extends GameTest
## 처리 순서 (I-019) 게임 연결: 행동을 순서표대로 하나씩 효과 끝까지, 자리 교환, 무력화 취소, 암초 융기 맨 앞,
## 설치는 설치자 차례, 도착 보너스 유지, 순서표 기록.


func test_queue_recorded_and_tokens() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O], ["돌격수", P, O + W * 3], ["유적 파수기", X, O + E * 3]])
	var shot := Order.new(u["사수"], u["사수"].get_action("shoot"), u["유적 파수기"].tile, u["유적 파수기"])
	shot.charge_step = shot.charge_total  # 효과 페이즈
	main.turns.set_order(shot)
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("leap"), O + W * 2))
	_force_order(main, ["사수", "돌격수"])
	await _execute(main)
	var err := ""
	if main.turns.last_queue.slice(0, 2) != ["사수", "돌격수"]:
		err = "순서표 %s" % [main.turns.last_queue]
	elif u["사수"].get_action("shoot").order_tokens() != 1 or u["돌격수"].get_action("leap").order_tokens() != 2:
		err = "토큰: 공격 1 / 이동 2 이어야 함"
	main.queue_free()
	return err


func test_attack_before_move_hits_old_tile() -> String:
	# 사수 사격(2~3, 충전 2) 대상 파수기가 효과 페이즈에 사거리 밖(거리 4)으로 이동.
	# 순서 [사수, 파수기] → 원래 칸에서 맞음, [파수기, 사수] → 취소
	for first_shooter in [true, false]:
		var main := _make_main()
		var u := _setup(main, [["사수", P, O], ["유적 파수기", X, O + E * 3, ["walker_legs", "cutter_arm"]]])
		var shooter: Character = u["사수"]
		var target: Character = u["유적 파수기"]
		var hp := target.hp
		main.turns.set_order(Order.new(shooter, shooter.get_action("shoot"), target.tile, target))
		await _execute_phases(main, 1)  # 충전 1/2 (적은 대기)
		main.turns.set_enemy_plan(target, Order.new(target, target.get_action("move"), target.tile + E))
		_force_order(main, ["사수", "유적 파수기"] if first_shooter else ["유적 파수기", "사수"])
		await _execute(main)
		var hit := target.hp < hp
		var moved := target.tile == O + E * 4
		main.queue_free()
		if not moved:
			return "시나리오: 파수기가 이동하지 않음"
		if first_shooter and not hit:
			return "사수가 먼저인데 맞지 않음"
		if not first_shooter and hit:
			return "대상이 먼저 사거리 밖으로 나갔는데 맞음"
	return ""


func test_swap_collides_first_mover() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O], ["척탄수", P, O + E], ["유적 파수기", X, _far(11, 0)]])
	main.turns.set_order(Order.new(u["사수"], u["사수"].get_action("move"), O + E))
	main.turns.set_order(Order.new(u["척탄수"], u["척탄수"].get_action("move"), O))
	_force_order(main, ["사수", "척탄수"])
	await _execute(main)
	var err := ""
	# 사수(2+2) 가 아직 떠나지 않은 척탄수(2) 칸에 들어가 이김 → 척탄수 동쪽으로 밀림 → 척탄수 차례: 원래 명령대로 O 로
	if not main.turns.last_result.events.any(func(e: Dictionary) -> bool: return e.type == "overlap"):
		err = "자리 교환인데 충돌 없음"
	elif u["사수"].tile == O:
		err = "사수가 움직이지 않음"
	main.queue_free()
	return err


func test_incapacitated_actor_cancelled() -> String:
	var main := _make_main()
	var u := _setup(main, [["유적 파수기", X, O, ["walker_legs", "cutter_arm"]], ["척탄수", P, O + E, ["boots"]]])
	var victim: Character = u["척탄수"]
	victim.set_durability([1])  # 절단 2 → 무력화
	main.turns.set_order(Order.new(victim, victim.get_action("move"), O + E * 2))
	main.turns.set_enemy_plan(u["유적 파수기"], Order.new(u["유적 파수기"], u["유적 파수기"].get_action("cut"), victim.tile, victim))
	_force_order(main, ["유적 파수기", "척탄수"])
	await _execute(main)
	var err := ""
	if not victim.is_incapacitated():
		err = "시나리오: 척탄수가 무력화되지 않음"
	elif victim.tile != O + E:
		err = "무력화된 행동자의 이동이 취소되지 않음: %s" % victim.tile
	main.queue_free()
	return err


