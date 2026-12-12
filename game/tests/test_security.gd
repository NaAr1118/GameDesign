extends Node
## 적 정보 보안 단계 · 탐지 (I-011): 보안 단계(기본값 + 전투 보정, 0~3), 단계별 예고 표시,
## 관측수의 광역·정밀 탐지, 탐지 표식의 기간(현재 행동이 끝날 때까지 · 다음 행동으로 넘어감), 중복 규칙.

const E := Vector2i(1, 0)
const W := Vector2i(-1, 0)
const O := Vector2i(5, 4)
const P := Character.Team.PLAYER
const X := Character.Team.ENEMY


func _make_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	return main


## 맵을 비우고 [이름, 팀, 칸, (장비), (보안)] 만 둔다. 적 계획은 새로 정한다.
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
		if u.size() > 4:
			ch.security = u[4]
		map.place_character(ch, u[2])
		by_name[u[0]] = ch
	main._start_enemy_phase()
	return by_name


func _execute(main: Node2D) -> void:
	main.execute_orders()
	while main.state == main.State.BUSY:
		await get_tree().process_frame


func _action(ch: Character, id: String) -> CharacterAction:
	for a in ch.actions:
		if a.id == id:
			return a
	return null


func test_security_levels_base_bonus_clamp_and_url() -> String:
	var main := _make_main()
	var turns: TurnManager = main.turns
	var goblin: Character = null
	var crab: Character = null
	var player: Character = null
	for ch: Character in main.map.get_characters():
		match ch.display_name:
			"유적 파수기": goblin = ch
			"바위 갑각수": crab = ch
			"사수": player = ch
	var err := ""
	if turns.security_level(goblin) != 2 or turns.security_level(crab) != 1 or turns.security_level(player) != 0:
		err = "기본 단계: %d %d %d" % [turns.security_level(goblin), turns.security_level(crab), turns.security_level(player)]
	turns.security_bonus = 1
	if err == "" and (turns.security_level(goblin) != 3 or turns.security_level(crab) != 2):
		err = "보정 +1: %d %d" % [turns.security_level(goblin), turns.security_level(crab)]
	turns.security_bonus = 5
	if err == "" and turns.security_level(goblin) != 3:
		err = "3 으로 자르지 않음"
	turns.security_bonus = -2
	if err == "" and (turns.security_level(goblin) != 0 or turns.security_level(crab) != 0):
		err = "보정 -2: %d %d" % [turns.security_level(goblin), turns.security_level(crab)]
	var script: GDScript = load("res://scripts/main.gd")
	if err == "" and (script.parse_security("?security=-2") != -2 or script.parse_security("?seed=3&security=1") != 1
			or script.parse_security("") != 0):
		err = "주소 파라미터 해석"
	main.queue_free()
	return err


func test_display_per_level() -> String:
	var main := _make_main()
	var u := _setup(main, [["적", X, O, ["legs", "claw"], 0], ["사수", P, O + E],
			["걷는 적", X, O + W * 4 + Vector2i(0, 2), ["legs"], 1], ["서 있는 적", X, O + W * 4, ["rock_shell"], 2]])
	var en: Character = u["적"]
	var turns: TurnManager = main.turns
	var err := ""
	# 0단계: 보라 선·표지·충전 표지·호버 대상
	if en.get_intent() != "집게질" or en.get_charge() != "충전 1/3":
		err = "0단계 표지: '%s' '%s'" % [en.get_intent(), en.get_charge()]
	elif main.map.get_enemy_order_lines().attacks.size() != 1:
		err = "0단계 선 없음"
	main._on_hovered_tile_changed(en.tile, true)
	if err == "" and not main.info_label.text.contains("예정: 집게질 → 사수"):
		err = "0단계 호버: %s" % main.info_label.text
	# 1단계: 선 대신 위험 범위, 표지는 기술 이름, 호버는 대상 숨김
	en.security = 1
	main._show_enemy_plans()
	main._refresh_charges()
	var lines: Dictionary = main.map.get_enemy_order_lines()
	if err == "" and (not lines.attacks.is_empty() or not (lines.danger as Array).has(O + E) or (lines.danger as Array).has(O)):
		err = "1단계 선·위험 범위: %s" % lines
	elif err == "" and (en.get_intent() != "집게질" or en.get_charge() != "충전 1/3"):
		err = "1단계 표지: '%s' '%s'" % [en.get_intent(), en.get_charge()]
	main._on_hovered_tile_changed(en.tile, true)
	if err == "" and not main.info_label.text.contains("예정: 집게질 (충전 1/3) — 대상 숨김"):
		err = "1단계 호버: %s" % main.info_label.text
	main._on_hovered_tile_changed(O + E, true)
	if err == "" and (not main.info_label.text.contains("위험: 적 집게질 (대상 미상)") or main.info_label.text.contains("적 공격 예정")):
		err = "1단계 위험 칸 호버: %s" % main.info_label.text
	# 1단계 이동: 표지 `이동` 만, 화살표 없음
	var walker: Character = u["걷는 적"]
	if err == "" and (walker.get_intent() != "이동" or not main.map.get_enemy_order_lines().moves.is_empty()):
		err = "1단계 이동: '%s' %s" % [walker.get_intent(), main.map.get_enemy_order_lines().moves]
	# 2단계: `? N` (대기도 `? 1`), 충전 표지 숨김
	en.security = 2
	main._show_enemy_plans()
	main._refresh_charges()
	if err == "" and (en.get_intent() != "? 3" or en.get_charge() != "" or not (main.map.get_enemy_order_lines().danger as Array).is_empty()):
		err = "2단계 표지: '%s' '%s'" % [en.get_intent(), en.get_charge()]
	elif err == "" and (u["서 있는 적"] as Character).get_intent() != "? 1":
		err = "2단계 대기: '%s'" % (u["서 있는 적"] as Character).get_intent()
	main._on_hovered_tile_changed(en.tile, true)
	if err == "" and not main.info_label.text.contains("예정: ? (3페이즈 후)"):
		err = "2단계 호버: %s" % main.info_label.text
	# 3단계: 아무것도 없음
	en.security = 3
	main._show_enemy_plans()
	main._refresh_charges()
	main._on_hovered_tile_changed(en.tile, true)
	if err == "" and (en.get_intent() != "" or en.get_charge() != ""):
		err = "3단계 표지: '%s' '%s'" % [en.get_intent(), en.get_charge()]
	elif err == "" and not main.info_label.text.contains("예정: 알 수 없음"):
		err = "3단계 호버: %s" % main.info_label.text
	# 정보 패널 보안 줄
	main.select_character(u["서 있는 적"])
	if err == "" and not main.status_panel.get_info_text().contains("보안 2"):
		err = "패널 보안: %s" % main.status_panel.get_info_text()
	if err == "" and turns.has_enemy_plan(en) and turns.get_enemy_plan(en).action.id != "pinch":
		err = "보안이 계획 결정에 영향"
	main.queue_free()
	return err


