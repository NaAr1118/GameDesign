class_name GiantPart
extends Character
## 거대 생명체의 부위 하나 (I-017). 생명체 1마리 = 칸마다 부위 노드 하나 + 서로 연결.
## 칸 점유·충돌 키·피해 분배는 Character 그대로 (장비 = 그 부위 1개) → '맞은 칸의 부위만 피해'.
## 생명체 단위의 일(명령·계획·보안·표식·승패·무력화 카운트)은 핵심 부위(core, 사슬형 = 머리)가 맡는다.
## 유형별: giant_kind "chain" (사슬형) — front/rear 연결, 헤엄, 사슬 밀림 (CollisionResolver effects.chain).
##        giant_kind "rigid" (강체형, 2부) — 모양 불변 (shape_rel), 여러 칸 부위는 같은 장비 인스턴스 공유 (대표 = part_owner),
##        게걸음, 모양 전체 밀림 (effects.rigid). 핵심 = 중심 갑피, 행동(집게·다리)은 핵심이 모두 가짐.
## 기획: design/systems/giant.md

## 사슬형 부위 사이 띠 폭 (반지름 비율)
const BAND_WIDTH_RATIO := 1.1
## 장어 몸 색 (적 팀 색보다 어둡고 푸른 기)
const EEL_COLOR := Color(0.62, 0.24, 0.36)
const EEL_BELLY := Color(0.82, 0.45, 0.5)
const EYE_COLOR := Color(1.0, 0.92, 0.5)
## 거대 게 색 (등딱지 · 집게 · 다리)
const CRAB_SHELL := Color(0.72, 0.3, 0.18)
const CRAB_DARK := Color(0.42, 0.15, 0.08)
const CRAB_CLAW := Color(0.86, 0.42, 0.24)
const CRAB_LEG := Color(0.62, 0.28, 0.16)
## 생명체 종류 → { name, parts: [[부위 이름, 장비 id]], power, security, role }
const KINDS := {
	"eel": { "name": "심해 장어", "parts": [["머리", "eel_head"], ["몸통", "eel_body"], ["꼬리", "eel_tail"]] },
}

## 기본 맵에 심해 장어를 둘지 (테스트 GameTest 는 giant = false 면 끔, 웹은 ?eel=off)
static var spawn_default := true
## 기본 맵의 심해 장어 머리 칸 (offset 열, 행)·향한 방향 (W)
const EEL_START := Vector2i(9, 7)
const EEL_FACING := 3
## 강체형 모양의 중심 칸 표시 (shape_rel). 그 밖의 칸은 향한 방향 + shape_rel (−2 ~ 3)
const CENTER := 99
## 거대 게 (I-017 2부): 모양 [칸 이름, 부위 이름, 장비 id, 상대 방향 (CENTER = 중심, 아니면 향한 방향 + 이 값)]
## 같은 부위의 칸은 같은 장비 인스턴스. 첫 칸이 부위 대표 (part_owner), 맨 앞이 핵심 (중심 갑피)
const CRAB_SHAPE := [
	["갑피", "갑피", "crab_shell", CENTER], ["갑피 뒤", "갑피", "crab_shell", 3],
	["왼 집게", "집게", "crab_claw", 1], ["오른 집게", "집게", "crab_claw", -1],
	["왼 다리", "다리", "crab_legs", 2], ["오른 다리", "다리", "crab_legs", -2],
]
## 기본 맵의 거대 게 중심 칸 (offset 열, 행)·향한 방향 (W). 기본 배치 켜기/끄기 = spawn_default (장어와 함께)
const CRAB_START := Vector2i(10, 1)
const CRAB_FACING := 3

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
## 강체형: 중심 기준 상대 방향 (CENTER = 중심) · 부위 대표 칸 노드 (자신이면 self)
var shape_rel := CENTER
var part_owner: GiantPart
## 칸 이름 (`왼 집게`) — 부위 이름(part_name)과 다를 수 있음
var cell_name := ""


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


## 거대 게 (강체형) 를 만들고 핵심(중심 갑피)을 반환. 맵에는 place_rigid 로 배치.
static func create_crab(p_team: Character.Team = Character.Team.ENEMY) -> GiantPart:
	var cname := "거대 게"
	var nodes: Array[GiantPart] = []
	var owners := {}  # 장비 id → 대표 노드
	for c: Array in CRAB_SHAPE:
		var g := GiantPart.new()
		g.giant_kind = "rigid"
		g.creature_name = cname
		g.cell_name = c[0]
		g.part_name = c[1]
		g.shape_rel = c[3]
		g.display_name = "%s(%s)" % [cname, c[0]]
		g.name = g.display_name
		g.team = p_team
		g.base_collision_power = COLLISION_POWER.get(cname, DEFAULT_COLLISION_POWER)
		g.security = SECURITY.get(cname, 0) if p_team == Team.ENEMY else 0
		g.role = ROLE.get(cname, DEFAULT_ROLE)
		if owners.has(c[2]):
			var o: GiantPart = owners[c[2]]
			g.part_owner = o
			g.equipment = [o.equipment[0]]  # 같은 부위 = 같은 장비 인스턴스
			g.actions.clear()
		else:
			g.part_owner = g
			g.set_equipment([c[2]])
			owners[c[2]] = g
		nodes.append(g)
	for g in nodes:
		g.core = nodes[0]
		g.members = nodes
	var core := nodes[0]
	core.actions.clear()  # 핵심이 생명체의 모든 행동을 가짐: 게걸음(다리) → 집게 내려찍기(집게)
	for id: String in ["crab_legs", "crab_claw"]:
		core.actions.append((owners[id] as GiantPart).equipment[0].action)
	core.refresh_state()
	return core


