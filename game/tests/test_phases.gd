extends Node
## 턴 · 페이즈 구조와 충전 행동 (I-010): 9페이즈 턴, 충전 페이즈 수, 충전 중 명령 불가·표지,
## 남은 페이즈 제한(아군 버튼·적 AI), 충전 취소(사거리 이탈·장비 파괴·무력화), 집게질 회피.

const E := Vector2i(1, 0)
const W := Vector2i(-1, 0)
const NE := Vector2i(1, -1)
const SE := Vector2i(0, 1)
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
	main._on_orders_changed()
	return by_name


func _execute(main: Node2D) -> void:
	main.execute_orders()
	while main.state == main.State.BUSY:
		await get_tree().process_frame


## 적 계획을 지우고 한 페이즈 (적은 가만히).
func _execute_hold(main: Node2D) -> void:
	main.turns.clear_enemy_plans()
	await _execute(main)


func _far_units() -> Array:
	return [["돌격수", P, HexGrid.offset_to_axial(0, 8)], ["유적 파수기", X, HexGrid.offset_to_axial(11, 0)]]


func test_nine_phases_then_next_turn_banner_and_dial() -> String:
	var main := _make_main()
	_setup(main, _far_units())
	var turns: TurnManager = main.turns
	var turn_signals := [0]
	turns.turn_changed.connect(func(_t: int) -> void: turn_signals[0] += 1)
	var err := ""
	if main.turn_label.text != "턴 1 · 페이즈 1/9 · 명령 단계" or main.phase_dial.lit != 9:
		err = "시작 표시: %s / 눈금 %d" % [main.turn_label.text, main.phase_dial.lit]
	for k in 8:
		await _execute_hold(main)
	if err == "" and (turns.phase != 9 or turns.turn != 1 or main.phase_dial.lit != 1):
		err = "8페이즈 뒤: 턴 %d 페이즈 %d 눈금 %d" % [turns.turn, turns.phase, main.phase_dial.lit]
	elif err == "" and main.turn_label.text != "턴 1 · 페이즈 9/9 · 명령 단계":
		err = "표시: %s" % main.turn_label.text
	# 페이즈 9 수행 → 턴 2 페이즈 1, 턴 배너, 태엽 감기
	main.turns.clear_enemy_plans()
	main.execute_orders()
	await get_tree().process_frame
	if err == "" and main.turn_label.text != "턴 1 · 페이즈 9/9 · 수행 단계":
		err = "수행 중 표시: %s" % main.turn_label.text
	var saw_banner := false
	while main.state == main.State.BUSY:
		if main.turn_banner.is_playing and main.turn_banner.get_title() == "턴 2":
			saw_banner = true
		await get_tree().process_frame
	if err == "":
		if turns.turn != 2 or turns.phase != 1 or turn_signals[0] != 1:
			err = "턴 변경: 턴 %d 페이즈 %d 신호 %d" % [turns.turn, turns.phase, turn_signals[0]]
		elif not saw_banner:
			err = "턴 배너 없음"
		elif main.phase_dial.lit != 9:
			err = "태엽 감기 후 눈금 %d" % main.phase_dial.lit
		elif main.turn_label.text != "턴 2 · 페이즈 1/9 · 명령 단계":
			err = "표시: %s" % main.turn_label.text
	main.queue_free()
	return err


func test_slash_charges_two_phases_and_locks_actor() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O], ["유적 파수기", X, O + E], ["사수", P, O + W * 3]])
	var warrior: Character = u["돌격수"]
	var goblin: Character = u["유적 파수기"]
	main.select_character(warrior)
	var err := ""
	var slash_btn: Button = main.panel.get_action_button("slash")
	if slash_btn == null or slash_btn.text != "베기 (2페이즈)" or main.panel.get_action_button("move").text != "이동":
		err = "버튼 글자: %s" % (slash_btn.text if slash_btn else "없음")
	main.begin_action(warrior.get_action("slash"))
	main.choose_target(goblin.tile)
	if err == "" and warrior.get_charge() != "충전 1/2":
		err = "접수 후 표지: '%s'" % warrior.get_charge()
	await _execute_hold(main)  # 페이즈 1: 준비
	if err == "" and goblin.hp != 5:
		err = "준비 페이즈에 피해: HP %d" % goblin.hp
	elif err == "" and (warrior.get_charge() != "충전 2/2" or not main.turns.is_charging(warrior)):
		err = "다음 페이즈 표지: '%s'" % warrior.get_charge()
	# 충전 중: 패널 버튼 비활성, 안내, 명령·취소 불가
	main.select_character(warrior)
	if err == "":
		var move_btn: Button = main.panel.get_action_button("move")
		if move_btn == null or not move_btn.disabled:
			err = "충전 중 이동 버튼이 활성"
		elif main.panel.get_note_text() != "충전 중: 베기 (2/2) — 명령할 수 없음":
			err = "충전 안내: '%s'" % main.panel.get_note_text()
	main.begin_action(warrior.get_action("move"))
	main.turns.cancel_order(warrior)
	if err == "" and (main.state != main.State.SELECTED or main.turns.get_order(warrior) == null):
		err = "충전 중 명령이 바뀌거나 취소됨"
	main._on_hovered_tile_changed(warrior.tile, true)
	if err == "" and not main.info_label.text.contains("· 충전: 베기 (2/2)"):
		err = "호버: %s" % main.info_label.text
	main.deselect()
	await _execute_hold(main)  # 페이즈 2: 효과 (피해 4)
	if err == "" and goblin.hp != 1:
		err = "효과 페이즈 피해: HP %d" % goblin.hp
	elif err == "" and (warrior.get_charge() != "" or main.turns.get_order(warrior) != null or main.turns.is_charging(warrior)):
		err = "효과 뒤 충전이 남음"
	main.queue_free()
	return err


