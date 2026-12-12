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
const COLLISION_POWER := {
	"전사": 5,
	"궁수": 2,
	"마법사": 2,
	"고블린": 3,
	"오크": 6,
}
const DEFAULT_COLLISION_POWER := 3

@export var display_name: String = "캐릭터"
@export var team: Team = Team.PLAYER
## 기본 충돌력. 이동 명령으로 도착한 칸에 있는 동안 +CollisionResolver.ARRIVAL_BONUS
@export var collision_power: int = DEFAULT_COLLISION_POWER

## 현재 서 있는 타일 (axial). HexMap 이 관리.
var tile := Vector2i.ZERO
var radius := 22.0
## 이 캐릭터가 쓸 수 있는 행동 목록 (정보 패널의 행동 버튼).
var actions: Array[CharacterAction] = [MoveAction.new()]
## 선택 표시 (발밑 노란 링). 링은 한 번만 그리고 깜빡임은 투명도 트윈으로 처리.
var selected := false:
	set(value):
		selected = value
		_update_ring()

var _ring: Node2D
var _ring_tween: Tween

var _label: Label


static func create(p_name: String, p_team: Team) -> Character:
	var ch := Character.new()
	ch.display_name = p_name
	ch.team = p_team
	ch.collision_power = COLLISION_POWER.get(p_name, DEFAULT_COLLISION_POWER)
	ch.name = p_name
	return ch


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
