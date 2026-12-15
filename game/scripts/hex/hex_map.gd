class_name HexMap
extends Node2D
## 직사각형 헥사 타일맵. 타일 그리기, 좌표 변환, 캐릭터 배치(점유) 관리.
##
## 그리기 구조 (성능): 매 프레임 다시 그리는 것이 없도록 레이어를 나눈다.
##   Tiles      — 모든 타일을 메시 하나로 (generate 때 1회 생성, 그리기 호출 1회)
##   Highlights — 행동 대상 칸 메시 (set_highlights 때만 재생성). 맥동은 투명도 트윈
##   Hover      — 육각형 하나(Polygon2D)를 마우스 아래 칸으로 옮기기만 함
##   AreaPreview — 범위형 대상 지정 중 범위 7칸 (메시 1개, 시작 시 1회 생성 → 위치만 이동)
##   EnemyOrders — 적 예정 행동: 보라 화살표·선 (턴 시작 시 1회 그림, 나타날 때 투명도 트윈)
##   OrderArrows — 접수된 이동 명령 화살표 + 공격 명령 빨간 선 + 충돌 예상 `!` 마커 (명령이 바뀔 때만 다시 그림)
##   Characters — 캐릭터들 (씬에 있음)
##   Effects    — 충돌 번쩍임·'충돌!' 글자 (CollisionPlayer 가 만들고 트윈 후 제거)
## 기획: design/systems/hex_map.md

signal hovered_tile_changed(hex: Vector2i, has_tile: bool)
## 맵 위(또는 맵 바깥)를 클릭. button 은 MOUSE_BUTTON_LEFT / RIGHT.
## 좌클릭은 '뗄 때' 발생하며, 누른 채 DRAG_THRESHOLD 이상 움직이면(드래그) 발생하지 않는다.
signal tile_clicked(hex: Vector2i, button: MouseButton)
## 좌클릭 드래그 중 마우스 이동량(화면 픽셀). 첫 신호는 누른 지점부터의 누적 이동량.
signal map_dragged(screen_delta: Vector2)

## 좌클릭을 누른 채 이만큼(화면 px) 움직이면 클릭이 아니라 드래그로 본다.
const DRAG_THRESHOLD := 8.0

@export var columns: int = 12
@export var rows: int = 9
@export var hex_size: float = 36.0

@export var tile_color_a := Color(0.27, 0.42, 0.30)
@export var tile_color_b := Color(0.31, 0.47, 0.33)
@export var outline_color := Color(0.12, 0.18, 0.13)
@export var hover_color := Color(1.0, 1.0, 1.0, 0.25)
## 명령 화살표
@export var arrow_color := Color(1.0, 0.85, 0.3)
@export var arrow_outline_color := Color(0.1, 0.08, 0.02, 0.9)
## 행동 대상 칸 하이라이트
@export var target_fill_color := Color(0.35, 0.85, 1.0, 0.35)
@export var target_outline_color := Color(0.55, 0.95, 1.0, 1.0)
## 공격 대상 칸 하이라이트 / 공격 명령 선
@export var attack_fill_color := Color(1.0, 0.25, 0.2, 0.32)
@export var attack_outline_color := Color(1.0, 0.4, 0.35, 1.0)
@export var attack_line_color := Color(1.0, 0.3, 0.25)
## 수리 (I-008): 대상 하이라이트·명령 선·링
@export var repair_fill_color := Color(0.3, 0.95, 0.45, 0.3)
@export var repair_outline_color := Color(0.45, 1.0, 0.55, 1.0)
@export var repair_line_color := Color(0.35, 0.95, 0.45)
## 적 예정 행동 (보라)
@export var enemy_color := Color(0.72, 0.45, 1.0)
const ENEMY_FADE_SEC := 0.2
## 범위형 공격 미리보기 (주황) / 접수된 범위 공격 채움
@export var area_preview_color := Color(1.0, 0.6, 0.15, 0.35)
@export var area_fill_alpha := 0.22
## 보안 1단계 적의 위험 범위 채움 투명도 (I-011)
@export var danger_fill_alpha := 0.16
## 탐지 연출 (I-011): 광역 범위 번쩍임 / 정밀 선 번쩍임 길이
@export var detect_flash_sec := 0.6
## 오브젝트 지정형 공격의 조준 링 반지름
@export var aim_ring_radius := 30.0
## 충돌 예상 `!` 마커
@export var warning_color := Color(1.0, 0.55, 0.1)
@export var warning_radius := 10.0
## 탐지 스캔 미리보기 채움 (I-016)
const SCAN_FILL := Color(0.45, 1.0, 0.6, 0.18)
## 자동 요격 선 (I-015, 노랑)
@export var intercept_color := Color(1.0, 0.92, 0.3)
## 요격기 설치 명령 (I-015): 대상 칸 초록 점선 육각
## 암초 융기 (I-014, 청록): 위험 구역 채움 + 실선 테두리 / 감지된 칸 진한 테두리 / 칸 안 글자
@export var uprising_color := Color(0.3, 0.85, 0.85)
const HAZARD_FILL := Color(0.3, 0.85, 0.85, 0.16)
const HAZARD_EDGE := Color(0.3, 0.85, 0.85, 0.55)
const HAZARD_FOUND := Color(0.1, 0.7, 0.7, 0.95)
const UPRISING_FONT_SIZE := 13
const UPRISING_DASH := 7.0

