extends Node
## 웹 검증 도구용 질의 창구(WebDebug) 테스트. 헤드리스에서는 JS 연결 없이 query() 만 확인.


func _make_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	TestFixtures.classic(main)  # I-012 이전 배치 (돌격수 톱날검 등)
	return main


func test_query_tile_unit_button_state() -> String:
	var main := _make_main()
	for i in WebDebug.READY_FRAMES:  # 시작 prewarm 이 끝난 뒤 (웹의 godotReady 와 같은 시점)
		await get_tree().process_frame
	var dbg: Node = get_tree().root.get_node("WebDebug")
	var err := ""
	var warrior_pos = dbg.query("unit", "돌격수", main)
	var tile_pos = dbg.query("tile", [2, 3], main)  # 돌격수 시작 위치
	if warrior_pos == null or tile_pos == null:
		err = "위치 질의 실패: %s / %s" % [warrior_pos, tile_pos]
	elif warrior_pos != tile_pos:
		err = "돌격수 위치 %s != 타일 (2,3) %s" % [warrior_pos, tile_pos]
	elif dbg.query("unit", "없는이름", main) != null:
		err = "없는 캐릭터가 null 이 아님"
	if err == "":
		var b = dbg.query("button", "명령 실행", main)
		# 화면 좌표 = 창 배율(final transform) × 뷰포트 좌표 (헤드리스는 창 배율이 웹과 다름)
		var c: Vector2 = main.get_viewport().get_final_transform() * main.execute_button.get_global_rect().get_center()
		if b == null or Vector2(b[0], b[1]).distance_to(c) > 1.0:
			err = "버튼 위치 %s != 버튼 중심 %s" % [b, c]
		elif dbg.query("button", "이동", main) != null:
			err = "닫힌 패널(화면 밖)의 버튼이 찾아짐"
	if err == "":
		main.select_character(main.map.get_characters()[0])
		await get_tree().create_timer(0.6).timeout  # 패널 슬라이드 인
		if dbg.query("button", "이동", main) == null:
			err = "열린 패널의 이동 버튼을 찾지 못함"
		main.deselect()
	if err == "":
		var st: Dictionary = dbg.query("state", null, main)
		if st.state != "IDLE" or st.turn != 1 or st.units.get("사수") != [1, 5]:
			err = "상태: %s" % st
	main.queue_free()
	return err


func test_query_arrange() -> String:
	var main := _make_main()
	await get_tree().process_frame
	var dbg: Node = get_node("/root/WebDebug")
	var st = dbg.query("arrange", { "바위 갑각수": null, "유적 파수기": [0, 0] }, main)
	var err := ""
	if st == null:
		err = "arrange 실패"
	elif st.units.has("바위 갑각수") or st.units.get("유적 파수기") != [0, 0]:
		err = "배치 결과: %s" % [st.units]
	elif st.outcome != "NONE":
		err = "outcome: %s" % st.outcome
	elif dbg.query("arrange", { "돌격수": [0, 0] }, main) != null:
		err = "다른 캐릭터가 있는 칸에 배치됨"
	main.queue_free()
	return err
