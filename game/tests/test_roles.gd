extends Node
## 캐릭터 역할군 (I-012): 역할 표시(패널·호버), 역할 전용/공용 장비 규칙, 도약(거리 1~2, 도착 충돌),
## 유적 파수기(와해꾼) AI — 절단·아군 칸 도약·다가가는 도약, 유적 수복기(수선인) AI — 수복 우선순위·곁에 머묾·무력화 해제.

const E := Vector2i(1, 0)
const W := Vector2i(-1, 0)
const O := Vector2i(5, 4)
const P := Character.Team.PLAYER
const X := Character.Team.ENEMY


func _make_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	return main


## 맵을 비우고 [이름, 팀, 칸, (장비)] 만 둔다. 적 계획은 새로 정한다.
func _setup(main: Node2D, units: Array) -> Dictionary:
	var map: HexMap = main.map
	for ch in map.get_characters():
		map.remove_character(ch)
		ch.free()
	var by_name := {}
	for u: Array in units:
		var ch := Character.create(u[0], u[1])
		if u.size() > 3 and u[3] != null:
			ch.set_equipment(u[3])
		map.place_character(ch, u[2])
		by_name[u[0]] = ch
	main._start_enemy_phase()
	return by_name


func _execute(main: Node2D) -> void:
	main.execute_orders()
	while main.state == main.State.BUSY:
		await get_tree().process_frame


func test_roles_shown_in_panel_and_hover() -> String:
	var main := _make_main()
	var expect := { "돌격수": "와해꾼", "사수": "청소부", "척탄수": "청소부", "정비공": "수선인", "관측수": "주시자",
			"유적 파수기": "와해꾼", "바위 갑각수": "청소부", "유적 수복기": "수선인" }
	var err := ""
	for ch: Character in main.map.get_characters():
		if ch.role_name() != expect.get(ch.display_name, "?"):
			err = "%s 역할 %s" % [ch.display_name, ch.role_name()]
			break
		if not Character.ROLE_COLORS.has(ch.role):
			err = "%s 역할 색 없음" % ch.display_name
			break
	var warrior: Character = null
	for ch: Character in main.map.get_characters():
		if ch.display_name == "돌격수":
			warrior = ch
	main._on_hovered_tile_changed(warrior.tile, true)
	if err == "" and not main.info_label.text.contains("돌격수 (아군) · 와해꾼 ·"):
		err = "호버: %s" % main.info_label.text
	main.select_character(warrior)
	if err == "" and main.status_panel.get_role_text() != "와해꾼":
		err = "패널 역할: %s" % main.status_panel.get_role_text()
	main.queue_free()
	return err


func test_start_loadouts_follow_role_rule() -> String:
	for n: String in Character.START_EQUIPMENT:
		var role: String = Character.ROLE.get(n, Character.DEFAULT_ROLE)
		for id: String in Character.START_EQUIPMENT[n]:
			var e := Equipment.make(id)
			if e.role != "common" and e.role != role:
				return "%s(%s) 의 %s 는 %s 전용" % [n, role, e.display_name, e.role]
			if e.kind == Equipment.Kind.PASSIVE and e.role != "common":
				return "방어구 %s 가 공용이 아님" % e.display_name
	for id: String in ["boots", "walker_legs", "legs", "leather", "iron", "rock_shell"]:
		if Equipment.make(id).role != "common":
			return "%s 공용 아님" % id
	var main := _make_main()
	var err := ""
	var mender: Character = null
	for ch: Character in main.map.get_characters():
		if ch.display_name == "유적 수복기":
			mender = ch
	if mender == null or HexGrid.axial_to_offset(mender.tile) != Vector2i(10, 4) or mender.team != X:
		err = "유적 수복기 배치"
	elif mender.collision_power != 2 or mender.security != 2:
		err = "유적 수복기 충돌력 %d 보안 %d" % [mender.collision_power, mender.security]
	main.queue_free()
	return err


func test_leap_range_and_arrival_collision() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O], ["적", X, O + E * 2, ["rock_shell"]]])
	var warrior: Character = u["돌격수"]
	var leap := warrior.get_action("leap")
	var tiles := leap.get_target_tiles(main.map, warrior)
	var err := ""
	if tiles.size() != 18 or tiles.has(O) or tiles.any(func(t: Vector2i) -> bool: return HexGrid.distance(O, t) > 2):
		err = "도약 칸 %d개" % tiles.size()
	elif leap.charge_steps != 1 or not leap is MoveAction:
		err = "도약 = 1페이즈 이동이어야 함"
	main.select_character(warrior)
	main.begin_action(leap)
	main.choose_target(O + E * 2)
	var lines: Array = main.map.get_order_arrows()
	if err == "" and (lines.size() != 1 or lines[0] != [O, O + E * 2, "leap"]):
		err = "도약 화살표: %s" % [lines]
	elif err == "" and main.map.get_collision_warnings().get(O + E * 2, 0) != 2:
		err = "충돌 예상 `!` 없음"
	await _execute(main)
	# 돌격수 충돌력 6 + 도착 보너스 2 > 적 4 → 돌격수가 칸 주인, 적은 밀려남
	if err == "" and (warrior.tile != O + E * 2 or (u["적"] as Character).tile == O + E * 2):
		err = "도약 충돌: 돌격수 %s 적 %s" % [warrior.tile, (u["적"] as Character).tile]
	elif err == "" and not main.turns.last_result.arrived.has(warrior):
		err = "도착 보너스 없음"
	main.queue_free()
	return err


