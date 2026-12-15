class_name Character
extends Node2D
## 타일 위에 놓이는 오브젝트 (I-013). 이 클래스 자체는 캐릭터이고, 구조물(Structure)이 이를 상속한다.
## 칸 점유·충돌·부위(= 장비)·피해는 오브젝트 공통 — 구조물도 같은 코드를 쓴다.
## 위치는 HexMap.place_character() 로만 바꾼다.
## 기획: design/systems/character.md, design/systems/objects.md

## NEUTRAL: 환경 구조물(암초 등, I-013)
enum Team { PLAYER, ENEMY, NEUTRAL }

const TEAM_COLORS := {
	Team.PLAYER: Color(0.30, 0.55, 0.95),
	Team.ENEMY: Color(0.90, 0.32, 0.30),
	Team.NEUTRAL: Color(0.55, 0.52, 0.48),
}

## 캐릭터별 기본 충돌력 (design/systems/collision.md). 표에 없는 이름은 DEFAULT_COLLISION_POWER.
## 실제 충돌력 = 기본 + 지속 장비(황동 흉갑 +1).
const COLLISION_POWER := {
	"돌격수": 5,
	"사수": 2,
	"척탄수": 2,
	"유적 파수기": 3,
	"바위 갑각수": 6,
	"정비공": 2,
	"관측수": 2,
	"유적 수복기": 2,
	"심해 장어": 6,  # 거대 생명체 (I-017) — 부위마다 같은 값
	"거대 게": 8,  # 거대 생명체 강체형 (I-017 2부) — 갑피가 살아 있으면 +3, 모든 칸이 같은 값
}
const DEFAULT_COLLISION_POWER := 3

## 시작 장비 (슬롯 순). 표에 없는 이름은 기본값. HP 는 장비 체력의 합 (I-007). 기획: design/systems/combat.md
const START_EQUIPMENT := {
	"돌격수": ["leap_boots", "shield", "iron"],
	"사수": ["boots", "bow", "leather"],
	"척탄수": ["boots", "staff"],
	"유적 파수기": ["leap_legs", "cutter_arm"],
	"바위 갑각수": ["legs", "claw", "rock_shell"],
	"정비공": ["boots", "repair_kit", "leather"],
	"관측수": ["boots", "radar", "scope", "turret_kit"],
	"유적 수복기": ["walker_legs", "mend_arm"],
}
## 역할군 (I-012). 표에 없는 이름은 DEFAULT_ROLE. 행동 장비는 역할 전용, 이동·방어구는 공용 (Equipment.role)
const ROLE := {
	"돌격수": "disruptor",
	"사수": "sweeper",
	"척탄수": "sweeper",
	"정비공": "mender",
	"관측수": "watcher",
	"바위 갑각수": "sweeper",
	"유적 파수기": "disruptor",
	"유적 수복기": "mender",
}
const DEFAULT_ROLE := "sweeper"
const ROLE_NAMES := { "sweeper": "청소부", "disruptor": "와해꾼", "mender": "수선인", "watcher": "주시자" }
const ROLE_COLORS := {
	"sweeper": Color(0.95, 0.3, 0.28),
	"disruptor": Color(1.0, 0.6, 0.15),
	"mender": Color(0.35, 0.9, 0.45),
	"watcher": Color(0.35, 0.65, 1.0),
}
## 맵 위 역할 색 점 (원 오른쪽 아래, 작은 사각형)
const ROLE_DOT_RADIUS := 5.0
const ROLE_DOT_OFFSET := Vector2(16, 14)
## 적의 기본 보안 단계 (I-011, 0 완전 공개 ~ 3 완전 비공개). 표에 없으면 0. 실제 단계 = 기본 + 전투 보정 (TurnManager)
const SECURITY := {
	"유적 파수기": 2,
	"바위 갑각수": 1,
	"유적 수복기": 2,
	"심해 장어": 1,  # 거대 생명체 (I-017) — 머리 기준
	"거대 게": 0,  # 강체형 (I-017 2부) — 3페이즈 예고를 보고 피하는 것이 핵심이라 공개
}
const MAX_SECURITY := 3
const DEFAULT_EQUIPMENT := ["boots"]
## 장비 슬롯 수 (자유 슬롯, 비워 둘 수 있음)
const MAX_SLOTS := 4
## 받는 피해의 최솟값 (가죽 비행복 등으로 줄어도)
const MIN_DAMAGE := 1
## 무력화(모든 장비 파괴) 후 이 페이즈 수 안에 수리받지 못하면 제거 (I-007, I-010 임시값: 무력화된 순간부터 9페이즈)
const INCAP_PHASES := 9
## 무력화 표시: 원 색을 회색 쪽으로 섞는 비율·투명도, 머리 위 표지 배경
const INCAP_GRAY := Color(0.42, 0.42, 0.45)
const INCAP_ALPHA := 0.7
const INCAP_BG := Color(0.3, 0.3, 0.33, 0.95)

