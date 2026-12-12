extends Node
## 장비 체력 · 무력화 (I-007): 장비별 체력, 무작위 피해 분배(시드), 파괴 즉시 효과, 무력화·3턴 제거, 승패.

const E := Vector2i(1, 0)
const W := Vector2i(-1, 0)
const NE := Vector2i(1, -1)
const O := Vector2i(5, 4)
const P := Character.Team.PLAYER
const X := Character.Team.ENEMY


func _make_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	TestFixtures.classic(main)  # I-012 이전 배치 (돌격수 톱날검 등)
	return main


## 맵을 비우고 [이름, 팀, 칸, (장비)] 만 둔다. 적 계획은 지운다.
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
	main.turns.clear_enemy_plans()
	return by_name


func _execute(main: Node2D) -> void:
	main.execute_orders()
	while main.state == main.State.BUSY:
		await get_tree().process_frame


## n 페이즈 진행 (I-010). 페이즈마다 적 계획을 지워 적은 그 자리에 둔다.
func _execute_phases(main: Node2D, n: int) -> void:
	for k in n:
		if main.turns.is_game_over():
			return
		main.turns.clear_enemy_plans()
		await _execute(main)


func _g(durs: Array, reds: Array = []) -> Array:
	var list: Array = []
	for i in durs.size():
		list.append({ "id": "boots", "dur": durs[i], "red": reds[i] if i < reds.size() else 0 })
	return list


func _sum(a: Array) -> int:
	var t := 0
	for v: int in a:
		t += v
	return t


func _far(col: int, row: int) -> Vector2i:
	return HexGrid.offset_to_axial(col, row)


# --- 장비 체력 -------------------------------------------------------------

func test_equipment_durability_table_and_hp_sum() -> String:
	var expect := { "boots": 2, "sword": 3, "shield": 4, "bow": 2, "staff": 2, "leather": 3, "iron": 4 }
	for id: String in expect:
		var e := Equipment.make(id)
		if e.max_durability != expect[id] or e.durability != expect[id]:
			return "%s 체력 %d/%d" % [id, e.durability, e.max_durability]
	var ch := Character.create("돌격수", P)
	ch.equipment[0].durability = 0  # 도약 부츠 파괴 (I-012 돌격수: 도약 부츠 3·황동 방패 4·황동 흉갑 4)
	var err := ""
	if ch.hp != 8 or ch.max_hp != 11 or ch.hp_text() != "HP 8/11":
		err = "HP 합: %s" % ch.hp_text()
	ch.free()
	return err


# --- 피해 분배 (순수 계산) ---------------------------------------------------

func test_random_distribution_and_overflow() -> String:
	# 장비 [1, 1, 5] 에 피해 3: 합은 항상 3 감소. 1짜리가 먼저 뽑히면 넘친 피해가 다른 장비로 이어짐
	var pos := { "공": O + W, "맞": O }
	var atk := { "attacker": "공", "origin": O + W, "tile": O, "damage": 3, "push": false,
			"kind": "object", "target": "맞", "area": 0 }
	var first := {}
	var overflowed := false
	for s in 40:
		var r := AttackResolver.resolve(pos, [atk], { "공": _g([2]), "맞": _g([1, 1, 5]) }, s)
		var d: Array = r.gear["맞"]
		if _sum(d) != 4:
			return "시드 %d: 합 %s" % [s, d]
		var changed := 0
		for i in 3:
			if d[i] != [1, 1, 5][i]:
				changed += 1
				first[i] = true
		overflowed = overflowed or changed >= 2
	if first.size() != 3:
		return "무작위로 모든 장비가 뽑히지 않음: %s" % first
	if not overflowed:
		return "넘치는 피해가 다른 장비로 이어지지 않음"
	# 남은 장비가 없으면 넘친 피해는 소멸, 무력화
	var r := AttackResolver.resolve(pos, [atk], { "공": _g([2]), "맞": _g([1, 0]) }, 1)
	if r.gear["맞"] != [0, 0] or r.disabled != ["맞"] or r.hits[0].broken.size() != 1:
		return "전부 파괴: %s %s" % [r.gear, r.hits]
	return ""


