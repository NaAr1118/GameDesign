class_name GiantPart
extends Character
## 거대 생명체의 부위 하나 (I-017). 생명체 1마리 = 칸마다 부위 노드 하나 + 서로 연결.
## 칸 점유·충돌 키·피해 분배는 Character 그대로 (장비 = 그 부위 1개) → '맞은 칸의 부위만 피해'.
## 생명체 단위의 일(명령·계획·보안·표식·승패·무력화 카운트)은 핵심 부위(core, 사슬형 = 머리)가 맡는다.
## 유형별: giant_kind "chain" (사슬형) — front/rear 연결, 헤엄, 사슬 밀림 (CollisionResolver effects.chain).
## 기획: design/systems/giant.md

## 사슬형 부위 사이 띠 폭 (반지름 비율)
const BAND_WIDTH_RATIO := 1.1
## 장어 몸 색 (적 팀 색보다 어둡고 푸른 기)
const EEL_COLOR := Color(0.62, 0.24, 0.36)
const EEL_BELLY := Color(0.82, 0.45, 0.5)
const EYE_COLOR := Color(1.0, 0.92, 0.5)
## 생명체 종류 → { name, parts: [[부위 이름, 장비 id]], power, security, role }
const KINDS := {
	"eel": { "name": "심해 장어", "parts": [["머리", "eel_head"], ["몸통", "eel_body"], ["꼬리", "eel_tail"]] },
}

## 기본 맵에 심해 장어를 둘지 (테스트 GameTest 는 giant = false 면 끔, 웹은 ?eel=off)
static var spawn_default := true
## 기본 맵의 심해 장어 머리 칸 (offset 열, 행)·향한 방향 (W)
const EEL_START := Vector2i(9, 7)
const EEL_FACING := 3

var giant_kind := "chain"
## 생명체 이름 (`심해 장어`) — display_name 은 `심해 장어(머리)` 처럼 부위까지
var creature_name := ""
var part_name := ""
## 핵심 부위 (사슬형 = 머리). 자신이 핵심이면 self
var core: GiantPart
## 모든 부위 (머리부터)
var members: Array[GiantPart] = []
## 사슬형 연결: 앞 부위(머리 쪽) / 뒤 부위
var front: GiantPart
var rear: GiantPart
## 향한 방향 (머리만 의미, HexGrid.DIRECTIONS 인덱스)
var facing := 3
## 헤엄 (머리 고유 행동, 장비에 묶이지 않음)
var swim: SwimAction


## 사슬형 생명체를 만들고 머리를 반환. 부위 노드는 아직 맵에 없음 (place_on 으로 배치).
static func create_chain(kind: String, p_team: Character.Team) -> GiantPart:
	var def: Dictionary = KINDS[kind]
	var cname: String = def.name
	var parts: Array[GiantPart] = []
	for p: Array in def.parts:
		var g := GiantPart.new()
		g.creature_name = cname
		g.part_name = p[0]
		g.display_name = "%s(%s)" % [cname, p[0]]
		g.name = g.display_name
		g.team = p_team
		g.base_collision_power = COLLISION_POWER.get(cname, DEFAULT_COLLISION_POWER)
		g.security = SECURITY.get(cname, 0) if p_team == Team.ENEMY else 0
		g.role = ROLE.get(cname, DEFAULT_ROLE)
		parts.append(g)
	for i in parts.size():
		var g := parts[i]
		g.core = parts[0]
		g.members = parts
		g.front = parts[i - 1] if i > 0 else null
		g.rear = parts[i + 1] if i + 1 < parts.size() else null
	parts[0].swim = SwimAction.new()
	for i in parts.size():
		parts[i].set_equipment([def.parts[i][1]])
	return parts[0]


static func create_eel(p_team: Character.Team = Character.Team.ENEMY) -> GiantPart:
	return create_chain("eel", p_team)


## 머리 칸 head_hex, 향한 방향 dir 로 배치: 몸통 = 머리에서 반대 방향 1칸, 꼬리 = 그 뒤 1칸.
## 칸이 맵 밖이거나 막혀 있으면 아무것도 놓지 않고 false.
func place_on(map: HexMap, head_hex: Vector2i, dir: int) -> bool:
	var back: Vector2i = HexGrid.DIRECTIONS[posmod(dir + 3, 6)]
	var hexes: Array[Vector2i] = []
	for i in members.size():
		var h: Vector2i = head_hex + back * i
		if not map.has_tile(h) or not map.is_free(h):
			return false
		hexes.append(h)
	for i in members.size():
		map.place_character(members[i], hexes[i])
	core.facing = dir
	core.refresh_bands()
	return true


func is_giant() -> bool:
	return true


func giant_head() -> Character:
	return core


func is_head() -> bool:
	return core == self


func parts() -> Array[GiantPart]:
	return members


## 장비 행동 + 머리의 헤엄 (맨 앞).
func set_equipment(ids: Array) -> void:
	super(ids)
	if swim:
		actions.insert(0, swim)


## 헤엄은 장비가 아니라 생명체 고유 — 무력화되지 않았으면 쓸 수 있음.
func can_use_action(action: CharacterAction) -> bool:
	if action != null and action == swim:
		return not is_incapacitated()
	return super(action)