## HP 바 (원 아래)
const HP_BAR_SIZE := Vector2(36, 5)
const HP_BAR_Y := 21.0
const HP_BAR_COLOR := Color(0.35, 0.9, 0.4)
const HP_BAR_LOW_COLOR := Color(1.0, 0.75, 0.2)
const HP_BAR_BG := Color(0.08, 0.08, 0.08, 0.85)

## 머리 위 표지(예정 행동·충전·무력화·탐지 눈)의 z_index — 다른 캐릭터·명령 선보다 앞에 (R-027)
const LABEL_Z := 1
## 적 예정 행동 표지 (머리 위 보라 상자)
const INTENT_BG := Color(0.42, 0.22, 0.68, 0.95)
const INTENT_FONT_SIZE := 12
const INTENT_FADE_SEC := 0.2
## 충전 표지 `충전 1/2` (머리 위, 예정 행동 표지보다 위) — I-010
const CHARGE_BG := Color(0.55, 0.38, 0.08, 0.95)
const CHARGE_COLOR := Color(1.0, 0.92, 0.7)

@export var display_name: String = "캐릭터"
@export var team: Team = Team.PLAYER
## 충돌력 (기본 + 지속 장비). 이동 명령으로 도착한 칸에 있는 동안 +CollisionResolver.ARRIVAL_BONUS
@export var collision_power: int = DEFAULT_COLLISION_POWER
## 역할군 id (I-012, ROLE_NAMES 의 키)
var role: String = DEFAULT_ROLE
## 기본 보안 단계 (I-011, 적만 사용)
var security: int = 0
## 장비 효과를 빼기 전 기본 충돌력
var base_collision_power: int = DEFAULT_COLLISION_POWER
## 최대 HP = 모든 장비의 최대 체력 합 / 현재 HP = 살아 있는 장비 체력 합 (I-007, 본체 HP 없음)
var max_hp: int:
	get:
		var t := 0
		for e in equipment:
			t += e.max_durability
		return t
var hp: int:
	get:
		var t := 0
		for e in equipment:
			t += maxi(0, e.durability)
		return t
## 무력화 남은 페이즈 (무력화가 아니면 0). 페이즈 종료마다 1 감소, 0 이 되면 제거 (TurnManager)
var incap_left := 0
## 장비 슬롯 (최대 MAX_SLOTS, 슬롯 순). 빈 슬롯은 목록에 없음
var equipment: Array[Equipment] = []

## 현재 서 있는 타일 (axial). HexMap 이 관리.
var tile := Vector2i.ZERO
var radius := 22.0
## 이 캐릭터가 쓸 수 있는 행동 목록 = 행동 장비의 행동 (슬롯 순, 정보 패널의 행동 버튼).
var actions: Array[CharacterAction] = []
## 선택 표시 (발밑 노란 링). 링은 한 번만 그리고 깜빡임은 투명도 트윈으로 처리.
var selected := false:
	set(value):
		selected = value
		_update_ring()

