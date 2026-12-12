extends Node
## 정비공 · 장비 수리 (I-008): 수리 대상 지정·장비 선택 창, 피해 뒤 수리, 복구·무력화 해제, 취소.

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


func _repair(main: Node2D, mech: Character, target: Character, slot: int) -> Order:
	var o := Order.new(mech, mech.get_action("repair"), target.tile, target)
	o.slot = slot
	main.turns.set_order(o)
	return o


func _far(col: int, row: int) -> Vector2i:
	return HexGrid.offset_to_axial(col, row)


# --- 정비공 ---------------------------------------------------------------

func test_mechanic_start_and_stats() -> String:
	var main := _make_main()
	var mech: Character = null
	for ch in main.map.get_characters():
		if ch.display_name == "정비공":
			mech = ch
	var err := ""
	if mech == null:
		err = "정비공 없음"
	elif HexGrid.axial_to_offset(mech.tile) != Vector2i(1, 4) or mech.team != P:
		err = "위치/소속: %s" % HexGrid.axial_to_offset(mech.tile)
	elif mech.equipment.map(func(e: Equipment) -> String: return e.display_name) != ["증기 부츠", "수리 도구", "가죽 비행복"]:
		err = "장비: %s" % [mech.equipment.map(func(e: Equipment) -> String: return e.display_name)]
	elif mech.collision_power != 2 or mech.hp != 7 or mech.max_hp != 7:
		err = "충돌력 %d / %s" % [mech.collision_power, mech.hp_text()]
	elif not mech.get_action("repair") is RepairAction or mech.equipment[1].max_durability != 2:
		err = "수리 도구"
	main.queue_free()
	return err


# --- 대상 지정 · 장비 선택 창 ----------------------------------------------

func test_repair_targets_allies_including_self_and_incapacitated() -> String:
	var main := _make_main()
	var u := _setup(main, [["정비공", P, O], ["돌격수", P, O + E * 2], ["사수", P, O + E * 3],
			["척탄수", P, O + NE], ["유적 파수기", X, O + W]])
	(u["척탄수"] as Character).set_total_hp(0)
	main.select_character(u["정비공"])
	main.begin_action(u["정비공"].get_action("repair"))
	var got: Array = main.map.get_highlights()
	got.sort()
	var want: Array = [O, O + E * 2, O + NE]
	want.sort()
	var err := ""
	if got != want:
		err = "수리 대상: %s (기대 %s — 자신·거리 2 돌격수·무력화 척탄수, 거리 3 사수·적 제외)" % [got, want]
	elif not main.map.is_repair_highlight():
		err = "하이라이트가 초록(수리)이 아님"
	main.queue_free()
	return err


func test_gear_picker_flow_and_order_texts() -> String:
	var main := _make_main()
	var u := _setup(main, [["정비공", P, O], ["돌격수", P, O + E * 2], ["유적 파수기", X, _far(11, 0)]])
	var warrior: Character = u["돌격수"]
	warrior.equipment[1].durability = 0  # 톱날검 파괴
	warrior.equipment[2].durability = 3  # 황동 방패 3/4
	warrior.refresh_state()
	main.select_character(u["정비공"])
	main.begin_action(u["정비공"].get_action("repair"))
	main.choose_target(O + E * 2)
	var err := ""
	var lines: Array[String] = main.gear_picker.get_lines()
	if main.state != main.State.CHOOSING_SLOT or not main.gear_picker.is_open():
		err = "장비 선택 창이 열리지 않음"
	elif lines != ["1. 증기 부츠  2/2 (가득)", "2. 톱날검  파괴", "3. 황동 방패  3/4", "4. 황동 흉갑  4/4 (가득)"]:
		err = "창 목록: %s" % [lines]
	# 우클릭 → 대상 지정으로 돌아감 (선택은 유지)
	main._on_tile_clicked(_far(0, 0), MOUSE_BUTTON_RIGHT)
	if err == "" and (main.state != main.State.TARGETING or main.gear_picker.is_open()):
		err = "우클릭으로 대상 지정에 돌아가지 않음: %s" % main.State.keys()[main.state]
	# ESC 도 같음
	main.choose_target(O + E * 2)
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	main._unhandled_input(esc)
	if err == "" and main.state != main.State.TARGETING:
		err = "ESC 로 대상 지정에 돌아가지 않음"
	# 장비 줄 클릭 → 접수
	main.choose_target(O + E * 2)
	main.gear_picker.get_slot_button(1).pressed.emit()
	var o: Order = main.turns.get_order(u["정비공"])
	if err == "" and (o == null or o.slot != 1 or o.target_character != warrior):
		err = "수리 명령 접수 안 됨"
	elif err == "" and o.describe() != "수리 → 돌격수 (톱날검)":
		err = "설명: %s" % o.describe()
	elif err == "" and main.map.get_repair_lines() != [[O, O + E * 2]]:
		err = "초록 선: %s" % [main.map.get_repair_lines()]
	elif err == "" and main.state != main.State.IDLE:
		err = "접수 후 선택 해제 안 됨"
	main._on_hovered_tile_changed(O + E * 2, true)
	if err == "" and not main.info_label.text.contains("· 수리 예정: 톱날검 +2"):
		err = "호버: %s" % main.info_label.text
	main.queue_free()
	return err