func test_same_seed_same_result_and_url_seed() -> String:
	var pos := { "공": O + W, "맞": O, "공2": O + NE }
	var atks := [
		{ "attacker": "공", "origin": O + W, "tile": O, "damage": 2, "kind": "object", "target": "맞" },
		{ "attacker": "공2", "origin": O + NE, "tile": O, "damage": 3, "kind": "object", "target": "맞" }]
	var gear := { "공": _g([2]), "공2": _g([2]), "맞": _g([2, 3, 4, 3], [0, 0, 0, 1]) }
	for s in 10:
		var a := AttackResolver.resolve(pos, atks, gear, s * 7919)
		var b := AttackResolver.resolve(pos, atks, gear, s * 7919)
		if a.gear != b.gear or a.hits != b.hits:
			return "같은 시드인데 결과가 다름: %s / %s" % [a.gear, b.gear]
	var main_script: GDScript = load("res://scripts/main.gd")
	var parsed := [main_script.parse_seed("?seed=42"), main_script.parse_seed("?perf&seed=7"),
			main_script.parse_seed(""), main_script.parse_seed("?seeds=3")]
	if parsed != [42, 7, -1, -1]:
		return "주소 시드: %s" % [parsed]
	var t := TurnManager.new()
	t.set_seed(5)
	var x := t.rng.randi()
	t.set_seed(5)
	var y := t.rng.randi()
	t.free()
	if x != y:
		return "set_seed 로 난수가 고정되지 않음"
	return ""


func test_leather_reduction_only_while_alive() -> String:
	var pos := { "공": O + W, "사수": O }
	var atk := { "attacker": "공", "origin": O + W, "tile": O, "damage": 3, "kind": "object", "target": "사수" }
	var alive := AttackResolver.resolve(pos, [atk], { "공": _g([2]), "사수": _g([2, 2, 3], [0, 0, 1]) }, 1)
	var broken := AttackResolver.resolve(pos, [atk], { "공": _g([2]), "사수": _g([2, 2, 0], [0, 0, 1]) }, 1)
	if alive.hits[0].amount != 2 or broken.hits[0].amount != 3:
		return "가죽 감소: 살아 있음 %d / 파괴 %d" % [alive.hits[0].amount, broken.hits[0].amount]
	return ""


# --- 파괴 즉시 효과 --------------------------------------------------------

func test_broken_equipment_disables_action_and_passive() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O], ["돌격수", P, O + W * 3], ["유적 파수기", X, O + E * 2]])
	var archer: Character = u["사수"]
	archer.equipment[1].durability = 0  # 증기 소총 파괴
	archer.equipment[2].durability = 0  # 가죽 비행복 파괴
	archer.refresh_state()
	main.select_character(archer)
	var b: Button = main.panel.get_action_button("shoot")
	var err := ""
	if b == null or not b.disabled or b.tooltip_text != "장비 파괴됨":
		err = "파괴된 증기 소총 버튼: %s" % ("없음" if b == null else "%s %s" % [b.disabled, b.tooltip_text])
	elif not main.status_panel.get_slot_texts()[1].contains("증기 소총 — 파괴"):
		err = "슬롯 파괴 표시: %s" % [main.status_panel.get_slot_texts()]
	elif archer.damage_reduction() != 0:
		err = "파괴된 가죽 비행복 감소가 남음"
	main.begin_action(archer.get_action("shoot"))
	if err == "" and main.state == main.State.TARGETING:
		err = "파괴된 장비의 행동으로 대상 지정 시작"
	var warrior: Character = u["돌격수"]
	warrior.equipment[3].durability = 0  # 황동 흉갑 파괴
	warrior.refresh_state()
	if err == "" and warrior.collision_power != 5:
		err = "황동 흉갑 파괴 후 충돌력 %d" % warrior.collision_power
	# 적 AI: 검이 파괴된 유적 파수기은 옆 아군을 베지 않음 (증기 부츠로 이동 또는 대기)
	u = _setup(main, [["유적 파수기", X, O, ["boots", "sword"]], ["사수", P, O + E], ["돌격수", P, O + W * 4]])
	u["유적 파수기"].equipment[1].durability = 0
	u["유적 파수기"].refresh_state()
	main._start_enemy_phase()
	var plan: Order = main.turns.get_enemy_plan(u["유적 파수기"])
	if err == "" and plan != null and plan.action.id == "slash":
		err = "검이 파괴됐는데 베기 계획"
	main.queue_free()
	return err