func test_disruptor_ai_cut_leap_onto_weakest_and_approach() -> String:
	var main := _make_main()
	main.turns.security_bonus = -Character.MAX_SECURITY
	var err := ""
	# ① 인접 아군 → 절단 (1페이즈, 피해 2 → 사수 가죽 비행복 −1 = 1)
	var u := _setup(main, [["유적 파수기", X, O], ["사수", P, O + E]])
	var o: Order = main.turns.get_enemy_plan(u["유적 파수기"])
	if o == null or o.action.id != "cut" or o.target_character != u["사수"] or o.charge_total != 1:
		err = "① 절단 아님: %s" % main.plan_text(o)
	await _execute(main)
	if err == "" and (u["사수"] as Character).hp != 6:
		err = "절단 피해: 사수 HP %d" % (u["사수"] as Character).hp
	# ② 도약 착지 가능 아군 중 충돌력 낮은 쪽 칸으로
	u = _setup(main, [["유적 파수기", X, O], ["사수", P, O + E * 2], ["돌격수", P, O + W * 2]])
	o = main.turns.get_enemy_plan(u["유적 파수기"])
	if err == "" and (o == null or o.action.id != "leap" or o.target != O + E * 2):
		err = "② 약한 아군 칸 도약 아님: %s" % main.plan_text(o)
	elif err == "" and (main.map.get_enemy_order_lines().moves as Array) != [[O, O + E * 2, "leap"]]:
		err = "적 도약 화살표: %s" % [main.map.get_enemy_order_lines().moves]
	# ③ 멀리 있으면 거리를 가장 많이 줄이는 칸 (2칸 다가감)
	u = _setup(main, [["유적 파수기", X, O + E * 3], ["사수", P, O + W * 3]])
	o = main.turns.get_enemy_plan(u["유적 파수기"])
	if err == "" and (o == null or o.action.id != "leap" or o.target != O + E):
		err = "③ 다가가는 도약: %s" % main.plan_text(o)
	main.queue_free()
	return err


func test_mender_ai_priorities_and_stays_near() -> String:
	var main := _make_main()
	main.turns.security_bonus = -Character.MAX_SECURITY
	var err := ""
	# 무력화된 동료 > 손상된 동료. 장비: 파괴된 행동 장비 → 잃은 체력 큰 장비 (절단 팔 3 > 도약 다리 2)
	var u := _setup(main, [["유적 수복기", X, O], ["바위 갑각수", X, O + E], ["유적 파수기", X, O + W * 2],
			["사수", P, HexGrid.offset_to_axial(0, 8)]])
	(u["바위 갑각수"] as Character).equipment[1].durability = 1
	for q in (u["유적 파수기"] as Character).equipment:
		q.durability = 0
	(u["유적 파수기"] as Character).refresh_state()
	main._start_enemy_phase()
	var o: Order = main.turns.get_enemy_plan(u["유적 수복기"])
	if o == null or o.action.id != "mend" or o.target_character != u["유적 파수기"] or o.slot != 1:
		err = "무력화 동료 수복 아님: %s" % main.plan_text(o)
	elif not main.plan_text(o).contains("수복 → 유적 파수기 (절단 팔)"):
		err = "수복 글자: %s" % main.plan_text(o)
	elif (u["유적 수복기"] as Character).get_intent() != "수복":
		err = "머리 위 표지: %s" % (u["유적 수복기"] as Character).get_intent()
	await _execute(main)
	if err == "" and ((u["유적 파수기"] as Character).is_incapacitated() or (u["유적 파수기"] as Character).equipment[1].durability != 2):
		err = "수복으로 무력화가 풀리지 않음"
	# 손상된 동료가 사거리 밖 → 한 칸 다가감
	u = _setup(main, [["유적 수복기", X, O], ["바위 갑각수", X, O + E * 4], ["사수", P, HexGrid.offset_to_axial(0, 8)]])
	(u["바위 갑각수"] as Character).equipment[0].durability = 1
	main._start_enemy_phase()
	o = main.turns.get_enemy_plan(u["유적 수복기"])
	if err == "" and (o == null or o.action.id != "move" or o.target != O + E):
		err = "손상된 동료에게 다가가지 않음: %s" % main.plan_text(o)
	# 손상 없음: 멀면 가장 가까운 동료 쪽으로, 곁이면 대기. 아군이 옆에 있어도 공격하지 않음
	u = _setup(main, [["유적 수복기", X, O], ["바위 갑각수", X, O + E * 3], ["사수", P, O + W]])
	o = main.turns.get_enemy_plan(u["유적 수복기"])
	if err == "" and (o == null or o.action.id != "move" or o.target != O + E):
		err = "동료 곁으로 가지 않음: %s" % main.plan_text(o)
	u = _setup(main, [["유적 수복기", X, O], ["바위 갑각수", X, O + E], ["사수", P, O + W]])
	if err == "" and (not main.turns.has_enemy_plan(u["유적 수복기"]) or main.turns.get_enemy_plan(u["유적 수복기"]) != null):
		err = "곁에 있는데 대기하지 않음"
	main.queue_free()
	return err