var _ring: Node2D
var _ring_tween: Tween

var _label: Label
var _intent: Label
var _status: Label
var _charge: Label
var _eye: Node2D


static func create(p_name: String, p_team: Team) -> Character:
	var ch := Character.new()
	ch.display_name = p_name
	ch.team = p_team
	ch.base_collision_power = COLLISION_POWER.get(p_name, DEFAULT_COLLISION_POWER)
	ch.security = SECURITY.get(p_name, 0) if p_team == Team.ENEMY else 0
	ch.role = ROLE.get(p_name, DEFAULT_ROLE)
	ch.set_equipment(START_EQUIPMENT.get(p_name, DEFAULT_EQUIPMENT))
	ch.name = p_name
	return ch


## 장비 착용 (id 목록, 슬롯 순). 같은 장비 중복·없는 id 는 무시, 최대 MAX_SLOTS 개.
## 행동 목록과 충돌력을 다시 계산한다.
func set_equipment(ids: Array) -> void:
	equipment.clear()
	var seen := {}
	for id: String in ids:
		if equipment.size() >= MAX_SLOTS or seen.has(id):
			continue
		var e := Equipment.make(id)
		if e:
			seen[id] = true
			equipment.append(e)
	actions.clear()
	for e in equipment:
		if e.action:
			actions.append(e.action)
	refresh_state()


## 첫 이동 장비(행동이 MoveAction 인 장비)를 id 장비로 바꾼다 (I-018 시험용 `?equip=`). 이동 장비가 없으면 false.
func replace_move_gear(id: String) -> bool:
	var e := Equipment.make(id)
	if e == null:
		return false
	for i in equipment.size():
		if equipment[i].action is MoveAction:
			equipment[i] = e
			actions.clear()
			for q in equipment:
				if q.action:
					actions.append(q.action)
			refresh_state()
			return true
	return false


## 슬롯 순 장비 체력을 한꺼번에 바꾼다 (공격 결과 적용). 파괴·무력화 상태와 표시를 갱신.
## redraw = false 면 상태(충돌력·무력화)만 바꾸고 화면은 refresh_visual() 때 (R-041 연출 겹침 — 계산은 먼저 확정).
func set_durability(values: Array, redraw := true) -> void:
	for i in mini(values.size(), equipment.size()):
		equipment[i].durability = int(values[i])
	refresh_state(redraw)


## 장비 상태가 바뀐 뒤: 충돌력(파괴된 지속 장비 제외), 무력화 카운트, HP 바·무력화 표시.
func refresh_state(redraw := true) -> void:
	var bonus := 0
	for e in equipment:
		if not e.is_broken():
			bonus += e.collision_bonus
	collision_power = base_collision_power + bonus
	if is_structure():
		incap_left = 0  # 구조물은 무력화되지 않고 모든 부위가 손상되면 바로 제거 (TurnManager)
	elif is_incapacitated():
		if incap_left <= 0:
			incap_left = INCAP_PHASES
	else:
		incap_left = 0
	if redraw:
		refresh_visual()


## HP 바·무력화 색·표지 다시 그림 (그리기 호출 추가 없음).
func refresh_visual() -> void:
	_update_status()
	queue_redraw()


## 테스트·디버그용: 뒤 슬롯부터 장비 체력을 깎아 HP 합이 value 가 되게 한다 (늘리지는 않음).
func set_total_hp(value: int) -> void:
	var over := hp - value
	for i in range(equipment.size() - 1, -1, -1):
		var take := mini(over, equipment[i].durability)
		equipment[i].durability -= take
		over -= take
	refresh_state()


## 구조물(I-013)인지. 구조물은 명령을 받지 않고, 승패에 세지 않으며, 모든 부위가 손상되면 즉시 제거된다.
func is_structure() -> bool:
	return false