var _tiles: Dictionary[Vector2i, bool] = {}
var _occupants: Dictionary[Vector2i, Array] = {}  # 타일 → 그 위의 캐릭터들
var _arrows: Array = []
var _attacks: Array = []  # [[from, to], ...] 공격 명령 선
var _repairs: Array = []  # [[from, to], ...] 수리 명령 (초록 선 + 링)
var _installs: Array = []  # [칸, ...] 요격기 설치 명령 (초록 점선 육각, I-015)
var _enemy_moves: Array = []
var _enemy_attacks: Array = []
var _enemy_danger: Array = []  # 보안 1단계 적의 위험 범위 칸 (I-011, 옅은 보라 채움)
var _enemy_layer: Node2D
var _enemy_tween: Tween
var _highlight_attack := false
var _highlight_repair := false
var _warnings: Dictionary = {}  # 칸 → 예상 인원 (충돌 예상 `!` 마커)
var _hovered := Vector2i(999999, 999999)
var _highlights: Array[Vector2i] = []
var _last_mouse := Vector2(INF, INF)
var _left_down := false
var _dragging := false
var _press_pos := Vector2.ZERO

var _tile_layer: MeshInstance2D
var _highlight_layer: MeshInstance2D
var _hover_layer: Polygon2D
var _arrow_layer: Node2D
var _arrow_fill_layer: Node2D  # 아군 범위 채움 (캐릭터 뒤, R-027)
var _enemy_fill_layer: Node2D  # 적 범위·위험 채움 (캐릭터 뒤, R-027)
var _uprising_fill_layer: Node2D  # 융기 위험 범위 채움 (캐릭터 뒤, I-014)
var _uprising_layer: Node2D  # 융기 점선 테두리·글자 (캐릭터 앞, I-014)
var _uprisings: Array = []  # set_uprisings 입력
var _uprising_tween: Tween
var _area_layer: MeshInstance2D
var _area_center: Variant = null
var _path_layer: MeshInstance2D  # 행군 경로·돌진 미리보기 (I-018, 캐릭터 뒤 — 바뀔 때만 메시 교체)
var _path_cells: Array = []
var _scan_layer: MeshInstance2D  # 탐지 스캔 범위 미리보기 (I-016, 캐릭터 뒤)
var _scan_meshes: Dictionary[int, ArrayMesh] = {}  # 반경 → 메시 (처음 쓸 때 한 번 만듦)
var _scan_preview: Variant = null  # [중심, 반경] 또는 null
var _scans: Array = []  # [[중심, 반경], ...] 탐지·설치 명령의 스캔 범위 (초록 테두리)
var _pulse_tween: Tween

@onready var characters_root: Node2D = $Characters
var effects_root: Node2D


func _ready() -> void:
	_tile_layer = MeshInstance2D.new()
	_highlight_layer = MeshInstance2D.new()
	_hover_layer = Polygon2D.new()
	_arrow_layer = Node2D.new()
	_arrow_layer.name = "OrderArrows"
	_arrow_layer.draw.connect(_draw_arrows)
	_enemy_layer = Node2D.new()
	_enemy_layer.name = "EnemyOrders"
	_enemy_layer.draw.connect(_draw_enemy_orders)
	_arrow_fill_layer = Node2D.new()
	_arrow_fill_layer.name = "OrderFills"
	_arrow_fill_layer.draw.connect(_draw_arrow_fills)
	_enemy_fill_layer = Node2D.new()
	_enemy_fill_layer.name = "EnemyFills"
	_enemy_fill_layer.draw.connect(_draw_enemy_fills)
	_uprising_fill_layer = Node2D.new()
	_uprising_fill_layer.name = "UprisingFills"
	_uprising_fill_layer.draw.connect(_draw_uprising_fills)
	_uprising_layer = Node2D.new()
	_uprising_layer.name = "Uprisings"
	_uprising_layer.draw.connect(_draw_uprisings)
	_tile_layer.name = "Tiles"
	_highlight_layer.name = "Highlights"
	_hover_layer.name = "Hover"
	_area_layer = MeshInstance2D.new()
	_area_layer.name = "AreaPreview"
	_area_layer.visible = false
	_scan_layer = MeshInstance2D.new()
	_scan_layer.name = "ScanPreview"
	_scan_layer.visible = false
	_path_layer = MeshInstance2D.new()
	_path_layer.name = "PathPreview"
	_path_layer.visible = false
	for layer: Node2D in [_arrow_fill_layer, _enemy_fill_layer, _uprising_fill_layer, _scan_layer, _path_layer, _area_layer, _hover_layer, _highlight_layer, _tile_layer]:
		add_child(layer)
		move_child(layer, 0)
	# 명령 표시는 캐릭터 앞, 반투명 범위 채움만 캐릭터 뒤 (R-027). 최종 순서:
	# Tiles, Highlights, Hover, AreaPreview, ScanPreview, UprisingFills, EnemyFills, OrderFills, Characters, Uprisings, EnemyOrders, OrderArrows, Effects
	add_child(_uprising_layer)
	add_child(_enemy_layer)
	add_child(_arrow_layer)
	effects_root = Node2D.new()
	effects_root.name = "Effects"
	add_child(effects_root)  # Characters 위
	_hover_layer.visible = false
	_highlight_layer.visible = false
	generate()


func generate() -> void:
	_tiles.clear()
	for row in rows:
		for col in columns:
			_tiles[HexGrid.offset_to_axial(col, row)] = true
	var builder := HexMesh.new()
	for hex in _tiles:
		var c := tile_to_local(hex)
		var shade := tile_color_a if (hex.x + hex.y * 2) % 3 == 0 else tile_color_b
		builder.add_fill(c, hex_size - 1.0, shade)
		builder.add_ring(c, hex_size, hex_size - 1.2, outline_color)  # 이웃과 합쳐 약 2px 테두리
	_tile_layer.mesh = builder.build()
	_hover_layer.polygon = HexGrid.corners(hex_size)
	_hover_layer.color = hover_color
	var area := HexMesh.new()
	for hex: Vector2i in [Vector2i.ZERO] + HexGrid.neighbors(Vector2i.ZERO):
		var c := tile_to_local(hex)
		area.add_fill(c, hex_size * 0.92, area_preview_color)
		area.add_ring(c, hex_size * 0.92, hex_size * 0.92 - 2.0, Color(area_preview_color, 0.9))
	_area_layer.mesh = area.build()


