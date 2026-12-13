extends GameTest
## 주시자 설치물: 요격기 (I-015): 관측수 장비, 요격기 설치(인접 빈 칸·충전 2·밀리면 취소), 자동 요격(페이즈 종료, 거리 2,
## 가까운 적), 설치자마다 1대, 적 AI 의 요격기 공격, 정비공 수리, 충돌력 1, 호버 글자.


func _turret(main: Node2D, hex: Vector2i, installer: Character = null) -> Structure:
	var t: Structure = main.place_structure("turret", hex, P)
	t.installer = installer
	main._on_orders_changed()
	return t


func _turrets(main: Node2D) -> Array:
	return main.map.get_characters().filter(func(c: Character) -> bool:
		return c is Structure and (c as Structure).kind == "turret")


func test_watcher_loadout() -> String:
	var main := _make_main()
	var err := ""
	var w: Character = _unit(main, "관측수")
	var ids: Array = w.equipment.map(func(e: Equipment) -> String: return e.id)
	if ids != ["boots", "radar", "scope", "turret_kit"] or w.max_hp != 8 or w.collision_power != 2:
		err = "관측수 장비 %s HP %d" % [ids, w.max_hp]
	elif w.get_action("install_turret") == null or w.get_action("install_turret").charge_steps != 2:
		err = "요격기 설치 행동 없음"
	main.queue_free()
	return err


func test_install_on_adjacent_empty_tile_after_two_phases() -> String:
	var main := _make_main()
	var u := _setup(main, [["관측수", P, O], ["돌격수", P, O + W], ["유적 파수기", X, O + E * 2]])
	var act: CharacterAction = u["관측수"].get_action("install_turret")
	var tiles: Array[Vector2i] = act.get_target_tiles(main.map, u["관측수"])
	var err := ""
	if tiles.size() != 5 or O + W in tiles:
		err = "설치 칸: %s (캐릭터 칸 제외, 5칸)" % [tiles]
	if err == "":
		main.turns.set_order(Order.new(u["관측수"], act, O + E))
		if main.map.get_install_marks() != [O + E] or u["관측수"].get_charge() != "설치 1/2":
			err = "설치 명령 표시: %s / %s" % [main.map.get_install_marks(), u["관측수"].get_charge()]
	if err == "":
		var hp0: int = u["유적 파수기"].hp
		await _execute_phases(main, 1)
		if not _turrets(main).is_empty():
			err = "첫 페이즈에 생성됨"
		await _execute_phases(main, 1)
		var ts := _turrets(main)
		if ts.size() != 1 or ts[0].tile != O + E or ts[0].team != P or ts[0].installer != u["관측수"]:
			err = "두 번째 페이즈에 요격기 생성 안 됨: %s" % [ts]
		elif u["유적 파수기"].hp != hp0 - 2:
			err = "생성 페이즈 끝에 요격 안 함: HP %d → %d" % [hp0, u["유적 파수기"].hp]
	main.queue_free()
	return err


func test_install_cancelled_when_pushed_away() -> String:
	var main := _make_main()
	var u := _setup(main, [["관측수", P, O], ["유적 파수기", X, O + SE * 3]])
	main.turns.set_order(Order.new(u["관측수"], u["관측수"].get_action("install_turret"), O + E))
	await _execute_phases(main, 1)
	main.map.place_character(u["관측수"], O + W * 2)  # 밀려난 것으로 (설치 칸과 거리 3)
	main._on_orders_changed()
	await _execute_phases(main, 1)
	var err := ""
	if not _turrets(main).is_empty():
		err = "멀어졌는데 설치됨"
	elif main.turns.get_order(u["관측수"]) != null:
		err = "취소된 설치 명령이 남음"
	main.queue_free()
	return err


func test_intercept_nearest_enemy_each_phase_end() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O + W * 3], ["바위 갑각수", X, O + E], ["유적 파수기", X, O + E * 2],
			["유적 수복기", X, O + SE * 3]])
	var t := _turret(main, O)
	var hp_near: int = u["바위 갑각수"].hp
	var hp_far: int = u["유적 파수기"].hp
	await _execute_phases(main, 1)
	var err := ""
	if u["바위 갑각수"].hp != hp_near - 2 or u["유적 파수기"].hp != hp_far:
		err = "가까운 적에게 피해 2: 갑각수 %d→%d 파수기 %d→%d" % [hp_near, u["바위 갑각수"].hp, hp_far, u["유적 파수기"].hp]
	elif main.turns.last_intercept.shots.size() != 1 or main.turns.last_intercept.shots[0][0] != t:
		err = "요격 기록: %s" % [main.turns.last_intercept.shots]
	if err == "":
		main.map.remove_character(u["바위 갑각수"])
		u["바위 갑각수"].free()
		main.map.place_character(u["유적 파수기"], O + E * 3)  # 거리 3 → 사거리 밖
		await _execute_phases(main, 1)
		if u["유적 파수기"].hp != hp_far:
			err = "사거리 밖 적을 요격함"
	main.queue_free()
	return err


