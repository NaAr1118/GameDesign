extends GameTest
## 거대 생명체 강체형 (I-017 2부, 거대 게) + 새 고정 규칙 + 새 밀치기.
## 게는 O 에서 서쪽(방향 3)을 봄 → 갑피 O·O+E, 집게 O+SW(왼)·O+NW(오른), 다리 O+SE(왼)·O+NE(오른), 앞 칸 O+W 빔.


func _cells_at(g: GiantPart) -> Dictionary:
	var result := {}
	for c in g.cells():
		result[c] = c.tile
	return result


func _cell(g: GiantPart, cell_name: String) -> GiantPart:
	for c in g.cells():
		if c.cell_name == cell_name:
			return c
	return null


## 강체 키 6개 (순수 계산용): 이름 → 칸.
func _rigid_keys(center: Vector2i, facing: int) -> Dictionary:
	var rels := { "c": -99, "r": 3, "lc": 1, "rc": -1, "ll": 2, "rl": -2 }
	var result := {}
	for k: String in rels:
		result[k] = center if rels[k] == -99 else center + HexGrid.DIRECTIONS[posmod(facing + int(rels[k]), 6)]
	return result


func _tiles() -> Dictionary:
	var t := {}
	for r in 9:
		for c in 12:
			t[HexGrid.offset_to_axial(c, r)] = true
	return t


## 게걸음 계획을 직접 정하고 n 페이즈 진행 (다른 적 없음 — 게 계획은 충전 중이라 유지됨).
func _step(main: Node2D, g: GiantPart, center: Vector2i, facing: int, phases: int = 3) -> void:
	var o := Order.new(g, g.get_action("rigid_step"), center)
	o.facing = facing
	main.turns.set_enemy_plan(g, o)
	for k in phases:
		await _execute(main)


func test_crab_start_layout() -> String:
	giant = true
	var main := _make_main()
	giant = false
	var crab: GiantPart = null
	for c in main.map.get_characters():
		if c is GiantPart and (c as GiantPart).is_rigid():
			crab = (c as GiantPart).core
	var err := ""
	if crab == null:
		err = "거대 게 없음"
	else:
		var offs := {}
		for c in crab.cells():
			offs[HexGrid.axial_to_offset(c.tile)] = true
		var expect := [Vector2i(10, 1), Vector2i(11, 1), Vector2i(10, 0), Vector2i(10, 2), Vector2i(11, 0), Vector2i(11, 2)]
		if offs.size() != 6 or expect.any(func(v: Vector2i) -> bool: return not offs.has(v)):
			err = "칸 %s" % [offs.keys()]
		elif main.map.get_character_at(HexGrid.offset_to_axial(9, 1)) != null:
			err = "앞 칸 (9, 1) 이 비지 않음"
		elif crab.cells().any(func(c: GiantPart) -> bool: return c.collision_power != 11):
			err = "충돌력 (기대 11 = 8 + 갑피 3)"
		elif crab.parts().map(func(p: GiantPart) -> int: return p.hp) != [10, 6, 6]:
			err = "부위 체력 %s" % [crab.parts().map(func(p: GiantPart) -> int: return p.hp)]
		elif main.turns.base_security(crab) != 0:
			err = "보안 %d" % main.turns.base_security(crab)
		elif crab.facing != 3:
			err = "방향 %d" % crab.facing
	main.queue_free()
	return err


func test_rigid_step_targets() -> String:
	var main := _make_main()
	_setup(main, [["사수", P, _far(0, 8)]])
	var g := _crab(main, O)
	var step := g.get_action("rigid_step") as RigidStepAction
	var list := step.targets(main.map, g)
	var err := ""
	var count := 0
	for t in main.map.get_tiles():
		if HexGrid.distance(t, O) > 3:
			continue
		for f in 6:
			if not (t == O and f == 3) and g.fits(main.map, t, f):
				count += 1
	if list.size() != count:
		err = "후보 %d (기대 %d)" % [list.size(), count]
	elif list.any(func(tf: Array) -> bool: return tf[0] == O and tf[1] == 3):
		err = "지금 위치·방향이 후보에 있음"
	elif not list.any(func(tf: Array) -> bool: return tf[0] == O and tf[1] == 4):
		err = "제자리 회전이 후보에 없음"
	elif step.charge_steps != 3 or g.get_action("rigid_step") == null:
		err = "충전 %d" % step.charge_steps
	main.queue_free()
	return err


