class_name CharacterPanel
extends SlidePanel
## 캐릭터 정보 패널 (오른쪽). 슬라이드·크기는 SlidePanel.
## 위치·HP·충돌력, 장비 슬롯 4줄(장비 체력 `2/3`, 파괴 `— 파괴` 회색, 빈 칸 `—`, 툴팁), 하단에 행동 버튼(슬롯 순).
## 파괴된 장비의 버튼은 비활성(툴팁 `장비 파괴됨`), 무력화된 캐릭터는 버튼 없음.
## 기획: design/systems/selection.md

signal action_pressed(action: CharacterAction)
signal close_pressed

var character: Character

@onready var _swatch: ColorRect = %Swatch
@onready var _name: Label = %NameLabel
@onready var _team: Label = %TeamLabel
@onready var _info: Label = %InfoLabel
@onready var _buttons: VBoxContainer = %ActionButtons
@onready var _close: Button = %CloseButton
var _slots: VBoxContainer

const SLOT_FONT_SIZE := 17
const EMPTY_SLOT := "—"
const BROKEN_TEXT := "파괴"
const BROKEN_TOOLTIP := "장비 파괴됨"
const BROKEN_COLOR := Color(0.5, 0.5, 0.53)


func _ready() -> void:
	super()
	_slots = VBoxContainer.new()
	_slots.name = "Slots"
	_slots.add_theme_constant_override("separation", 2)
	_info.add_sibling(_slots)
	for i in Character.MAX_SLOTS:
		var l := Label.new()
		l.name = "Slot%d" % i
		l.add_theme_font_size_override("font_size", SLOT_FONT_SIZE)
		l.mouse_filter = Control.MOUSE_FILTER_PASS  # 툴팁
		_slots.add_child(l)
	_close.pressed.connect(func() -> void: close_pressed.emit())


## 캐릭터 정보를 채운다. usable: action.id → 사용 가능 여부, note: 버튼이 비활성인 이유,
## order_text: 접수된 명령 설명 (없으면 ""), plan_text: 적의 예정 행동 설명 (없으면 "").
func show_character(ch: Character, usable: Dictionary, note: String = "", order_text: String = "",
		plan_text: String = "") -> void:
	character = ch
	_swatch.color = Character.TEAM_COLORS[ch.team]
	_name.text = ch.display_name
	_team.text = ch.team_name()
	var off := HexGrid.axial_to_offset(ch.tile)
	_info.text = "위치: (%d, %d)\n%s\n충돌력 %d (이동 시 +%d)\n장비" % [off.x, off.y, ch.hp_text(),
			ch.collision_power, CollisionResolver.ARRIVAL_BONUS]
	for i in Character.MAX_SLOTS:
		var l: Label = _slots.get_child(i)
		var e: Equipment = ch.equipment[i] if i < ch.equipment.size() else null
		if e == null:
			l.text = "  %d. %s" % [i + 1, EMPTY_SLOT]
			l.tooltip_text = ""
			l.add_theme_color_override("font_color", Color(0.55, 0.55, 0.6))
		elif e.is_broken():
			l.text = "  %d. %s — %s" % [i + 1, e.display_name, BROKEN_TEXT]
			l.tooltip_text = e.description
			l.add_theme_color_override("font_color", BROKEN_COLOR)
		elif e.kind == Equipment.Kind.PASSIVE:
			l.text = "  %d. %s (지속)  %d/%d" % [i + 1, e.display_name, e.durability, e.max_durability]
			l.tooltip_text = e.description
			l.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0))
		else:
			l.text = "  %d. %s — %s  %d/%d" % [i + 1, e.display_name, e.action.display_name,
					e.durability, e.max_durability]
			l.tooltip_text = e.description
			l.add_theme_color_override("font_color", Color(0.92, 0.92, 0.92))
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
	if plan_text != "":
		var pl := Label.new()
		pl.name = "PlanLabel"
		pl.text = "예정된 행동: " + plan_text
		pl.add_theme_font_size_override("font_size", 18)
		pl.add_theme_color_override("font_color", Color(0.78, 0.6, 1.0))
		_buttons.add_child(pl)
	for action in ([] if ch.is_incapacitated() else ch.actions):
		var b := Button.new()
		b.text = action.display_name if order_text == "" else action.display_name + " (다시 명령)"
		b.tooltip_text = action.description if ch.can_use_action(action) else BROKEN_TOOLTIP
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


func get_slot_texts() -> Array[String]:
	var result: Array[String] = []
	for l: Label in _slots.get_children():
		result.append(l.text)
	return result


func get_slot_tooltip(i: int) -> String:
	return (_slots.get_child(i) as Label).tooltip_text


func get_info_text() -> String:
	return _info.text


func get_plan_label() -> Label:
	return _buttons.get_node_or_null("PlanLabel")


func get_order_label() -> Label:
	return _buttons.get_node_or_null("OrderLabel")


## 첫 선택 때 끊김 방지: 시작 시 패널을 거의 투명하게 화면 안에 한 번 그려서
## 글자(글리프)와 스타일을 미리 준비해 둔다.
func prewarm(ch: Character) -> void:
	show_character(ch, {}, "", "이동 → (0, 0)", "베기 → (0, 0) 피해 3 대기")
	prewarm_draw()
