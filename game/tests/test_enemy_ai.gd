extends Node
## 적 행동 (I-005): 턴 시작 결정, 공격·이동·대기 규칙, 결정성, 표시, 실행.

const E := Vector2i(1, 0)
const W := Vector2i(-1, 0)
const NE := Vector2i(1, -1)
const NW := Vector2i(0, -1)
const SW := Vector2i(-1, 1)
const SE := Vector2i(0, 1)
const O := Vector2i(5, 4)
const P := Character.Team.PLAYER
const X := Character.Team.ENEMY


func _make_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	TestFixtures.classic(main)  # I-012 이전 배치 (돌격수 톱날검 등)
	# 예고 표시 규칙(보안 0단계) 테스트 — 모든 적을 완전 공개로 (I-011 보안 단계는 test_security.gd)
	main.turns.security_bonus = -Character.MAX_SECURITY
	main._start_enemy_phase()
	return main


## 맵을 비우고 [이름, 팀, 칸, (장비 id 목록)] 만 둔 뒤 적 계획을 새로 세운다.
func _setup(main: Node2D, units: Array) -> Dictionary:
	var map: HexMap = main.map
	for ch in map.get_characters():
		map.remove_character(ch)
		ch.free()
	var by_name := {}
	for u: Array in units:
		var ch := Character.create(u[0], u[1])
		TestFixtures.classic_unit(ch)
		if u.size() > 3:
			ch.set_equipment(u[3])
		map.place_character(ch, u[2])
		by_name[u[0]] = ch
	main._start_enemy_phase()
	return by_name


func _plan(main: Node2D, ch: Character) -> Order:
	return main.turns.get_enemy_plan(ch)


func _execute(main: Node2D) -> void:
	main.execute_orders()
	while main.state == main.State.BUSY:
		await get_tree().process_frame


func test_turn_one_plans_at_start() -> String:
	var main := _make_main()
	var err := ""
	for ch: Character in main.map.get_characters():
		if ch.team != X:
			continue
		if not main.turns.has_enemy_plan(ch):
			err = "%s 계획 없음" % ch.display_name
			break
		var o: Order = main.turns.get_enemy_plan(ch)
		# 시작 배치에서 적은 아군과 멀리 있음 → 다가가는 이동
		if o == null or o.action.id != "move" or HexGrid.distance(o.target, ch.tile) != 1:
			err = "%s 계획: %s" % [ch.display_name, main.plan_text(o)]
		elif ch.get_intent() != "이동":
			err = "%s 머리 위 표지: '%s'" % [ch.display_name, ch.get_intent()]
	if err == "" and main.map.get_enemy_order_lines().moves.size() != 2:
		err = "보라 화살표 수: %s" % main.map.get_enemy_order_lines()
	if err == "" and main.turns.order_count() != 0:
		err = "적 명령이 아군 명령 수에 포함됨"
	main.queue_free()
	return err


func test_attack_nearest_then_lowest_hp_strongest_skill() -> String:
	var main := _make_main()
	# 적(톱날검 3·소이탄 투척기 2) 옆에 돌격수(HP 10)와 사수(HP 3): 같은 거리 → HP 낮은 사수, 둘 다 닿음 → 피해 큰 베기
	var u := _setup(main, [["적", X, O, ["boots", "staff", "sword"]], ["돌격수", P, O + E], ["사수", P, O + W]])
	u["사수"].set_total_hp(3)
	main._start_enemy_phase()
	var o := _plan(main, u["적"])
	var err := ""
	if o == null or o.action.id != "slash" or o.target != O + W:
		err = "인접 공격: %s" % main.plan_text(o)
	# 거리 2 에만 아군 → 검은 안 닿음 → 소이탄
	main.map.place_character(u["돌격수"], O + E * 2)
	main.map.place_character(u["사수"], O + W * 4)
	main._start_enemy_phase()
	o = _plan(main, u["적"])
	if err == "" and (o == null or o.action.id != "fireball" or o.target != O + E * 2):
		err = "거리 2 공격: %s" % main.plan_text(o)
	if err == "" and u["적"].get_intent() != "소이탄":
		err = "표지: %s" % u["적"].get_intent()
	main.queue_free()
	return err