## 범위 1 미리보기를 center 칸 중심으로 보여 줌 (위치만 이동).
func show_area_preview(center: Vector2i) -> void:
	_area_center = center
	_area_layer.position = tile_to_local(center)
	_area_layer.visible = true


func hide_area_preview() -> void:
	_area_center = null
	_area_layer.visible = false


## 행군 경로·돌진 칸 미리보기 (I-018): 칸들을 주황 반투명으로. 같은 칸 목록이면 다시 만들지 않음.
func show_path_preview(cells: Array) -> void:
	if cells == _path_cells and _path_layer.visible:
		return
	_path_cells = cells.duplicate()
	var m := HexMesh.new()
	for t: Vector2i in cells:
		var c := tile_to_local(t)
		m.add_fill(c, hex_size * 0.92, area_preview_color)
		m.add_ring(c, hex_size * 0.92, hex_size * 0.92 - 2.0, Color(area_preview_color, 0.9))
	_path_layer.mesh = m.build()
	_path_layer.visible = not cells.is_empty()


func hide_path_preview() -> void:
	_path_cells = []
	_path_layer.visible = false


func get_path_preview() -> Array:
	return _path_cells.duplicate() if _path_layer.visible else []


## 탐지 스캔 범위 미리보기 (I-016): 중심 칸 반경 radius 를 옅은 초록으로. 위치·메시만 바꿈.
## 맵 밖 칸까지 그려지는 것은 허용 (중심 기준 모양).
func show_scan_preview(center: Vector2i, radius: int) -> void:
	if not _scan_meshes.has(radius):
		var b := HexMesh.new()
		for dq in range(-radius, radius + 1):
			for dr in range(maxi(-radius, -dq - radius), mini(radius, -dq + radius) + 1):
				var c := tile_to_local(Vector2i(dq, dr)) - tile_to_local(Vector2i.ZERO)
				b.add_fill(c, hex_size * 0.92, SCAN_FILL)
				b.add_ring(c, hex_size * 0.92, hex_size * 0.92 - 1.5, Color(repair_line_color, 0.7))
		_scan_meshes[radius] = b.build()
	_scan_layer.mesh = _scan_meshes[radius]
	_scan_layer.position = tile_to_local(center)
	_scan_layer.visible = true
	_scan_preview = [center, radius]


func hide_scan_preview() -> void:
	_scan_layer.visible = false
	_scan_preview = null


## [중심, 반경] 또는 null (테스트용).
func get_scan_preview() -> Variant:
	return _scan_preview


## 미리보기 중심 칸 (안 보이면 null).
func get_area_preview() -> Variant:
	return _area_center


func get_tile_mesh() -> ArrayMesh:
	return _tile_layer.mesh


func has_tile(hex: Vector2i) -> bool:
	return _tiles.has(hex)


func tile_count() -> int:
	return _tiles.size()


func get_tiles() -> Array[Vector2i]:
	return _tiles.keys()


## 타일 집합 (Vector2i → true). 충돌 계산 입력용 — 수정하지 말 것.
func get_tile_set() -> Dictionary:
	return _tiles


func tile_to_local(hex: Vector2i) -> Vector2:
	return HexGrid.axial_to_pixel(hex, hex_size)


func local_to_tile(p: Vector2) -> Vector2i:
	return HexGrid.pixel_to_axial(p, hex_size)


## 맵 전체가 차지하는 영역 (로컬 좌표).
func get_bounds() -> Rect2:
	var rect := Rect2()
	var first := true
	var half := Vector2(HexGrid.SQRT3 / 2.0 * hex_size, hex_size)
	for hex in _tiles:
		var c := tile_to_local(hex)
		var r := Rect2(c - half, half * 2.0)
		rect = r if first else rect.merge(r)
		first = false
	return rect


# --- 캐릭터 배치 -------------------------------------------------------
# 한 타일에는 1명. 명령 실행 중에만 잠깐 겹치고(이동 단계), 충돌 해소가 끝나면
# 항상 1칸 1명이 된다. → design/systems/collision.md

## 타일 위 캐릭터 (겹쳐 있으면 가장 나중에 온 캐릭터). 없으면 null.
func get_character_at(hex: Vector2i) -> Character:
	var list: Array = _occupants.get(hex, [])
	return list.back() if not list.is_empty() else null


func get_characters_at(hex: Vector2i) -> Array[Character]:
	var result: Array[Character] = []
	result.assign(_occupants.get(hex, []))
	return result


func is_free(hex: Vector2i) -> bool:
	return has_tile(hex) and not _occupants.has(hex)


## 캐릭터를 타일에 놓는다. 맵 밖이거나 이미 다른 캐릭터가 있으면 false.
func place_character(ch: Character, hex: Vector2i) -> bool:
	if not is_free(hex):
		return false
	if ch.get_parent() != characters_root:
		if ch.get_parent():
			ch.get_parent().remove_child(ch)
		characters_root.add_child(ch)
	_vacate(ch)
	_occupy(ch, hex)
	ch.position = tile_to_local(hex)
	return true


## 다른 오브젝트가 있어도 그 칸에 겹쳐 놓는다 (암초 융기·설치 등 생성, I-014). 겹침은 충돌 해소로 풀린다.
func add_stacked(ch: Character, hex: Vector2i) -> void:
	if ch.get_parent() != characters_root:
		if ch.get_parent():
			ch.get_parent().remove_child(ch)
		characters_root.add_child(ch)
	_vacate(ch)
	_occupy(ch, hex)
	ch.position = tile_to_local(hex)


## 연출 겹침 (R-041): true 면 move_character·set_character_tile 은 화면(노드 위치)만 — 칸 점유는 TurnManager 가
## 계산 때 place_logical / drop_character 로 바로 확정한다.
var visual_only := false


