extends GameTest
## 턴: 명령 접수 / 재명령 교체 / 일제 실행 / 턴 배너 테스트.



func _init() -> void:
	classic = true  # I-012 이전 배치 (돌격수 톱날검 등)


## UI 흐름 그대로 명령 접수: 선택 → 이동 버튼 → 대상 칸.
func _order_move(main: Node2D, ch: Character, target: Vector2i) -> void:
	main.select_character(ch)
	main.begin_action(ch.actions[0])
	main.choose_target(target)


func test_action_button_cancels_existing_order() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	var n := HexGrid.neighbors(warrior.tile)
	_order_move(main, warrior, n[0])
	main.select_character(warrior)
	var err := ""
	if main.panel.get_order_label() == null:
		err = "재선택 시 패널에 접수된 명령이 표시되지 않음"
	elif not main.panel.get_action_button("move").text.contains("다시"):
		err = "행동 버튼에 '다시 명령' 표시 없음"
	main.panel.get_action_button("move").pressed.emit()
	if err == "":
		if main.turns.order_count() != 0:
			err = "행동 버튼을 눌러도 기존 명령이 남아 있음"
		elif not main.map.get_order_arrows().is_empty():
			err = "행동 버튼을 눌러도 화살표가 남아 있음"
		elif main.execute_button.text != "명령 실행 (0)":
			err = "실행 버튼 표시: %s" % main.execute_button.text
		elif not main.hint_label.text.contains("기존 명령은 취소"):
			err = "안내 문구에 취소 알림 없음"
	main.choose_target(n[3])
	if err == "":
		if main.turns.order_count() != 1 or main.turns.get_order(warrior).target != n[3]:
			err = "새 명령이 접수되지 않음"
		elif main.map.get_order_arrows().size() != 1:
			err = "화살표 %d개" % main.map.get_order_arrows().size()
	main.queue_free()
	return err


func test_cancel_targeting_after_reorder_leaves_no_order() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	_order_move(main, warrior, HexGrid.neighbors(warrior.tile)[0])
	main.select_character(warrior)
	main.begin_action(warrior.actions[0])
	main._on_tile_clicked(warrior.tile, MOUSE_BUTTON_RIGHT)
	var err := ""
	if main.turns.get_order(warrior) != null:
		err = "대상 지정 취소 후 기존 명령이 되살아남"
	elif not main.map.get_order_arrows().is_empty():
		err = "화살표가 남아 있음"
	main.queue_free()
	return err


func test_panel_has_no_cancel_order_button() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	_order_move(main, warrior, HexGrid.neighbors(warrior.tile)[0])
	main.select_character(warrior)
	var err := ""
	for b in main.panel.find_children("*", "Button", true, false):
		if (b as Button).text.contains("명령 취소"):
			err = "패널에 '명령 취소' 버튼이 남아 있음"
	main.queue_free()
	return err


## I-019: 이동은 처리 순서표대로 하나씩 (돌격수 → 사수 고정).
func test_execute_moves_in_order_then_phase_changes() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	var archer := _unit(main, "사수")
	var mage := _unit(main, "척탄수")
	var w_to := HexGrid.neighbors(warrior.tile)[0]
	var a_to := HexGrid.neighbors(archer.tile)[0]
	var w_pos := warrior.position
	var a_pos := archer.position
	_order_move(main, warrior, w_to)
	_order_move(main, archer, a_to)
	var mage_tile := mage.tile
	main.turns.clear_enemy_plans()
	_force_order(main, ["돌격수", "사수"])
	main.execute_button.pressed.emit()
	await _wait(0.12)  # 돌격수 이동(0.25초) 도중
	var err := ""
	if warrior.position == w_pos or archer.position != a_pos:
		err = "차례대로 움직이지 않음 (돌격수 먼저, 사수는 아직)"
	elif not main.execute_button.disabled:
		err = "실행 중 버튼이 비활성화되지 않음"
	elif not main.map.get_order_arrows().is_empty():
		err = "실행 시작 후 화살표가 남아 있음"
	while main.turns.is_executing:  # 이동 완료 → 다이얼 한 칸 풀림 (I-010: 페이즈 변경은 배너 없음)
		await get_tree().process_frame
	await _wait(0.05)
	if err == "":
		if warrior.tile != w_to or archer.tile != a_to:
			err = "목표 칸에 도착하지 않음"
		elif mage.tile != mage_tile:
			err = "명령 없는 캐릭터가 움직임"
		elif main.turns.turn != 1 or main.turns.phase != 2 or main.turn_label.text != "턴 1 · 페이즈 2/9 · 명령 단계":
			err = "페이즈가 바뀌지 않음: %d-%d / %s" % [main.turns.turn, main.turns.phase, main.turn_label.text]
		elif main.turn_banner.is_playing:
			err = "페이즈 변경에 배너가 나옴"
	await _wait(0.5)
	if err == "":
		if main.state != main.State.IDLE or main.execute_button.disabled:
			err = "실행 후 입력 가능 상태로 돌아오지 않음"
		elif main.phase_dial.lit != 8:
			err = "다이얼 눈금 %d (기대 8)" % main.phase_dial.lit
		elif main.turns.order_count() != 0 or main.execute_button.text != "명령 실행 (0)":
			err = "실행 후 명령이 비워지지 않음"
	main.queue_free()
	return err


