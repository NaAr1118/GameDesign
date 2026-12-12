class_name ActionPanel
extends SlidePanel
## 전투 · 조작 패널 (오른쪽). 슬라이드·크기는 SlidePanel.
## 조작 대상 이름·`닫기`, 접수된 명령 / 적의 예정 행동, 하단에 행동 버튼(슬롯 순)과 안내.
## 파괴된 장비의 버튼은 비활성(툴팁 `장비 파괴됨`), 무력화된 캐릭터는 버튼 없음.
## 캐릭터 스테이터스(능력치·장비)는 왼쪽 StatusPanel.
## 기획: design/systems/selection.md

signal action_pressed(action: CharacterAction)
signal close_pressed

const BROKEN_TOOLTIP := "장비 파괴됨"
const ORDER_COLOR := Color(1.0, 0.85, 0.3)
const PLAN_COLOR := Color(0.78, 0.6, 1.0)
const NONE_TEXT := "접수된 명령 없음"
const NONE_COLOR := Color(0.55, 0.55, 0.6)

var character: Character

@onready var _swatch: ColorRect = %Swatch
@onready var _name: Label = %NameLabel
@onready var _commands: VBoxContainer = %Commands
@onready var _buttons: VBoxContainer = %ActionButtons
@onready var _close: Button = %CloseButton


func _ready() -> void:
	super()
	_close.pressed.connect(func() -> void: close_pressed.emit())


## 조작 정보를 채운다. usable: action.id → 사용 가능 여부, note: 버튼이 비활성인 이유,
## order_text: 접수된 명령 설명 (없으면 ""), plan_text: 적의 예정 행동 설명 (없으면 ""),
## reasons: action.id → 비활성 버튼 툴팁 (예: `남은 페이즈 부족`, I-010).
func show_character(ch: Character, usable: Dictionary, note: String = "", order_text: String = "",
		plan_text: String = "", reasons: Dictionary = {}) -> void:
	character = ch
	_swatch.color = Character.TEAM_COLORS[ch.team]
	_name.text = ch.display_name
	for box: Container in [_commands, _buttons]:
		for child in box.get_children():
			box.remove_child(child)  # 이름(Action_*)이 바로 비도록 즉시 떼어낸 뒤 해제
			child.queue_free()
	if order_text != "":
		_add_label(_commands, "OrderLabel", "접수된 명령: " + order_text, ORDER_COLOR)
	if plan_text != "":
		_add_label(_commands, "PlanLabel", "예정된 행동: " + plan_text, PLAN_COLOR)
	if order_text == "" and plan_text == "" and ch.team == Character.Team.PLAYER:
		_add_label(_commands, "NoOrderLabel", NONE_TEXT, NONE_COLOR)
	for action in ([] if ch.is_incapacitated() else ch.actions):
		var b := Button.new()
		b.text = action.button_text() if order_text == "" else action.button_text() + " (다시 명령)"
		b.tooltip_text = action.description if ch.can_use_action(action) else BROKEN_TOOLTIP
		if reasons.has(action.id):
			b.tooltip_text = reasons[action.id]
		b.custom_minimum_size = Vector2(0, 48)
		b.add_theme_font_size_override("font_size", 20)
		b.disabled = not usable.get(action.id, false)
		b.name = "Action_" + action.id
		b.pressed.connect(func() -> void: action_pressed.emit(action))
		_buttons.add_child(b)
	if note != "":
		var l := Label.new()
		l.name = "NoteLabel"
		l.text = note
		l.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_buttons.add_child(l)


func _add_label(box: Container, node_name: String, text: String, color: Color) -> void:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", color)
	box.add_child(l)


func get_action_button(action_id: String) -> Button:
	return _buttons.get_node_or_null("Action_" + action_id)


func get_plan_label() -> Label:
	return _commands.get_node_or_null("PlanLabel")


func get_order_label() -> Label:
	return _commands.get_node_or_null("OrderLabel")


func get_note_text() -> String:
	var l: Label = _buttons.get_node_or_null("NoteLabel")
	return l.text if l else ""


## 첫 선택 때 끊김 방지: 시작 시 패널을 거의 투명하게 화면 안에 한 번 그려서
## 글자(글리프)와 스타일을 미리 준비해 둔다.
func prewarm(ch: Character) -> void:
	show_character(ch, {}, "충전 중: 베기 (1/2) — 명령할 수 없음 0123456789", "이동 → (0, 0)",
			"베기 → (0, 0) 피해 3 대기 (3페이즈 중 1)")
	_add_label(_commands, "NoOrderLabel", NONE_TEXT, NONE_COLOR)
	prewarm_draw()
