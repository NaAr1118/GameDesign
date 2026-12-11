class_name HexMap
extends Node2D
## 직사각형 헥사 타일맵. 타일 그리기, 좌표 변환, 캐릭터 배치(점유) 관리.
##
## 그리기 구조 (성능): 매 프레임 다시 그리는 것이 없도록 레이어를 나눈다.
##   Tiles      — 모든 타일을 메시 하나로 (generate 때 1회 생성, 그리기 호출 1회)
##   Highlights — 행동 대상 칸 메시 (set_highlights 때만 재생성). 맥동은 투명도 트윈
##   Hover      — 육각형 하나(Polygon2D)를 마우스 아래 칸으로 옮기기만 함
##   Characters — 캐릭터들 (씬에 있음)
## 기획: design/systems/hex_map.md

signal hovered_tile_changed(hex: Vector2i, has_tile: bool)
## 맵 위(또는 맵 바깥)를 클릭. button 은 MOUSE_BUTTON_LEFT / RIGHT.
signal tile_clicked(hex: Vector2i, button: MouseButton)

@export var columns: int = 12
@export var rows: int = 9
@export var hex_size: float = 36.0

@export var tile_color_a := Color(0.27, 0.42, 0.30)
@export var tile_color_b := Color(0.31, 0.47, 0.33)
@export var outline_color := Color(0.12, 0.18, 0.13)
@export var hover_color := Color(1.0, 1.0, 1.0, 0.25)
## 행동 대상 칸 하이라이트
@export var target_fill_color := Color(0.35, 0.85, 1.0, 0.35)
@export var target_outline_color := Color(0.55, 0.95, 1.0, 1.0)

var _tiles: Dictionary[Vector2i, bool] = {}
var _occupants: Dictionary[Vector2i, Character] = {}
var _hovered := Vector2i(999999, 999999)
var _highlights: Array[Vector2i] = []
var _last_mouse := Vector2(INF, INF)

var _tile_layer: MeshInstance2D
var _highlight_layer: MeshInstance2D
var _hover_layer: Polygon2D
var _pulse_tween: Tween

@onready var characters_root: Node2D = $Characters


func _ready() -> void:
	_tile_layer = MeshInstance2D.new()
	_highlight_layer = MeshInstance2D.new()
	_hover_layer = Polygon2D.new()
	_tile_layer.name = "Tiles"
	_highlight_layer.name = "Highlights"
	_hover_layer.name = "Hover"
	for layer: Node2D in [_hover_layer, _highlight_layer, _tile_layer]:
		add_child(layer)
		move_child(layer, 0)  # 최종 순서: Tiles, Highlights, Hover, Characters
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


func get_tile_mesh() -> ArrayMesh:
	return _tile_layer.mesh


func has_tile(hex: Vector2i) -> bool:
	return _tiles.has(hex)


func tile_count() -> int:
	return _tiles.size()


func get_tiles() -> Array[Vector2i]:
	return _tiles.keys()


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

func get_character_at(hex: Vector2i) -> Character:
	return _occupants.get(hex)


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
	if _occupants.get(ch.tile) == ch:
		_occupants.erase(ch.tile)
	_occupants[hex] = ch
	ch.tile = hex
	ch.position = tile_to_local(hex)
	return true


func remove_character(ch: Character) -> void:
	if _occupants.get(ch.tile) == ch:
		_occupants.erase(ch.tile)
	if ch.get_parent() == characters_root:
		characters_root.remove_child(ch)


## 캐릭터를 다른 타일로 옮기고 이동 애니메이션 Tween 을 돌려준다. 이동 불가면 null.
## 점유 정보는 즉시 갱신된다.
func move_character(ch: Character, hex: Vector2i, duration: float) -> Tween:
	if not is_free(hex) or _occupants.get(ch.tile) != ch:
		return null
	_occupants.erase(ch.tile)
	_occupants[hex] = ch
	ch.tile = hex
	var tween := ch.create_tween()
	tween.tween_property(ch, "position", tile_to_local(hex), duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tween


func get_characters() -> Array[Character]:
	var result: Array[Character] = []
	result.assign(_occupants.values())
	return result


# --- 하이라이트 ---------------------------------------------------------

func set_highlights(tiles: Array[Vector2i]) -> void:
	_highlights = tiles.duplicate()
	var builder := HexMesh.new()
	for hex in _highlights:
		var c := tile_to_local(hex)
		builder.add_fill(c, hex_size * 0.92, target_fill_color)
		builder.add_ring(c, hex_size * 0.92, hex_size * 0.92 - 3.0, target_outline_color)
	_highlight_layer.mesh = builder.build()
	_highlight_layer.visible = not _highlights.is_empty()
	_restart_pulse()


func clear_highlights() -> void:
	set_highlights([])


func get_highlights() -> Array[Vector2i]:
	return _highlights.duplicate()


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
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			tile_clicked.emit(local_to_tile(get_local_mouse_position()), mb.button_index)
			get_viewport().set_input_as_handled()

