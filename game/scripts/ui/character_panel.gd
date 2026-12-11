class_name CharacterPanel
extends PanelContainer
## 캐릭터 정보 패널. 화면 오른쪽 바깥에서 슬라이드해 들어온다.
## 하단에 선택 캐릭터의 행동 버튼을 나열한다.
## 기획: design/systems/selection.md

signal action_pressed(action: CharacterAction)
signal close_pressed
signal cancel_order_pressed

## 화면 너비 대비 패널 너비
const WIDTH_RATIO := 1.0 / 3.0
const MARGIN := 16.0
const SLIDE_DURATION := 0.3

var is_open := false
var character: Character

var _tween: Tween

@onready var _swatch: ColorRect = %Swatch
@onready var _name: Label = %NameLabel
@onready var _team: Label = %TeamLabel
@onready var _info: Label = %InfoLabel
@onready var _buttons: VBoxContainer = %ActionButtons
@onready var _close: Button = %CloseButton


func _ready() -> void:
	_close.pressed.connect(func() -> void: close_pressed.emit())
	get_viewport().size_changed.connect(_layout)
	_layout()
	position.x = _closed_x()
	visible = false


## 캐릭터 정보를 채운다. usable: action.id → 사용 가능 여부, note: 버튼이 비활성인 이유,
## order_text: 접수된 명령 설명 (없으면 "").
func show_character(ch: Character, usable: Dictionary, note: String = "", order_text: String = "") -> void:
	character = ch
	_swatch.color = Character.TEAM_COLORS[ch.team]
	_name.text = ch.display_name
	_team.text = ch.team_name()
	var off := HexGrid.axial_to_offset(ch.tile)
	_info.text = "위치: (%d, %d)\n능력치: 미정" % [off.x, off.y]
	for child in _buttons.get_children():
		_buttons.remove_child(child)  # 이름(Action_*)이 바로 비도록 즉시 떼어낸 뒤 해제
		child.queue_free()
	if order_text != "":
		var ol := Label.new()
		ol.name = "OrderLabel"
		ol.text = "접수된 명령: " + order_text
		ol.add_theme_font_size_override("font_size", 18)
		ol.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
		_buttons.add_child(ol)
		var cb := Button.new()
		cb.name = "CancelOrder"
		cb.text = "명령 취소"
		cb.custom_minimum_size = Vector2(0, 36)
		cb.pressed.connect(func() -> void: cancel_order_pressed.emit())
		_buttons.add_child(cb)
	for action in ch.actions:
		var b := Button.new()
		b.text = action.display_name if order_text == "" else action.display_name + " (다시 명령)"
		b.tooltip_text = action.description
		b.custom_minimum_size = Vector2(0, 48)
		b.add_theme_font_size_override("font_size", 20)
		b.disabled = not usable.get(action.id, false)
		b.name = "Action_" + action.id
		b.pressed.connect(func() -> void: action_pressed.emit(action))
		_buttons.add_child(b)
	if note != "":
		var l := Label.new()
		l.text = note
		l.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_buttons.add_child(l)


func get_action_button(action_id: String) -> Button:
	return _buttons.get_node_or_null("Action_" + action_id)


func get_cancel_order_button() -> Button:
	return _buttons.get_node_or_null("CancelOrder")


## 첫 선택 때 끊김 방지: 시작 시 패널을 거의 투명하게 화면 안에 한 번 그려서
## 글자(글리프)와 스타일을 미리 준비해 둔다. 이미 열렸으면 건드리지 않는다.
func prewarm(ch: Character) -> void:
	show_character(ch, {}, "", "이동 → (0, 0)")
	visible = true
	modulate.a = 0.01
	position.x = _open_x()
	await get_tree().process_frame
	await get_tree().process_frame
	modulate.a = 1.0
	if not is_open:
		visible = false
		position.x = _closed_x()


func slide_in() -> void:
	modulate.a = 1.0
	visible = true
	is_open = true
	_slide_to(_open_x())


func slide_out() -> void:
	is_open = false
	_slide_to(_closed_x())
	_tween.tween_callback(func() -> void:
		if not is_open:
			visible = false)


func _slide_to(x: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "position:x", x, SLIDE_DURATION) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _layout() -> void:
	var view := get_viewport_rect().size
	size = Vector2(view.x * WIDTH_RATIO, view.y - MARGIN * 2.0)
	position = Vector2(_open_x() if is_open else _closed_x(), MARGIN)


func _open_x() -> float:
	return get_viewport_rect().size.x * (1.0 - WIDTH_RATIO)


func _closed_x() -> float:
	return get_viewport_rect().size.x + 8.0
