class_name Character
extends Node2D
## 타일 위에 놓이는 캐릭터. 위치는 HexMap.place_character() 로만 바꾼다.
## 기획: design/systems/character.md

enum Team { PLAYER, ENEMY }

const TEAM_COLORS := {
	Team.PLAYER: Color(0.30, 0.55, 0.95),
	Team.ENEMY: Color(0.90, 0.32, 0.30),
}

@export var display_name: String = "캐릭터"
@export var team: Team = Team.PLAYER

## 현재 서 있는 타일 (axial). HexMap 이 관리.
var tile := Vector2i.ZERO
var radius := 22.0
## 이 캐릭터가 쓸 수 있는 행동 목록 (정보 패널의 행동 버튼).
var actions: Array[CharacterAction] = [MoveAction.new()]
## 선택 표시 (발밑 노란 링)
var selected := false:
	set(value):
		selected = value
		_ring_time = 0.0
		queue_redraw()

var _ring_time := 0.0

var _label: Label


static func create(p_name: String, p_team: Team) -> Character:
	var ch := Character.new()
	ch.display_name = p_name
	ch.team = p_team
	ch.name = p_name
	return ch


func _ready() -> void:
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


func _process(delta: float) -> void:
	if selected:
		_ring_time += delta
		queue_redraw()


func _draw() -> void:
	if selected:
		var a := 0.6 + 0.4 * sin(_ring_time * 6.0)
		draw_arc(Vector2.ZERO, radius + 7, 0, TAU, 40, Color(1.0, 0.85, 0.25, a), 4.0, true)
	draw_circle(Vector2(0, 4), radius, Color(0, 0, 0, 0.3))  # 그림자
	draw_circle(Vector2.ZERO, radius, TEAM_COLORS[team])
	draw_arc(Vector2.ZERO, radius, 0, TAU, 32, Color(1, 1, 1, 0.9), 2.5, true)
	draw_circle(Vector2(0, -6), 6, Color(1, 1, 1, 0.85))  # 머리 표시