func test_shoot_two_phases_damage_three_and_fireball_three_phases() -> String:
	var main := _make_main()
	var u := _setup(main, [["사수", P, O], ["유적 파수기", X, O + E * 3, ["boots", "sword", "iron"]],
			["척탄수", P, O + SE * 3], ["바위 갑각수", X, O + SE * 3 + E * 2, ["legs", "claw", "rock_shell"]]])
	var turns: TurnManager = main.turns
	turns.set_order(Order.new(u["사수"], u["사수"].get_action("shoot"), u["유적 파수기"].tile, u["유적 파수기"]))
	turns.set_order(Order.new(u["척탄수"], u["척탄수"].get_action("fireball"), u["바위 갑각수"].tile))
	var hp := []
	for k in 3:
		await _execute_hold(main)
		hp.append([u["유적 파수기"].hp, u["바위 갑각수"].hp])
	var err := ""
	# 유적 파수기 9 → 사격(2페이즈) 피해 3 → 6. 바위 갑각수 9 → 소이탄(3페이즈) 피해 4 → 5
	if hp != [[9, 9], [6, 9], [6, 5]]:
		err = "페이즈별 HP: %s" % [hp]
	main.queue_free()
	return err


func test_remaining_phases_limit_buttons_and_enemy_ai() -> String:
	var main := _make_main()
	var u := _setup(main, [["척탄수", P, O], ["돌격수", P, O + W], ["유적 파수기", X, O + E * 2, ["boots", "staff"]]])
	var turns: TurnManager = main.turns
	turns.phase = 8  # 남은 페이즈 2
	main.select_character(u["척탄수"])
	var fb: Button = main.panel.get_action_button("fireball")
	var err := ""
	if fb == null or not fb.disabled or fb.tooltip_text != "남은 페이즈 부족":
		err = "페이즈 8 소이탄 버튼: %s" % (fb.tooltip_text if fb else "없음")
	main.begin_action(u["척탄수"].get_action("fireball"))
	if err == "" and main.state != main.State.SELECTED:
		err = "남은 페이즈 부족인데 대상 지정으로 넘어감"
	main.select_character(u["돌격수"])
	if err == "" and main.panel.get_action_button("slash").disabled:
		err = "페이즈 8 베기(2)가 비활성"
	turns.phase = 9
	main.select_character(u["돌격수"])
	if err == "" and not main.panel.get_action_button("slash").disabled:
		err = "페이즈 9 베기(2)가 활성"
	elif err == "" and main.panel.get_action_button("shield_bash").disabled:
		err = "페이즈 9 방패 밀치기(1)가 비활성"
	main.deselect()
	# 적 AI: 페이즈 8 에는 소이탄(3) 대신 다가감, 페이즈 1 이면 소이탄
	turns.phase = 8
	main._start_enemy_phase()
	var o: Order = turns.get_enemy_plan(u["유적 파수기"])
	if err == "" and (o == null or o.action.id != "move"):
		err = "페이즈 8 적 계획: %s" % main.plan_text(o)
	turns.phase = 1
	turns.clear_enemy_plans()
	main._start_enemy_phase()
	o = turns.get_enemy_plan(u["유적 파수기"])
	if err == "" and (o == null or o.action.id != "fireball"):
		err = "페이즈 1 적 계획: %s" % main.plan_text(o)
	main.queue_free()
	return err


