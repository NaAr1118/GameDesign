extends Node
## 장비와 공격·피격 (I-004): 장비 데이터, 정보 패널, 사거리, 공격 판정·제거·밀침, 실행 순서.

const E := Vector2i(1, 0)
const W := Vector2i(-1, 0)
const NE := Vector2i(1, -1)
const SE := Vector2i(0, 1)
const O := Vector2i(5, 4)  # 맵 안쪽 기준 칸 (axial)
const TILES_W := 12
const TILES_H := 9


func _make_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	TestFixtures.classic(main)  # I-012 이전 배치 (돌격수 톱날검 등)
	return main


func _unit(main: Node2D, unit_name: String) -> Character:
	for ch in main.map.get_characters():
		if ch.display_name == unit_name:
			return ch
	return null


## 맵을 비우고 [이름, 팀, 칸] 만 둔다 → 이름 → 캐릭터.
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
	main._on_orders_changed()
	return by_name


func _execute(main: Node2D) -> void:
	main.execute_orders()
	while main.state == main.State.BUSY:
		await get_tree().process_frame


## n 페이즈 진행 (충전 행동이 효과를 낼 때까지, I-010). 페이즈마다 적 계획을 지워 적은 그 자리에 둔다.
func _execute_phases(main: Node2D, n: int) -> void:
	for k in n:
		if main.turns.is_game_over():
			return
		main.turns.clear_enemy_plans()
		await _execute(main)


func _tiles() -> Dictionary:
	var t := {}
	for r in TILES_H:
		for c in TILES_W:
			t[HexGrid.offset_to_axial(c, r)] = true
	return t


func _attack(attacker: String, origin: Vector2i, tile: Vector2i, damage: int, push := false) -> Dictionary:
	return { "attacker": attacker, "origin": origin, "tile": tile, "damage": damage, "push": push }


## AttackResolver gear 입력: 슬롯 체력 목록 (+ 슬롯별 피해 감소).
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


# --- 장비 데이터 ---------------------------------------------------------

func test_equipment_catalog_and_start_loadout() -> String:
	if Equipment.CATALOG.size() != 18:
		return "장비 종류 %d" % Equipment.CATALOG.size()
	var expected := {
		"돌격수": [11, ["도약 부츠", "황동 방패", "황동 흉갑"], 6, ["leap", "shield_bash"]],
		"사수": [7, ["증기 부츠", "증기 소총", "가죽 비행복"], 2, ["move", "shoot"]],
		"척탄수": [4, ["증기 부츠", "소이탄 투척기"], 2, ["move", "fireball"]],
		"유적 파수기": [5, ["도약 다리", "절단 팔"], 3, ["leap", "cut"]],
		"유적 수복기": [4, ["보행 다리", "수복 팔"], 2, ["move", "mend"]],
		"바위 갑각수": [9, ["다리", "집게", "바위 껍질"], 7, ["move", "pinch"]],
	}
	for n: String in expected:
		var ch := Character.create(n, Character.Team.PLAYER)
		var x: Array = expected[n]
		var names := ch.equipment.map(func(e: Equipment) -> String: return e.display_name)
		var ids := ch.actions.map(func(a: CharacterAction) -> String: return a.id)
		var err := ""
		if ch.max_hp != x[0] or ch.hp != x[0]:
			err = "%s HP %d/%d" % [n, ch.hp, ch.max_hp]
		elif names != x[1]:
			err = "%s 장비 %s" % [n, names]
		elif ch.collision_power != x[2]:
			err = "%s 충돌력 %d" % [n, ch.collision_power]
		elif ids != x[3]:
			err = "%s 행동(슬롯 순) %s" % [n, ids]
		ch.free()
		if err != "":
			return err
	return ""


func test_slots_max_four_no_duplicates() -> String:
	var ch := Character.create("테스트", Character.Team.PLAYER)
	ch.set_equipment(["sword", "sword", "bow", "staff", "boots", "iron"])
	var ids := ch.equipment.map(func(e: Equipment) -> String: return e.id)
	ch.free()
	if ids != ["sword", "bow", "staff", "boots"]:
		return "슬롯: %s" % [ids]
	return ""