func test_iron_broken_same_turn_lowers_push_power() -> String:
	# 방패 밀치기 대상 T(기본 3 + 황동 흉갑 1 = 4, 살아 있는 장비는 황동 흉갑 체력 1뿐) → 황동 흉갑 파괴 → 같은 턴 밀침은 3
	# 뒤 칸 유적 파수기(3): 황동 흉갑이 살아 있으면 4 > 3 으로 밀어내지만, 3 대 3 이면 원래 캐릭터(유적 파수기)가 이김
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O + W], ["대상", X, O, ["boots", "iron"]], ["유적 파수기", X, O + E, ["boots", "sword"]]])
	var t: Character = u["대상"]
	t.equipment[0].durability = 0
	t.equipment[1].durability = 1
	t.refresh_state()
	var err := ""
	if t.collision_power != 4:
		err = "시나리오: 대상 충돌력 %d" % t.collision_power
	var atk := TurnManager.attack_orders([Order.new(u["돌격수"], u["돌격수"].get_action("shield_bash"), O, t)] as Array[Order])
	var r := TurnManager.compute_attacks(main.map, atk, {}, 3)
	if err == "" and r.push.positions[u["유적 파수기"]] != O + E:
		err = "황동 흉갑 파괴 후에도 유적 파수기을 밀어냄 (밀침 충돌력이 파괴 전 기준)"
	elif err == "" and r.attack.disabled != [t]:
		err = "황동 흉갑만 남은 대상이 무력화되지 않음: %s" % [r.attack.disabled]
	main.queue_free()
	return err


# --- 무력화 ----------------------------------------------------------------

func test_incapacitated_state_display_and_no_command() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O], ["돌격수", P, O + W * 3], ["유적 파수기", X, O + E]])
	var archer: Character = u["사수"]
	archer.set_total_hp(0)
	var err := ""
	if not archer.is_incapacitated() or archer.get_status_text() != "무력화 9" or archer.incap_left != 9:
		err = "무력화 표지: '%s'" % archer.get_status_text()
	main.select_character(archer)
	var buttons: Array = main.panel.get_node("%ActionButtons").get_children().filter(
			func(n: Node) -> bool: return n is Button)
	if err == "" and not buttons.is_empty():
		err = "무력화인데 행동 버튼 있음"
	elif err == "" and not main.panel.get_node("%ActionButtons").get_children().any(
			func(n: Node) -> bool: return n is Label and n.text == "무력화됨 — 9페이즈 안에 수리하지 않으면 제거"):
		err = "무력화 안내 없음"
	# 오브젝트 지정 대상에서 제외 (I-006)
	main.select_character(u["돌격수"])
	main.begin_action(u["돌격수"].get_action("move"))
	main.cancel_targeting()
	var slash := (u["유적 파수기"] as Character).get_action("slash") as AttackAction
	if err == "" and slash.get_target_tiles(main.map, u["유적 파수기"]).has(O):
		err = "무력화 캐릭터가 오브젝트 대상에 포함"
	# 승패 판정에서 빠짐: 행동 가능한 아군 = 돌격수 1명
	if err == "" and TurnManager.judge(main.map.get_characters()) != TurnManager.Outcome.NONE:
		err = "판정 시나리오 오류"
	(u["돌격수"] as Character).set_total_hp(0)
	if err == "" and TurnManager.judge(main.map.get_characters()) != TurnManager.Outcome.DEFEAT:
		err = "행동 가능한 아군 0명인데 패배 아님"
	(u["유적 파수기"] as Character).set_total_hp(0)
	if err == "" and TurnManager.judge(main.map.get_characters()) != TurnManager.Outcome.DRAW:
		err = "양쪽 0명인데 무승부 아님"
	main.queue_free()
	return err