## 거대 생명체(I-017)의 부위인지. 부위면 생명체 단위의 일은 giant_head() 가 맡는다.
func is_giant() -> bool:
	return false


## 거대 생명체의 핵심 부위 (머리). 보통 캐릭터·구조물은 자신.
func giant_head() -> Character:
	return self


## 지속 효과 '고정' (I-013): 살아 있는 부위 중 하나라도 고정이면 밀리지 않는다.
func is_fixed() -> bool:
	for e in equipment:
		if not e.is_broken() and e.fixed:
			return true
	return false


## 지속 효과 '충돌 피해' (I-013): 충돌 1회마다 상대에게 주는 피해 (살아 있는 부위 합).
func crash_damage() -> int:
	var t := 0
	for e in equipment:
		if not e.is_broken():
			t += e.crash_damage
	return t


## 모든 장비가 파괴됨 (장비 0개 포함) → 명령 불가, 공격 무효, 승패에서 빠짐.
func is_incapacitated() -> bool:
	for e in equipment:
		if not e.is_broken():
			return false
	return true


## 행동을 주는 장비가 파괴되지 않았는지.
func can_use_action(action: CharacterAction) -> bool:
	for e in equipment:
		if e.action == action:
			return not e.is_broken()
	return false


## 파괴되지 않은 장비의 행동 (슬롯 순).
func usable_actions() -> Array[CharacterAction]:
	var result: Array[CharacterAction] = []
	for a in actions:
		if can_use_action(a):
			result.append(a)
	return result


func get_action(action_id: String) -> CharacterAction:
	for a in actions:
		if a.id == action_id:
			return a
	return null


## 공격 1회로 실제 받는 피해 (지속 장비 감소 적용, 최소 MIN_DAMAGE).
func damage_from(raw: int) -> int:
	return maxi(MIN_DAMAGE, raw - damage_reduction())


## 파괴되지 않은 지속 장비의 피해 감소 합.
func damage_reduction() -> int:
	var r := 0
	for e in equipment:
		if not e.is_broken():
			r += e.damage_reduction
	return r


func _ready() -> void:
	_ring = Node2D.new()
	_ring.name = "SelectionRing"
	_ring.draw.connect(func() -> void:
		_ring.draw_arc(Vector2.ZERO, radius + 7, 0, TAU, 40, Color(1.0, 0.85, 0.25), 4.0, true))
	add_child(_ring)
	_update_ring()
	_label = Label.new()
	_label.text = display_name
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_label.size = Vector2(80, 18)
	_label.position = Vector2(-40, radius - 2)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_label.position.y += HP_BAR_SIZE.y + 1.0  # HP 바 아래로
	_label.visible = false  # 이름은 선택 시 캐릭터 정보 창에서만 (R-039) — 맵 위 이름표 없음
	_update_status()


