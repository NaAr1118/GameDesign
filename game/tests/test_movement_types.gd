extends GameTest
## 이동 유형 (I-018): 유형 표기, 도약·게걸음 무작위 진입 방향, 행군(여러 칸·조각·중단), 돌진, 시험용 장비 `?equip`.


func _tiles() -> Dictionary:
	var t := {}
	for r in 9:
		for c in 12:
			t[HexGrid.offset_to_axial(c, r)] = true
	return t


func test_move_type_tooltips() -> String:
	var cases := { "boots": ["normal", "일반 이동"], "leap_boots": ["leap", "도약"], "trek_boots": ["normal", "일반 이동"],
			"dash_legs": ["dash", "돌진"], "crab_legs": ["leap", "도약"] }
	for id: String in cases:
		var a := Equipment.make(id).action
		if a.move_type != cases[id][0] or not a.description.get_slice("\n", 0).ends_with("· " + cases[id][1]):
			return "%s: 유형 %s / 설명 %s" % [id, a.move_type, a.description]
		if a.order_tokens() != 2:
			return "%s 토큰 %d" % [id, a.order_tokens()]
	var swim := SwimAction.new()
	if swim.move_type != "normal" or swim.type_text() != "일반 이동":
		return "헤엄 유형"
	if (Equipment.make("sword").action as CharacterAction).move_type != "" or Equipment.make("sword").action.order_tokens() != 1:
		return "공격은 이동 유형 아님·토큰 1"
	return ""


func test_leap_random_direction() -> String:
	# 도약 착지에서 진 상대(파수기)의 밀림 방향: 시드마다 다름, 같은 시드면 같음
	var dirs := {}
	for s in [1, 2, 3, 4, 5, 6, 7, 8]:
		var results := []
		for rep in 2:
			var main := _make_main()
			main.turns.set_seed(s)
			var u := _setup(main, [["돌격수", P, O + W * 2], ["유적 파수기", X, O, ["walker_legs"]]])
			main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("leap"), O))
			await _execute(main)
			results.append(u["유적 파수기"].tile - O)
			main.queue_free()
		if results[0] != results[1]:
			return "시드 %d: 같은 시드인데 밀림 방향이 다름 %s" % [s, results]
		dirs[results[0]] = true
	if dirs.size() < 3:
		return "도약 밀림 방향이 거의 고정 (%d가지)" % dirs.size()
	return ""


func test_rigid_step_random_direction() -> String:
	var dirs := {}
	for s in [1, 2, 3, 4, 5, 6]:
		var main := _make_main()
		main.turns.set_seed(s)
		var u := _setup(main, [["사수", P, O + W * 2]])
		var g := _crab(main, O)
		var o := Order.new(g, g.get_action("rigid_step"), O + W * 2)
		o.facing = 3
		o.charge_step = 3
		main.turns.set_enemy_plan(g, o)
		await _execute(main)
		# 사수의 첫 밀림 시도 방향 = 진입 방향 (게 몸에 막혀 결국 앞 빈 칸으로 나가더라도 첫 시도는 무작위)
		var first: Array = main.turns.last_result.events.filter(func(e: Dictionary) -> bool:
			return e.get("char") == u["사수"] and e.type in ["bump", "slide"])
		if not first.is_empty():
			dirs[first[0].to - first[0].from] = true
		main.queue_free()
	if dirs.size() < 2:
		return "게걸음 착지 밀림 방향이 고정"
	return ""


func test_path_move_pieces() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O, ["trek_boots", "bow"]], ["유적 파수기", X, _far(11, 0)]])
	var w: Character = u["사수"]
	var o := Order.new(w, w.get_action("path_move"), O + E * 2)
	o.path = [O + E, O + E * 2]
	main.turns.set_order(o)
	await _execute(main)
	var err := ""
	if main.turns.last_queue.filter(func(k: String) -> bool: return k.begins_with("사수#")).size() != 2:
		err = "조각 2개가 아님: %s" % [main.turns.last_queue]
	elif w.tile != O + E * 2:
		err = "행군 도착 %s" % w.tile
	main.queue_free()
	return err


func test_path_interrupt_skips_rest() -> String:
	# _turn_ok: 2번째 조각 차례에 직전 조각 칸에 없으면 false
	var main := _make_main()
	var u := _setup(main, [["사수", P, O, ["trek_boots", "bow"]]])
	var w: Character = u["사수"]
	var o := Order.new(w, w.get_action("path_move"), O + E * 2)
	o.path = [O + E, O + E * 2]
	var err := ""
	if not main.turns._turn_ok(main.map, o, 0):
		err = "1번째 조각이 거부됨"
	elif main.turns._turn_ok(main.map, o, 1):
		err = "직전 조각 칸(O+E)에 없는데 2번째 조각 진행"
	main.map.place_character(w, O + E)
	if err == "" and not main.turns._turn_ok(main.map, o, 1):
		err = "직전 조각 칸에 있는데 2번째 조각 거부"
	main.queue_free()
	return err


