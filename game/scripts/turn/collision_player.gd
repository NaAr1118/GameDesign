class_name CollisionPlayer
extends RefCounted
## CollisionResolver 가 만든 연출 이벤트를 화면에 한 걸음씩 재생한다.
## 점유 정보(HexMap)도 이벤트에 맞춰 갱신하므로, 재생이 끝나면 맵 상태 = 계산 결과.
## 성능: 번쩍임·글자는 충돌마다 노드 1개 → 트윈 후 제거. 매 프레임 다시 그리는 것 없음.
## 기획: design/systems/collision.md

signal character_removed(ch: Character)

## 연속된 제거 연출이 끝날 때마다 호출. true 를 돌려주면 남은 이벤트를 재생하지 않고 멈춘다 (승부 판정).
var stop_check: Callable

## 연출 시간 (초)
const FLASH_SEC := 0.25
const TEXT_SEC := 0.6
const TEXT_RISE := 34.0
const SLIDE_SEC := 0.2
const BUMP_SEC := 0.09       ## 막힘: 밀렸다가 돌아오는 한쪽 시간
const BUMP_DEPTH := 0.3      ## 막힘: 다음 칸 쪽으로 밀리는 비율
const OVERLAP_HOLD := 0.3    ## 겹친 칸의 첫 충돌 후 대기
const CLASH_HOLD := 0.08     ## 이긴 충돌 후 밀림 시작까지 대기
const REMOVE_SEC := 0.3
## 새 밀치기 (I-017): 공격자가 대상 칸 쪽으로 들어가는 비율 · 들어갔다 돌아오는 전체 시간
const BASH_LUNGE := 0.45
const BASH_SEC := 0.3
## 같은 연쇄에서 같은 캐릭터가 이 횟수보다 많이 막히면 반복 구간으로 보고 빠르게 재생
const FAST_AFTER_BUMPS := 3
const FAST_SCALE := 0.5

const FLASH_RADIUS := 20.0
const TEXT_FONT_SIZE := 20
const TEXT := "충돌!"

var _map: HexMap


func _init(map: HexMap) -> void:
	_map = map


## 이벤트를 순서대로 재생. 모두 끝나면 반환.
func play(events: Array) -> void:
	var bumps := {}  # "연쇄|캐릭터" → 막힌 횟수
	var batch: Array = []  # 강체 모양 전체 이동 묶음 (I-017)
	for i in events.size():
		var e: Dictionary = events[i]
		if e.type == "slide" and e.has("batch"):
			batch.append(e)
			var nxt: Variant = events[i + 1] if i + 1 < events.size() else null
			if not (nxt is Dictionary and nxt.type == "slide" and nxt.get("batch") == e.batch):
				await _slide_all(batch)
				batch = []
			continue
		match e.type:
			"overlap":
				_flash(_center(e.tile))
				await _wait(OVERLAP_HOLD)
			"clash":
				_flash(_between(e.from, e.to))
				await _wait(CLASH_HOLD)
			"bump":
				var k := "%d|%d" % [e.chain, (e.char as Object).get_instance_id()]
				bumps[k] = bumps.get(k, 0) + 1
				var s := FAST_SCALE if bumps[k] > FAST_AFTER_BUMPS else 1.0
				await _bump(e.char, e.from, e.to, s)
			"slide":
				await _slide(e.char, e.to)
			"cancel":
				_cancel_text(e.char)  # 사거리 이탈 → 공격 취소 (기다리지 않음)
			"bash":
				await _bash(e.char, e.from, e.to)
			"crumble":  # 고정 오브젝트가 부서짐 (I-017 새 고정 규칙)
				_flash((e.char as Character).position)
				await _fade_out(e.char)
				if stop_check.is_valid() and stop_check.call():
					return
			"remove":
				await _fade_out(e.char)
				# 한 충돌에서 함께 제거되는 캐릭터(연속된 remove)를 모두 지운 뒤 판정 → 동시 전멸 = 무승부
				var more: bool = i + 1 < events.size() and (events[i + 1] as Dictionary).type == "remove"
				if not more and stop_check.is_valid() and stop_check.call():
					return


## 첫 사용 끊김 방지: '충돌!' 글자를 거의 투명하게 한 번 그려 둔다.
static func prewarm(map: HexMap) -> void:
	var label := _make_text()
	label.modulate.a = 0.01
	map.effects_root.add_child(label)
	# 몇 프레임 그린 뒤 제거 (트윈이 노드에 묶여 있어 맵이 먼저 사라져도 안전)
	label.create_tween().tween_callback(label.queue_free).set_delay(0.1)