func test_observer_start_and_detect_buttons() -> String:
	var main := _make_main()
	var obs: Character = null
	for ch: Character in main.map.get_characters():
		if ch.display_name == "관측수":
			obs = ch
	var err := ""
	if obs == null or obs.team != P:
		err = "관측수 없음"
	elif HexGrid.axial_to_offset(obs.tile) != Vector2i(1, 3):
		err = "관측수 위치 %s" % HexGrid.axial_to_offset(obs.tile)
	elif obs.equipment.map(func(e: Equipment) -> String: return e.id) != ["boots", "radar", "scope", "leather"]:
		err = "관측수 장비"
	elif obs.hp != 9 or obs.collision_power != 2:
		err = "관측수 HP %d 충돌력 %d" % [obs.hp, obs.collision_power]
	elif _action(obs, "detect_wide") == null or _action(obs, "detect_focus") == null:
		err = "탐지 행동 없음"
	elif _action(obs, "detect_wide").charge_steps != 1 or _action(obs, "detect_focus").charge_steps != 1:
		err = "탐지 충전 페이즈"
	main.queue_free()
	return err


func test_wide_and_focus_detection_and_mark_lifetime() -> String:
	var main := _make_main()
	var u := _setup(main, [["관측수", P, O], ["가", X, O + E * 3, ["rock_shell"], 2],
			["나", X, O + E * 4 + Vector2i(0, -2), ["rock_shell"], 1], ["다", X, O + W * 5, ["rock_shell"], 2]])
	var obs: Character = u["관측수"]
	var ga: Character = u["가"]
	var na: Character = u["나"]
	var da: Character = u["다"]
	var turns: TurnManager = main.turns
	var err := ""
	if HexGrid.distance(O, na.tile) != 4:
		err = "배치: 나 거리 %d" % HexGrid.distance(O, na.tile)
	# 광역 탐지: 버튼을 누르면 바로 접수 (대상 지정 없음), 관측수 둘레 초록 링
	main.select_character(obs)
	main.begin_action(_action(obs, "detect_wide"))
	var order := turns.get_order(obs)
	if err == "" and (order == null or order.action.id != "detect_wide" or main.state == main.State.TARGETING):
		err = "광역 탐지 접수 안 됨 (상태 %s)" % main.State.keys()[main.state]
	elif err == "" and not main.map.get_repair_lines().has([O, O]):
		err = "광역 탐지 링 없음: %s" % main.map.get_repair_lines()
	elif err == "" and (turns.security_level(ga) != 2 or ga.get_intent() != "? 1"):
		err = "탐지 전에 바뀜"
	await _execute(main)
	if err == "" and (turns.security_level(ga) != 1 or turns.security_level(na) != 0 or turns.security_level(da) != 2):
		err = "광역 뒤: %d %d %d" % [turns.security_level(ga), turns.security_level(na), turns.security_level(da)]
	elif err == "" and (ga.get_intent() != "대기" or na.get_intent() != "대기" or da.get_intent() != "? 1"):
		err = "다음 페이즈 표지: '%s' '%s' '%s'" % [ga.get_intent(), na.get_intent(), da.get_intent()]
	elif err == "" and (not ga.is_detected_shown() or not na.is_detected_shown() or da.is_detected_shown()):
		err = "눈 아이콘"
	main.select_character(ga)
	if err == "" and not main.status_panel.get_info_text().contains("보안 2 → 1 (탐지)"):
		err = "패널: %s" % main.status_panel.get_info_text()
	# 정밀 탐지: 적 지정 (초록 하이라이트) → 다 0
	main.select_character(obs)
	main.begin_action(_action(obs, "detect_focus"))
	if err == "" and (main.state != main.State.TARGETING or not main.map.is_repair_highlight() or not da.tile in main.target_tiles):
		err = "정밀 탐지 대상 지정"
	main.choose_target(da.tile)
	if err == "" and turns.get_order(obs).target_character != da:
		err = "정밀 탐지 대상"
	await _execute(main)
	# 가·나 표식: 페이즈 1 에 걸림 → 페이즈 2 의 행동(대기)이 끝나면 사라짐. 다: 0 단계
	if err == "" and (turns.security_level(ga) != 2 or turns.security_level(na) != 1 or turns.security_level(da) != 0):
		err = "정밀 뒤: %d %d %d" % [turns.security_level(ga), turns.security_level(na), turns.security_level(da)]
	elif err == "" and (da.get_intent() != "대기" or ga.is_detected_shown() or not da.is_detected_shown()):
		err = "정밀 뒤 표지: '%s'" % da.get_intent()
	await _execute(main)
	if err == "" and (turns.security_level(da) != 2 or da.is_detected_shown()):
		err = "다 표식이 끝나지 않음"
	main.queue_free()
	return err