## 강체형 모양: 중심 center, 향한 방향 dir 일 때 칸 노드 → 칸.
func shape_cells(center: Vector2i, dir: int) -> Dictionary:
	var result := {}
	for m in core.members:
		result[m] = center if m.shape_rel == CENTER else center + HexGrid.DIRECTIONS[posmod(dir + m.shape_rel, 6)]
	return result


## 그 모양의 모든 칸이 맵 안인지.
func fits(map: HexMap, center: Vector2i, dir: int) -> bool:
	for t: Vector2i in shape_cells(center, dir).values():
		if not map.has_tile(t):
			return false
	return true


## 강체형 배치: 모든 칸이 맵 안이고 비었을 때만 (아니면 아무것도 놓지 않고 false).
func place_rigid(map: HexMap, center: Vector2i, dir: int) -> bool:
	var cells := shape_cells(center, dir)
	for t: Vector2i in cells.values():
		if not map.has_tile(t) or not map.is_free(t):
			return false
	for m: GiantPart in cells:
		map.place_character(m, cells[m])
	core.facing = dir
	core.refresh_bands()
	return true


func is_rigid() -> bool:
	return giant_kind == "rigid"


## 모든 칸 노드 (사슬형은 부위 = 칸).
func cells() -> Array[GiantPart]:
	return core.members if core else members


## 이 행동을 주는 부위의 칸 노드들 (강체형 — 집게 내려찍기의 사거리 기준 칸). 없으면 [핵심].
func action_cells(action: CharacterAction) -> Array[GiantPart]:
	var result: Array[GiantPart] = []
	for m in cells():
		if not m.equipment.is_empty() and m.equipment[0].action == action:
			result.append(m)
	if result.is_empty():
		result.append(core)
	return result


## 같은 부위의 칸 노드들 (여러 칸 부위 — 오브젝트 지정형 사거리·맞는 칸).
func part_cells() -> Array[GiantPart]:
	var rep := part_owner if part_owner else self
	var result: Array[GiantPart] = []
	for m in cells():
		if m == rep or m.part_owner == rep:
			result.append(m)
	return result


## 앞 칸 (향한 방향 바로 앞, 강체형의 빈 칸 — 입).
func front_cell() -> Vector2i:
	return core.tile + HexGrid.DIRECTIONS[core.facing]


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


## 부위 목록 (머리부터 / 강체형은 부위 대표 칸만 — 패널·체력 글자용).
func parts() -> Array[GiantPart]:
	if giant_kind != "rigid":
		return members
	var result: Array[GiantPart] = []
	for m in members:
		if m.part_owner == m:
			result.append(m)
	return result


## 장비 행동 + 머리의 헤엄 (맨 앞).
func set_equipment(ids: Array) -> void:
	super(ids)
	if swim:
		actions.insert(0, swim)


## 헤엄은 장비가 아니라 생명체 고유 — 무력화되지 않았으면 쓸 수 있음.
func can_use_action(action: CharacterAction) -> bool:
	if action != null and action == swim:
		return not is_incapacitated()
	if is_rigid() and core == self:  # 강체형 핵심: 생명체 모든 부위의 장비 기준 (집게·다리)
		for g in parts():
			for e in g.equipment:
				if e.action == action:
					return not e.is_broken() and not is_incapacitated()
		return false
	return super(action)


## 무력화는 핵심 부위를 따른다 (몸통·꼬리가 파괴돼도 머리가 살아 있으면 무력화 아님).
func is_incapacitated() -> bool:
	if core != null and core != self:
		return core.is_incapacitated()
	return super()


## 남은 페이즈 카운트는 머리만. 머리 상태가 바뀌면 모든 부위를 다시 그림 (회색).
func refresh_state(redraw := true) -> void:
	super(redraw)
	if core != null and core != self:
		incap_left = 0
	elif core == self and redraw:
		for m in members:
			if m != self:
				m.queue_redraw()
	if is_rigid() and core != null:
		# 강체형 충돌력은 생명체 단위: 기본 + 살아 있는 부위 장비의 충돌력 보너스 (갑피 +3) → 모든 칸 같은 값
		var p := core.base_collision_power
		for g in core.parts():
			for e in g.equipment:
				if not e.is_broken():
					p += e.collision_bonus
		for m in core.members:
			m.collision_power = p
			if redraw:
				m.queue_redraw()
		if core != self and core.is_incapacitated() and core.incap_left <= 0:
			core.incap_left = INCAP_PHASES  # 갑피 뒤 칸에서 갑피가 부서져도 핵심 카운트 시작
			if redraw:
				core._update_status()