func test_reef_rise_before_queue() -> String:
	var main := _make_main()
	var u := _setup(main, [["척탄수", P, O], ["유적 파수기", X, _far(11, 0)]])
	main.turns.force_reef_event(main.map, O + E, 0)
	main.turns.set_order(Order.new(u["척탄수"], u["척탄수"].get_action("move"), O + E))
	await _execute(main)
	var err := ""
	var reef: Character = main.map.get_character_at(O + E)
	if reef == null or not reef is Structure:
		err = "암초가 먼저 솟아 칸을 지키지 않음: %s" % [reef]
	elif u["척탄수"].tile == O + E:
		err = "척탄수가 암초 칸에 남음"
	main.queue_free()
	return err


func test_install_on_installer_turn() -> String:
	var main := _make_main()
	var u := _setup(main, [["관측수", P, O], ["사수", P, O + E * 2], ["유적 파수기", X, _far(11, 0)]])
	var obs: Character = u["관측수"]
	var o := Order.new(obs, obs.get_action("install_turret"), O + E)
	o.charge_step = o.charge_total  # 마지막 페이즈 (바로 효과)
	main.turns.set_order(o)
	main.turns.set_order(Order.new(u["사수"], u["사수"].get_action("move"), O + E))
	_force_order(main, ["사수", "관측수"])
	await _execute(main)
	var err := ""
	var turrets: Array = main.map.get_characters().filter(func(c: Character) -> bool: return c is Structure)
	if turrets.size() != 1:
		err = "요격기 %d개" % turrets.size()
	elif not main.turns.last_result.events.any(func(e: Dictionary) -> bool: return e.type == "overlap"):
		err = "먼저 도착한 사수와 설치자 차례의 요격기가 충돌하지 않음"
	main.queue_free()
	return err


func test_arrival_bonus_persists() -> String:
	# 같은 칸으로 두 이동: 먼저 도착한 사수(2+2)와 나중 척탄수(2+2) → 동점 도착끼리 → 주인 없음 → 둘 다 밀림
	var main := _make_main()
	var u := _setup(main, [["사수", P, O + W], ["척탄수", P, O + E], ["유적 파수기", X, _far(11, 0)]])
	main.turns.set_order(Order.new(u["사수"], u["사수"].get_action("move"), O))
	main.turns.set_order(Order.new(u["척탄수"], u["척탄수"].get_action("move"), O))
	_force_order(main, ["사수", "척탄수"])
	await _execute(main)
	var err := ""
	if main.map.get_character_at(O) != null:
		err = "먼저 도착한 쪽이 보너스를 잃음 (칸 주인이 생김): %s" % main.map.get_character_at(O).display_name
	main.queue_free()
	return err


## R-041: 다음 행동 연출은 앞 연출이 끝나기 전에 (ACTION_STAGGER 뒤) 시작 — 관련 없는 두 이동이 겹쳐 재생.
func test_visual_overlap_with_stagger() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O], ["척탄수", P, O + SE * 2], ["유적 파수기", X, _far(11, 0)]])
	var a: Character = u["사수"]
	var b: Character = u["척탄수"]
	var a0 := a.position
	var b0 := b.position
	main.turns.set_order(Order.new(a, a.get_action("move"), O + W))
	main.turns.set_order(Order.new(b, b.get_action("move"), O + SE * 2 + W))
	_force_order(main, ["사수", "척탄수"])
	main.execute_orders()
	await _wait(0.05)
	var err := ""
	if a.position == a0:
		err = "첫 행동 연출이 시작되지 않음"
	elif b.position != b0:
		err = "간격 없이 두 번째 행동이 바로 시작됨"
	await _wait(0.17)  # 0.22초: 첫 이동(0.25초)이 끝나기 전
	if err == "" and (b.position == b0 or a.position == main.map.tile_to_local(O + W)):
		err = "앞 연출이 끝나기 전에 다음 연출이 겹쳐 시작되지 않음"
	while main.state == main.State.BUSY:
		await get_tree().process_frame
	if err == "" and (a.tile != O + W or b.tile != O + SE * 2 + W):
		err = "최종 위치"
	main.queue_free()
	return err