## 칸 점유만 옮긴다 (visual_only 와 무관 — 계산 결과 확정용).
func place_logical(ch: Character, hex: Vector2i) -> void:
	_vacate(ch)
	_occupy(ch, hex)


## 점유에서만 뺀다 (노드는 남아 흐려지는 연출 뒤 remove_character / queue_free).
func drop_character(ch: Character) -> void:
	if ch in _occupants.get(ch.tile, []):
		_vacate(ch)


func remove_character(ch: Character) -> void:
	_vacate(ch)
	if ch.get_parent() == characters_root:
		characters_root.remove_child(ch)


## 캐릭터를 다른 타일로 옮기고 이동 애니메이션 Tween 을 돌려준다. 이동 불가면 null.
## 점유 정보는 즉시 갱신된다. allow_stack 이면 다른 캐릭터가 있는 칸에도 겹쳐 선다.
func move_character(ch: Character, hex: Vector2i, duration: float, allow_stack := false) -> Tween:
	if visual_only and has_tile(hex):  # 화면만 (R-041)
		var tw := ch.create_tween()
		tw.tween_property(ch, "position", tile_to_local(hex), duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		return tw
	if not has_tile(hex) or not _is_at(ch, ch.tile):
		return null
	if not allow_stack and not is_free(hex):
		return null
	_vacate(ch)
	_occupy(ch, hex)
	var tween := ch.create_tween()
	tween.tween_property(ch, "position", tile_to_local(hex), duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tween


## 점유 정보만 옮긴다 (위치 애니메이션은 호출한 쪽에서). 겹침 허용 — 충돌 연출용.
func set_character_tile(ch: Character, hex: Vector2i) -> void:
	if visual_only or not _is_at(ch, ch.tile):
		return
	_vacate(ch)
	_occupy(ch, hex)


func get_characters() -> Array[Character]:
	var result: Array[Character] = []
	for list in _occupants.values():
		result.append_array(list)
	return result


func _is_at(ch: Character, hex: Vector2i) -> bool:
	return ch in _occupants.get(hex, [])


func _occupy(ch: Character, hex: Vector2i) -> void:
	if not _occupants.has(hex):
		_occupants[hex] = []
	_occupants[hex].append(ch)
	ch.tile = hex


func _vacate(ch: Character) -> void:
	var list: Array = _occupants.get(ch.tile, [])
	list.erase(ch)
	if list.is_empty():
		_occupants.erase(ch.tile)


# --- 명령 화살표 ---------------------------------------------------------

## 이동 명령 화살표. moves: [[from: Vector2i, to: Vector2i], ...]
## warnings: 충돌 예상 칸 → 예상 인원 (`!` 마커). 명령이 바뀔 때만 다시 그린다.
## attacks: [[from, to, "object"/"tile", 범위], ...] 공격 명령 (빨간 선 + 오브젝트는 조준 링, 칸은 테두리,
## 범위형은 범위 칸 채움). 앞의 두 값만 있으면 칸 지정·범위 0.
## repairs: [[from, to], ...] 수리 명령 (초록 선 + 대상 둘레 링).
## scans: [[중심, 반경], ...] 탐지 명령의 스캔 범위 (초록 테두리, I-016).
func set_order_arrows(moves: Array, warnings: Dictionary = {}, attacks: Array = [], repairs: Array = [],
		installs: Array = [], scans: Array = []) -> void:
	_arrows = moves.duplicate()
	_warnings = warnings.duplicate()
	_attacks = attacks.duplicate()
	_repairs = repairs.duplicate()
	_installs = installs.duplicate()
	_scans = scans.duplicate()
	_arrow_layer.queue_redraw()
	_arrow_fill_layer.queue_redraw()


func get_collision_warnings() -> Dictionary:
	return _warnings.duplicate()


## 첫 명령 때 끊김 방지: 시작 시 화살표를 거의 투명하게 한 번 그려 둔다.
func prewarm_arrows() -> void:
	if not _arrows.is_empty():
		return
	_arrow_layer.modulate.a = 0.01
	_arrow_fill_layer.modulate.a = 0.01
	set_order_arrows([[Vector2i(0, 0), Vector2i(1, 0)]], { Vector2i(1, 0): 2 },
			[[Vector2i(0, 0), Vector2i(2, 0)], [Vector2i(0, 1), Vector2i(1, 1), "object", 0], [Vector2i(0, 2), Vector2i(2, 2), "tile", 1]])
	await get_tree().process_frame
	await get_tree().process_frame
	_arrow_layer.modulate.a = 1.0
	_arrow_fill_layer.modulate.a = 1.0
	if _arrows == [[Vector2i(0, 0), Vector2i(1, 0)]]:
		set_order_arrows([])


func get_order_arrows() -> Array:
	return _arrows.duplicate()


func get_attack_lines() -> Array:
	return _attacks.duplicate()


func get_repair_lines() -> Array:
	return _repairs.duplicate()


## 적 예정 행동 표시 (보라). fade 면 0.2초에 걸쳐 나타남.
## danger: 보안 1단계 적의 위험 범위 칸 (I-011) — 옅은 보라 채움 하나로 그림.
func set_enemy_orders(moves: Array, attacks: Array, fade := false, danger: Array = []) -> void:
	_enemy_moves = moves.duplicate()
	_enemy_attacks = attacks.duplicate()
	_enemy_danger = danger.duplicate()
	_enemy_layer.queue_redraw()
	_enemy_fill_layer.queue_redraw()
	if _enemy_tween:
		_enemy_tween.kill()
	_enemy_layer.modulate.a = 1.0
	_enemy_fill_layer.modulate.a = 1.0
	if fade:
		_enemy_layer.modulate.a = 0.0
		_enemy_fill_layer.modulate.a = 0.0
		_enemy_tween = create_tween().set_parallel()
		_enemy_tween.tween_property(_enemy_layer, "modulate:a", 1.0, ENEMY_FADE_SEC)
		_enemy_tween.tween_property(_enemy_fill_layer, "modulate:a", 1.0, ENEMY_FADE_SEC)


## 암초 융기 표시 (I-014). items: [{ "exact": 칸 또는 null, "area": [칸], "label_at": 칸, "text": 글자, "eye": bool }].
## area 면 옅은 청록 채움 + 실선 테두리 (위험 구역), exact 면 진한 청록 테두리 (감지된 칸). 글자는 label_at 칸 안 ("" 이면 없음). fade 면 0.2초에 걸쳐 나타남. 바뀔 때만 다시 그림.
func set_uprisings(items: Array, fade := false) -> void:
	_uprisings = items.duplicate(true)
	_uprising_fill_layer.queue_redraw()
	_uprising_layer.queue_redraw()
	for child in _uprising_layer.get_children():
		_uprising_layer.remove_child(child)
		child.queue_free()
	for it: Dictionary in _uprisings:
		if it.text == "":
			continue
		var label := Label.new()
		label.text = it.text
		label.add_theme_font_size_override("font_size", UPRISING_FONT_SIZE)
		label.add_theme_color_override("font_color", uprising_color.lightened(0.5))
		label.add_theme_color_override("font_outline_color", Color(0.02, 0.1, 0.1))
		label.add_theme_constant_override("outline_size", 4)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.size = Vector2(64, 18)
		label.position = tile_to_local(it.label_at) + Vector2(-32, hex_size * 0.28)
		_uprising_layer.add_child(label)
		if it.get("eye", false):
			var eye := Character.EyeIcon.new()
			eye.position = label.position + Vector2(label.size.x - 2.0, 9.0)
			_uprising_layer.add_child(eye)
	if _uprising_tween:
		_uprising_tween.kill()
	for layer in [_uprising_layer, _uprising_fill_layer]:
		layer.modulate.a = 1.0
	if fade and not _uprisings.is_empty():
		_uprising_tween = create_tween().set_parallel()
		for layer in [_uprising_layer, _uprising_fill_layer]:
			layer.modulate.a = 0.0
			_uprising_tween.tween_property(layer, "modulate:a", 1.0, ENEMY_FADE_SEC)


func get_uprisings() -> Array:
	return _uprisings.duplicate(true)


func _draw_uprising_fills() -> void:
	var tiles := {}
	for it: Dictionary in _uprisings:
		for t: Vector2i in it.get("area", []):
			tiles[t] = true
	if not tiles.is_empty():
		_fill_tiles(_uprising_fill_layer, tiles.keys(), HAZARD_FILL, HAZARD_EDGE)


## 감지된 칸: 진한 청록 육각 테두리 (선분 묶음 하나).
func _draw_uprisings() -> void:
	var edges := PackedVector2Array()
	var corners := HexGrid.corners(hex_size * 0.86)
	for it: Dictionary in _uprisings:
		if it.get("exact") == null:
			continue
		var c := tile_to_local(it.exact)
		for i in corners.size():
			edges.append(c + corners[i])
			edges.append(c + corners[(i + 1) % corners.size()])
	if not edges.is_empty():
		_uprising_layer.draw_multiline(edges, HAZARD_FOUND, 3.5)


func get_enemy_order_lines() -> Dictionary:
	return { "moves": _enemy_moves.duplicate(), "attacks": _enemy_attacks.duplicate(), "danger": _enemy_danger.duplicate() }


## 반투명 채움은 캐릭터 뒤 레이어에 (캐릭터가 물들지 않게, R-027).
func _draw_enemy_fills() -> void:
	if not _enemy_danger.is_empty():
		_fill_tiles(_enemy_fill_layer, _enemy_danger, Color(enemy_color, danger_fill_alpha), Color(enemy_color, 0.35))
	for m in _enemy_attacks:
		_draw_area_fill(_enemy_fill_layer, m, enemy_color)


func _draw_arrow_fills() -> void:
	for m in _attacks:
		_draw_area_fill(_arrow_fill_layer, m, attack_line_color)
	if not _scans.is_empty():  # 탐지 스캔 범위 (I-016): 거의 투명한 채움 + 초록 테두리, 한 번에
		var tiles: Array = []
		for s: Array in _scans:
			for t in HexGrid.range_tiles(s[0], int(s[1])):
				if has_tile(t) and not t in tiles:
					tiles.append(t)
		_fill_tiles(_arrow_fill_layer, tiles, Color(repair_line_color, 0.06), Color(repair_line_color, 0.8))


## 명령의 스캔 범위 [[중심, 반경], ...] (테스트용).
func get_scan_lines() -> Array:
	return _scans.duplicate()


func _draw_enemy_orders() -> void:
	var rigid_dashes := PackedVector2Array()
	for m in _enemy_moves:
		if m.size() > 2 and m[2] is Array:  # 게걸음 (I-017 2부): [from, to, 목표 모양 칸, 앞 칸]
			rigid_dashes.append_array(_dashed_hexes(m[2]))
			_draw_rigid_step(_enemy_layer, m, enemy_color)
			continue
		_draw_move_arrow(_enemy_layer, m[0], m[1], enemy_color, m.size() > 2 and m[2] == "leap")
	if not rigid_dashes.is_empty():
		_enemy_layer.draw_multiline(rigid_dashes, enemy_color, 2.5)
	for m in _enemy_attacks:
		_draw_attack_line(_enemy_layer, m, enemy_color)


func _draw_arrows() -> void:
	for m in _arrows:
		if m.size() > 3 and m[3] is Array and not (m[3] as Array).is_empty():  # 행군·돌진 (I-018): [from, to, 종류, path]
			_draw_path_arrow(_arrow_layer, m[0], m[3], arrow_color, m[2] == "dash")
			continue
		_draw_move_arrow(_arrow_layer, m[0], m[1], arrow_color, m.size() > 2 and m[2] == "leap")
	for m in _attacks:
		_draw_attack_line(_arrow_layer, m, attack_line_color)
	for m in _repairs:
		_draw_attack_line(_arrow_layer, [m[0], m[1], "object", 0], repair_line_color)
	if not _installs.is_empty():
		_arrow_layer.draw_multiline(_dashed_hexes(_installs), repair_line_color, 3.0)
	for hex: Vector2i in _warnings:
		_draw_warning(tile_to_local(hex) + Vector2(hex_size * 0.42, -hex_size * 0.5))


func get_install_marks() -> Array:
	return _installs.duplicate()


## 게걸음 예고 (I-017 2부): 중심 → 목표 중심 화살표 (제자리 회전이면 없음) + 목표 중심에서 앞 칸 쪽 짧은 눈금.
func _draw_rigid_step(layer: Node2D, m: Array, color: Color) -> void:
	var c := tile_to_local(m[1])
	if m[0] != m[1]:
		var a := tile_to_local(m[0])
		var dir := (c - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var tip := c - dir * 10.0
		var head_base := tip - dir * 16.0
		var head := PackedVector2Array([tip, head_base + side * 11.0, head_base - side * 11.0])
		layer.draw_line(a + dir * 16.0, head_base, arrow_outline_color, 10.0)
		layer.draw_colored_polygon(_grow(head, 2.5), arrow_outline_color)
		layer.draw_line(a + dir * 16.0, head_base + dir, color, 5.0)
		layer.draw_colored_polygon(head, color)
	var f := (tile_to_local(m[3]) - c).normalized()
	layer.draw_line(c + f * hex_size * 0.35, c + f * hex_size * 0.95, arrow_outline_color, 8.0)
	layer.draw_line(c + f * hex_size * 0.35, c + f * hex_size * 0.95, color, 4.0)


## 여러 칸 이동 화살표 (I-018): 출발 → 경로 칸들을 잇는 꺾인 선 + 마지막 칸 화살표 머리. 돌진은 폭 1.5배 직선.
func _draw_path_arrow(layer: Node2D, from: Vector2i, path: Array, color: Color, dash := false) -> void:
	var w := 1.5 if dash else 1.0
	var pts := PackedVector2Array([tile_to_local(from)])
	for t: Vector2i in path:
		pts.append(tile_to_local(t))
	var b := pts[pts.size() - 1]
	var dir := (b - pts[pts.size() - 2]).normalized()
	var side := Vector2(-dir.y, dir.x)
	var tip := b - dir * 6.0
	var head_base := tip - dir * 16.0
	pts[0] = pts[0] + (pts[1] - pts[0]).normalized() * 16.0
	pts[pts.size() - 1] = head_base
	var head := PackedVector2Array([tip, head_base + side * 11.0 * w, head_base - side * 11.0 * w])
	layer.draw_polyline(pts, arrow_outline_color, 10.0 * w)
	layer.draw_colored_polygon(_grow(head, 2.5), arrow_outline_color)
	layer.draw_polyline(pts, color, 5.0 * w)
	layer.draw_colored_polygon(head, color)


## 칸들의 점선 육각 테두리 (선분 묶음 하나로 그릴 점 목록).
func _dashed_hexes(tiles: Array) -> PackedVector2Array:
	var dashes := PackedVector2Array()
	var corners := HexGrid.corners(hex_size * 0.86)
	for t: Vector2i in tiles:
		var c := tile_to_local(t)
		for i in corners.size():
			var a: Vector2 = c + corners[i]
			var b: Vector2 = c + corners[(i + 1) % corners.size()]
			var n := maxi(1, int(a.distance_to(b) / (UPRISING_DASH * 2.0)))
			for k in n:
				dashes.append(a.lerp(b, (k + 0.15) / n))
				dashes.append(a.lerp(b, (k + 0.65) / n))
	return dashes


## 이동 화살표 + 도착 칸 테두리. leap 이면 화살표 머리 뒤에 작은 호 (도약, I-012).
func _draw_move_arrow(layer: Node2D, from: Vector2i, to: Vector2i, color: Color, leap := false) -> void:
	var a := tile_to_local(from)
	var b := tile_to_local(to)
	var dir := (b - a).normalized()
	var start := a + dir * 16.0
	var tip := b - dir * 6.0
	var head_base := tip - dir * 16.0
	var side := Vector2(-dir.y, dir.x)
	var head := PackedVector2Array([tip, head_base + side * 11.0, head_base - side * 11.0])
	# 도착 칸 테두리
	var ring := PackedVector2Array()
	for p in HexGrid.corners(hex_size * 0.86):
		ring.append(b + p)
	ring.append(ring[0])
	layer.draw_polyline(ring, Color(color, 0.75), 2.5, true)
	# 테두리 → 본체 순서로 그려 어떤 타일 색 위에서도 보이게
	layer.draw_line(start, head_base, arrow_outline_color, 10.0)
	layer.draw_colored_polygon(_grow(head, 2.5), arrow_outline_color)
	layer.draw_line(start, head_base + dir, color, 5.0)
	layer.draw_colored_polygon(head, color)
	if leap:  # 도약 표시: 화살표 몸통 가운데 위로 솟은 호
		var mid := (start + head_base) / 2.0
		var up := -side if side.y > 0.0 else side
		layer.draw_arc(mid + up * 2.0, 12.0, up.angle() - PI * 0.45, up.angle() + PI * 0.45, 10, arrow_outline_color, 6.0, true)
		layer.draw_arc(mid + up * 2.0, 12.0, up.angle() - PI * 0.45, up.angle() + PI * 0.45, 10, color, 3.0, true)


## 공격 선 + 대상 표시. m = [from, to, kind, area]:
## 오브젝트 지정형 = 대상 캐릭터 둘레 조준 링, 타일 지정형 = 칸 테두리, 범위형 = 범위 칸 채움 + 테두리.
func _draw_attack_line(layer: Node2D, m: Array, color: Color) -> void:
	var from: Vector2i = m[0]
	var to: Vector2i = m[1]
	var kind: String = m[2] if m.size() > 2 else "tile"
	var area: int = m[3] if m.size() > 3 else 0
	var a := tile_to_local(from)
	var b := tile_to_local(to)
	var dir := (b - a).normalized()
	var end_gap := 12.0
	if kind == "object":
		end_gap = aim_ring_radius
		layer.draw_arc(b, aim_ring_radius, 0, TAU, 32, arrow_outline_color, 6.0, true)
		layer.draw_arc(b, aim_ring_radius, 0, TAU, 32, color, 3.0, true)
		var ticks := PackedVector2Array()  # 조준 눈금 4개를 한 번에
		for k in 4:
			var v := Vector2.RIGHT.rotated(TAU * k / 4.0)
			ticks.append(b + v * (aim_ring_radius - 6.0))
			ticks.append(b + v * (aim_ring_radius + 6.0))
		layer.draw_multiline(ticks, color, 3.0)
	else:
		# 범위 칸 테두리는 선분 묶음 하나 (채움은 _draw_area_fill 이 캐릭터 뒤에)
		var corners := HexGrid.corners(hex_size * 0.86)
		var edges := PackedVector2Array()
		if area >= 1:
			for t in HexGrid.neighbors(to):
				if not has_tile(t):
					continue
				var c := tile_to_local(t)
				for i in corners.size():
					edges.append(c + corners[i])
					edges.append(c + corners[(i + 1) % corners.size()])
		if not edges.is_empty():
			layer.draw_multiline(edges, color, 2.0)
		var ring := PackedVector2Array()
		for q in corners:
			ring.append(b + q)
		ring.append(ring[0])
		layer.draw_polyline(ring, color, 3.0, true)
	if from == to:
		return  # 자기 자신 대상 (광역 탐지 표시 = 링만)
	layer.draw_line(a + dir * 16.0, b - dir * end_gap, arrow_outline_color, 7.0)
	layer.draw_line(a + dir * 16.0, b - dir * end_gap, color, 3.5)


## 범위형 공격의 범위 칸 채움 (중심+이웃). 삼각형 배열 하나 = 그리기 호출 1개.
func _draw_area_fill(layer: Node2D, m: Array, color: Color) -> void:
	var kind: String = m[2] if m.size() > 2 else "tile"
	var area: int = m[3] if m.size() > 3 else 0
	if kind == "object" or area < 1:
		return
	var to: Vector2i = m[1]
	var tiles: Array[Vector2i] = [to]
	tiles.append_array(HexGrid.neighbors(to))
	var corners := HexGrid.corners(hex_size * 0.86)
	var points := PackedVector2Array()
	var indices := PackedInt32Array()
	for t in tiles:
		if not has_tile(t):
			continue
		var c := tile_to_local(t)
		var base := points.size()
		for i in corners.size():
			points.append(c + corners[i])
			if i >= 2:
				indices.append_array([base, base + i - 1, base + i])
	var colors := PackedColorArray()
	colors.resize(points.size())
	colors.fill(Color(color, area_fill_alpha))
	RenderingServer.canvas_item_add_triangle_array(layer.get_canvas_item(), indices, points, colors)


## 칸 채움(삼각형 배열 하나) + 테두리(선분 묶음 하나). 맵 밖 칸은 건너뜀. 칸 수와 무관하게 그리기 호출 2개.
func _fill_tiles(layer: CanvasItem, tiles: Array, fill: Color, edge: Color) -> void:
	var corners := HexGrid.corners(hex_size * 0.86)
	var points := PackedVector2Array()
	var indices := PackedInt32Array()
	var edges := PackedVector2Array()
	for t: Vector2i in tiles:
		if not has_tile(t):
			continue
		var c := tile_to_local(t)
		var base := points.size()
		for i in corners.size():
			points.append(c + corners[i])
			edges.append(c + corners[i])
			edges.append(c + corners[(i + 1) % corners.size()])
			if i >= 2:
				indices.append_array([base, base + i - 1, base + i])
	if points.is_empty():
		return
	var colors := PackedColorArray()
	colors.resize(points.size())
	colors.fill(fill)
	RenderingServer.canvas_item_add_triangle_array(layer.get_canvas_item(), indices, points, colors)
	layer.draw_multiline(edges, edge, 1.5)


## 칸 묶음을 잠깐 칠했다가 흐리게 지움 (광역 탐지 범위·탐지 연출, I-011). 한 번만 그리고 투명도 트윈.
func flash_tiles(tiles: Array, color: Color, sec := -1.0) -> Node2D:
	var node := _Flash.new()
	node.map = self
	node.tiles = tiles.duplicate()
	node.color = color
	effects_root.add_child(node)
	var tw := node.create_tween()
	tw.tween_property(node, "modulate:a", 0.0, detect_flash_sec if sec < 0.0 else sec) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(node.queue_free)
	return node


## 두 칸 사이 선을 잠깐 그렸다가 흐리게 지움 (정밀 탐지 연출, I-011).
func flash_line(from: Vector2i, to: Vector2i, color: Color, sec := -1.0) -> Node2D:
	var node := _Flash.new()
	node.map = self
	node.line = [tile_to_local(from), tile_to_local(to)]
	node.color = color
	effects_root.add_child(node)
	var tw := node.create_tween()
	tw.tween_property(node, "modulate:a", 0.0, detect_flash_sec if sec < 0.0 else sec).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(node.queue_free)
	return node


class _Flash extends Node2D:
	var map: HexMap
	var tiles: Array = []
	var line: Array = []
	var color := Color.WHITE

	func _draw() -> void:
		if not tiles.is_empty():
			map._fill_tiles(self, tiles, Color(color, 0.35), color)
		if line.size() == 2:
			draw_line(line[0], line[1], map.arrow_outline_color, 8.0)
			draw_line(line[0], line[1], color, 4.0)


## 충돌 예상 `!` 마커: 주황 원 + 느낌표 (글꼴 없이 도형으로).
func _draw_warning(c: Vector2) -> void:
	var r := warning_radius
	_arrow_layer.draw_circle(c, r + 2.0, arrow_outline_color)
	_arrow_layer.draw_circle(c, r, warning_color)
	_arrow_layer.draw_rect(Rect2(c + Vector2(-1.5, -r * 0.62), Vector2(3.0, r * 0.8)), Color.WHITE)
	_arrow_layer.draw_rect(Rect2(c + Vector2(-1.5, r * 0.32), Vector2(3.0, 3.0)), Color.WHITE)


## 삼각형을 중심에서 바깥으로 d 만큼 키운다 (테두리용).
static func _grow(tri: PackedVector2Array, d: float) -> PackedVector2Array:
	var c := (tri[0] + tri[1] + tri[2]) / 3.0
	var out := PackedVector2Array()
	for p in tri:
		out.append(p + (p - c).normalized() * d)
	return out


# --- 하이라이트 ---------------------------------------------------------

## attack: 공격 대상이면 빨간색, repair: 수리 대상이면 초록색 (이동은 하늘색).
func set_highlights(tiles: Array[Vector2i], attack := false, repair := false) -> void:
	_highlights = tiles.duplicate()
	_highlight_attack = attack
	_highlight_repair = repair
	var fill := attack_fill_color if attack else (repair_fill_color if repair else target_fill_color)
	var outline := attack_outline_color if attack else (repair_outline_color if repair else target_outline_color)
	var builder := HexMesh.new()
	for hex in _highlights:
		var c := tile_to_local(hex)
		builder.add_fill(c, hex_size * 0.92, fill)
		builder.add_ring(c, hex_size * 0.92, hex_size * 0.92 - 3.0, outline)
	_highlight_layer.mesh = builder.build()
	_highlight_layer.visible = not _highlights.is_empty()
	_restart_pulse()


func clear_highlights() -> void:
	set_highlights([])


func get_highlights() -> Array[Vector2i]:
	return _highlights.duplicate()


func is_attack_highlight() -> bool:
	return _highlight_attack and not _highlights.is_empty()


func is_repair_highlight() -> bool:
	return _highlight_repair and not _highlights.is_empty()


## 하이라이트 맥동: 메시를 다시 그리지 않고 레이어 투명도만 바꾼다.
func _restart_pulse() -> void:
	if _pulse_tween:
		_pulse_tween.kill()
		_pulse_tween = null
	_highlight_layer.modulate.a = 1.0
	if _highlights.is_empty():
		return
	_pulse_tween = create_tween().set_loops()
	_pulse_tween.tween_property(_highlight_layer, "modulate:a", 0.55, 0.6).set_trans(Tween.TRANS_SINE)
	_pulse_tween.tween_property(_highlight_layer, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)


func is_highlight_pulsing() -> bool:
	return _pulse_tween != null and _pulse_tween.is_running()


# --- 호버 ---------------------------------------------------------------

func _process(_delta: float) -> void:
	# 카메라가 움직여도 마우스 아래 타일이 맞도록 확인. 마우스(화면 좌표)도 카메라도 그대로면 건너뜀
	var mouse := get_local_mouse_position()
	if mouse == _last_mouse:
		return
	_last_mouse = mouse
	_update_hover()


## 맵 입력(호버·클릭·드래그) 켜기/끄기. 끄면 호버 강조도 숨긴다 (게임 종료 시).
func set_input_enabled(enabled: bool) -> void:
	set_process(enabled)
	set_process_input(enabled)
	set_process_unhandled_input(enabled)
	_left_down = false
	_dragging = false
	if not enabled:
		_hover_layer.visible = false
		_hovered = Vector2i(999999, 999999)


func is_input_enabled() -> bool:
	return is_processing_unhandled_input()


## 호버 정보 다시 알림 (마우스 아래 칸의 내용이 바뀌었을 때: 명령 변경, 캐릭터 제거 등).
func refresh_hover() -> void:
	hovered_tile_changed.emit(_hovered, has_tile(_hovered))


func _update_hover() -> void:
	var hex := local_to_tile(get_local_mouse_position())
	if hex == _hovered:
		return
	_hovered = hex
	_hover_layer.visible = has_tile(hex)
	_hover_layer.position = tile_to_local(hex)
	hovered_tile_changed.emit(hex, has_tile(hex))


# --- 입력 / 그리기 -----------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			# 클릭/드래그 판정은 뗄 때까지 미룬다 (_input 에서 이어서 처리)
			_left_down = true
			_dragging = false
			_press_pos = mb.position
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			tile_clicked.emit(local_to_tile(get_local_mouse_position()), mb.button_index)
			get_viewport().set_input_as_handled()


## 맵에서 누른 좌클릭의 이동·떼기는 UI(패널 등) 위를 지나도 끝까지 따라간다.
func _input(event: InputEvent) -> void:
	if not _left_down:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			map_dragged.emit(mm.relative)
		elif mm.position.distance_to(_press_pos) >= DRAG_THRESHOLD:
			_dragging = true
			map_dragged.emit(mm.position - _press_pos)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and not event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var was_drag := _dragging
		_left_down = false
		_dragging = false
		get_viewport().set_input_as_handled()
		if not was_drag:
			tile_clicked.emit(local_to_tile(get_local_mouse_position()), MOUSE_BUTTON_LEFT)


func is_dragging() -> bool:
	return _dragging