func test_leather_reduces_damage_min_one() -> String:
	var archer := Character.create("사수", Character.Team.PLAYER)
	var warrior := Character.create("돌격수", Character.Team.PLAYER)
	var got := [archer.damage_from(3), archer.damage_from(1), warrior.damage_from(3)]
	archer.free()
	warrior.free()
	if got != [2, 1, 3]:
		return "피해: %s (기대 [2, 1, 3])" % [got]
	return ""


# --- 정보 패널 / 버튼 ----------------------------------------------------

func test_panel_hp_slots_and_buttons() -> String:
	var main := _make_main()
	var archer := _unit(main, "사수")
	archer.set_total_hp(4)  # 뒤 슬롯부터: 가죽 비행복 3 → 0 (파괴)
	main.select_character(archer)
	var panel: ActionPanel = main.panel
	var status: StatusPanel = main.status_panel
	var slots := status.get_slot_texts()
	var err := ""
	if not status.get_info_text().contains("HP 4/7"):
		err = "HP 줄 없음: %s" % status.get_info_text()
	elif slots.size() != 4 or not slots[3].contains("—"):
		err = "슬롯 4줄/빈 칸: %s" % [slots]
	elif not slots[2].contains("가죽 비행복 — 파괴") or not status.get_slot_tooltip(2).contains("피해 -1"):
		err = "파괴된 지속 장비 / 툴팁: %s / %s" % [slots[2], status.get_slot_tooltip(2)]
	elif not slots[0].contains("증기 부츠 — 이동  2/2") or not slots[1].contains("증기 소총 — 사격  2/2"):
		err = "슬롯 장비 체력: %s" % [slots]
	else:
		var buttons := panel.get_node("%ActionButtons").get_children().map(func(n: Node) -> String: return n.name)
		if buttons != ["Action_move", "Action_shoot"]:
			err = "버튼 순서: %s" % [buttons]
	main.queue_free()
	return err


func test_no_boots_no_move_button() -> String:
	var main := _make_main()
	var mage := _unit(main, "척탄수")
	mage.set_equipment(["staff"])
	main.select_character(mage)
	var err := ""
	if main.panel.get_action_button("move") != null:
		err = "증기 부츠 없는데 이동 버튼 있음"
	elif main.panel.get_action_button("fireball") == null:
		err = "소이탄 버튼 없음"
	mage.set_equipment([])
	main.select_character(mage)
	if err == "" and main.panel.get_node("%ActionButtons").get_children().any(
			func(n: Node) -> bool: return n is Button):
		err = "장비 0개인데 행동 버튼 있음"
	main.queue_free()
	return err


func test_iron_armor_in_collision() -> String:
	# 돌격수(5+황동 흉갑1=6) 가 도착(+2=8)해 바위 갑각수(6+1=7)를 이김 — 황동 흉갑이 없으면 7 대 7 로 원래 캐릭터(바위 갑각수) 승
	var main := _make_main()
	var u := _setup(main, [["돌격수", Character.Team.PLAYER, O + W], ["바위 갑각수", Character.Team.ENEMY, O]])
	var warrior: Character = u["돌격수"]
	var orders: Array[Order] = [Order.new(warrior, warrior.get_action("move"), O)]
	var r := TurnManager.compute_collisions(main.map, orders)
	var err := ""
	if r.positions[warrior] != O:
		err = "황동 흉갑 반영 돌격수가 이기지 못함"
	warrior.set_equipment(["boots"])
	r = TurnManager.compute_collisions(main.map, orders)
	if err == "" and r.positions[warrior] == O:
		err = "황동 흉갑 없는 돌격수가 이김 (보너스가 반영 안 됨?)"
	main.queue_free()
	return err