func test_move_closer_charge_and_avoid_other_enemies() -> String:
	var main := _make_main()
	# 증기 부츠만 가진 적: 인접 아군 칸으로 돌진 (거리 1 → 0)
	var u := _setup(main, [["돌격", X, O, ["boots"]], ["사수", P, O + E]])
	var o := _plan(main, u["돌격"])
	var err := ""
	if o == null or o.action.id != "move" or o.target != O + E:
		err = "아군 칸 돌진: %s" % main.plan_text(o)
	# 두 적이 같은 칸을 원함: 먼저 결정하는 적((행, 열) 순)이 차지, 다음 적은 다른 칸
	# 사수 O, 적A O+NW+NW (행 위), 적B O+W+W. 적이 서 있는 칸은 후보에서 제외
	u = _setup(main, [["사수", P, O], ["적A", X, O + NW * 2, ["boots"]], ["적B", X, O + NW + W, ["boots"]]])
	var a := _plan(main, u["적A"])
	var b := _plan(main, u["적B"])
	if err == "" and (a == null or b == null):
		err = "이동 계획 없음: A %s / B %s" % [main.plan_text(a), main.plan_text(b)]
	elif err == "" and a.target == b.target:
		err = "두 적이 같은 칸으로: %s" % a.target
	elif err == "" and (a.target == u["적B"].tile or b.target == u["적A"].tile):
		err = "적이 서 있는 칸으로 이동"
	elif err == "" and (HexGrid.distance(a.target, O) >= 2 or HexGrid.distance(b.target, O) >= 2):
		err = "가까워지지 않음: %s %s" % [a.target, b.target]
	main.queue_free()
	return err


func test_wait_when_no_action_or_cannot_approach() -> String:
	var main := _make_main()
	var u := _setup(main, [["빈손", X, O, ["leather"]], ["사수", P, O + E * 3]])
	var err := ""
	if not main.turns.has_enemy_plan(u["빈손"]) or _plan(main, u["빈손"]) != null:
		err = "행동 장비 없는 적이 대기가 아님"
	elif u["빈손"].get_intent() != "대기":
		err = "대기 표지: %s" % u["빈손"].get_intent()
	# 앞을 다른 적들이 막아 다가갈 칸이 없음 → 대기 (같은 거리 이동은 하지 않음)
	u = _setup(main, [["갇힌적", X, O, ["boots"]], ["사수", P, O + E * 3],
			["막이1", X, O + E, []], ["막이2", X, O + NE, []], ["막이3", X, O + SE, []]])
	if err == "" and _plan(main, u["갇힌적"]) != null:
		err = "다가갈 수 없는데 이동: %s" % main.plan_text(_plan(main, u["갇힌적"]))
	main.queue_free()
	return err


func test_decision_is_deterministic() -> String:
	var main := _make_main()
	var first := EnemyAI.decide(main.map)
	for i in 5:
		var again := EnemyAI.decide(main.map)
		for e: Character in first:
			var a: Order = first[e]
			var b: Order = again[e]
			if (a == null) != (b == null) or (a and (a.action != b.action or a.target != b.target)):
				main.queue_free()
				return "결정이 달라짐: %s" % e.display_name
	main.queue_free()
	return ""


func test_warning_includes_enemy_move_and_hover_panel() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격", X, O, ["boots"]], ["사수", P, O + E]])
	var err := ""
	if main.map.get_collision_warnings().get(O + E, 0) != 2:
		err = "적 돌진 칸에 `!` 없음: %s" % main.map.get_collision_warnings()
	main._on_hovered_tile_changed(O, true)
	var off := HexGrid.axial_to_offset(O + E)
	if err == "" and not main.info_label.text.contains("· 예정: 이동 → (%d, %d)" % [off.x, off.y]):
		err = "적 호버: %s" % main.info_label.text
	main.select_character(u["돌격"])
	var pl: Label = main.panel.get_plan_label()
	if err == "" and (pl == null or not pl.text.begins_with("예정된 행동: 이동")):
		err = "패널 예정 행동: %s" % (pl.text if pl else "없음")
	main.deselect()
	# 적 공격 대상 칸 호버
	u = _setup(main, [["검적", X, O, ["sword"]], ["사수", P, O + E]])
	main._on_hovered_tile_changed(O + E, true)
	if err == "" and not main.info_label.text.contains("· 적 공격 예정: 검적 베기 (피해 4)"):
		err = "공격 칸 호버: %s" % main.info_label.text
	if err == "" and main.map.get_enemy_order_lines().attacks != [[O, O + E, "object", 0]]:
		err = "보라 공격 선: %s" % main.map.get_enemy_order_lines()
	main.queue_free()
	return err


