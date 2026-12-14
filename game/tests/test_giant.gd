extends GameTest
## 거대 생명체 (I-017, 사슬형 심해 장어): 배치·헤엄·사슬 밀림·칸별 피해·머리 무력화·적 AI·보안.
## 장어는 O 에서 서쪽(방향 3)을 봄 → 몸통 O+E, 꼬리 O+2E (기본).


func _parts_at(g: GiantPart) -> Array:
	return g.parts().map(func(p: GiantPart) -> Vector2i: return p.tile)


func _no_self_clash(events: Array, g: GiantPart) -> String:
	var mine: Array = []
	mine.assign(g.parts())  # 구조물이 섞인 이벤트도 검사 (형식 있는 배열이면 오류)
	for e: Dictionary in events:
		if e.type in ["clash", "bump"] and e.char in mine and e.other in mine:
			return "같은 생명체끼리 충돌 이벤트 %s" % e.type
		if e.type == "overlap" and (e.chars as Array).filter(func(k: Variant) -> bool: return k in mine).size() > 1:
			return "같은 생명체끼리 겹침 이벤트"
	return ""


func test_eel_start_layout() -> String:
	giant = true
	var main := _make_main()
	giant = false
	var err := ""
	var parts: Array = main.map.get_characters().filter(func(c: Character) -> bool:
		return c is GiantPart and not (c as GiantPart).is_rigid())  # 거대 게(I-017 2부) 제외
	if parts.size() != 3:
		err = "장어 부위 %d개" % parts.size()
	else:
		var head: GiantPart = (parts[0] as GiantPart).core
		var offs: Array = head.parts().map(func(p: GiantPart) -> Vector2i: return HexGrid.axial_to_offset(p.tile))
		var hps: Array = head.parts().map(func(p: GiantPart) -> int: return p.hp)
		if offs != [Vector2i(9, 7), Vector2i(10, 7), Vector2i(11, 7)]:
			err = "장어 칸 %s" % [offs]
		elif head.facing != 3 or hps != [6, 5, 4] or head.collision_power != 6 or head.parts()[2].collision_power != 6:
			err = "방향 %d 체력 %s 충돌력 %d" % [head.facing, hps, head.collision_power]
		elif head.display_name != "심해 장어(머리)" or main.turns.base_security(head.parts()[2]) != 1:
			err = "이름 %s 보안 %d" % [head.display_name, main.turns.base_security(head.parts()[2])]
	main.queue_free()
	return err


func test_swim_targets_front_three() -> String:
	var main := _make_main()
	_setup(main, [["사수", P, _far(0, 8)]])
	var g := _eel(main, O)
	var err := ""
	var tiles := g.swim.get_target_tiles(main.map, g)
	if tiles != [O + W, O + NW, O + SW]:
		err = "앞 3칸: %s" % [tiles]
	if err == "":
		for m in g.parts():
			main.map.remove_character(m)
		var corner := HexGrid.offset_to_axial(0, 0)
		g.place_on(main.map, corner, 3)  # 서쪽을 봄 → 앞 3칸 모두 맵 밖
		tiles = g.swim_tiles(main.map)
		if tiles != [corner + SE]:
			err = "모서리 예외: %s (기대 뒤쪽 양옆 중 맵 안·몸통 아님 = %s)" % [tiles, corner + SE]
	main.queue_free()
	return err


func test_swim_follow() -> String:
	var main := _make_main()
	_setup(main, [["사수", P, _far(0, 8)]])
	var g := _eel(main, O)
	main.turns.set_enemy_plan(g, Order.new(g, g.swim, O + W))
	await _execute(main)
	var err := ""
	if _parts_at(g) != [O + W, O, O + E] or g.facing != 3:
		err = "직진 헤엄: %s 방향 %d" % [_parts_at(g), g.facing]
	if err == "":
		main.turns.set_enemy_plan(g, Order.new(g, g.swim, O + W + NW))
		await _execute(main)
		if _parts_at(g) != [O + W + NW, O + W, O] or g.facing != 2:
			err = "꺾어 헤엄: %s 방향 %d" % [_parts_at(g), g.facing]
	main.queue_free()
	return err


