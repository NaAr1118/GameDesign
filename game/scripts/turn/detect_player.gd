class_name DetectPlayer
extends RefCounted
## 탐지 연출 (I-016 지점 스캔): 스캔 범위를 초록으로 번쩍 + 관측수 → 중심 칸 초록 선 번쩍 (광역/정밀 차이는 범위 크기뿐).
## 걸린 적 머리 위에 `탐지` 글자. 기다리지 않음 (공격 글자와 함께 뜸).
## 기획: design/systems/security.md

const TEXT := "탐지"
const FONT_SIZE := 16
const COLOR := Color(0.45, 1.0, 0.6)
const TEXT_OFFSET := Vector2(0, -44)


## results: TurnManager.apply_detects 의 반환.
static func play(map: HexMap, results: Array) -> void:
	for r: Dictionary in results:
		var actor: Character = r.actor
		if not is_instance_valid(actor):
			continue
		map.flash_tiles(r.tiles, map.repair_line_color)
		if r.center != actor.tile:
			map.flash_line(actor.tile, r.center, map.repair_line_color)
		for e: Character in r.hits:
			if not is_instance_valid(e):
				continue
			AttackPlayer.float_text(map, TEXT, FONT_SIZE, COLOR, map.tile_to_local(e.tile) + TEXT_OFFSET)


## 첫 탐지 끊김 방지: 글자를 거의 투명하게 한 번 그려 둔다.
static func prewarm(map: HexMap) -> void:
	var label := AttackPlayer._make_text(TEXT + "?0123456789", FONT_SIZE, COLOR)
	label.modulate.a = 0.01
	map.effects_root.add_child(label)
	label.create_tween().tween_callback(label.queue_free).set_delay(0.1)
