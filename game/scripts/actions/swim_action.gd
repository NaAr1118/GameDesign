class_name SwimAction
extends MoveAction
## 헤엄 (I-017, 사슬형 거대 생명체 머리의 고유 행동): 머리가 앞쪽 3방향 중 1칸으로, 뒤 부위는 앞 부위가 떠난 칸으로
## 같은 순간에 이동 (충돌 계산에서 모두 '도착' — TurnManager.move_targets). 기획: design/systems/giant.md

const SWIM_SEC := 0.3
## 방향이 바뀌는 헤엄: 머리가 먼저 새 방향으로 돌아본 뒤 이만큼 멈췄다가 이동 (R-037)
const TURN_SEC := 0.15
## 몸통·꼬리가 진행 방향 옆으로 흔들리는 폭 (px)
const WIGGLE_PX := 6.0


func _init() -> void:
	super()
	id = "swim"
	display_name = "헤엄"
	description = "머리가 앞쪽 3방향 중 1칸으로, 몸통·꼬리가 따라옴 (앞이 모두 맵 밖이면 뒤쪽 양옆도) · 일반 이동"


func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	if actor is GiantPart:
		return (actor as GiantPart).swim_tiles(map)
	return []


func execute(map: HexMap, actor: Character, target: Vector2i) -> void:
	var head := actor as GiantPart
	if head == null:
		return
	var parts := head.parts()
	# 머리가 먼저 갈 방향으로 고개를 돌린다 (방향이 바뀔 때만 잠깐 멈춤)
	var dir := CollisionResolver.direction_index(head.tile, target)
	if dir >= 0 and dir != head.facing:
		head.facing = dir
		head.queue_redraw()
		await head.get_tree().create_timer(TURN_SEC).timeout
	var goals: Array[Vector2i] = [target]
	for i in range(1, parts.size()):
		goals.append(parts[i - 1].tile)
	var last: Tween = null
	for i in parts.size():
		var p := parts[i]
		var from := p.position
		var base := map.move_character(p, goals[i], SWIM_SEC, true)
		if base == null:
			continue
		base.kill()  # 점유만 옮기고 위치 트윈은 아래에서 따로 (흔들림)
		var to := map.tile_to_local(goals[i])
		p.position = from
		var tw := p.create_tween()
		if i == 0:
			tw.tween_property(p, "position", to, SWIM_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		else:  # 진행 방향 옆으로 살짝 흔들림 (부위마다 반대쪽)
			var mid := (from + to) * 0.5 + (to - from).orthogonal().normalized() * WIGGLE_PX * (1.0 if i % 2 == 1 else -1.0)
			tw.tween_property(p, "position", mid, SWIM_SEC * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(p, "position", to, SWIM_SEC * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		last = tw
	if last:
		head.create_tween().tween_callback(head.refresh_bands).set_delay(SWIM_SEC * 0.5)
		await last.finished
	head.update_facing()