func test_rigid_step_charge_and_land() -> String:
	var main := _make_main()
	_setup(main, [["사수", P, _far(0, 8)]])
	var g := _crab(main, O)
	var before := _cells_at(g)
	var goal := O + W * 2
	var o := Order.new(g, g.get_action("rigid_step"), goal)
	o.facing = 3
	main.turns.set_enemy_plan(g, o)
	await _execute(main)
	var err := ""
	if _cells_at(g) != before:
		err = "페이즈 1 에 움직임"
	elif g.get_charge() != "충전 2/3":
		err = "충전 표지 '%s'" % g.get_charge()
	if err == "":
		await _execute(main)
		await _execute(main)
		var expect := g.shape_cells(goal, 3)
		if _cells_at(g) != expect:
			err = "착지: %s" % [_cells_at(g).values()]
		elif g.facing != 3:
			err = "방향 %d" % g.facing
	main.queue_free()
	return err


func test_rigid_rotate_in_place() -> String:
	var main := _make_main()
	_setup(main, [["사수", P, _far(0, 8)]])
	var g := _crab(main, O)
	await _step(main, g, O, 4)
	var err := ""
	if g.tile != O or _cells_at(g) != g.shape_cells(O, 4) or g.facing != 4:
		err = "제자리 회전: 중심 %s 방향 %d" % [g.tile, g.facing]
	main.queue_free()
	return err


func test_rigid_wins_arrival() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O + W * 2]])
	var g := _crab(main, O)
	await _step(main, g, O + W * 2, 3)
	var err := ""
	if _cells_at(g) != g.shape_cells(O + W * 2, 3):
		err = "게 모양 %s" % [_cells_at(g).values()]
	elif u["사수"].tile != O + W * 3:
		err = "사수가 진입 방향(서)으로 밀리지 않음: %s" % u["사수"].tile
	main.queue_free()
	return err


func test_rigid_loses_whole_body_pushed() -> String:
	var a := _rigid_keys(O, 3)
	var b := _rigid_keys(O + W, 3)
	var start := a.duplicate()
	start["S"] = O + W  # 착지 중심 칸에 센 S (20)
	var power := { "S": 20 }
	var rigid := {}
	var entry := {}
	for k in a:
		power[k] = 11
		rigid[k] = "G"
		entry[k] = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var r := CollisionResolver.resolve(start, b, power, _tiles(), rng, { "rigid": rigid, "entry_dir": entry })
	for k in a:
		if r.positions[k] != a[k]:
			return "모양 전체가 진입 반대로 1칸 돌아가지 않음: %s → %s" % [k, r.positions[k]]
	if r.positions["S"] != O + W:
		return "S 위치 %s" % r.positions["S"]
	var slides: Array = r.events.filter(func(e: Dictionary) -> bool: return e.type == "slide")
	if slides.size() != 6 or slides.any(func(e: Dictionary) -> bool: return e.get("batch") != "G"):
		return "밀림 slide %d개 (기대 6, 한 묶음)" % slides.size()
	if r.removed.size() > 0:
		return "제거됨 %s" % [r.removed]
	return ""


