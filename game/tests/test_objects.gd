extends GameTest
## 오브젝트 · 구조물 · 암초 (I-013): 암초 배치(`?reef=`)·호버·패널, 고정(밀리지 않음)·충돌 피해 2,
## 밀림 연쇄 중 두 번 부딪힘, 방패 밀치기, 공격으로 파괴, 풍화 소멸, 무력화 캐릭터 면제, 적 AI 무시, 승패 제외.


func _reef(main: Node2D, hex: Vector2i) -> Structure:
	var s: Structure = main.place_structure("reef", hex)
	main._on_orders_changed()
	return s


func test_reef_url_hover_and_panel() -> String:
	var hexes: Array[Vector2i] = main_script().parse_reefs("?seed=3&reef=5,4;6,2")
	if hexes != [HexGrid.offset_to_axial(5, 4), HexGrid.offset_to_axial(6, 2)]:
		return "reef 주소 해석: %s" % [hexes]
	var main := _make_main()
	var u := _setup(main, [["사수", P, O + W * 3]])
	var reef := _reef(main, O)
	var err := ""
	if reef == null or main.map.get_character_at(O) != reef or reef.team != Character.Team.NEUTRAL:
		err = "암초 배치"
	elif reef.hp != 5 or not reef.is_fixed() or reef.crash_damage() != 2:
		err = "암초 수치: 몸체 %d 고정 %s 충돌 피해 %d" % [reef.hp, reef.is_fixed(), reef.crash_damage()]
	elif main.place_structure("reef", u["사수"].tile) != null:
		err = "캐릭터가 있는 칸에 암초가 놓임"
	if err == "":
		reef.set_durability([4])
		main._on_hovered_tile_changed(O, true)
		if not main.info_label.text.contains("· 암초 (구조물) · 몸체 4/5 · 고정 · 충돌 피해 2 · 풍화"):
			err = "호버: %s" % main.info_label.text
	if err == "":
		main.select_character(reef)
		await _wait(0.4)
		if main.state != main.State.SELECTED or main.camera.zoom != Vector2.ONE:
			err = "선택: 상태 %s 확대 %s" % [main.state, main.camera.zoom]
		elif main.panel.is_open or not main.status_panel.is_open:
			err = "구조물 선택은 정보 패널만 (조작 패널 %s)" % main.panel.is_open
		elif not main.status_panel.get_info_text().contains("고정 · 충돌 피해 2") \
				or main.status_panel.get_role_text() != "구조물":
			err = "패널: %s / %s" % [main.status_panel.get_info_text(), main.status_panel.get_role_text()]
		elif not main.status_panel.get_slot_texts()[0].contains("몸체") \
				or main.status_panel.get_node("Margin/VBox/GearTitle").text != "부위":
			err = "부위 목록: %s" % [main.status_panel.get_slot_texts()]
	main.queue_free()
	return err


func main_script() -> GDScript:
	return load("res://scripts/main.gd")


func test_moving_into_reef_pushes_back_with_damage() -> String:
	var main := _make_main()
	var u := _setup(main, [["척탄수", P, O]])
	var reef := _reef(main, O + E)
	main.turns.set_order(Order.new(u["척탄수"], u["척탄수"].get_action("move"), O + E))
	if not main.map.get_collision_warnings().has(O + E):
		main.queue_free()
		return "암초 칸 이동에 충돌 예상 `!` 없음"
	await _execute(main)
	var err := ""
	if reef.tile != O + E or not is_instance_valid(reef) or reef.hp != 4:  # 풍화 −1
		err = "암초가 움직이거나 다침: %s HP %d" % [reef.tile, reef.hp]
	elif u["척탄수"].tile != O:
		err = "척탄수가 밀려나지 않음: %s" % u["척탄수"].tile
	elif u["척탄수"].hp != 2:
		err = "충돌 피해 2: HP %d (기대 2)" % u["척탄수"].hp
	main.queue_free()
	return err


func test_two_bumps_in_one_chain_two_damages() -> String:
	# 돌격수(b)가 a 칸에 도착 → a 가 동쪽 암초에 막힘(1) → 양옆 암초 중 하나에 막힘(2) → 빈 칸으로 비켜남
	var start := { "b": O + W, "a": O, "r1": O + E, "r2": O + NE, "r3": O + SE }
	var power := { "b": 5, "a": 2, "r1": 9, "r2": 9, "r3": 9 }  # 암초 충돌력 9 (I-017 새 고정 규칙)
	var tiles := {}
	for c in 12:
		for r in 9:
			tiles[HexGrid.offset_to_axial(c, r)] = true
	var fx := { "fixed": { "r1": true, "r2": true, "r3": true }, "crash": { "r1": 2, "r2": 2, "r3": 2 } }
	for s in 6:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var res := CollisionResolver.resolve(start, { "b": O }, power, tiles, rng, fx)
		var on_a: Array = res.crash.filter(func(c: Dictionary) -> bool: return c.target == "a")
		if on_a.size() != 2 or on_a.any(func(c: Dictionary) -> bool: return c.amount != 2):
			return "시드 %d: a 충돌 피해 %s (기대 2회)" % [s, on_a]
		for k in ["r1", "r2", "r3"]:
			if res.positions[k] != start[k]:
				return "고정 암초 %s 가 밀림" % k
		if res.positions["a"] in [O, O + E, O + NE, O + SE]:
			return "a 가 빈 칸으로 비켜나지 않음: %s" % res.positions["a"]
	# 게임에서도 피해가 두 번 들어감 (가죽 비행복 없음: 8 → 4)
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O + W, ["boots", "shield", "iron"]], ["척탄수", P, O, ["boots", "staff", "shield"]]])
	for h in [O + E, O + NE, O + SE]:
		_reef(main, h)
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("move"), O))  # 일반 이동 (도약은 밀림 방향 무작위, I-018)
	await _execute(main)
	var err := ""
	if u["척탄수"].hp != 4:
		err = "두 번 충돌 피해: HP %d (기대 4)" % u["척탄수"].hp
	main.queue_free()
	return err


