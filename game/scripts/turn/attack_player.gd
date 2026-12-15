class_name AttackPlayer
extends RefCounted
## AttackResolver 결과의 연출: 모든 피해 숫자·빗나감·`장비 파괴` 글자를 동시에 띄우고 장비 체력(HP 바)을 줄인다.
## 모든 장비가 파괴된 캐릭터는 회색 무력화 표시로 바뀐다 (제거하지 않음, I-007).
## remove_all: 여러 캐릭터를 동시에 흐리게 지움 (무력화 제한 시간 제거에 사용). 점유 정보도 함께 갱신.
## 성능: 글자마다 노드 1개 → 트윈 후 제거. HP 바는 HP 가 바뀔 때만 다시 그림.
## 기획: design/systems/combat.md

signal character_removed(ch: Character)

const TEXT_SEC := 0.6
const TEXT_RISE := 30.0
const REMOVE_SEC := 0.3
const DAMAGE_FONT_SIZE := 24
const MISS_FONT_SIZE := 15
const DAMAGE_COLOR := Color(1.0, 0.25, 0.2)
const MISS_COLOR := Color(0.75, 0.75, 0.78)
const MISS_TEXT := "빗나감"
## 장비 파괴 글자 `톱날검 파괴` (작은 주황)
const BREAK_FONT_SIZE := 14
const BREAK_COLOR := Color(1.0, 0.62, 0.2)
const BREAK_SUFFIX := " 파괴"
## 수리 글자 `+2`, 파괴됐던 장비가 살아나면 `톱날검 복구` (초록, I-008)
const REPAIR_FONT_SIZE := 22
const REPAIR_COLOR := Color(0.4, 1.0, 0.5)
const RESTORE_SUFFIX := " 복구"
## 수리 글자는 피해 글자와 겹치지 않게 왼쪽 위로
const REPAIR_OFFSET := Vector2(-20, -40)
## 실행 중 사거리를 벗어나 공격이 취소될 때 공격자 위에 (CollisionPlayer 가 사용)
const CANCEL_TEXT := "취소"
## 같은 캐릭터가 여러 번 맞으면 숫자를 이만큼씩 비켜 띄움
const STACK_OFFSET := Vector2(18, -24)

var _map: HexMap


func _init(map: HexMap) -> void:
	_map = map


## result: AttackResolver.resolve 의 반환 (key = Character).
## apply = false 면 장비 체력은 이미 적용된 것으로 보고 화면만 갱신 (R-041 연출 겹침).
func play(result: Dictionary, apply := true) -> void:
	var count := {}  # 칸 → 띄운 글자 수
	for h: Dictionary in result.hits:
		var tile: Vector2i = h.tile
		var n: int = count.get(tile, 0)
		count[tile] = n + 1
		var at := _map.tile_to_local(tile) + STACK_OFFSET * n
		if h.target == null:
			float_text(_map, MISS_TEXT, MISS_FONT_SIZE, MISS_COLOR, at)
		else:
			float_text(_map, "-%d" % h.amount, DAMAGE_FONT_SIZE, DAMAGE_COLOR, at + Vector2(0, -24))
			for k in (h.broken as Array).size():  # 파괴된 장비 이름 — 피해 숫자 아래로 한 줄씩
				var id: String = h.broken[k]
				float_text(_map, Equipment.CATALOG[id].name + BREAK_SUFFIX, BREAK_FONT_SIZE, BREAK_COLOR,
						at + Vector2(0, -2 + 16 * k))
	for r: Dictionary in result.get("repairs", []):
		var ch: Character = r.target
		if r.amount <= 0 or not is_instance_valid(ch):
			continue  # 가득 찬 장비 → 조용히 끝
		var at := _map.tile_to_local(ch.tile) + REPAIR_OFFSET
		float_text(_map, "+%d" % r.amount, REPAIR_FONT_SIZE, REPAIR_COLOR, at)
		if r.restored:
			float_text(_map, ch.equipment[r.slot].display_name + RESTORE_SUFFIX, BREAK_FONT_SIZE, REPAIR_COLOR,
					at + Vector2(0, 20))
	for ch: Character in result.gear:
		if is_instance_valid(ch):
			if apply:
				ch.set_durability(result.gear[ch])
			else:
				ch.refresh_visual()
	if not result.hits.is_empty() or not result.get("repairs", []).is_empty():
		await _map.get_tree().create_timer(TEXT_SEC).timeout


## 첫 공격 끊김 방지: 피해 숫자·빗나감 글자를 거의 투명하게 한 번 그려 둔다.
static func prewarm(map: HexMap) -> void:
	for label in [_make_text("-0123456789", DAMAGE_FONT_SIZE, DAMAGE_COLOR),
			_make_text(MISS_TEXT + CANCEL_TEXT, MISS_FONT_SIZE, MISS_COLOR),
			_make_text(_break_glyphs(), BREAK_FONT_SIZE, BREAK_COLOR),
			_make_text("+0123456789", REPAIR_FONT_SIZE, REPAIR_COLOR),
			_make_text(_break_glyphs() + RESTORE_SUFFIX, BREAK_FONT_SIZE, REPAIR_COLOR)]:
		label.modulate.a = 0.01
		map.effects_root.add_child(label)
		label.create_tween().tween_callback(label.queue_free).set_delay(0.1)


static func _break_glyphs() -> String:
	var t := BREAK_SUFFIX
	for id: String in Equipment.CATALOG:
		t += Equipment.CATALOG[id].name
	return t


## 여러 캐릭터를 동시에 흐리게 → 맵에서 제거.
## apply = false 면 이미 맵 점유에서 뺀 것 — 흐려지는 연출 뒤 노드만 지움 (신호 없음).
func remove_all(list: Array, apply := true) -> void:
	var alive: Array[Character] = []
	for ch: Character in list:
		if is_instance_valid(ch):
			alive.append(ch)
	if alive.is_empty():
		return
	var tw := alive[0].create_tween().set_parallel()
	for ch in alive:
		tw.tween_property(ch, "modulate:a", 0.0, REMOVE_SEC)
	await tw.finished
	for ch in alive:
		_map.remove_character(ch)
		if apply:
			character_removed.emit(ch)
		ch.queue_free()


## 떠오르며 사라지는 글자 하나 (0.6초, 노드 1개 → 트윈 후 제거).
static func float_text(map: HexMap, text: String, font_size: int, color: Color, at: Vector2) -> void:
	var label := _make_text(text, font_size, color)
	label.position = at - label.size / 2.0
	map.effects_root.add_child(label)
	var tw := label.create_tween().set_parallel()
	tw.tween_property(label, "position:y", label.position.y - TEXT_RISE, TEXT_SEC) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(label, "modulate:a", 0.0, TEXT_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(label.queue_free)


static func _make_text(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.02, 0.02))
	label.add_theme_constant_override("outline_size", 5)
	label.size = Vector2(90, font_size + 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