func test_rigid_brace_second_push() -> String:
	# 한 연쇄에서 두 번째로 밀려야 하면 버팀 → 상대가 대신 반대로 밀림
	var a := _rigid_keys(O, 3)
	var pos := a.duplicate()
	pos["X1"] = O + W + W  # 밀치는 쪽 (센 공격자)
	var power := { "X1": 30 }
	var rigid := {}
	for k in a:
		power[k] = 11
		rigid[k] = "G"
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var r := CollisionResolver.resolve_pushes(pos, {}, [["lc", 0, "X1"], ["c", 0, "X1"]], power, _tiles(), rng,
			{ "rigid": rigid })
	# 각 밀치기는 연쇄가 따로라 두 번 모두 1칸씩 밀림 (E 방향 2칸)
	for k in a:
		if r.positions[k] != a[k] + E * 2:
			return "밀치기 2번 → 2칸: %s %s" % [k, r.positions[k]]
	# 같은 연쇄에서 두 번 밀려야 함: S 가 게 칸에 도착(겹침 2곳) → 첫 겹침에서 밀리고, 두 번째는 버팀
	var start := a.duplicate()
	start["S1"] = O + W + SW
	start["S2"] = O + W + NW
	var targets := { "S1": a["lc"], "S2": a["rc"] }
	var p2 := { "S1": 30, "S2": 30 }
	for k in a:
		p2[k] = 11
	r = CollisionResolver.resolve(start, targets, p2, _tiles(), rng, { "rigid": rigid })
	var moved: int = a.keys().filter(func(k: String) -> bool: return r.positions[k] != a[k]).size()
	if moved != 6 and moved != 0:
		return "모양이 갈라짐 (%d칸만 이동)" % moved
	return ""


func test_rigid_crumbles_reef() -> String:
	var main := _make_main()
	_setup(main, [["사수", P, _far(0, 8)]])
	var g := _crab(main, O)
	var goal := O + W * 2
	var claw_tile: Vector2i = g.shape_cells(goal, 3)[_cell(g, "왼 집게")]
	var shell_tile: Vector2i = g.shape_cells(goal, 3)[_cell(g, "갑피 뒤")]
	var reef: Structure = main.place_structure("reef", claw_tile)  # 몸체 5 → 충전 2페이즈 풍화 → 착지 때 3
	var reef2: Structure = main.place_structure("reef", shell_tile)
	main._on_orders_changed()
	await _step(main, g, goal, 3)
	var err := ""
	if is_instance_valid(reef) and reef.is_inside_tree():
		err = "집게 칸 암초가 남음"
	elif is_instance_valid(reef2) and reef2.is_inside_tree():
		err = "갑피 칸 암초가 남음"
	elif _cells_at(g) != g.shape_cells(goal, 3):
		err = "게가 밀림: %s" % [_cells_at(g).values()]
	elif _cell(g, "왼 집게").hp != 3:
		err = "집게 피해 (기대 남은 몸체 3 → 6−3=3, 충돌 피해 2 없음): %d" % _cell(g, "왼 집게").hp
	elif g.hp != 10 - 1:
		err = "갑피 피해 (기대 3 − 감소 2 = 1 → 9): %d" % g.hp
	main.queue_free()
	if err != "":
		return err
	# 몸 아래 암초 융기: 게(11) > 암초(9) → 솟자마자 부서지고 그 칸 부위 피해 (몸체 5)
	main = _make_main()
	_setup(main, [["사수", P, _far(0, 8)]])
	g = _crab(main, O)
	var leg := _cell(g, "왼 다리")
	main.turns.force_reef_event(main.map, leg.tile, 0)
	await _execute(main)
	var reefs: Array = main.map.get_characters().filter(func(c: Character) -> bool: return c is Structure)
	if not reefs.is_empty():
		err = "융기 암초가 남음"
	elif leg.hp != 1:
		err = "다리 피해 (기대 6 − 5 = 1): %d" % leg.hp
	elif _cells_at(g) != g.shape_cells(O, 3):
		err = "게가 밀림"
	main.queue_free()
	if err != "":
		return err
	# 갑피가 부서진 게(8) 아래 융기 → 암초(9) 가 이겨 모양 전체가 밀림
	main = _make_main()
	_setup(main, [["사수", P, _far(0, 8)]])
	g = _crab(main, O)
	g.set_durability([0])
	leg = _cell(g, "왼 다리")
	var leg_tile := leg.tile
	main.turns.force_reef_event(main.map, leg_tile, 0)
	await _execute(main)
	if g.collision_power != 8:
		err = "갑피 파괴 충돌력 %d" % g.collision_power
	elif leg.tile == leg_tile:
		err = "약해진 게가 융기 암초에 밀리지 않음"
	elif main.map.get_character_at(leg_tile) == null or not main.map.get_character_at(leg_tile) is Structure:
		err = "암초가 솟지 않음"
	main.queue_free()
	return err