func test_mark_lasts_through_enemy_charge() -> String:
	var main := _make_main()
	var u := _setup(main, [["관측수", P, O + W * 3], ["돌격수", P, O + E], ["적", X, O, ["claw"], 2]])
	var obs: Character = u["관측수"]
	var en: Character = u["적"]
	var turns: TurnManager = main.turns
	var err := ""
	if en.get_intent() != "? 3":
		err = "시작 표지: '%s'" % en.get_intent()
	main.select_character(obs)
	main.begin_action(_action(obs, "detect_focus"))
	main.choose_target(en.tile)
	await _execute(main)  # 집게질 1/3 → 2/3, 표식
	if err == "" and (turns.security_level(en) != 0 or en.get_intent() != "집게질" or en.get_charge() != "충전 2/3"):
		err = "탐지 뒤: %d '%s' '%s'" % [turns.security_level(en), en.get_intent(), en.get_charge()]
	elif err == "" and main.map.get_enemy_order_lines().attacks.size() != 1:
		err = "충전 중 선 없음"
	await _execute(main)  # 2/3 → 3/3: 충전 계속 → 표식 유지
	if err == "" and (turns.security_level(en) != 0 or en.get_charge() != "충전 3/3"):
		err = "충전 중 표식 끝남: %d" % turns.security_level(en)
	await _execute(main)  # 집게질 효과 → 표식 끝
	if err == "" and turns.security_level(en) != 2:
		err = "효과 뒤 표식 남음: %d" % turns.security_level(en)
	main.queue_free()
	return err


func test_overlap_rules_and_hidden_enemy() -> String:
	var main := _make_main()
	var u := _setup(main, [["관측수", P, O], ["가", X, O + E * 2, ["rock_shell"], 2], ["숨은", X, O + W * 2, ["rock_shell"], 3]])
	var obs: Character = u["관측수"]
	var ga: Character = u["가"]
	var turns: TurnManager = main.turns
	var wide := _action(obs, "detect_wide")
	var focus := _action(obs, "detect_focus")
	var err := ""
	var hits := turns.apply_detects(main.map, [Order.new(obs, wide, O), Order.new(obs, wide, O)] as Array[Order])
	if turns.security_level(ga) != 1:
		err = "광역 두 번: %d" % turns.security_level(ga)
	elif turns.security_level(u["숨은"]) != 2:
		err = "3단계 적 탐지: %d" % turns.security_level(u["숨은"])
	elif (hits[0].hits as Array).size() != 2:
		err = "광역 걸린 수 %d" % (hits[0].hits as Array).size()
	turns.apply_detects(main.map, [Order.new(obs, focus, ga.tile, ga), Order.new(obs, wide, O)] as Array[Order])
	if err == "" and turns.security_level(ga) != 0:
		err = "광역 + 정밀: %d" % turns.security_level(ga)
	# 무력화된 관측수의 탐지는 무효
	var other := _setup(main, [["관측수", P, O], ["가", X, O + E * 2, ["rock_shell"], 2]])
	for e in (other["관측수"] as Character).equipment:
		e.durability = 0
	turns.apply_detects(main.map, [Order.new(other["관측수"], wide, O)] as Array[Order])
	if err == "" and turns.security_level(other["가"]) != 2:
		err = "무력화된 관측수가 탐지함"
	main.queue_free()
	return err