func test_skill_ranges_red_highlight() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", Character.Team.PLAYER, O], ["사수", Character.Team.PLAYER, O + W * 3],
			["척탄수", Character.Team.PLAYER, O + SE * 3], ["유적 파수기", Character.Team.ENEMY, O + NE * 3],
			["바위 갑각수", Character.Team.ENEMY, O + E]])
	# I-006: 베기·황동 방패·사격은 오브젝트 지정형 → 사거리 안 '캐릭터가 있는 칸'만. 소이탄는 타일 지정형 → 모든 칸
	var cases := [["돌격수", "slash", 1, 1], ["돌격수", "shield_bash", 1, 1], ["사수", "shoot", 2, 3],
			["척탄수", "fireball", 1, 2]]
	var err := ""
	for c: Array in cases:
		var ch: Character = u[c[0]]
		main.select_character(ch)
		main.begin_action(ch.get_action(c[1]))
		var tiles: Array[Vector2i] = main.map.get_highlights()
		var bad := tiles.filter(func(h: Vector2i) -> bool:
			var d := HexGrid.distance(ch.tile, h)
			return d < c[2] or d > c[3])
		var expected := 0
		var object: bool = (ch.get_action(c[1]) as AttackAction).is_object()
		for h in main.map.get_tiles():
			var d := HexGrid.distance(ch.tile, h)
			if d >= c[2] and d <= c[3] and (not object or main.map.get_character_at(h) != null):
				expected += 1
		if not bad.is_empty() or tiles.size() != expected:
			err = "%s 사거리: %d칸 (기대 %d), 범위 밖 %s" % [c[1], tiles.size(), expected, bad]
		elif not main.map.is_attack_highlight():
			err = "%s 하이라이트가 빨간색(공격)이 아님" % c[1]
		main.cancel_targeting()
		if err != "":
			break
	if err == "":
		main.select_character(u["돌격수"])
		main.begin_action(u["돌격수"].get_action("move"))
		if main.map.is_attack_highlight():
			err = "이동 하이라이트가 빨간색"
	main.queue_free()
	return err


# --- 판정 (순수 계산) -----------------------------------------------------

func test_resolver_damage_sum_and_miss() -> String:
	var pos := { "사수": O, "돌격수": O + W, "척탄수": O + E * 2 }
	# 사수 장비 [증기 부츠 2, 증기 소총 2, 가죽 3(-1)]: (3-1) + (2-1) = 3 → 7-3 = 4 (가죽은 체력 3이라 첫 공격에 안 부서짐)
	# 세 번째는 빈 칸 → 빗나감. 여러 시드에서 합은 항상 같음
	for s in 20:
		var r := AttackResolver.resolve(pos,
				[_attack("돌격수", O + W, O, 3), _attack("척탄수", O + E * 2, O, 2), _attack("돌격수", O + W, O + NE * 2, 3)],
				{ "사수": _g([2, 2, 3], [0, 0, 1]), "돌격수": _g([2]), "척탄수": _g([2]) }, s)
		if _sum(r.gear.get("사수", [])) != 4:
			return "시드 %d 합산 HP %s" % [s, r.gear]
		if r.hits.filter(func(h: Dictionary) -> bool: return h.target == null).size() != 1:
			return "빈 칸 공격이 빗나감이 아님: %s" % [r.hits]
	return ""


func test_resolver_kill_cancel_and_push_order() -> String:
	var pos := { "유적 파수기": O, "바위 갑각수": O + E * 2, "돌격수": O + W, "사수": O + E }
	var attacks := [
		_attack("척탄수", O, O, 9),            # 공격자가 이미 제거됨 → 취소
		_attack("돌격수", O + W, O, 3),           # 유적 파수기 장비 [1, 2] → 전부 파괴 → 무력화 (제거 아님)
		_attack("사수", O + E, O + E * 2, 1, true),  # 바위 갑각수 밀침 (E 방향)
	]
	var r := AttackResolver.resolve(pos, attacks, { "유적 파수기": _g([1, 2]), "바위 갑각수": _g([2, 3, 4]),
			"돌격수": _g([2]), "사수": _g([2]) }, 7)
	if r.hits.size() != 2:
		return "제거된 공격자의 공격이 취소되지 않음: %d" % r.hits.size()
	if r.disabled != ["유적 파수기"] or r.gear["유적 파수기"] != [0, 0]:
		return "무력화: %s %s" % [r.disabled, r.gear]
	if (r.hits[0].broken as Array).size() != 2:
		return "파괴 목록: %s" % [r.hits[0]]
	if r.pushes != [["바위 갑각수", 0]]:
		return "밀침: %s" % [r.pushes]
	return ""


