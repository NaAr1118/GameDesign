class_name GearPicker
extends PanelContainer
## 수리할 장비 선택 창 (I-008). 수리 대상 아군을 클릭하면 그 캐릭터 옆에 뜨는 작은 목록.
## 줄: `1. 톱날검  2/3`, 파괴 `3. 황동 방패  파괴`, 가득 찬 장비 `… (가득)`. 빈 슬롯은 안 보임. 줄 클릭 → slot_chosen.
## 닫기·되돌아가기(우클릭/ESC/창 밖 클릭)는 main 이 처리한다.
## 기획: design/systems/combat.md

signal slot_chosen(slot: int)

const FONT_SIZE := 17
const BROKEN_TEXT := "파괴"
const FULL_TEXT := " (가득)"
const MARGIN := 12.0
## 대상 캐릭터의 화면 위치에서 이만큼 오른쪽 위에 띄움
const OFFSET := Vector2(34, -40)

var character: Character
var _opens := 0  # open 횟수 (prewarm 뒤 실제로 열린 창을 닫지 않기 위함)
var _list: VBoxContainer
var _title: Label


func _ready() -> void:
	name = "GearPicker"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.13, 0.17, 0.97)
	style.border_color = Color(0.45, 1.0, 0.55)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	add_child(_list)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 15)
	_title.add_theme_color_override("font_color", Color(0.6, 1.0, 0.65))
	_list.add_child(_title)


## ch 의 장비 목록으로 창을 열고 screen_pos(캐릭터의 화면 위치) 옆에 둔다.
func open(ch: Character, screen_pos: Vector2) -> void:
	character = ch
	_opens += 1
	_title.text = "수리할 장비 — %s" % ch.display_name
	for child in _list.get_children():
		if child != _title:
			_list.remove_child(child)
			child.queue_free()
	for i in ch.equipment.size():
		var e: Equipment = ch.equipment[i]
		var b := Button.new()
		b.name = "Slot_%d" % i
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", FONT_SIZE)
		b.text = line_text(i, e)
		if e.is_broken():
			b.add_theme_color_override("font_color", Color(1.0, 0.62, 0.3))
		b.pressed.connect(func() -> void: slot_chosen.emit(i))
		_list.add_child(b)
	visible = true
	reset_size()
	var view := get_viewport_rect().size
	var p := screen_pos + OFFSET
	p.x = clampf(p.x, MARGIN, view.x - size.x - MARGIN)
	p.y = clampf(p.y, MARGIN, view.y - size.y - MARGIN)
	position = p


static func line_text(i: int, e: Equipment) -> String:
	if e.is_broken():
		return "%d. %s  %s" % [i + 1, e.display_name, BROKEN_TEXT]
	var text := "%d. %s  %d/%d" % [i + 1, e.display_name, e.durability, e.max_durability]
	if e.durability >= e.max_durability:
		text += FULL_TEXT
	return text


func close() -> void:
	visible = false
	character = null


func is_open() -> bool:
	return visible


func get_lines() -> Array[String]:
	var result: Array[String] = []
	for child in _list.get_children():
		if child is Button:
			result.append((child as Button).text)
	return result


func get_slot_button(i: int) -> Button:
	return _list.get_node_or_null("Slot_%d" % i)


## 첫 열림 끊김 방지: 거의 투명하게 한 번 그려 둔다.
func prewarm(ch: Character) -> void:
	open(ch, Vector2.ZERO)
	var mine := _opens
	modulate.a = 0.01
	await get_tree().process_frame
	await get_tree().process_frame
	modulate.a = 1.0
	if _opens == mine:
		close()