func _slide(ch: Character, to: Vector2i) -> void:
	ch.move_to_front()  # 겹친 칸에서 밀리는 캐릭터가 가려지지 않게
	_map.set_character_tile(ch, to)
	var tw := ch.create_tween()
	tw.tween_property(ch, "position", _center(to), SLIDE_SEC) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished


## 강체 모양 전체 미끄러짐 (한 번에).
func _slide_all(list: Array) -> void:
	var last: Tween = null
	for e: Dictionary in list:
		var ch: Character = e.char
		_map.set_character_tile(ch, e.to)
		last = ch.create_tween()
		last.tween_property(ch, "position", _center(e.to), SLIDE_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if last:
		await last.finished
	var first: Character = (list[0] as Dictionary).char
	if first is GiantPart:
		(first as GiantPart).refresh_bands()


## 새 밀치기 (I-017): 대상 칸 쪽으로 반쯤 들어감 → 번쩍임 → 원래 칸으로 (점유는 그대로).
func _bash(ch: Character, from: Vector2i, to: Vector2i) -> void:
	ch.move_to_front()
	var a := _center(from)
	var b := _center(to)
	var tw := ch.create_tween()
	tw.tween_property(ch, "position", a.lerp(b, BASH_LUNGE), BASH_SEC * 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished
	_flash(a.lerp(b, 0.5))
	tw = ch.create_tween()
	tw.tween_property(ch, "position", a, BASH_SEC * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


func _bump(ch: Character, from: Vector2i, to: Vector2i, s: float) -> void:
	ch.move_to_front()
	var a := _center(from)
	var b := _center(to)
	var tw := ch.create_tween()
	tw.tween_property(ch, "position", a.lerp(b, BUMP_DEPTH), BUMP_SEC * s) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished
	_flash(a.lerp(b, 0.5))
	tw = ch.create_tween()
	tw.tween_property(ch, "position", a, BUMP_SEC * s) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


func _fade_out(ch: Character) -> void:
	var tw := ch.create_tween()
	tw.tween_property(ch, "modulate:a", 0.0, REMOVE_SEC)
	await tw.finished
	_map.remove_character(ch)
	character_removed.emit(ch)
	ch.queue_free()


## 맞붙은 지점의 하얀 번쩍임 + '충돌!' 글자 (기다리지 않음).
func _flash(at: Vector2) -> void:
	var flash := CollisionFlash.new()
	flash.radius = FLASH_RADIUS
	flash.position = at
	_map.effects_root.add_child(flash)
	var tw := flash.create_tween().set_parallel()
	tw.tween_property(flash, "modulate:a", 0.0, FLASH_SEC)
	tw.tween_property(flash, "scale", Vector2.ONE * 1.4, FLASH_SEC).from(Vector2.ONE * 0.6)
	tw.chain().tween_callback(flash.queue_free)

	var label := _make_text()
	label.position = at - label.size / 2.0 + Vector2(0, -12)
	_map.effects_root.add_child(label)
	var tl := label.create_tween().set_parallel()
	tl.tween_property(label, "position:y", label.position.y - TEXT_RISE, TEXT_SEC) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tl.tween_property(label, "modulate:a", 0.0, TEXT_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tl.chain().tween_callback(label.queue_free)


func _cancel_text(ch: Character) -> void:
	cancel_text(_map, ch)


## 회색 `취소` 글자를 캐릭터 위에 띄움 (사거리 이탈, 충전 취소 I-010).
static func cancel_text(map: HexMap, ch: Character) -> void:
	if not is_instance_valid(ch) or not ch.is_inside_tree():
		return
	AttackPlayer.float_text(map, AttackPlayer.CANCEL_TEXT, AttackPlayer.MISS_FONT_SIZE,
			AttackPlayer.MISS_COLOR, ch.position + Vector2(0, -34))


static func _make_text() -> Label:
	var label := Label.new()
	label.text = TEXT
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", TEXT_FONT_SIZE)
	label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.8))
	label.add_theme_color_override("font_outline_color", Color(0.25, 0.08, 0.02))
	label.add_theme_constant_override("outline_size", 6)
	label.size = Vector2(80, 28)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _center(hex: Vector2i) -> Vector2:
	return _map.tile_to_local(hex)


func _between(a: Vector2i, b: Vector2i) -> Vector2:
	return _center(a).lerp(_center(b), 0.5)


func _wait(sec: float) -> void:
	await _map.get_tree().create_timer(sec).timeout
