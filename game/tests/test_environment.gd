extends GameTest
## 환경 특성 · 암초 융기 (I-014): 사건 뽑기(구역·실제 칸·잠복), 잠복 끝 페이즈에 융기, 융기 충돌,
## 탐지로 감지(잠복 ≤ 3), 암초 수명, 턴 시작 배너·구역, 끄기, 호버 문구.

func _init() -> void:
	environment = true


func _main_with(units: Array) -> Array:
	var main := _make_main()
	var u := _setup(main, units)
	return [main, u]


func test_roll_zone_tile_latent() -> String:
	var main := _make_main()
	var map: HexMap = main.map
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var err := ""
	for i in 100:
		var ev := ReefUprising.roll(map, rng)
		if ev == null:
			err = "사건 없음"
			break
		for t in ev.zone:
			if not map.has_tile(t) or HexGrid.distance(t, ev.center) > ReefUprising.ZONE_RADIUS:
				err = "구역 밖 칸 %s" % [t]
		if not ev.tile in ev.zone:
			err = "실제 칸이 구역 밖"
		elif ev.latent < 3 or ev.latent > 7:
			err = "잠복 %d" % ev.latent
		var s := map.get_character_at(ev.tile)
		if s != null and s.is_structure():
			err = "구조물 칸"
		if err != "":
			break
	if err == "":
		var a := RandomNumberGenerator.new()
		var b := RandomNumberGenerator.new()
		a.seed = 7
		b.seed = 7
		var ea := ReefUprising.roll(map, a)
		var eb := ReefUprising.roll(map, b)
		if ea.tile != eb.tile or ea.latent != eb.latent or ea.center != eb.center:
			err = "같은 시드 다른 결과"
	main.queue_free()
	return err


func test_rises_on_phase_latent_plus_one() -> String:
	var r := _main_with([["사수", P, O + W * 4], ["유적 파수기", X, O + SE * 4]])
	var main: Node2D = r[0]
	main.turns.force_reef_event(main.map, O, 3)
	main._refresh_hazard()
	var err := ""
	for p in 3:
		await _execute_phases(main, 1)
		if main.map.get_character_at(O) != null:
			err = "페이즈 %d 에 벌써 솟음" % (p + 1)
			break
	if err == "":
		await _execute_phases(main, 1)
		var s: Character = main.map.get_character_at(O)
		if s == null or not s is Structure or main.turns.reef_event != null:
			err = "페이즈 4 에 솟지 않음"
		elif not main.map.get_uprisings().is_empty():
			err = "솟은 뒤에도 구역 표시"
	main.queue_free()
	return err


func test_rise_pushes_and_damages() -> String:
	var r := _main_with([["사수", P, O], ["척탄수", P, O + E * 2, ["boots", "staff", "shield"]], ["유적 파수기", X, O + SE * 4]])
	var main: Node2D = r[0]
	var u: Dictionary = r[1]
	main.turns.force_reef_event(main.map, O, 0)
	await _execute_phases(main, 1)
	var err := ""
	var reef: Character = main.map.get_character_at(O)
	if reef == null or not reef is Structure:
		err = "융기 없음"
	elif u["사수"].tile == O or HexGrid.distance(u["사수"].tile, O) != 1:
		err = "사수가 밀리지 않음: %s" % [u["사수"].tile]
	elif u["사수"].hp != 6:
		err = "사수 피해 (가죽 −1 → 1): HP %d" % u["사수"].hp
	if err == "":
		# 그 칸으로 이동해 온 캐릭터도 밀림
		main.map.remove_character(reef)
		reef.free()
		main.turns.force_reef_event(main.map, O + E, 0)
		var g: Character = u["척탄수"]
		main.turns.set_order(Order.new(g, g.get_action("move"), O + E))
		await _execute_phases(main, 1)
		if g.tile == O + E or g.hp != 6:
			err = "도착한 척탄수: %s HP %d" % [g.tile, g.hp]
	main.queue_free()
	return err


func test_detect_only_when_latent_le_3() -> String:
	var r := _main_with([["관측수", P, O], ["유적 파수기", X, O + SE * 4]])
	var main: Node2D = r[0]
	var obs: Character = r[1]["관측수"]
	var turns: TurnManager = main.turns
	turns.force_reef_event(main.map, O + E * 2, 5)
	turns.set_order(Order.new(obs, obs.get_action("detect_wide"), O + E))
	await _execute_phases(main, 1)
	var err := ""
	if turns.reef_event.detected:
		err = "잠복 5 에서 감지됨"
	turns.reef_event.latent = 3
	turns.set_order(Order.new(obs, obs.get_action("detect_wide"), O + E))
	if err == "":
		await _execute_phases(main, 1)
		if not turns.reef_event.detected:
			err = "잠복 3 에서 감지 안 됨"
		elif main.map.get_uprisings().size() != 2 or main.map.get_uprisings()[1].text != "암초 3":
			err = "다음 명령 단계 표시: %s" % [main.map.get_uprisings()]
	main.queue_free()
	return err