## 무력화 표지는 머리만.
func _update_status() -> void:
	if core != null and core != self:
		if _status:
			_status.visible = false
		return
	super()


## 몸통 → 머리 방향으로 향한 방향 갱신 (몸통이 이웃이 아니면 그대로). 모든 부위 다시 그림.
func update_facing() -> void:
	update_facing_logic()
	refresh_bands()


## 향한 방향만 갱신 (화면은 연출 뒤 refresh_bands, R-041).
func update_facing_logic() -> void:
	var head := core
	if head.rear and HexGrid.distance(head.rear.tile, head.tile) == 1:
		head.facing = CollisionResolver.direction_index(head.rear.tile, head.tile)


## 생명체 전체 다시 그림 (핵심 상태가 바뀌면 모든 칸 회색 등).
func refresh_visual() -> void:
	super()
	if core != null:
		for m in core.members:
			if m != self:
				m.queue_redraw()
		if core != self:
			core._update_status()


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
	for m in parts():  # 강체형은 부위 대표 칸만 (같은 부위 두 칸을 한 번)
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
	_label.visible = false  # 이름표 없음 (R-039, 정보 창에서만)
	if is_head():
		_label.text = creature_name


func _draw() -> void:
	if is_rigid():
		_draw_rigid()
		return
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


## 강체형 그림: 이웃 칸 쪽 띠 → 부위별 모양 (갑피 = 두꺼운 등딱지, 집게 = 앞쪽 집게, 다리 = 가는 다리) → 체력바(대표 칸만).
func _draw_rigid() -> void:
	var incap := is_incapacitated()
	var shade := func(c: Color) -> Color:
		if not incap:
			return c
		var g := c.lerp(INCAP_GRAY, 0.75)
		g.a = INCAP_ALPHA
		return g
	var body: Color = shade.call(CRAB_SHELL)
	var w := radius * 0.42
	for other in cells():  # 이웃 칸 쪽으로 절반 길이 띠 (한 몸처럼)
		if other == self or not is_instance_valid(other) or other.get_parent() != get_parent():
			continue
		var v := (other.position - position) * 0.5
		if v.length() > radius * 2.5:
			continue
		var n := v.orthogonal().normalized() * w
		draw_colored_polygon(PackedVector2Array([n, v + n, v - n, -n]), body)
	var f := HexGrid.axial_to_pixel(HexGrid.DIRECTIONS[core.facing], 1.0).normalized()
	var out := position - core.position
	out = out.normalized() if out.length() > 1.0 else f
	match part_name:
		"갑피":
			draw_circle(Vector2.ZERO, radius * 1.05, shade.call(CRAB_DARK))
			draw_circle(Vector2.ZERO, radius * 0.88, body)
			draw_circle(-f * radius * 0.15, radius * 0.45, shade.call(CRAB_CLAW))
		"집게":  # 바깥·앞쪽으로 벌린 집게 두 날
			var c: Color = shade.call(CRAB_CLAW)
			draw_circle(Vector2.ZERO, radius * 0.75, c)
			var tip := (out + f).normalized()
			var side := tip.orthogonal()
			for s in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([side * s * radius * 0.35, tip * radius * 1.15 + side * s * radius * 0.35,
						tip * radius * 0.7 + side * s * radius * 0.05]), c)
		_:  # 다리: 작은 몸통 + 바깥으로 뻗은 다리
			draw_circle(Vector2.ZERO, radius * 0.55, shade.call(CRAB_LEG))
	var edge := Color(1, 1, 1, 0.4 if incap else 0.75)
	if part_name == "다리":
		var side2 := out.orthogonal()
		for a in [-0.6, 0.0, 0.6]:
			var d: Vector2 = (out + side2 * a).normalized()
			draw_polyline(PackedVector2Array([d * radius * 0.4, d * radius * 0.95 + side2 * a * 4.0, d * radius * 1.15 + f * 6.0]),
					shade.call(CRAB_DARK), 3.0, true)
	elif part_name == "갑피" and self == core:
		for s in [-1.0, 1.0]:  # 눈 (중심 갑피, 앞쪽)
			var p: Vector2 = f * radius * 0.7 + f.orthogonal() * s * radius * 0.3
			draw_circle(p, 3.5, Color(0.1, 0.05, 0.05))
			draw_circle(p, 2.0, EYE_COLOR if not incap else INCAP_GRAY)
	draw_arc(Vector2.ZERO, radius * (1.05 if part_name == "갑피" else 0.75 if part_name == "집게" else 0.55), 0, TAU, 28, edge, 1.5, true)
	if part_owner == self:
		_draw_hp_bar()
	if self == core:
		var r := ROLE_DOT_RADIUS
		draw_rect(Rect2(ROLE_DOT_OFFSET - Vector2.ONE * (r + 1.5), Vector2.ONE * (r + 1.5) * 2.0), Color(0.08, 0.08, 0.08, 0.9))
		draw_rect(Rect2(ROLE_DOT_OFFSET - Vector2.ONE * r, Vector2.ONE * r * 2.0), ROLE_COLORS.get(role, Color.WHITE))
