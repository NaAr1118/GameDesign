class_name Character
extends Node2D
## 타일 위에 놓이는 캐릭터. 위치는 HexMap.place_character() 로만 바꾼다.
## 기획: design/systems/character.md

enum Team { PLAYER, ENEMY }

const TEAM_COLORS := {
	Team.PLAYER: Color(0.30, 0.55, 0.95),
	Team.ENEMY: Color(0.90, 0.32, 0.30),
}

## 캐릭터별 기본 충돌력 (design/systems/collision.md). 표에 없는 이름은 DEFAULT_COLLISION_POWER.
## 실제 충돌력 = 기본 + 지속 장비(철갑 +1).
const COLLISION_POWER := {
	"전사": 5,
	"궁수": 2,
	"마법사": 2,
	"고블린": 3,
	"오크": 6,
}
const DEFAULT_COLLISION_POWER := 3

## 최대 HP / 시작 장비 (슬롯 순). 표에 없는 이름은 기본값. 기획: design/systems/combat.md
const MAX_HP := {
	"전사": 10,
	"궁수": 6,
	"마법사": 6,
	"고블린": 6,
	"오크": 10,
}
const DEFAULT_MAX_HP := 6
const START_EQUIPMENT := {
	"전사": ["boots", "sword", "shield", "iron"],
	"궁수": ["boots", "bow", "leather"],
	"마법사": ["boots", "staff"],
	"고블린": ["boots", "sword"],
	"오크": ["boots", "sword", "iron"],
}
const DEFAULT_EQUIPMENT := ["boots"]
## 장비 슬롯 수 (자유 슬롯, 비워 둘 수 있음)
const MAX_SLOTS := 4
## 받는 피해의 최솟값 (가죽 갑옷 등으로 줄어도)
const MIN_DAMAGE := 1

## HP 바 (원 아래)
const HP_BAR_SIZE := Vector2(36, 5)
const HP_BAR_Y := 21.0
const HP_BAR_COLOR := Color(0.35, 0.9, 0.4)
const HP_BAR_LOW_COLOR := Color(1.0, 0.75, 0.2)
const HP_BAR_BG := Color(0.08, 0.08, 0.08, 0.85)

## 적 예정 행동 표지 (머리 위 보라 상자)
const INTENT_BG := Color(0.42, 0.22, 0.68, 0.95)
const INTENT_FONT_SIZE := 12
const INTENT_FADE_SEC := 0.2

@export var display_name: String = "캐릭터"
@export var team: Team = Team.PLAYER
## 충돌력 (기본 + 지속 장비). 이동 명령으로 도착한 칸에 있는 동안 +CollisionResolver.ARRIVAL_BONUS
@export var collision_power: int = DEFAULT_COLLISION_POWER
## 장비 효과를 빼기 전 기본 충돌력
var base_collision_power: int = DEFAULT_COLLISION_POWER
var max_hp: int = DEFAULT_MAX_HP
## 현재 HP. 바뀔 때만 HP 바를 다시 그림
var hp: int = DEFAULT_MAX_HP:
	set(value):
		hp = value
		queue_redraw()  # HP 바는 캐릭터 그리기에 포함 (그리기 호출 추가 없음)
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


static func create(p_name: String, p_team: Team) -> Character:
	var ch := Character.new()
	ch.display_name = p_name
	ch.team = p_team
	ch.base_collision_power = COLLISION_POWER.get(p_name, DEFAULT_COLLISION_POWER)
	ch.max_hp = MAX_HP.get(p_name, DEFAULT_MAX_HP)
	ch.hp = ch.max_hp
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
	var bonus := 0
	for e in equipment:
		if e.action:
			actions.append(e.action)
		bonus += e.collision_bonus
	collision_power = base_collision_power + bonus


func get_action(action_id: String) -> CharacterAction:
	for a in actions:
		if a.id == action_id:
			return a
	return null


## 공격 1회로 실제 받는 피해 (지속 장비 감소 적용, 최소 MIN_DAMAGE).
func damage_from(raw: int) -> int:
	return maxi(MIN_DAMAGE, raw - damage_reduction())


func damage_reduction() -> int:
	var r := 0
	for e in equipment:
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


func hp_text() -> String:
	return "HP %d/%d" % [hp, max_hp]


func team_name() -> String:
	return "아군" if team == Team.PLAYER else "적"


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
	draw_circle(Vector2.ZERO, radius, TEAM_COLORS[team])
	draw_arc(Vector2.ZERO, radius, 0, TAU, 32, Color(1, 1, 1, 0.9), 2.5, true)
	draw_circle(Vector2(0, -6), 6, Color(1, 1, 1, 0.85))  # 머리 표시
	_draw_hp_bar()
