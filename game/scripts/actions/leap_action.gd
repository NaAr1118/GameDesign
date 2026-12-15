class_name LeapAction
extends MoveAction
## 도약 (I-012, 와해꾼 — 도약 부츠 · 도약 다리): 거리 min~max 칸으로 곧장 날아간다 (사이 칸·캐릭터 무시).
## 이동의 한 종류 — 처리 순서의 이동에서 다른 이동과 동시에 실행, 도착은 이동과 같다
## (캐릭터 칸이면 충돌, 도착 보너스 +2). 연출은 직선 이동 + 살짝 커졌다 작아지는 뜀.
## 기획: design/systems/roles.md

const LEAP_DURATION := 0.35
const HOP_SCALE := 1.3

var min_range: int = 1


func _init(p_min := 1, p_max := 2) -> void:
	super()
	id = "leap"
	display_name = "도약"
	min_range = p_min
	move_range = p_max
	description = "거리 %d~%d칸으로 곧장 도약 (사이 칸 무시, 캐릭터가 있으면 충돌·도착 보너스 +2, 밀림 방향 무작위) · 도약" % [p_min, p_max]
	move_type = "leap"


func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for hex in map.get_tiles():
		var d := HexGrid.distance(actor.tile, hex)
		if d >= min_range and d <= move_range:
			result.append(hex)
	return result


func execute(map: HexMap, actor: Character, target: Vector2i) -> void:
	var tween := map.move_character(actor, target, LEAP_DURATION, true)
	var hop := actor.create_tween()
	hop.tween_property(actor, "scale", Vector2.ONE * HOP_SCALE, LEAP_DURATION / 2.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop.tween_property(actor, "scale", Vector2.ONE, LEAP_DURATION / 2.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if tween:
		await tween.finished