func test_fixed_rule_unchanged_for_units() -> String:
	var tiles := _tiles()
	var fx := { "fixed": { "R": true }, "crash": { "R": 2 }, "fixed_hp": { "R": 4 } }
	for p in [7, 6]:  # 도착 9 (동점 → 원래 있던 암초), 도착 8
		var r := CollisionResolver.resolve({ "A": O + W, "R": O }, { "A": O }, { "A": p, "R": 9 }, tiles, null, fx)
		if r.positions.get("R") != O or r.positions["A"] == O:
			return "충돌력 %d+2: 암초가 이기지 않음 %s" % [p, r.positions]
		if (r.crash as Array).filter(func(c: Dictionary) -> bool: return c.target == "A" and c.amount == 2).size() != 1:
			return "충돌력 %d+2: 암초 충돌 피해 2 기록 %s" % [p, r.crash]
	var r2 := CollisionResolver.resolve({ "A": O + W, "R": O }, { "A": O }, { "A": 8, "R": 9 }, tiles, null, fx)
	if r2.positions.has("R") or r2.positions["A"] != O:
		return "도착 10: 암초가 제거되지 않음 %s" % r2.positions
	var crumble: Array = (r2.crash as Array).filter(func(c: Dictionary) -> bool: return c.get("crumble", false))
	if crumble.size() != 1 or crumble[0].target != "A" or crumble[0].amount != 4:
		return "남은 체력 피해 %s" % [r2.crash]
	if (r2.crash as Array).any(func(c: Dictionary) -> bool: return c.amount == 2):
		return "보통 충돌 피해가 기록됨 %s" % [r2.crash]
	if not r2.events.any(func(e: Dictionary) -> bool: return e.type == "crumble" and e.char == "R" and e.by == "A"):
		return "crumble 이벤트 없음"
	return ""


func test_claw_slam_once_per_part() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O + W * 2], ["관측수", P, O + W + SW]])
	var g := _crab(main, O)
	var hp0: int = u["돌격수"].hp
	var hp1: int = u["관측수"].hp
	var o := Order.new(g, g.get_action("claw_slam"), O + W)
	main.turns.set_enemy_plan(g, o)
	await _execute(main)
	await _execute(main)
	var err := ""
	if u["돌격수"].hp != hp0 - 4 or u["관측수"].hp != hp1 - 4:
		err = "아군 피해 %d %d (기대 각 4)" % [hp0 - u["돌격수"].hp, hp1 - u["관측수"].hp]
	elif g.core.parts().map(func(p: GiantPart) -> int: return p.hp) != [10, 6, 6]:
		err = "게 자기 몸이 맞음"
	main.queue_free()
	if err != "":
		return err
	# 순수: 별칭이 같은 두 칸이 범위에 걸려도 대표 1회
	var atk := { "attacker": "Z", "origin": O + E * 3, "tile": O, "damage": 4, "kind": "tile", "area": 1, "push": false }
	var r := AttackResolver.resolve({ "a1": O, "a2": O + E, "Z": O + E * 3 }, [atk], { "a1": _g([10]), "Z": _g([2]) }, 1,
			Character.MIN_DAMAGE, [], { "a2": "a1" })
	if r.hits.size() != 1 or r.gear["a1"] != [6]:
		return "부위당 1회: %s %s" % [r.hits.size(), r.gear]
	return ""