func test_push_chain_uses_collision_procedure() -> String:
	# 방패 밀치기(E): 유적 파수기 → 앞 칸 사수(2) 보다 강함(3) → 사수가 연쇄로 밀려남
	var pos := { "유적 파수기": O, "사수": O + E }
	var power := { "유적 파수기": 3, "사수": 2 }
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var r := CollisionResolver.resolve_pushes(pos, {}, [["유적 파수기", 0]], power, _tiles(), rng)
	if r.positions["유적 파수기"] != O + E or r.positions["사수"] != O + E * 2:
		return "연쇄 밀림: %s" % r.positions
	# 빈 칸이면 1칸만
	r = CollisionResolver.resolve_pushes({ "유적 파수기": O }, {}, [["유적 파수기", 3]], { "유적 파수기": 3 }, _tiles(), rng)
	if r.positions["유적 파수기"] != O + W:
		return "빈 칸 밀림: %s" % r.positions
	return ""


# --- 게임 연결 -------------------------------------------------------------

func test_attack_order_preview_and_texts() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", Character.Team.PLAYER, O], ["유적 파수기", Character.Team.ENEMY, O + E]])
	var warrior: Character = u["돌격수"]
	main.select_character(warrior)
	main.begin_action(warrior.get_action("slash"))
	main.choose_target(O + E)
	var err := ""
	var off := HexGrid.axial_to_offset(O + E)
	if main.map.get_attack_lines() != [[O, O + E, "object", 0]]:
		err = "공격 선: %s" % [main.map.get_attack_lines()]
	elif not main.map.get_order_arrows().is_empty() or not main.map.get_collision_warnings().is_empty():
		err = "공격 명령에 이동 화살표/`!` 가 생김"
	main.select_character(warrior)
	var ol: Label = main.panel.get_order_label()
	if err == "" and (ol == null or ol.text != "접수된 명령: 베기 → 유적 파수기"):
		err = "패널 접수 명령: %s" % (ol.text if ol else "없음")
	main.deselect()
	main._on_hovered_tile_changed(O + E, true)
	if err == "" and not main.info_label.text.contains("· HP 5/5"):
		err = "호버 HP: %s" % main.info_label.text
	main.queue_free()
	return err


func test_friendly_fire_hint() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", Character.Team.PLAYER, O], ["사수", Character.Team.PLAYER, O + E],
			["유적 파수기", Character.Team.ENEMY, O + W]])
	main.select_character(u["돌격수"])
	main.begin_action(u["돌격수"].get_action("slash"))
	main._on_hovered_tile_changed(O + E, true)
	var err := ""
	if not main.hint_label.text.contains(main.FRIENDLY_FIRE_HINT):
		err = "아군 칸 안내 없음: %s" % main.hint_label.text
	main._on_hovered_tile_changed(O + W, true)
	if err == "" and main.hint_label.text.contains(main.FRIENDLY_FIRE_HINT):
		err = "적 칸에도 아군 안내"
	main.queue_free()
	return err