# --- 판정 (순수 계산) -------------------------------------------------------

func test_resolver_repair_after_damage_sum_and_cap() -> String:
	var pos := { "공": O + W, "맞": O, "정": O + E, "정2": O + NE }
	var atk := { "attacker": "공", "origin": O + W, "tile": O, "damage": 3, "kind": "object", "target": "맞" }
	var gear := { "공": [{ "id": "boots", "dur": 2, "max": 2 }], "정": [{ "id": "boots", "dur": 2, "max": 2 }],
			"정2": [{ "id": "boots", "dur": 2, "max": 2 }], "맞": [{ "id": "sword", "dur": 3, "max": 3 }] }
	# 피해 3 으로 톱날검 파괴 → 같은 턴 수리 +2 → 2, 무력화되지 않음, 복구
	var r := AttackResolver.resolve(pos, [atk], gear, 1, 1, [{ "actor": "정", "target": "맞", "slot": 0, "amount": 2 }])
	if r.gear["맞"] != [2] or not r.disabled.is_empty():
		return "피해 뒤 수리: %s 무력화 %s" % [r.gear, r.disabled]
	if r.repairs != [{ "target": "맞", "slot": 0, "amount": 2, "restored": true }]:
		return "수리 결과: %s" % [r.repairs]
	# 여러 수리 합산, 최대까지 (1 + 2 + 2 → 3)
	gear["맞"] = [{ "id": "sword", "dur": 1, "max": 3 }]
	r = AttackResolver.resolve(pos, [], gear, 1, 1, [{ "actor": "정", "target": "맞", "slot": 0, "amount": 2 },
			{ "actor": "정2", "target": "맞", "slot": 0, "amount": 2 }])
	if r.gear["맞"] != [3] or r.repairs[0].amount != 2 or r.repairs[0].restored:
		return "합산·최대: %s %s" % [r.gear, r.repairs]
	# 무력화된 캐릭터 수리 → 해제 목록
	gear["맞"] = [{ "id": "sword", "dur": 0, "max": 3 }]
	r = AttackResolver.resolve(pos, [], gear, 1, 1, [{ "actor": "정", "target": "맞", "slot": 0, "amount": 2 }])
	if r.revived != ["맞"]:
		return "무력화 해제: %s" % [r.revived]
	# 수리자가 없으면 무시
	r = AttackResolver.resolve({ "맞": O }, [], gear, 1, 1, [{ "actor": "정", "target": "맞", "slot": 0, "amount": 2 }])
	if not r.repairs.is_empty():
		return "없는 수리자의 수리가 적용됨"
	return ""