func test_shell_reduction_and_core() -> String:
	var main := _make_main()
	_setup(main, [["사수", P, _far(0, 8)]])
	var g := _crab(main, O)
	var map: HexMap = main.map
	var shell := _cell(g, "갑피 뒤")
	var leg := _cell(g, "오른 다리")
	var shots := [
		{ "attacker": main.map.get_characters()[0], "origin": O, "tile": shell.tile, "damage": 3, "push": false,
				"kind": "object", "target": shell, "area": 0 },
		{ "attacker": main.map.get_characters()[0], "origin": O, "tile": leg.tile, "damage": 3, "push": false,
				"kind": "object", "target": leg, "area": 0 },
	]
	var res := TurnManager.compute_attacks(map, shots, {}, 1)
	var err := ""
	var shell_hit: Array = res.attack.hits.filter(func(h: Dictionary) -> bool: return h.target == g)
	var leg_hit: Array = res.attack.hits.filter(func(h: Dictionary) -> bool: return h.target == _cell(g, "왼 다리"))
	if shell_hit.size() != 1 or shell_hit[0].amount != 1:
		err = "갑피 피해 (기대 3 − 2 = 1): %s" % [shell_hit]
	elif leg_hit.size() != 1 or leg_hit[0].amount != 3:
		err = "다리 피해 (기대 3): %s" % [leg_hit]
	if err == "":
		g.set_durability([0])
		if g.cells().any(func(c: GiantPart) -> bool: return not c.is_incapacitated()):
			err = "갑피 파괴 → 모든 칸 무력화 아님"
		elif g.collision_power != 8 or leg.collision_power != 8:
			err = "갑피 파괴 충돌력 %d" % g.collision_power
		elif TurnManager.judge(map.get_characters()) != TurnManager.Outcome.VICTORY:
			err = "무력화된 게가 승패에 셈"
	main.queue_free()
	return err


func test_crab_range_nearest_cell() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O + W * 3]])
	var g := _crab(main, O)
	var rear := _cell(g, "갑피 뒤")  # O+E — 사수와 거리 4, 같은 부위의 중심 칸은 거리 3
	var o := Order.new(u["사수"], u["사수"].get_action("shoot"), rear.tile, rear)
	var list := TurnManager.attack_orders([o] as Array[Order])
	var start := {}
	for c in main.map.get_characters():
		start[c] = c.tile
	var r := AttackTracker.track(start, {}, [], list)
	var err := ""
	if r.cancelled.has(0):
		err = "여러 칸 부위의 가장 가까운 칸(거리 3) 기준이 아님"
	if err == "":
		list[0].erase("target_cells")
		if not AttackTracker.track(start, {}, [], list).cancelled.has(0):
			err = "시나리오 오류: 대상 칸만으로도 사거리 안"
	main.queue_free()
	return err


func test_bash_win_and_lose() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O], ["바위 갑각수", X, O + E]])
	var crab_w: Character = u["돌격수"]
	main.turns.set_order(Order.new(crab_w, crab_w.get_action("shield_bash"), O + E, u["바위 갑각수"]))
	await _execute(main)
	var err := ""
	if u["바위 갑각수"].tile != O + E * 2 or u["바위 갑각수"].hp != 9 - 2:
		err = "이긴 밀치기: 갑각수 %s HP %d (기대 밀림, 피해 2)" % [u["바위 갑각수"].tile, u["바위 갑각수"].hp]
	elif crab_w.tile != O:
		err = "공격자가 움직임 %s" % crab_w.tile
	elif not main.turns.last_attack.push.events.any(func(e: Dictionary) -> bool: return e.type == "bash" and e.win):
		err = "bash 이벤트 없음"
	main.queue_free()
	if err != "":
		return err
	# 게 칸 밀치기: 8 < 11 → 게 그대로, 피해 1 (다리 1, 갑피 칸이면 최소 1)
	main = _make_main()
	u = _setup(main, [["돌격수", P, O + W * 3]])
	var g := _crab(main, O + W)
	var w: Character = u["돌격수"]
	var leg := _cell(g, "왼 다리")
	main.map.place_character(w, leg.tile + SE)
	main._on_orders_changed()
	var before := _cells_at(g)
	main.turns.set_order(Order.new(w, w.get_action("shield_bash"), leg.tile, leg))
	await _execute(main)
	if _cells_at(g) != before:
		err = "진 밀치기에 게가 밀림"
	elif leg.hp != 5:
		err = "다리 피해 %d (기대 1)" % (6 - leg.hp)
	elif w.tile != leg.tile + SE:
		err = "공격자가 움직임"
	main.queue_free()
	return err


