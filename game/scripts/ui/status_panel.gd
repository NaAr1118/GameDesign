class_name StatusPanel
extends SlidePanel
## 캐릭터 정보 패널 (왼쪽) — 스테이터스 창. 슬라이드·크기는 SlidePanel.
## 소속 색·이름·역할군(색 띠 + 글자, I-012)·소속, 위치·HP·충돌력(무력화면 상태 줄), 장비 슬롯 4줄(장비 체력 `2/3`, 파괴 `— 파괴` 회색, 빈 칸 `—`, 툴팁).
## 조작(행동 버튼·명령)은 오른쪽 ActionPanel.
## 기획: design/systems/selection.md

const SLOT_FONT_SIZE := 18
const EMPTY_SLOT := "—"
const BROKEN_TEXT := "파괴"
const BROKEN_COLOR := Color(0.5, 0.5, 0.53)
const EMPTY_COLOR := Color(0.55, 0.55, 0.6)
const PASSIVE_COLOR := Color(0.75, 0.9, 1.0)
const ACTION_COLOR := Color(0.92, 0.92, 0.92)
const INCAP_COLOR := Color(1.0, 0.6, 0.45)
const INCAP_TEXT := "상태: 무력화 (%d페이즈 뒤 제거)"
## 구조물 (I-013): 역할 자리에 `구조물`, 장비 자리는 `부위`
const STRUCTURE_TEXT := "구조물"
const STRUCTURE_COLOR := Color(0.7, 0.68, 0.62)

var character: Character

@onready var _swatch: ColorRect = %Swatch
@onready var _name: Label = %NameLabel
@onready var _team: Label = %TeamLabel
@onready var _role_band: ColorRect = %RoleBand
@onready var _role: Label = %RoleLabel
@onready var _info: Label = %InfoLabel
@onready var _state: Label = %StateLabel
@onready var _slots: VBoxContainer = %Slots


func _ready() -> void:
	super()
	for i in Character.MAX_SLOTS:
		var l := Label.new()
		l.name = "Slot%d" % i
		l.add_theme_font_size_override("font_size", SLOT_FONT_SIZE)
		l.mouse_filter = Control.MOUSE_FILTER_PASS  # 툴팁
		_slots.add_child(l)


## security: 보안 줄 (I-011, 적만 `보안 2` / `보안 2 → 0 (탐지)`, 없으면 "").
func show_character(ch: Character, security := "") -> void:
	character = ch
	_swatch.color = Character.TEAM_COLORS[ch.team]
	_name.text = ch.display_name
	_team.text = ch.team_name()
	# 역할군 (I-012): 색 띠 + 글자
	var role_color: Color = Character.ROLE_COLORS.get(ch.role, Color.WHITE)
	_role.text = ch.role_name()
	if ch.is_structure():
		role_color = STRUCTURE_COLOR
		_role.text = STRUCTURE_TEXT
	_role_band.color = role_color
	_role.add_theme_color_override("font_color", role_color)
	var off := HexGrid.axial_to_offset(ch.tile)
	_info.text = "위치: (%d, %d)\n%s\n충돌력 %d (이동 시 +%d)" % [off.x, off.y, ch.hp_text(),
			ch.collision_power, CollisionResolver.ARRIVAL_BONUS]
	if ch is Structure:
		_info.text = "위치: (%d, %d)\n부위: %s" % [off.x, off.y, ch.hp_text()]
		var fx := (ch as Structure).effects_text()
		_info.text += "\n" + (fx if fx != "" else "충돌력 %d" % ch.collision_power)
	var parts: Array[Equipment] = ch.equipment
	if ch is GiantPart:  # 거대 생명체 (I-017): 생명체 이름, 부위 목록 (부위마다 노드 → 부위 장비를 모아 보임)
		var g := (ch as GiantPart).core
		_name.text = g.creature_name
		_info.text = "위치: (%d, %d) (%s)\n부위: %s\n충돌력 %d (이동 시 +%d)" % [off.x, off.y,
				"중심" if g.is_rigid() else "머리", g.parts_text(), g.collision_power, CollisionResolver.ARRIVAL_BONUS]
		parts = []
		for m in g.parts():
			parts.append_array(m.equipment)
	if security != "":
		_info.text += "\n" + security
	($Margin/VBox/GearTitle as Label).text = "부위" if ch.is_structure() or ch is GiantPart else "장비"
	_state.visible = ch.is_incapacitated()
	if _state.visible:
		_state.text = INCAP_TEXT % ch.incap_left
	for i in Character.MAX_SLOTS:
		var l: Label = _slots.get_child(i)
		var e: Equipment = parts[i] if i < parts.size() else null
		var color := ACTION_COLOR
		if e == null:
			l.text = "%d. %s" % [i + 1, EMPTY_SLOT]
			l.tooltip_text = ""
			color = EMPTY_COLOR
		elif e.is_broken():
			l.text = "%d. %s — %s" % [i + 1, e.display_name, BROKEN_TEXT]
			l.tooltip_text = e.description
			color = BROKEN_COLOR
		elif e.kind == Equipment.Kind.PASSIVE:
			l.text = "%d. %s (지속)  %d/%d" % [i + 1, e.display_name, e.durability, e.max_durability]
			l.tooltip_text = e.description
			color = PASSIVE_COLOR
		else:
			l.text = "%d. %s — %s  %d/%d" % [i + 1, e.display_name, e.action.display_name,
					e.durability, e.max_durability]
			l.tooltip_text = e.description
		l.add_theme_color_override("font_color", color)


func get_slot_texts() -> Array[String]:
	var result: Array[String] = []
	for l: Label in _slots.get_children():
		result.append(l.text)
	return result


func get_slot_tooltip(i: int) -> String:
	return (_slots.get_child(i) as Label).tooltip_text


func get_role_text() -> String:
	return _role.text


func get_info_text() -> String:
	return _info.text


func get_state_text() -> String:
	return _state.text if _state.visible else ""


## 첫 선택 때 끊김 방지: 글자(글리프)와 스타일을 미리 그려 둔다.
func prewarm(ch: Character) -> void:
	show_character(ch, "보안 0123 → (탐지)")
	_state.visible = true
	_state.text = INCAP_TEXT % 3
	prewarm_draw()