func test_incapacitated_is_obstacle_and_takes_no_damage() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O + W], ["잔해", X, O, ["boots", "iron"]], ["사수", P, O + W * 4],
			["유적 파수기", X, _far(11, 0), ["boots", "sword"]]])
	var wreck: Character = u["잔해"]
	wreck.set_total_hp(0)
	var err := ""
	if wreck.collision_power != 3:
		err = "무력화 충돌력 %d (기본만이어야 함)" % wreck.collision_power
	# 공격해도 피해 없음 → 빗나감
	var pos := { "돌격수": O + W, "잔해": O }
	var atk := { "attacker": "돌격수", "origin": O + W, "tile": O, "damage": 3, "kind": "tile", "area": 0 }
	var r := AttackResolver.resolve(pos, [atk], { "돌격수": _g([2]), "잔해": _g([0, 0]) }, 1)
	if err == "" and (r.hits[0].target != null or not r.gear.is_empty()):
		err = "무력화 캐릭터가 맞음: %s" % [r.hits]
	# 돌격수가 잔해 칸으로 이동 → 충돌로 밀어냄
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("move"), O))
	await _execute(main)
	if err == "" and (u["돌격수"].tile != O or wreck.tile == O):
		err = "무력화 캐릭터를 밀어내지 못함: 돌격수 %s 잔해 %s" % [u["돌격수"].tile, wreck.tile]
	main.queue_free()
	return err


func test_incapacitated_removed_after_nine_phases() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, _far(0, 8)], ["사수", P, _far(1, 8)], ["유적 파수기", X, _far(11, 0), ["boots", "sword"]]])
	var archer: Character = u["사수"]
	archer.set_total_hp(0)
	var seen: Array = []
	for i in 9:
		main.turns.clear_enemy_plans()
		await _execute(main)
		seen.append(archer.get_status_text() if is_instance_valid(archer) and main.map.get_characters().has(archer) else "제거")
	var err := ""
	if seen != ["무력화 8", "무력화 7", "무력화 6", "무력화 5", "무력화 4", "무력화 3", "무력화 2", "무력화 1", "제거"]:
		err = "카운트·제거: %s" % [seen]
	elif main.turns.is_game_over():
		err = "무력화 제거로 승부가 남 (돌격수가 남아 있음)"
	main.queue_free()
	return err


func test_enemy_ai_ignores_incapacitated_allies() -> String:
	var main := _make_main()
	var u := _setup(main, [["유적 파수기", X, O, ["boots", "sword"]], ["사수", P, O + E], ["돌격수", P, O + W * 3]])
	(u["사수"] as Character).set_total_hp(0)
	main._start_enemy_phase()
	var plan: Order = main.turns.get_enemy_plan(u["유적 파수기"])
	var err := ""
	if plan == null or plan.action.id != "move" or plan.target != O + W:
		err = "무력화 사수 대신 돌격수에게 다가가야 함: %s" % main.plan_text(plan)
	# 무력화된 적은 계획 없음
	(u["유적 파수기"] as Character).set_total_hp(0)
	main._start_enemy_phase()
	if err == "" and main.turns.has_enemy_plan(u["유적 파수기"]):
		err = "무력화된 적에게 계획이 있음"
	main.queue_free()
	return err


func test_execute_breaks_text_and_hp_bar() -> String:
	# 실제 실행: 피해 후 장비 체력이 캐릭터에 반영 (HP 합 감소), 마지막 결과의 파괴 목록이 슬롯 이름
	var main := _make_main()
	main.turns.set_seed(11)
	var u := _setup(main, [["돌격수", P, O], ["유적 파수기", X, O + E, ["boots", "sword"]], ["사수", P, _far(0, 8)]])
	# 베기 2페이즈, 피해 4 → HP 5 → 1
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("slash"), O + E, u["유적 파수기"]))
	await _execute_phases(main, 2)
	var err := ""
	var hit: Dictionary = main.turns.last_attack.attack.hits[0]
	if u["유적 파수기"].hp != 1:
		err = "피해 반영: HP %d" % u["유적 파수기"].hp
	elif (hit.broken as Array).is_empty() or not (hit.broken[0] in ["boots", "sword"]):
		err = "파괴 목록: %s" % [hit.broken]
	main.queue_free()
	return err