func test_bash_reef_pure() -> String:
	# 공격자 충돌력 8 (+2 = 10) > 암초 9 → 암초 제거 + 공격자가 남은 체력 피해
	var pos := { "A": O, "R": O + E }
	var fx := { "fixed": { "R": true }, "crash": { "R": 2 }, "fixed_hp": { "R": 5 } }
	var r := CollisionResolver.resolve_pushes(pos, {}, [["R", 0, "A"]], { "A": 8, "R": 9 }, _tiles(), null, fx)
	if r.positions.has("R") or r.positions["A"] != O:
		return "암초 제거 / 공격자 제자리: %s" % r.positions
	if not (r.crash as Array).any(func(c: Dictionary) -> bool: return c.target == "A" and c.amount == 5 and c.crumble):
		return "남은 체력 피해 %s" % [r.crash]
	if r.bash_wins != [["A", "R"]]:
		return "bash_wins %s" % [r.bash_wins]
	# 6 (+2 = 8) < 9 → 그대로, 공격자 충돌 피해 2
	r = CollisionResolver.resolve_pushes(pos, {}, [["R", 0, "A"]], { "A": 6, "R": 9 }, _tiles(), null, fx)
	if r.positions["R"] != O + E or not (r.crash as Array).any(func(c: Dictionary) -> bool: return c.target == "A" and c.amount == 2):
		return "진 밀치기: %s %s" % [r.positions, r.crash]
	return ""


func test_bash_pushes_rigid_when_stronger() -> String:
	var a := _rigid_keys(O, 3)
	var pos := a.duplicate()
	pos["Z"] = O + W  # 앞 칸에서 중심을 동쪽으로
	var power := { "Z": 10 }
	var rigid := {}
	for k in a:
		power[k] = 11
		rigid[k] = "G"
	var r := CollisionResolver.resolve_pushes(pos, {}, [["c", 0, "Z"]], power, _tiles(), null, { "rigid": rigid })
	for k in a:
		if r.positions[k] != a[k] + E:
			return "모양 전체 1칸: %s %s" % [k, r.positions[k]]
	if r.positions["Z"] != O + W:
		return "공격자가 움직임"
	r = CollisionResolver.resolve_pushes(pos, {}, [["c", 0, "Z"]], { "Z": 9, "c": 11, "r": 11, "lc": 11, "rc": 11,
			"ll": 11, "rl": 11 }, _tiles(), null, { "rigid": rigid })
	if r.positions["c"] != O:
		return "9+2 = 11 동점인데 밀림"
	return ""


func test_crab_ai_slam_then_step() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O + W * 2], ["돌격수", P, _far(0, 8)]])
	var g := _crab(main, O)
	var plans := EnemyAI.decide(main.map)
	var err := ""
	var o: Order = plans.get(g)
	if o == null or o.action.id != "claw_slam":
		err = "아군이 집게 범위 → 내려찍기 아님: %s" % [o.describe() if o else "대기"]
	elif not u["사수"].tile in (o.action as AttackAction).area_tiles(o.target):
		err = "내려찍기 범위에 사수 없음"
	if err == "":
		main.map.place_character(u["사수"], _far(0, 7))
		plans = EnemyAI.decide(main.map)
		o = plans.get(g)
		if o == null or not o.action is RigidStepAction or o.facing < 0:
			err = "게걸음 아님: %s" % [o.describe() if o else "대기"]
		elif HexGrid.distance(o.target, O) > 3:
			err = "게걸음 거리 %d" % HexGrid.distance(o.target, O)
	main.queue_free()
	return err