func test_head_pushed_back_chain_yields() -> String:
	var main := _make_main()
	_setup(main, [["사수", P, _far(0, 8)]])
	var g := _eel(main, O)
	main.place_structure("reef", O + W)
	main.turns.set_enemy_plan(g, Order.new(g, g.swim, O + W))
	await _execute(main)
	var err := ""
	if _parts_at(g) != [O, O + E, O + E * 2]:
		err = "고정 암초에 막혀 되밀림: %s" % [_parts_at(g)]
	if err == "":
		err = _no_self_clash(main.turns.last_result.events, g)
	main.queue_free()
	return err


func test_bash_tail_bends() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O + E * 2 + SW]])
	var g := _eel(main, O)
	var tail := g.parts()[2]
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("shield_bash"), tail.tile, tail))
	await _execute(main)
	var err := ""
	if _parts_at(g) != [O, O + E, O + Vector2i(2, -1)]:
		err = "꼬리 휨: %s" % [_parts_at(g)]
	main.queue_free()
	return err


func test_bash_body_tail_follows() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O + SE]])
	var g := _eel(main, O)
	var body := g.parts()[1]
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("shield_bash"), body.tile, body))
	await _execute(main)
	var err := ""
	if _parts_at(g) != [O, O + NE, O + E]:
		err = "몸통 휨 + 꼬리 따라옴: %s" % [_parts_at(g)]
	main.queue_free()
	return err


func test_damage_hits_tile_part_only() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O + E + SW * 2]])
	var g := _eel(main, O)
	var body := g.parts()[1]
	var shoot: CharacterAction = u["사수"].get_action("shoot")
	main.turns.set_order(Order.new(u["사수"], shoot, body.tile, body))
	await _execute_phases(main, shoot.charge_steps)
	var hps: Array = g.parts().map(func(p: GiantPart) -> int: return p.hp)
	main.queue_free()
	return "" if hps == [6, 2, 4] else "몸통만 피해 3 기대: %s" % [hps]


func test_head_destroyed_incapacitates_all() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, _far(0, 8)], ["바위 갑각수", X, _far(11, 0)]])
	var g := _eel(main, O)
	g.set_durability([0])
	var err := ""
	if not g.parts().all(func(p: GiantPart) -> bool: return p.is_incapacitated()):
		err = "머리 파괴인데 몸통·꼬리가 무력화 아님"
	elif TurnManager.judge([u["사수"], g, g.parts()[1], g.parts()[2]] as Array[Character]) != TurnManager.Outcome.VICTORY:
		err = "무력화된 장어가 승패에 셈"
	elif g.parts()[1].get_status_text() != "" or g.get_status_text() == "":
		err = "무력화 표지는 머리만: 머리 '%s' 몸통 '%s'" % [g.get_status_text(), g.parts()[1].get_status_text()]
	if err == "":
		await _execute_phases(main, Character.INCAP_PHASES)
		var left: Array = main.map.get_characters().filter(func(c: Character) -> bool: return c is GiantPart)
		if not left.is_empty():
			err = "9페이즈 뒤 부위가 남음: %d" % left.size()
	main.queue_free()
	return err


func test_ai_bite_front_only() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O + W]])
	var g := _eel(main, O)
	var plans := EnemyAI.decide(main.map)
	var err := ""
	var o: Order = plans.get(g)
	if o == null or o.action.id != "bite" or o.target_character != u["사수"]:
		err = "앞 칸 아군 → 물기: %s" % [o.describe() if o else "대기"]
	if plans.has(g.parts()[1]) or plans.has(g.parts()[2]):
		err = "몸통·꼬리에 계획이 있음"
	if err == "":
		main.map.place_character(u["사수"], O + NE)  # 머리 뒤쪽 옆 칸
		plans = EnemyAI.decide(main.map)
		o = plans.get(g)
		if o == null or not o.action is SwimAction:
			err = "뒤쪽 옆 아군 → 헤엄: %s" % [o.describe() if o else "대기"]
	main.queue_free()
	return err