func test_repair_cancelled_by_range_or_removal() -> String:
	var rep := { "attacker": "정", "kind": "object", "target": "돌격수", "tile": O + E, "min": 1, "max": 2 }
	var r := AttackTracker.track({ "정": O, "돌격수": O + E }, { "돌격수": O + E * 3 }, [], [rep])
	if r.cancelled.size() != 1:
		return "사거리 이탈인데 수리 유지"
	r = AttackTracker.track({ "정": O, "돌격수": O + E }, {}, [{ "type": "remove", "char": "돌격수", "chain": 1 }], [rep])
	if r.cancelled.size() != 1 or r.events.filter(func(e: Dictionary) -> bool: return e.type == "cancel").size() != 1:
		return "대상 제거인데 수리 유지: %s" % [r.events]
	# 자기 수리는 최소 사거리 0 (repair_orders)
	var main := _make_main()
	var u := _setup(main, [["정비공", P, O], ["유적 파수기", X, _far(11, 0)]])
	var o := Order.new(u["정비공"], u["정비공"].get_action("repair"), O, u["정비공"])
	o.slot = 0
	var list := TurnManager.repair_orders([o] as Array[Order])
	main.queue_free()
	if list[0].min != 0 or list[0].slot != 0 or list[0].amount != 2:
		return "자기 수리 형식: %s" % [list[0]]
	return ""


# --- 게임 연결 -------------------------------------------------------------

func test_execute_repair_revives_and_restores_passive() -> String:
	# 무력화된 돌격수(모든 장비 파괴)의 황동 흉갑을 수리 → 무력화 해제, 충돌력 기본 5 + 1
	var main := _make_main()
	var u := _setup(main, [["정비공", P, O], ["돌격수", P, O + E], ["유적 파수기", X, _far(11, 0), ["boots", "sword"]]])
	var warrior: Character = u["돌격수"]
	warrior.set_total_hp(0)
	_repair(main, u["정비공"], warrior, 3)
	await _execute(main)
	var err := ""
	if warrior.is_incapacitated() or warrior.incap_left != 0 or warrior.get_status_text() != "":
		err = "무력화가 풀리지 않음: %s" % warrior.get_status_text()
	elif warrior.equipment[3].durability != 2 or warrior.collision_power != 6:
		err = "황동 흉갑 복구: 체력 %d 충돌력 %d" % [warrior.equipment[3].durability, warrior.collision_power]
	elif main.turns.last_attack.attack.repairs[0].restored != true:
		err = "복구 결과 없음"
	main.queue_free()
	return err


func test_restored_iron_counts_in_same_turn_push() -> String:
	# 방패 밀치기 대상 T(기본 3, 황동 흉갑 파괴 → 3). 같은 턴 수리로 황동 흉갑 복구 → 4 > 뒤 유적 파수기 3 → 유적 파수기을 밀어냄
	var main := _make_main()
	var u := _setup(main, [["돌격수", X, O + W], ["대상", P, O, ["boots", "iron"]], ["유적 파수기", P, O + E, ["boots", "sword"]],
			["정비공", P, O + NE + W]])
	var t: Character = u["대상"]
	t.equipment[1].durability = 0
	t.refresh_state()
	var bash := TurnManager.attack_orders([Order.new(u["돌격수"], u["돌격수"].get_action("shield_bash"), O, t)] as Array[Order])
	var fix := Order.new(u["정비공"], u["정비공"].get_action("repair"), O, t)
	fix.slot = 1
	var r := TurnManager.compute_attacks(main.map, bash, {}, 3, null, TurnManager.repair_orders([fix] as Array[Order]))
	var err := ""
	if r.attack.gear[t][1] != 2:
		err = "황동 흉갑 수리 안 됨: %s" % [r.attack.gear[t]]
	elif r.push.positions[u["유적 파수기"]] == O + E:
		err = "복구된 황동 흉갑이 같은 턴 밀침 충돌력에 반영되지 않음"
	# 수리가 없으면 3 대 3 → 유적 파수기이 그대로
	var r2 := TurnManager.compute_attacks(main.map, bash, {}, 3)
	if err == "" and r2.push.positions[u["유적 파수기"]] != O + E:
		err = "시나리오 오류: 수리 없이도 유적 파수기이 밀림"
	main.queue_free()
	return err