func _draw_hp_bar() -> void:
	var w := HP_BAR_SIZE.x
	var top_left := Vector2(-w / 2.0, HP_BAR_Y)
	# 사각형 2개는 한 묶음으로 그려짐 → 캐릭터당 그리기 호출 +1 (다각형으로 그리면 +2 라 사각형 유지)
	draw_rect(Rect2(top_left - Vector2.ONE, HP_BAR_SIZE + Vector2.ONE * 2.0), HP_BAR_BG)
	var ratio := clampf(float(hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
	if ratio > 0.0:
		var color := HP_BAR_COLOR if ratio > 0.5 else HP_BAR_LOW_COLOR
		draw_rect(Rect2(top_left, Vector2(w * ratio, HP_BAR_SIZE.y)), color)


## 머리 위 예정 행동 표지. 빈 문자열이면 숨김. fade 면 0.2초에 걸쳐 나타남.
func set_intent(text: String, fade := false) -> void:
	if _intent == null:
		if text == "":
			return
		_intent = Label.new()
		_intent.name = "Intent"
		_intent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_intent.add_theme_font_size_override("font_size", INTENT_FONT_SIZE)
		_intent.add_theme_color_override("font_color", Color.WHITE)
		var style := StyleBoxFlat.new()
		style.bg_color = INTENT_BG
		style.set_corner_radius_all(4)
		style.content_margin_left = 4
		style.content_margin_right = 4
		_intent.add_theme_stylebox_override("normal", style)
		_intent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_intent.z_index = LABEL_Z
		add_child(_intent)
	_intent.text = text
	_intent.visible = text != ""
	_intent.reset_size()
	_intent.position = Vector2(-_intent.size.x / 2.0, -radius - _intent.size.y - 2.0)
	_intent.modulate.a = 1.0
	if fade and _intent.visible and is_inside_tree():
		_intent.modulate.a = 0.0
		_intent.create_tween().tween_property(_intent, "modulate:a", 1.0, INTENT_FADE_SEC)


func get_intent() -> String:
	return _intent.text if _intent and _intent.visible else ""


## 머리 위 충전 표지 `충전 1/2` (I-010). 빈 문자열이면 숨김. 예정 행동 표지가 보이면 그 위에 놓는다.
func set_charge(text: String) -> void:
	if _charge == null:
		if text == "":
			return
		_charge = Label.new()
		_charge.name = "Charge"
		_charge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_charge.add_theme_font_size_override("font_size", INTENT_FONT_SIZE)
		_charge.add_theme_color_override("font_color", CHARGE_COLOR)
		var style := StyleBoxFlat.new()
		style.bg_color = CHARGE_BG
		style.set_corner_radius_all(4)
		style.content_margin_left = 4
		style.content_margin_right = 4
		_charge.add_theme_stylebox_override("normal", style)
		_charge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_charge.z_index = LABEL_Z
		add_child(_charge)
	_charge.text = text
	_charge.visible = text != ""
	_charge.reset_size()
	var top := -radius - 2.0
	if _intent and _intent.visible:
		top = _intent.position.y - 2.0
	_charge.position = Vector2(-_charge.size.x / 2.0, top - _charge.size.y)


## 탐지 표식 (I-011): 머리 위 표지 옆 작은 눈 아이콘. 표지가 없으면 머리 위.
## 아이콘은 한 번만 그리고 위치·보이기만 바꾼다.
func set_detected(on: bool) -> void:
	if _eye == null:
		if not on:
			return
		_eye = EyeIcon.new()
		_eye.name = "Eye"
		_eye.z_index = LABEL_Z
		add_child(_eye)
	_eye.visible = on
	var y := -radius - 2.0 - EyeIcon.SIZE.y / 2.0
	var x := 0.0
	if _intent and _intent.visible:
		y = _intent.position.y + _intent.size.y / 2.0
		x = _intent.position.x + _intent.size.x + EyeIcon.SIZE.x / 2.0 + 2.0
	_eye.position = Vector2(x, y)


func is_detected_shown() -> bool:
	return _eye != null and _eye.visible


## 역할군 이름 `와해꾼` (I-012).
func role_name() -> String:
	return ROLE_NAMES.get(role, "")


func get_charge() -> String:
	return _charge.text if _charge and _charge.visible else ""


## 무력화 표지 `무력화 N` (머리 위 회색 상자). 적 예정 행동 표지와는 동시에 보이지 않음 (무력화 적은 계획 없음).
func _update_status() -> void:
	if not is_inside_tree():
		return
	var text := "무력화 %d" % incap_left if is_incapacitated() else ""
	if _status == null:
		if text == "":
			return
		_status = Label.new()
		_status.name = "Status"
		_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_status.add_theme_font_size_override("font_size", INTENT_FONT_SIZE)
		_status.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
		var style := StyleBoxFlat.new()
		style.bg_color = INCAP_BG
		style.set_corner_radius_all(4)
		style.content_margin_left = 4
		style.content_margin_right = 4
		_status.add_theme_stylebox_override("normal", style)
		_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_status.z_index = LABEL_Z
		add_child(_status)
	_status.text = text
	_status.visible = text != ""
	_status.reset_size()
	_status.position = Vector2(-_status.size.x / 2.0, -radius - _status.size.y - 2.0)


func get_status_text() -> String:
	return _status.text if _status and _status.visible else ""


func hp_text() -> String:
	return "HP %d/%d" % [hp, max_hp]


func team_name() -> String:
	match team:
		Team.PLAYER:
			return "아군"
		Team.ENEMY:
			return "적"
	return "중립"


func is_ring_visible() -> bool:
	return _ring != null and _ring.visible


func _update_ring() -> void:
	if _ring_tween:
		_ring_tween.kill()
		_ring_tween = null
	if _ring == null:
		return  # _ready 에서 다시 호출됨
	_ring.visible = selected
	_ring.modulate.a = 1.0
	if selected and is_inside_tree():
		_ring_tween = create_tween().set_loops()
		_ring_tween.tween_property(_ring, "modulate:a", 0.25, 0.5).set_trans(Tween.TRANS_SINE)
		_ring_tween.tween_property(_ring, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)


func _draw() -> void:
	draw_circle(Vector2(0, 4), radius, Color(0, 0, 0, 0.3))  # 그림자
	var incap := is_incapacitated()
	var body: Color = TEAM_COLORS[team]
	if incap:  # 무력화: 회색으로 어둡게
		body = body.lerp(INCAP_GRAY, 0.75)
		body.a = INCAP_ALPHA
	draw_circle(Vector2.ZERO, radius, body)
	draw_arc(Vector2.ZERO, radius, 0, TAU, 32, Color(1, 1, 1, 0.45 if incap else 0.9), 2.5, true)
	draw_circle(Vector2(0, -6), 6, Color(1, 1, 1, 0.4 if incap else 0.85))  # 머리 표시
	_draw_hp_bar()
	# 역할 색 점 (I-012): 테두리 + 색 사각형 — HP 바 사각형과 한 묶음으로 그려짐 (원이면 캐릭터당 그리기 호출 +2)
	var r := ROLE_DOT_RADIUS
	draw_rect(Rect2(ROLE_DOT_OFFSET - Vector2.ONE * (r + 1.5), Vector2.ONE * (r + 1.5) * 2.0), Color(0.08, 0.08, 0.08, 0.9))
	draw_rect(Rect2(ROLE_DOT_OFFSET - Vector2.ONE * r, Vector2.ONE * r * 2.0), ROLE_COLORS.get(role, Color.WHITE))


## 탐지 표식 눈 아이콘 (I-011): 흰 눈꺼풀 윤곽 + 초록 눈동자. 한 번만 그린다.
class EyeIcon extends Node2D:
	const SIZE := Vector2(18, 11)
	const LID_COLOR := Color(0.95, 0.98, 0.95)
	const PUPIL_COLOR := Color(0.3, 0.85, 0.45)
	const BG := Color(0.1, 0.12, 0.1, 0.9)

	func _draw() -> void:
		var pts := PackedVector2Array()
		var hw := SIZE.x / 2.0
		var hh := SIZE.y / 2.0
		for i in 17:  # 위 눈꺼풀 → 아래 눈꺼풀 (아몬드 모양)
			var t := float(i) / 16.0
			pts.append(Vector2(lerpf(-hw, hw, t), -sin(t * PI) * hh))
		for i in range(15, 0, -1):
			var t := float(i) / 16.0
			pts.append(Vector2(lerpf(-hw, hw, t), sin(t * PI) * hh))
		draw_colored_polygon(pts, BG)
		pts.append(pts[0])
		draw_polyline(pts, LID_COLOR, 1.5, true)
		draw_circle(Vector2.ZERO, hh * 0.62, PUPIL_COLOR)