func test_attack_after_move_hits_tile_occupant() -> String:
	# 타일 지정형(소이탄): 척탄수가 빈 칸 X 를 지정, 같은 턴에 아군 사수가 X 로 이동
	# → 이동·충돌 후 판정이라 사수가 맞음 (아군 공격, 가죽 비행복 -1 → 1). 다른 소이탄는 빈 범위 → 빗나감
	var main := _make_main()
	var x := O + E * 2
	var far := O + SE * 3
	var u := _setup(main, [["척탄수", Character.Team.PLAYER, O], ["사수", Character.Team.PLAYER, x + NE],
			["척탄수2", Character.Team.PLAYER, far, ["staff"]], ["유적 파수기", Character.Team.ENEMY, O + NE * 3 + E * 3]])
	var turns: TurnManager = main.turns
	turns.set_order(Order.new(u["척탄수"], u["척탄수"].get_action("fireball"), x))
	turns.set_order(Order.new(u["사수"], u["사수"].get_action("move"), x))
	turns.set_order(Order.new(u["척탄수2"], u["척탄수2"].get_action("fireball"), far + E * 2))
	await _execute_phases(main, 3)  # 소이탄 3페이즈
	var err := ""
	var hits: Array = turns.last_attack.attack.hits
	if u["사수"].hp != 7 - 3:
		err = "이동해 온 아군 사수가 맞지 않음: HP %d" % u["사수"].hp
	elif not hits.any(func(h: Dictionary) -> bool: return h.target == null):
		err = "빈 칸 공격이 빗나감이 아님"
	elif turns.turn != 1 or turns.phase != 4:
		err = "페이즈가 넘어가지 않음: 턴 %d 페이즈 %d" % [turns.turn, turns.phase]
	main.queue_free()
	return err


func test_all_broken_incapacitated_and_victory() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", Character.Team.PLAYER, O], ["사수", Character.Team.PLAYER, O + W * 3],
			["유적 파수기", Character.Team.ENEMY, O + E]])
	u["유적 파수기"].set_total_hp(3)
	var turns: TurnManager = main.turns
	turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("slash"), O + E, u["유적 파수기"]))
	await _execute_phases(main, 2)  # 베기 2페이즈
	var err := ""
	if not main.map.get_characters().has(u["유적 파수기"]):
		err = "무력화된 유적 파수기이 제거됨 (필드에 남아야 함)"
	elif not u["유적 파수기"].is_incapacitated() or u["유적 파수기"].get_status_text() != "무력화 9":
		err = "무력화 표시: %s" % u["유적 파수기"].get_status_text()
	elif turns.outcome != TurnManager.Outcome.VICTORY:
		err = "무력화가 승패 판정에 반영되지 않음: %s" % TurnManager.Outcome.keys()[turns.outcome]
	main.queue_free()
	return err


func test_shield_bash_pushes_one_tile() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", Character.Team.PLAYER, O], ["바위 갑각수", Character.Team.ENEMY, O + E],
			["유적 파수기", Character.Team.ENEMY, O + SE * 3]])
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("shield_bash"), O + E, u["바위 갑각수"]))
	await _execute(main)
	var err := ""
	if u["바위 갑각수"].tile != O + E * 2:
		err = "방패 밀치기 후 바위 갑각수 위치 %s (기대 %s)" % [u["바위 갑각수"].tile, O + E * 2]
	elif u["바위 갑각수"].hp != 8:
		err = "황동 방패 피해: HP %d" % u["바위 갑각수"].hp
	elif u["바위 갑각수"].position != main.map.tile_to_local(O + E * 2):
		err = "화면 위치가 칸과 다름"
	main.queue_free()
	return err


func test_pushed_attacker_still_hits_target_tile() -> String:
	# 척탄수(2)가 칸 T 를 소이탄로 노림. 같은 턴에 돌격수가 척탄수 칸으로 이동해 척탄수를 밀어냄
	# → 척탄수는 밀려나도 원래 지정한 칸 T 를 공격
	var main := _make_main()
	var t := O + E * 2
	var u := _setup(main, [["척탄수", Character.Team.PLAYER, O], ["돌격수", Character.Team.PLAYER, O + W],
			["유적 파수기", Character.Team.ENEMY, t], ["바위 갑각수", Character.Team.ENEMY, O + SE * 3]])
	var turns: TurnManager = main.turns
	turns.set_order(Order.new(u["척탄수"], u["척탄수"].get_action("fireball"), t))
	turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("move"), O))
	await _execute_phases(main, 3)  # 소이탄 3페이즈
	var err := ""
	if u["척탄수"].tile == O:
		err = "척탄수가 밀리지 않음 (시나리오 오류)"
	elif u["유적 파수기"].hp != 1:
		err = "밀린 공격자의 공격이 지정 칸에 맞지 않음: 유적 파수기 HP %d" % u["유적 파수기"].hp
	main.queue_free()
	return err