func test_crab_pinch_telegraphed_and_dodged_or_hits() -> String:
	var main := _make_main()
	var u := _setup(main, [["바위 갑각수", X, O], ["사수", P, O + E], ["돌격수", P, O + W * 4]])
	main._start_enemy_phase()
	var crab: Character = u["바위 갑각수"]
	var archer: Character = u["사수"]
	var o: Order = main.turns.get_enemy_plan(crab)
	var err := ""
	if o == null or o.action.id != "pinch" or o.target_character != archer:
		err = "집게질 예고 없음: %s" % main.plan_text(o)
	elif crab.get_charge() != "충전 1/3" or crab.get_intent() != "집게질":
		err = "적 표지: '%s' / '%s'" % [crab.get_charge(), crab.get_intent()]
	elif main.plan_text(o) != "집게질 → 사수 피해 7 (3페이즈 중 1)":
		err = "예정 문구: %s" % main.plan_text(o)
	await _execute(main)  # 페이즈 1: 준비
	var o2: Order = main.turns.get_enemy_plan(crab)
	if err == "" and (o2 != o or o2.charge_step != 2 or crab.get_charge() != "충전 2/3"):
		err = "충전 중 적이 다시 결정함: %s" % main.plan_text(o2)
	# 페이즈 2: 사수가 사거리 밖으로 → 집게질 취소
	main.turns.set_order(Order.new(archer, archer.get_action("move"), O + E * 2))
	await _execute(main)
	if err == "" and (archer.hp != 7 or main.turns.last_result.cancelled.size() != 1):
		err = "피했는데: HP %d 취소 %s" % [archer.hp, main.turns.last_result.cancelled]
	elif err == "" and crab.get_charge() != "":
		err = "취소 뒤 표지가 남음"
	# 피하지 않으면 페이즈 3 에 피해 7 (가죽 비행복 -1 → 6)
	if err == "":
		u = _setup(main, [["바위 갑각수", X, O], ["사수", P, O + E], ["돌격수", P, O + W * 4]])
		main._start_enemy_phase()
		archer = u["사수"]
		for k in 3:
			await _execute(main)
		if archer.hp != 1:
			err = "집게질 피해: HP %d (기대 1)" % archer.hp
	main.queue_free()
	return err


func test_charge_cancelled_by_broken_gear_incapacitation_or_removal() -> String:
	var main := _make_main()
	var u := _setup(main, [["척탄수", P, O, ["boots", "staff"]], ["유적 파수기", X, O + E * 2, ["boots", "sword", "iron"]],
			["돌격수", P, O + W * 4]])
	var turns: TurnManager = main.turns
	var grenadier: Character = u["척탄수"]
	turns.set_order(Order.new(grenadier, grenadier.get_action("fireball"), O + E * 2))
	await _execute_hold(main)
	var err := ""
	if not turns.is_charging(grenadier):
		err = "충전이 시작되지 않음"
	# 페이즈 사이 장비 파괴 → 다음 수행 단계 시작에 취소
	grenadier.equipment[1].durability = 0
	grenadier.refresh_state()
	await _execute_hold(main)
	if err == "" and (turns.get_order(grenadier) != null or grenadier.get_charge() != ""):
		err = "장비 파괴 후 충전이 남음"
	# 수행 중 무력화 → 충전 취소: 척탄수(소이탄 투척기만) 충전 중 적 베기(효과 페이즈)로 장비 전부 파괴
	if err == "":
		u = _setup(main, [["척탄수", P, O, ["staff"]], ["유적 파수기", X, O + E, ["boots", "sword"]], ["돌격수", P, O + W * 4]])
		grenadier = u["척탄수"]
		var goblin: Character = u["유적 파수기"]
		turns.set_order(Order.new(grenadier, grenadier.get_action("fireball"), O + E * 2))
		var slash := Order.new(goblin, goblin.get_action("slash"), O, grenadier)
		slash.charge_step = 2  # 이번 페이즈에 효과
		turns._enemy_plans[goblin] = slash
		await _execute(main)
		if not grenadier.is_incapacitated():
			err = "시나리오 오류: 척탄수가 무력화되지 않음"
		elif turns.get_order(grenadier) != null or turns.is_charging(grenadier):
			err = "무력화 후 충전이 남음"
	# 오브젝트 대상이 제거되면 취소 (무력화 기한 만료로 제거)
	if err == "":
		u = _setup(main, [["돌격수", P, O], ["유적 파수기", X, O + E, ["boots", "sword"]], ["사수", P, O + W * 4],
				["바위 갑각수", X, HexGrid.offset_to_axial(11, 0)]])
		var goblin2: Character = u["유적 파수기"]
		turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("slash"), goblin2.tile, goblin2))
		goblin2.set_total_hp(0)
		goblin2.incap_left = 1
		goblin2.refresh_state()
		# 무력화된 캐릭터는 대상이 될 수 없지만, 충전 도중 무력화된 대상이 사라지는 경우를 재현
		await _execute_hold(main)
		if is_instance_valid(goblin2) and main.map.get_characters().has(goblin2):
			err = "시나리오 오류: 대상이 제거되지 않음"
		elif turns.get_order(u["돌격수"]) != null:
			err = "대상 제거 후 충전이 남음"
	main.queue_free()
	return err