func test_second_install_replaces_old() -> String:
	var main := _make_main()
	var u := _setup(main, [["관측수", P, O], ["유적 파수기", X, O + SE * 3]])
	var old := _turret(main, O + W * 2, u["관측수"])
	main.turns.set_order(Order.new(u["관측수"], u["관측수"].get_action("install_turret"), O + E))
	await _execute_phases(main, 2)
	await _wait(0.4)
	var ts := _turrets(main)
	var err := ""
	if ts.size() != 1 or ts[0].tile != O + E:
		err = "요격기 %d대 (기대 새 것 1대)" % ts.size()
	elif is_instance_valid(old):
		err = "예전 요격기가 남음"
	main.queue_free()
	return err


func test_enemy_attacks_turret_when_no_player_in_range() -> String:
	var main := _make_main()
	var u := _setup(main, [["바위 갑각수", X, O], ["사수", P, O + W * 4]])
	var t := _turret(main, O + E)
	var o: Order = EnemyAI.decide(main.map).get(u["바위 갑각수"])
	var err := ""
	if o == null or not o.action is AttackAction or o.target_character != t:
		err = "요격기 공격 안 함: %s" % (o.describe() if o else "대기")
	if err == "":
		main.map.place_character(u["사수"], O + SW)  # 아군 캐릭터가 사거리 안 → 캐릭터 우선
		o = EnemyAI.decide(main.map).get(u["바위 갑각수"])
		if o == null or o.target_character != u["사수"]:
			err = "아군 캐릭터보다 요격기를 우선함"
	main.queue_free()
	return err


func test_mechanic_repairs_turret() -> String:
	var main := _make_main()
	var u := _setup(main, [["정비공", P, O], ["유적 파수기", X, O + SE * 3]])
	var t := _turret(main, O + E)
	t.set_durability([1])
	var rep: CharacterAction = u["정비공"].get_action("repair")
	var err := ""
	if not O + E in rep.get_target_tiles(main.map, u["정비공"]):
		err = "수리 대상에 요격기 없음"
	if err == "":
		var order := Order.new(u["정비공"], rep, t.tile, t)
		order.slot = 0
		main.turns.set_order(order)
		await _execute(main)
		if t.hp != 2:
			err = "요격기 수리: %d (기대 2)" % t.hp
	main.queue_free()
	return err


func test_turret_power_one_gets_pushed_and_hover() -> String:
	var main := _make_main()
	var u := _setup(main, [["관측수", P, O + W], ["사수", P, O + W * 2], ["유적 파수기", X, O + SE * 3]])
	var t := _turret(main, O, u["관측수"])
	main._on_hovered_tile_changed(O, true)
	var err := ""
	if not main.info_label.text.contains("요격기 (구조물, 관측수) · 자동 요격 시스템 2/2 · 충돌력 1 · 요격 거리 2 · 피해 2"):
		err = "호버: %s" % main.info_label.text
	if err == "":
		if main.map.get_scan_preview() != [O, 2]:
			err = "호버 요격 범위 미리보기: %s" % [main.map.get_scan_preview()]
	if err == "":
		main._on_hovered_tile_changed(O + W * 3, true)
		if main.map.get_scan_preview() != null:
			err = "요격기 밖 호버인데 미리보기 남음"
	if err == "":
		main.select_character(t)
		main._on_hovered_tile_changed(O + W * 3, true)
		if main.map.get_scan_preview() != [O, 2]:
			err = "선택 중 요격 범위 미리보기: %s" % [main.map.get_scan_preview()]
		main.deselect()
		if main.map.get_scan_preview() != null:
			err = "선택 해제 뒤 미리보기 남음"
	if err == "":
		main.turns.set_order(Order.new(u["관측수"], u["관측수"].get_action("move"), O))
		await _execute(main)
		if u["관측수"].tile != O or t.tile == O:
			err = "요격기가 밀리지 않음: 관측수 %s 요격기 %s" % [u["관측수"].tile, t.tile]
	main.queue_free()
	return err


## 요격기는 설치자 칸 → 설치 칸으로 '도착'한 것으로 충돌 해소 (도착 +2 → 1+2=3): 서 있던 사수(2)를 밀어낸다.
func test_turret_spawn_counts_as_arrival() -> String:
	var main := _make_main()
	var u := _setup(main, [["관측수", P, O], ["사수", P, O + W * 3], ["유적 파수기", X, O + SE * 3]])
	main.turns.set_order(Order.new(u["관측수"], u["관측수"].get_action("install_turret"), O + E))
	await _execute_phases(main, 1)
	main.map.place_character(u["사수"], O + E)  # 설치 칸에 밀려 들어온 것으로
	main._on_orders_changed()
	await _execute_phases(main, 1)
	var ts := _turrets(main)
	var err := ""
	if ts.size() != 1 or ts[0].tile != O + E:
		err = "요격기 위치: %s" % [ts.map(func(c: Character) -> Vector2i: return c.tile)]
	elif u["사수"].tile == O + E or HexGrid.distance(u["사수"].tile, O + E) != 1:
		err = "사수가 밀리지 않음: %s" % [u["사수"].tile]
	main.queue_free()
	return err