## I-001: 같은 칸으로 이동한 두 캐릭터는 실행 후 겹치지 않는다 (충돌로 해소).
func test_two_characters_to_same_tile_no_overlap_after_execute() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	var archer := _unit(main, "사수")
	main.map.place_character(archer, HexGrid.neighbors(warrior.tile)[0] + HexGrid.DIRECTIONS[0])
	var common := Vector2i(999, 999)
	for n in HexGrid.neighbors(warrior.tile):
		if HexGrid.distance(n, archer.tile) == 1 and main.map.is_free(n):
			common = n
	var err := ""
	if common == Vector2i(999, 999):
		err = "테스트 준비 실패: 공통 이웃 없음"
	else:
		_order_move(main, warrior, common)
		_order_move(main, archer, common)
		main.execute_orders()
		while main.turns.is_executing:
			await get_tree().process_frame
		# 돌격수 7 > 사수 4 → 돌격수가 주인, 사수는 돌격수의 진입 방향으로 밀림
		if warrior.tile != common:
			err = "돌격수가 칸 주인이 되지 않음"
		elif archer.tile == common:
			err = "사수가 밀려나지 않음 (겹침 남음)"
		elif main.map.get_characters_at(common).size() != 1:
			err = "칸의 캐릭터 수 %d" % main.map.get_characters_at(common).size()
		elif main.map.get_characters().size() != 7:
			err = "전체 캐릭터 수 %d" % main.map.get_characters().size()
	await _wait(1.3)
	main.queue_free()
	return err


func test_execute_with_no_orders_still_advances_phase() -> String:
	var main := _make_main()
	main.execute_orders()
	await _wait(1.0)
	var err := "" if main.turns.phase == 2 and main.state == main.State.IDLE else "명령 없이 실행 시 페이즈가 넘어가지 않음"
	main.queue_free()
	return err


func test_turn_banner_path() -> String:
	var main := _make_main()
	var banner: TurnBanner = main.turn_banner
	var view: Vector2 = main.get_viewport_rect().size
	banner.play(3)
	var err := ""
	if banner.position.x > 0.0:
		err = "왼쪽 화면 밖에서 시작하지 않음: %f" % banner.position.x
	await _wait(TurnBanner.MOVE_IN_SEC + 0.12)  # 정지 구간 중간
	var center_x := (view.x - TurnBanner.BANNER_SIZE.x) / 2.0
	var center_y := (view.y - TurnBanner.BANNER_SIZE.y) / 2.0
	if err == "":
		if absf(banner.position.x - center_x) > 1.0:
			err = "0.3초 정지 중 중앙에 있지 않음: %f" % banner.position.x
		elif absf(banner.position.y - center_y) > 1.0:
			err = "세로 중앙 아님: %f" % banner.position.y
		elif banner.get_title() != "턴 3":
			err = "텍스트: %s" % banner.get_title()
	await _wait(TurnBanner.HOLD_SEC + TurnBanner.MOVE_OUT_SEC)
	if err == "" and (banner.visible or banner.position.x < view.x):
		err = "오른쪽 화면 밖으로 사라지지 않음"
	main.queue_free()
	return err


## R-026: 행동 종류별 명령 목록은 원래 순서를 지킨다 (AttackTracker 취소 번호와 맞춤).
func test_orders_of_filters_by_action_type_in_order() -> String:
	var main := _make_main()
	var a := _unit(main, "돌격수")
	var b := _unit(main, "사수")
	var c := _unit(main, "척탄수")
	var mech := _unit(main, "정비공")
	var orders: Array[Order] = [
		Order.new(b, b.get_action("shoot"), c.tile, c),
		Order.new(a, a.actions[0], a.tile + Vector2i(1, 0)),
		Order.new(mech, mech.get_action("repair"), a.tile, a),
		Order.new(c, c.get_action("fireball"), a.tile),
	]
	var err := ""
	var attacks := TurnManager.orders_of(orders, AttackAction)
	var repairs := TurnManager.orders_of(orders, RepairAction)
	var moves := TurnManager.orders_of(orders, MoveAction)
	if attacks.size() != 2 or attacks[0].actor != b or attacks[1].actor != c:
		err = "공격 목록 %s" % [attacks.map(func(o: Order) -> String: return o.actor.display_name)]
	elif repairs.size() != 1 or repairs[0].actor != mech:
		err = "수리 목록 %d개" % repairs.size()
	elif moves.size() != 1 or moves[0].actor != a:
		err = "이동 목록 %d개" % moves.size()
	main.queue_free()
	return err


## R-027: 명령 표시(아군·적 화살표·선·링·`!`)와 머리 위 표지는 캐릭터 앞에 그린다.
func test_order_layers_drawn_in_front_of_characters() -> String:
	var main := _make_main()
	var map: HexMap = main.map
	var order: Array = map.get_children().map(func(n: Node) -> String: return n.name)
	var err := ""
	var ci := order.find("Characters")
	if not (order.find("Tiles") < order.find("Highlights") and order.find("Highlights") < ci):
		err = "타일·하이라이트가 캐릭터 뒤가 아님: %s" % [order]
	elif not (ci < order.find("EnemyOrders") and order.find("EnemyOrders") < order.find("OrderArrows")
			and order.find("OrderArrows") < order.find("Effects")):
		err = "명령 표시가 캐릭터 앞이 아님: %s" % [order]
	elif not (order.find("Highlights") < order.find("EnemyFills") and order.find("EnemyFills") < ci
			and order.find("Highlights") < order.find("OrderFills") and order.find("OrderFills") < ci):
		err = "범위 채움이 캐릭터 뒤가 아님: %s" % [order]
	if err == "":
		for ch: Character in map.get_characters():
			var label := ch.get_node_or_null("Intent") as CanvasItem
			if label and label.z_index < 1:
				err = "%s 머리 위 표지가 다른 캐릭터 뒤에 그려짐" % ch.display_name
				break
	main.queue_free()
	return err