func test_enemy_charge_arrival_bonus_executes_with_player_orders() -> String:
	# 유적 파수기(3) 이 사수(2) 칸으로 돌진 → 도착 +2 = 5 로 칸 차지, 사수는 밀림. 같은 턴에 돌격수 이동도 함께 실행
	var main := _make_main()
	var u := _setup(main, [["유적 파수기", X, O, ["boots"]], ["사수", P, O + E], ["돌격수", P, O + SE * 3]])
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("move"), O + SE * 3 + E))
	await _execute(main)
	var err := ""
	if u["유적 파수기"].tile != O + E:
		err = "적 돌진 결과: 유적 파수기 %s" % u["유적 파수기"].tile
	elif u["사수"].tile == O + E:
		err = "사수가 밀리지 않음"
	elif u["돌격수"].tile != O + SE * 3 + E:
		err = "아군 이동이 함께 실행되지 않음"
	main.queue_free()
	return err


func test_enemy_attack_hits_or_misses_after_dodge() -> String:
	var main := _make_main()
	var u := _setup(main, [["검적", X, O, ["sword"]], ["사수", P, O + E], ["돌격수", P, O + W]])
	# 같은 거리: 돌격수 10 / 사수 6 → HP 낮은 사수를 베기 예정 (오브젝트 지정형 — 사수 캐릭터).
	# 사수가 2칸 거리로 피함 → 도착 순간 사거리 밖 → 취소 (I-006)
	var plan := _plan(main, u["검적"])
	var err := ""
	if plan == null or plan.target_character != u["사수"]:
		err = "예정: %s" % main.plan_text(plan)
	else:
		main.turns.set_order(Order.new(u["사수"], u["사수"].get_action("move"), O + E + E))
		await _execute(main)
		if u["사수"].hp != 7:
			err = "피한 사수가 맞음: HP %d" % u["사수"].hp
		elif main.turns.last_result.cancelled.size() != 1:
			err = "사거리 이탈 취소 없음: %s" % main.turns.last_result.cancelled
	# 피하지 않으면 맞음: 베기 2페이즈 — 두 번째 페이즈에 피해 4 (가죽 비행복 -1 → 3)
	if err == "":
		while main.turn_banner.is_playing:
			await get_tree().process_frame
		u = _setup(main, [["검적", X, O, ["sword"]], ["사수", P, O + E]])
		await _execute(main)
		if err == "" and u["사수"].hp != 7:
			err = "준비 페이즈에 맞음: HP %d" % u["사수"].hp
		await _execute(main)
		if err == "" and u["사수"].hp != 7 - 3:
			err = "예고된 공격이 맞지 않음: HP %d" % u["사수"].hp
	main.queue_free()
	return err


func test_new_plans_after_turn_banner() -> String:
	var main := _make_main()
	var goblin: Character = null
	for ch: Character in main.map.get_characters():
		if ch.display_name == "유적 파수기":
			goblin = ch
	var first: Order = main.turns.get_enemy_plan(goblin)
	main.execute_orders()
	await get_tree().create_timer(0.1).timeout
	var err := ""
	if goblin.get_intent() != "" and main.map.get_enemy_order_lines().moves.size() > 0:
		err = "실행 시작 후에도 적 명령 표시가 남음"
	while main.state != main.State.IDLE:
		await get_tree().process_frame
	if err == "":
		var o: Order = main.turns.get_enemy_plan(goblin)
		if not main.turns.has_enemy_plan(goblin):
			err = "다음 턴 계획 없음"
		elif goblin.tile != first.target:
			err = "유적 파수기이 예정대로 이동하지 않음: %s → %s" % [goblin.tile, first.target]
		elif o == null or o.origin != goblin.tile:
			err = "새 계획이 아님: %s" % main.plan_text(o)
		elif goblin.get_intent() == "":
			err = "다음 턴 표지 없음"
	main.queue_free()
	return err
