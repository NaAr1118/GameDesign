extends GameTest
## 환경 이벤트: 암초 융기 (I-014): 페이즈 1 예고 → 페이즈 3 융기, 최대 4개, 예고 칸의 캐릭터 밀림·피해,
## 보안 단계별 표시(정확한 칸 / 7칸 위험 범위 / 징후 글자), 시드 재현, 광역 탐지 −1, 호버 글자.


func _init() -> void:
	uprising = true


func _forecast(main: Node2D, tile: Vector2i, left: int, center: Variant = null) -> Dictionary:
	var u := { "tile": tile, "center": tile if center == null else center, "left": left, "mark": -1 }
	main.turns.uprisings.assign([u])
	main._show_uprisings()
	return u


func test_forecast_on_phase_one_rises_on_phase_three() -> String:
	var main := _make_main()
	var turns: TurnManager = main.turns
	var err := ""
	if turns.uprisings.size() != 1:
		err = "페이즈 1 예고 %d개" % turns.uprisings.size()
	else:
		var u: Dictionary = turns.uprisings[0]
		var tile: Vector2i = u.tile
		if main.map.get_character_at(tile) != null or u.left != 3:
			err = "예고 칸에 오브젝트 / 남은 페이즈 %d" % u.left
		if err == "":
			await _execute_phases(main, 2)
			if turns.uprisings.size() != 1 or turns.uprisings[0].left != 1:
				err = "페이즈 3 시작에 남은 페이즈 1 이 아님: %s" % [turns.uprisings]
			elif main.map.get_character_at(tile) is Structure:
				err = "페이즈 3 전에 솟음"
		if err == "":
			await _execute_phases(main, 1)
			var reef := main.map.get_character_at(tile) as Structure
			if reef == null or reef.kind != "reef" or reef.scale != Vector2.ONE:
				err = "페이즈 3 수행에 암초가 솟지 않음"
			elif not turns.uprisings.is_empty():
				err = "솟은 예고가 남음"
			elif turns.plan_uprising(main.map):
				err = "페이즈 1 이 아닌데 예고함"
	main.queue_free()
	return err


func test_no_forecast_when_four_reefs() -> String:
	var main := _make_main()
	var turns: TurnManager = main.turns
	var err := ""
	for c in 3:
		main.place_structure("reef", _far(c + 3, 0))
	turns.uprisings.clear()
	if not turns.plan_uprising(main.map):
		err = "암초 3개일 때 예고하지 않음"
	elif turns.plan_uprising(main.map):
		err = "암초 3 + 예고 1 = 4 인데 또 예고함"
	main.queue_free()
	return err


func test_character_on_forecast_tile_pushed_and_damaged() -> String:
	var main := _make_main()
	var u := _setup(main, [["척탄수", P, O], ["유적 파수기", X, O + E * 4]])
	_forecast(main, O, 1)
	await _execute(main)
	var err := ""
	var reef := main.map.get_character_at(O) as Structure
	if reef == null:
		err = "예고 칸에 암초가 없음"
	elif u["척탄수"].tile == O or HexGrid.distance(u["척탄수"].tile, O) != 1:
		err = "척탄수가 옆 칸으로 밀려나지 않음: %s" % u["척탄수"].tile
	elif u["척탄수"].hp != 2:
		err = "충돌 피해 2: HP %d" % u["척탄수"].hp
	main.queue_free()
	return err


func test_level_one_area_and_seed_reproducible() -> String:
	var main := _make_main()
	var turns: TurnManager = main.turns
	var err := ""
	var got: Array = []
	for k in 2:
		turns.set_seed(42)
		turns.uprisings.clear()
		turns.plan_uprising(main.map)
		got.append(turns.uprisings[0].duplicate())
	var u: Dictionary = got[0]
	if got[0].tile != got[1].tile or got[0].center != got[1].center:
		err = "같은 시드 다른 위치: %s" % [got]
	elif HexGrid.distance(u.tile, u.center) > 1:
		err = "위험 범위 중심이 실제 칸에서 멂"
	if err == "":
		main._show_uprisings()
		var items: Array = main.map.get_uprisings()
		if items.size() != 1 or items[0].exact != null or not u.tile in items[0].area:
			err = "1단계 표시: %s" % [items]
		elif items[0].text != "암초? 3":
			err = "1단계 글자: %s" % items[0].text
		main._on_hovered_tile_changed(u.tile, true)
		if err == "" and not main.info_label.text.contains("암초 융기 위험 (3페이즈 후, 정확한 칸 모름)"):
			err = "호버: %s" % main.info_label.text
	main.queue_free()
	return err


func test_wide_detect_reveals_exact_tile() -> String:
	var main := _make_main()
	var u := _setup(main, [["관측수", P, O], ["유적 파수기", X, O + SE * 3]])
	var f := _forecast(main, O + E * 3, 3, O + E * 3 + NE)
	main.turns.set_order(Order.new(u["관측수"], u["관측수"].get_action("detect_wide"), O))
	await _execute(main)
	var err := ""
	var items: Array = main.map.get_uprisings()
	if int(f.mark) != 0 or main.turns.uprising_level(f) != 0:
		err = "탐지 후 단계 %d" % main.turns.uprising_level(f)
	elif items.size() != 1 or items[0].exact != O + E * 3 or items[0].text != "암초 2" or not items[0].eye:
		err = "탐지 후 표시: %s" % [items]
	main._on_hovered_tile_changed(O + E * 3, true)
	if err == "" and not main.info_label.text.contains("암초 융기 예정 (2페이즈 후)"):
		err = "호버: %s" % main.info_label.text
	main.queue_free()
	return err


func test_security_bonus_shows_sign_only() -> String:
	var main := _make_main()
	main.turns.security_bonus = 1
	_forecast(main, O, 3)
	var err := ""
	if not main.map.get_uprisings().is_empty():
		err = "2단계인데 맵에 표시: %s" % [main.map.get_uprisings()]
	elif main.uprising_label.text != "암초 융기 징후 · 3페이즈 후":
		err = "징후 글자: '%s'" % main.uprising_label.text
	main.queue_free()
	return err