func test_dash_win_pass_through() -> String:
	var start := { "D": O, "a": O + E }
	var r := CollisionResolver.resolve_dash(start, "D", [O + E, O + E * 2], 0, { "D": 6, "a": 2 }, _tiles(), null,
			{ "breach": 2 })
	if r.positions["D"] != O + E * 2 or r.positions["a"] != O + E:
		return "통과: %s" % r.positions
	if not (r.crash as Array).any(func(c: Dictionary) -> bool: return c.target == "a" and c.amount == 2 and c.get("breach", false)):
		return "돌파 피해 %s" % [r.crash]
	if not r.arrived.has("D"):
		return "마지막 칸 도착 아님"
	return ""


func test_dash_win_last_pushes() -> String:
	var start := { "D": O, "a": O + E * 2 }
	var r := CollisionResolver.resolve_dash(start, "D", [O + E, O + E * 2], 0, { "D": 6, "a": 2 }, _tiles(), null,
			{ "breach": 2 })
	if r.positions["D"] != O + E * 2 or r.positions["a"] != O + E * 3:
		return "마지막 칸 이김 → 밀림: %s" % r.positions
	if not (r.crash as Array).any(func(c: Dictionary) -> bool: return c.target == "a" and c.get("breach", false)):
		return "돌파 피해 없음"
	return ""


func test_dash_lose_stops() -> String:
	var start := { "D": O, "a": O + E }
	var r := CollisionResolver.resolve_dash(start, "D", [O + E, O + E * 2], 0, { "D": 3, "a": 6 }, _tiles(), null,
			{ "breach": 2 })
	if r.positions["a"] != O + E:
		return "센 상대가 움직임"
	if r.positions["D"] == O + E * 2 or r.positions["D"] == O + E:
		return "진 돌진이 멈추지 않음: %s" % r.positions["D"]
	if (r.crash as Array).any(func(c: Dictionary) -> bool: return c.get("breach", false)):
		return "진 돌진에 돌파 피해"
	# 동점 (3+3 = 6 vs 6) → 상대 승
	r = CollisionResolver.resolve_dash(start, "D", [O + E], 0, { "D": 3, "a": 6 }, _tiles(), null, {})
	if r.positions["D"] == O + E:
		return "동점인데 돌진자 승"
	return ""


func test_dash_map_edge_and_reef() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, _far(10, 4), ["dash_legs", "shield", "iron"]]])
	var dash := u["돌격수"].get_action("dash") as DashAction
	var path := dash.dash_path(main.map, u["돌격수"].tile, 0)  # 동쪽: (11, 4) 까지만
	main.queue_free()
	if path.size() != 1:
		return "맵 끝에서 잘리지 않음: %d칸" % path.size()
	var fx := { "fixed": { "R": true }, "fixed_hp": { "R": 5 } }
	var r := CollisionResolver.resolve_dash({ "D": O, "R": O + E }, "D", [O + E, O + E * 2], 0, { "D": 6, "R": 9 }, _tiles(),
			null, fx)
	if r.positions["R"] != O + E or r.positions["D"] == O + E * 2:
		return "암초(9) 에 6+3 = 9 동점 → 패배여야 함: %s" % r.positions
	return ""


func test_dash_in_game() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O, ["dash_legs", "shield", "iron"]], ["사수", P, O + E], ["유적 파수기", X, _far(11, 0)]])
	var w: Character = u["돌격수"]
	var dash := w.get_action("dash") as DashAction
	var o := Order.new(w, dash, O + E)
	o.facing = 0
	o.path = dash.dash_path(main.map, O, 0)
	main.turns.set_order(o)
	var hp: int = u["사수"].hp
	await _execute(main)
	var err := ""
	if w.tile != O + E * 2:
		err = "돌진 도착 %s" % w.tile
	elif u["사수"].tile != O + E:
		err = "통과당한 사수가 움직임"
	elif u["사수"].hp >= hp:
		err = "돌파 피해 없음"
	main.queue_free()
	return err


func test_equip_param() -> String:
	var pairs: Array = load("res://scripts/main.gd").parse_equip("?seed=1&equip=%EB%8F%8C%EA%B2%A9%EC%88%98:dash_legs;사수:trek_boots")
	if pairs != [["돌격수", "dash_legs"], ["사수", "trek_boots"]]:
		return "파싱 %s" % [pairs]
	var order: Array = load("res://scripts/main.gd").parse_order("?order=사수,%EB%8F%8C%EA%B2%A9%EC%88%98")
	if order != ["사수", "돌격수"]:
		return "order 파싱 %s" % [order]
	var ch := Character.create("돌격수", P)
	var ok := ch.replace_move_gear("dash_legs")
	var has := ch.get_action("dash") != null and ch.get_action("leap") == null
	ch.free()
	if not ok or not has:
		return "replace_move_gear 후 돌진 없음"
	return ""