func test_ai_swims_toward() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O + W * 4]])
	var g := _eel(main, O)
	var o: Order = EnemyAI.decide(main.map).get(g)
	var err := ""
	if o == null or not o.action is SwimAction or o.target != O + W:
		err = "아군 쪽으로 헤엄: %s" % [o.describe() if o else "대기"]
	if err == "":
		main.map.place_character(u["사수"], O + E * 5)  # 등 뒤 — 가까워지는 칸이 없어도 헤엄
		o = EnemyAI.decide(main.map).get(g)
		if o == null or not o.action is SwimAction:
			err = "등 뒤 아군인데 대기"
	main.queue_free()
	return err


func test_security_on_head() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O + W], ["관측수", P, _far(0, 8)]])
	var g := _eel(main, O)
	main._start_enemy_phase()
	var err := ""
	var body := g.parts()[1]
	var tail := g.parts()[2]
	if main.turns.security_level(tail) != 1:
		err = "꼬리 보안 %d (머리 기준 1)" % main.turns.security_level(tail)
	elif g.get_intent() == "" or body.get_intent() != "" or tail.get_intent() != "":
		err = "표지: 머리 '%s' 몸통 '%s' 꼬리 '%s'" % [g.get_intent(), body.get_intent(), tail.get_intent()]
	if err == "":
		var danger: Array = OrderView.enemy_lines(main.map, main.turns).danger
		danger.sort()
		var front: Array = g.front_tiles(main.map)
		front.sort()
		if danger != front:
			err = "위험 범위 %s (기대 앞 3칸 %s)" % [danger, front]
	if err == "":
		var info := OrderView.tile_info(main.map, main.turns, body.tile)
		if not info.contains("· 적 · 몸통 5/5 · 충돌력 6") or info.contains("예정") or info.contains("심해 장어"):
			err = "몸통 호버: %s" % info
	if err == "":
		var scope: CharacterAction = u["관측수"].get_action("detect_focus")
		var hits: Array = main.turns.apply_detects(main.map, [Order.new(u["관측수"], scope, tail.tile + E)] as Array[Order])
		if not main.turns.is_detected(g) or (hits[0].hits as Array) != [g]:
			err = "꼬리만 스캔 → 생명체 탐지: %s" % [hits]
	if err == "":
		main.select_character(tail)
		if main.selected != g or main.status_panel.get_slot_texts()[2].find("꼬리") < 0:
			err = "꼬리 클릭 → 생명체 선택·부위 목록: %s" % [main.status_panel.get_slot_texts()]
	main.queue_free()
	return err


## R-037: 방향이 바뀌는 헤엄은 머리가 먼저 새 방향으로 돌아본 뒤 (TURN_SEC) 이동한다.
func test_swim_turns_head_first() -> String:
	var main := _make_main()
	_setup(main, [["사수", P, _far(0, 8)]])
	var g := _eel(main, O)
	main.turns.set_enemy_plan(g, Order.new(g, g.swim, O + NW))
	var start: Vector2 = g.position
	main.execute_orders()
	await _wait(SwimAction.TURN_SEC * 0.5)
	var err := ""
	if g.facing != 2:
		err = "이동 전에 방향이 바뀌지 않음: %d" % g.facing
	elif g.position != start:
		err = "방향을 돌리기 전에 이미 움직임"
	while main.state == main.State.BUSY:
		await get_tree().process_frame
	if err == "" and (g.tile != O + NW or g.facing != 2):
		err = "헤엄 결과: %s 방향 %d" % [g.tile, g.facing]
	main.queue_free()
	return err