func test_shield_bash_into_reef_and_on_reef() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O], ["척탄수", P, O + E, ["boots", "staff", "shield"]],
			["유적 파수기", X, O + SE * 3]])
	var reef := _reef(main, O + E * 2)
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("shield_bash"), O + E, u["척탄수"]))
	await _execute(main)
	var err := ""
	if u["척탄수"].hp != 4:
		err = "밀치기 1 + 이긴 밀치기 1 + 암초 충돌 2: HP %d (기대 4)" % u["척탄수"].hp
	elif reef.tile != O + E * 2 or reef.hp != 4:  # 풍화 −1
		err = "암초 위치·체력 %s %d" % [reef.tile, reef.hp]
	if err == "":
		# 암초를 밀치기 (새 밀치기, I-017): 돌격수 6+2 < 암초 9 → 짐. 암초는 밀치기 피해 1, 돌격수는 암초 충돌 피해 2
		var w: Character = u["돌격수"]
		var w_hp := w.hp
		main.map.place_character(w, O + E * 3)
		main._on_orders_changed()
		main.turns.set_order(Order.new(w, w.get_action("shield_bash"), reef.tile, reef))
		await _execute(main)
		if reef.tile != O + E * 2 or reef.hp != 2:
			err = "암초 밀치기: 위치 %s 몸체 %d (기대 그대로, 4 − 밀치기 1 − 풍화 1 = 2)" % [reef.tile, reef.hp]
		elif w.hp != w_hp - 2 or w.tile != O + E * 3:
			err = "암초 밀치기 공격자: HP %d (기대 %d) 칸 %s" % [w.hp, w_hp - 2, w.tile]
	main.queue_free()
	return err


func test_reef_destroyed_by_attack() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O], ["유적 파수기", X, O + SE * 3]])
	var reef := _reef(main, O + E)
	reef.set_durability([1])
	var tiles: Array[Vector2i] = u["돌격수"].get_action("shield_bash").get_target_tiles(main.map, u["돌격수"])
	if not O + E in tiles:
		main.queue_free()
		return "오브젝트 지정형 대상에 암초가 없음"
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("shield_bash"), O + E, reef))
	await _execute(main)
	var err := ""
	if is_instance_valid(reef) and reef.is_inside_tree():
		err = "몸체 0 인 암초가 남음"
	elif main.map.get_character_at(O + E) != null:
		err = "암초 칸이 비지 않음"
	elif main.turns.is_game_over():
		err = "암초 파괴로 승부가 남"
	main.queue_free()
	return err


func test_incapacitated_takes_no_crash_damage() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O + W], ["척탄수", P, O], ["유적 파수기", X, O + W * 4]])
	u["척탄수"].set_total_hp(0)
	for h in [O + E, O + NE, O + SE]:
		_reef(main, h)
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("leap"), O))
	await _execute(main)
	var err := ""
	var hits: Array = main.turns.last_attack.get("attack", {}).get("hits", [])
	if hits.any(func(h: Dictionary) -> bool: return h.target == u["척탄수"] or h.target == null):
		err = "무력화 캐릭터가 충돌 피해를 받음 / 빗나감 표시: %s" % [hits]
	elif u["척탄수"].tile == O:
		err = "무력화 캐릭터가 밀려나지 않음"
	main.queue_free()
	return err


func test_enemy_ai_ignores_reef() -> String:
	var main := _make_main()
	var u := _setup(main, [["바위 갑각수", X, O], ["사수", P, O + W * 2 + SW * 2]])  # 서쪽·남서쪽이 가까워지는 칸
	_reef(main, O + W)
	_reef(main, O + E)
	var plans := EnemyAI.decide(main.map)
	var o: Order = plans.get(u["바위 갑각수"])
	var err := ""
	if o == null or not o.action is MoveAction:
		err = "다가가는 이동이 아님: %s" % (o.describe() if o else "대기")
	elif o.target == O + W or o.target == O + E:
		err = "암초 칸을 목적지로 고름"
	elif plans.size() != 1:
		err = "구조물에 적 계획이 생김: %d" % plans.size()
	main.queue_free()
	return err


func test_judge_ignores_structures() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O]])
	_reef(main, O + E * 3)
	var err := ""
	if TurnManager.judge(main.map.get_characters()) != TurnManager.Outcome.VICTORY:
		err = "적 0명 + 암초 → 승리가 아님"
	main.queue_free()
	return err


func test_reef_weathers_away() -> String:
	var main := _make_main()
	_setup(main, [["사수", P, O + W * 3], ["유적 파수기", X, O + SE * 3]])
	var reef := _reef(main, O + E * 3)
	var seen: Array[int] = []
	for i in 5:
		await _execute(main)
		seen.append(reef.hp if is_instance_valid(reef) and reef.is_inside_tree() else -1)
	var err := ""
	if seen.slice(0, 4) != [4, 3, 2, 1]:
		err = "풍화 체력 변화: %s (기대 4,3,2,1)" % [seen]
	elif main.map.get_character_at(O + E * 3) != null and main.map.get_character_at(O + E * 3) is Structure:
		err = "5페이즈 뒤에도 암초가 남음"
	main.queue_free()
	return err