func test_scan_miss_no_detect() -> String:
	var r := _main_with([["관측수", P, O], ["유적 파수기", X, O + SE * 4]])
	var main: Node2D = r[0]
	var obs: Character = r[1]["관측수"]
	main.turns.force_reef_event(main.map, O + E * 6, 2)
	main.turns.set_order(Order.new(obs, obs.get_action("detect_focus"), O + W * 2))
	await _execute_phases(main, 1)
	var err := ""
	if main.turns.reef_event.detected:
		err = "스캔 범위 밖인데 감지"
	main.queue_free()
	return err


func test_reef_lasts_five_phases() -> String:
	var r := _main_with([["사수", P, O + W * 4], ["유적 파수기", X, O + SE * 4]])
	var main: Node2D = r[0]
	main.turns.force_reef_event(main.map, O, 0)
	var err := ""
	for i in 5:
		await _execute_phases(main, 1)
		var s: Character = main.map.get_character_at(O)
		var alive: bool = s != null and s is Structure
		if alive != (i < 4):
			err = "융기 뒤 %d번째 페이즈 종료: 암초 %s" % [i + 1, alive]
			break
	main.queue_free()
	return err


func test_banner_and_hazard_on_new_turn() -> String:
	var r := _main_with([["사수", P, O + W * 4], ["유적 파수기", X, O + SE * 4]])
	var main: Node2D = r[0]
	main.turns.reef_event = null
	await _execute_phases(main, 8)
	main.turns.clear_enemy_plans()
	main.execute_orders()
	var saw := false
	while main.state == main.State.BUSY:
		if main.turn_banner.visible and main.turn_banner.get_title() == ReefUprising.BANNER_TEXT % 2:
			saw = true
		await get_tree().process_frame
	var err := ""
	if main.turns.turn != 2:
		err = "턴 2 가 아님"
	elif not saw:
		err = "환경 배너 없음"
	elif main.turns.reef_event == null or main.map.get_uprisings().is_empty():
		err = "새 턴 위험 구역 없음"
	elif (main.map.get_uprisings()[0].area as Array).size() < 7:
		err = "구역 칸 수 %d" % (main.map.get_uprisings()[0].area as Array).size()
	main.queue_free()
	return err


func test_env_off() -> String:
	environment = false
	var r := _main_with([["사수", P, O + W * 4], ["유적 파수기", X, O + SE * 4]])
	environment = true
	var main: Node2D = r[0]
	var err := ""
	if main.turns.reef_event != null:
		err = "끔인데 시작 사건"
	await _execute_phases(main, 9)
	var reefs: Array = main.map.get_characters().filter(func(c: Character) -> bool: return c.is_structure())
	if err == "" and (main.turns.reef_event != null or not reefs.is_empty()):
		err = "끔인데 사건·암초"
	main.queue_free()
	return err


func test_hover_texts() -> String:
	var r := _main_with([["사수", P, O + W * 4]])
	var main: Node2D = r[0]
	main.turns.force_reef_event(main.map, O, 3)
	main._refresh_hazard()
	var err := ""
	main._on_hovered_tile_changed(O + E, true)
	if not main.info_label.text.contains("· 암초 융기 위험 구역 (시기·위치 모름)"):
		err = "구역 호버: %s" % main.info_label.text
	main.turns.reef_event.detected = true
	main._on_hovered_tile_changed(O, true)
	if err == "" and not main.info_label.text.contains("· 암초 융기 예정 (4페이즈 후)"):
		err = "감지 칸 호버: %s" % main.info_label.text
	main._on_hovered_tile_changed(O + E, true)
	if err == "" and not main.info_label.text.contains("(위치 확인됨)"):
		err = "감지 후 다른 칸: %s" % main.info_label.text
	main.turns.reef_event.latent = 0
	main._on_hovered_tile_changed(O, true)
	if err == "" and not main.info_label.text.contains("(이번 페이즈)"):
		err = "이번 페이즈: %s" % main.info_label.text
	main.queue_free()
	return err