## 무력화는 핵심 부위를 따른다 (몸통·꼬리가 파괴돼도 머리가 살아 있으면 무력화 아님).
func is_incapacitated() -> bool:
	if core != null and core != self:
		return core.is_incapacitated()
	return super()


## 남은 페이즈 카운트는 머리만. 머리 상태가 바뀌면 모든 부위를 다시 그림 (회색).
func refresh_state() -> void:
	super()
	if core != null and core != self:
		incap_left = 0
	elif core == self:
		for m in members:
			if m != self:
				m.queue_redraw()


## 무력화 표지는 머리만.
func _update_status() -> void:
	if core != null and core != self:
		if _status:
			_status.visible = false
		return
	super()


## 몸통 → 머리 방향으로 향한 방향 갱신 (몸통이 이웃이 아니면 그대로). 모든 부위 다시 그림.
func update_facing() -> void:
	var head := core
	if head.rear and HexGrid.distance(head.rear.tile, head.tile) == 1:
		head.facing = CollisionResolver.direction_index(head.rear.tile, head.tile)
	refresh_bands()


func refresh_bands() -> void:
	for m in members:
		m.queue_redraw()


## 머리 앞쪽 3칸 (정면·양옆 앞, 맵 안). 물기 위험 범위·적 AI 대상.
func front_tiles(map: HexMap) -> Array[Vector2i]:
	var head := core
	var result: Array[Vector2i] = []
	for turn in [0, -1, 1]:
		var h: Vector2i = head.tile + HexGrid.DIRECTIONS[posmod(head.facing + turn, 6)]
		if map.has_tile(h):
			result.append(h)
	return result


## 헤엄 대상 칸: 앞쪽 3칸. 셋 다 맵 밖이면 뒤쪽 양옆 2칸 (맵 안, 몸통 칸 제외).
func swim_tiles(map: HexMap) -> Array[Vector2i]:
	var head := core
	var result := front_tiles(map)
	if not result.is_empty():
		return result
	for turn in [-2, 2]:
		var h: Vector2i = head.tile + HexGrid.DIRECTIONS[posmod(head.facing + turn, 6)]
		if map.has_tile(h) and (head.rear == null or h != head.rear.tile):
			result.append(h)
	return result


## 생명체 전체 부위 체력 글자: `머리 6/6, 몸통 5/5, 꼬리 4/4`.
func parts_text() -> String:
	var list: Array[String] = []
	for m in members:
		list.append(m.hp_text())
	return ", ".join(list)


## 화면 글자: `몸통 5/5` (부위 체력).
func hp_text() -> String:
	var e: Equipment = equipment[0] if not equipment.is_empty() else null
	if e == null:
		return part_name
	return "%s %d/%d" % [part_name, maxi(0, e.durability), e.max_durability]


func _ready() -> void:
	super()
	_label.visible = is_head()
	if is_head():
		_label.text = creature_name


func _draw() -> void:
	# 그리기 호출을 줄이려고 같은 종류끼리 이어서 그린다: 다각형(띠·원·눈) → 선(테두리·턱) → 사각형(체력바·역할 점)
	var incap := is_incapacitated()
	var body := EEL_COLOR
	if incap:
		body = body.lerp(INCAP_GRAY, 0.75)
		body.a = INCAP_ALPHA
	var w := radius * BAND_WIDTH_RATIO
	# 띠: 앞·뒤 부위 쪽으로 절반 길이씩 (이웃 부위의 띠와 가운데서 만남)
	for other: GiantPart in [front, rear]:
		if other == null or not is_instance_valid(other) or other.get_parent() != get_parent():
			continue
		var v := (other.position - position) * 0.5
		if v.length() > radius * 4.0:
			continue  # 끊긴 사슬
		var n := v.orthogonal().normalized() * w
		draw_colored_polygon(PackedVector2Array([n, v + n, v - n, -n]), body)
	draw_circle(Vector2.ZERO, radius, body)
	draw_circle(Vector2.ZERO, radius * 0.45, Color(EEL_BELLY, body.a))
	var f := HexGrid.axial_to_pixel(HexGrid.DIRECTIONS[facing], 1.0).normalized()
	var side := f.orthogonal()
	if is_head():
		for s in [-1.0, 1.0]:  # 눈
			var p: Vector2 = f * radius * 0.45 + side * s * radius * 0.42
			draw_circle(p, 4.0, Color(0.1, 0.05, 0.05))
			draw_circle(p, 2.2, EYE_COLOR if not incap else INCAP_GRAY)
	draw_arc(Vector2.ZERO, radius, 0, TAU, 32, Color(1, 1, 1, 0.45 if incap else 0.8), 2.0, true)
	if is_head():  # 턱 (앞쪽 V)
		draw_polyline(PackedVector2Array([f * radius * 0.55 + side * radius * 0.45, f * radius * 0.95,
				f * radius * 0.55 - side * radius * 0.45]), Color(0.15, 0.05, 0.08), 2.5, true)
	_draw_hp_bar()
	if is_head():
		var r := ROLE_DOT_RADIUS
		draw_rect(Rect2(ROLE_DOT_OFFSET - Vector2.ONE * (r + 1.5), Vector2.ONE * (r + 1.5) * 2.0), Color(0.08, 0.08, 0.08, 0.9))
		draw_rect(Rect2(ROLE_DOT_OFFSET - Vector2.ONE * r, Vector2.ONE * r * 2.0), ROLE_COLORS.get(role, Color.WHITE))
