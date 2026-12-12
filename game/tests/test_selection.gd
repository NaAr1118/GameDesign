extends Node
## 캐릭터 선택 → 정보 패널 → 이동 명령 흐름 테스트.

const Main := preload("res://scripts/main.gd")


func _make_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	TestFixtures.classic(main)  # I-012 이전 배치 (돌격수 톱날검 등)
	return main


func _wait(sec: float = 0.5) -> void:
	await get_tree().create_timer(sec).timeout


func _unit(main: Node2D, unit_name: String) -> Character:
	for ch in main.map.get_characters():
		if ch.display_name == unit_name:
			return ch
	return null


## I-001: 캐릭터가 있는 인접 칸도 이동 대상 (맵 밖만 제외).
func test_move_action_targets_adjacent_tiles_including_occupied() -> String:
	var main := _make_main()
	var map: HexMap = main.map
	var warrior := _unit(main, "돌격수")
	var action := MoveAction.new()
	var targets := action.get_target_tiles(map, warrior)
	var err := ""
	if targets.size() != 6:
		err = "빈 공간 한가운데 대상 수 %d != 6" % targets.size()
	# 이웃 한 칸에 적이 있어도 6칸 (그 칸 포함)
	var blocker := Character.create("막는이", Character.Team.ENEMY)
	map.place_character(blocker, HexGrid.neighbors(warrior.tile)[0])
	targets = action.get_target_tiles(map, warrior)
	if err == "" and (targets.size() != 6 or not blocker.tile in targets):
		err = "캐릭터가 있는 칸이 대상에서 빠짐: %d" % targets.size()
	# 맵 모서리 (0,0) 은 이웃이 2~3칸뿐
	var corner := Character.create("구석", Character.Team.PLAYER)
	map.place_character(corner, HexGrid.offset_to_axial(0, 0))
	for t in action.get_target_tiles(map, corner):
		if not map.has_tile(t):
			err = "맵 밖 칸이 대상에 포함됨: %s" % t
	main.queue_free()
	return err


func test_focus_position_puts_character_in_visible_area() -> String:
	var view := Vector2(1280, 720)
	var world := Vector2(300, 200)
	var third := 1.0 / 3.0
	# 양옆 패널(각 1/3) → 화면 정중앙
	var cam := Main.focus_camera_position(world, view, 1.5, third, third)
	var screen_x := (world.x - cam.x) * 1.5 + view.x / 2.0
	if absf(screen_x - view.x / 2.0) > 0.01:
		return "양옆 패널: 화면 x %f != 중앙 %f" % [screen_x, view.x / 2.0]
	# 오른쪽 패널만 → 왼쪽 2/3 영역의 중앙
	cam = Main.focus_camera_position(world, view, 1.5, 0.0, third)
	screen_x = (world.x - cam.x) * 1.5 + view.x / 2.0
	var expected := view.x * (2.0 / 3.0) / 2.0
	return "" if absf(screen_x - expected) < 0.01 else "오른쪽 패널만: 화면 x %f != %f" % [screen_x, expected]


func test_select_zooms_and_opens_panel() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	main._on_tile_clicked(warrior.tile, MOUSE_BUTTON_LEFT)
	await _wait()
	var err := ""
	if main.state != main.State.SELECTED or main.selected != warrior:
		err = "선택 상태 아님"
	elif not is_equal_approx(main.camera.zoom.x, 1.5):
		err = "확대 배율 %s" % main.camera.zoom
	elif not main.panel.is_open or not main.panel.visible:
		err = "패널이 열리지 않음"
	elif absf(main.panel.position.x - 1280.0 * 2.0 / 3.0) > 1.0:
		err = "패널 위치 %f" % main.panel.position.x
	elif absf(main.panel.size.x - 1280.0 / 3.0) > 1.0:
		err = "패널 너비 %f (화면 1/3 아님)" % main.panel.size.x
	elif not warrior.selected:
		err = "선택 표시 없음"
	elif main.panel.get_action_button("move") == null or main.panel.get_action_button("move").disabled:
		err = "이동 버튼 없음/비활성"
	main.queue_free()
	return err


func test_move_button_shows_targets_and_unzooms() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	main.select_character(warrior)
	await _wait()
	main.panel.get_action_button("move").pressed.emit()
	await _wait()
	var err := ""
	if main.state != main.State.TARGETING:
		err = "대상 지정 상태 아님"
	elif not is_equal_approx(main.camera.zoom.x, 1.0):
		err = "확대가 풀리지 않음: %s" % main.camera.zoom
	elif main.map.get_highlights().size() != 6:
		err = "하이라이트 칸 수 %d" % main.map.get_highlights().size()
	elif main.panel.is_open:
		err = "패널이 닫히지 않음"
	elif not main.hint_label.visible:
		err = "안내 문구 없음"
	main.queue_free()
	return err


func test_choose_target_registers_order_without_moving() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	var from := warrior.tile
	main.select_character(warrior)
	main.begin_action(warrior.actions[0])
	var target: Vector2i = main.target_tiles[2]
	var err := ""
	main._on_tile_clicked(target, MOUSE_BUTTON_LEFT)
	await _wait()
	if err == "":
		var order: Order = main.turns.get_order(warrior)
		if order == null or order.target != target:
			err = "명령이 접수되지 않음"
		elif warrior.tile != from or main.map.get_character_at(from) != warrior:
			err = "명령 접수만 했는데 캐릭터가 움직임"
		elif main.map.get_order_arrows() != [[from, target]]:
			err = "이동 화살표 표시 불일치: %s" % [main.map.get_order_arrows()]
		elif main.state != main.State.IDLE or main.selected != null:
			err = "명령 접수 후 선택이 해제되지 않음"
		elif not main.map.get_highlights().is_empty():
			err = "하이라이트가 남아 있음"
		elif main.execute_button.text != "명령 실행 (1)":
			err = "실행 버튼 표시: %s" % main.execute_button.text
	main.queue_free()
	return err


func _start_targeting(main: Node2D) -> Character:
	var warrior := _unit(main, "돌격수")
	main.select_character(warrior)
	main.begin_action(warrior.actions[0])
	return warrior


func _expect_deselected(main: Node2D, how: String) -> String:
	if main.state != main.State.IDLE or main.selected != null:
		return "%s 후 선택이 해제되지 않음 (상태 %d)" % [how, main.state]
	if main.panel.is_open:
		return "%s 후 패널이 열려 있음" % how
	if not main.map.get_highlights().is_empty():
		return "%s 후 하이라이트가 남아 있음" % how
	if main.hint_label.visible:
		return "%s 후 안내 문구가 남아 있음" % how
	if not is_equal_approx(main.camera.zoom.x, 1.0):
		return "%s 후 확대 상태" % how
	if main.turns.order_count() != 0:
		return "%s 후 명령이 접수됨" % how
	return ""


func test_targeting_right_click_cancels() -> String:
	var main := _make_main()
	var warrior := _start_targeting(main)
	main._on_tile_clicked(main.target_tiles[0], MOUSE_BUTTON_RIGHT)  # 범위 안이어도 우클릭은 취소
	await _wait()
	var err := _expect_deselected(main, "우클릭")
	if err == "" and warrior.selected:
		err = "선택 링이 남아 있음"
	main.queue_free()
	return err


func test_targeting_left_click_outside_range_cancels() -> String:
	var main := _make_main()
	var warrior := _start_targeting(main)
	var outside := warrior.tile + Vector2i(3, 0)
	var err := ""
	if outside in main.target_tiles or not main.map.has_tile(outside):
		err = "테스트 준비 실패"
	main._on_tile_clicked(outside, MOUSE_BUTTON_LEFT)
	await _wait()
	if err == "":
		err = _expect_deselected(main, "범위 밖 좌클릭")
	main.queue_free()
	return err


func test_targeting_left_click_off_map_cancels() -> String:
	var main := _make_main()
	_start_targeting(main)
	main._on_tile_clicked(Vector2i(-50, -50), MOUSE_BUTTON_LEFT)
	await _wait()
	var err := _expect_deselected(main, "맵 바깥 좌클릭")
	main.queue_free()
	return err


func test_targeting_escape_cancels() -> String:
	var main := _make_main()
	_start_targeting(main)
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	main._unhandled_input(ev)
	await _wait()
	var err := _expect_deselected(main, "ESC")
	main.queue_free()
	return err


func test_targeting_click_other_character_selects_it() -> String:
	var main := _make_main()
	var warrior := _start_targeting(main)
	var goblin := _unit(main, "유적 파수기")
	main._on_tile_clicked(goblin.tile, MOUSE_BUTTON_LEFT)
	await _wait()
	var err := ""
	if main.state != main.State.SELECTED or main.selected != goblin:
		err = "범위 밖 캐릭터 클릭 시 그 캐릭터가 선택되지 않음"
	elif warrior.selected:
		err = "이전 캐릭터 선택 링이 남아 있음"
	elif not main.map.get_highlights().is_empty() or main.hint_label.visible:
		err = "대상 지정 표시가 남아 있음"
	elif main.panel.character != goblin or not main.panel.is_open:
		err = "패널에 새 캐릭터가 표시되지 않음"
	elif main.turns.order_count() != 0:
		err = "명령이 접수됨"
	main.queue_free()
	return err


func test_click_empty_deselects() -> String:
	var main := _make_main()
	main.select_character(_unit(main, "돌격수"))
	main._on_tile_clicked(HexGrid.offset_to_axial(6, 8), MOUSE_BUTTON_LEFT)
	await _wait()
	var err := ""
	if main.state != main.State.IDLE or main.panel.is_open or main.panel.visible:
		err = "빈 칸 클릭으로 선택 해제되지 않음"
	elif not is_equal_approx(main.camera.zoom.x, 1.0):
		err = "확대가 풀리지 않음"
	main.queue_free()
	return err


func test_enemy_cannot_be_commanded() -> String:
	var main := _make_main()
	var goblin := _unit(main, "유적 파수기")
	main.select_character(goblin)
	var err := ""
	if not main.panel.get_action_button("move").disabled:
		err = "적 캐릭터 이동 버튼이 활성화됨"
	main.begin_action(goblin.actions[0])
	if err == "" and main.state != main.State.SELECTED:
		err = "적에게 행동 명령이 들어감"
	main.queue_free()
	return err


func test_panel_refresh_twice_in_one_frame_keeps_buttons() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	main.select_character(warrior)
	main.select_character(_unit(main, "사수"))  # 같은 프레임에 패널 두 번 갱신
	var b: Button = main.panel.get_action_button("move")
	var err := ""
	if b == null:
		err = "같은 프레임 재갱신 후 이동 버튼을 찾을 수 없음"
	elif main.panel.get_node("%ActionButtons").get_child_count() != _unit(main, "사수").actions.size():
		err = "버튼이 중복됨: %d" % main.panel.get_node("%ActionButtons").get_child_count()
	main.queue_free()
	return err


func _mouse_button(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	return ev


func _mouse_motion(pos: Vector2, relative: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.relative = relative
	return ev


func test_drag_pans_camera_and_keeps_zoom() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	main.select_character(warrior)
	await _wait()
	var cam: Camera2D = main.camera
	var before: Vector2 = cam.get_screen_center_position()
	main.pan_camera(Vector2(-60, 30))  # 마우스를 왼쪽·아래로 끌면 화면은 오른쪽·위를 보여 준다
	await get_tree().process_frame
	var err := ""
	var moved: Vector2 = cam.get_screen_center_position() - before
	if main.state != main.State.SELECTED or main.selected != warrior:
		err = "드래그 후 선택이 풀림"
	elif not is_equal_approx(cam.zoom.x, 1.5):
		err = "드래그 후 확대 배율 %s" % cam.zoom
	elif not moved.is_equal_approx(Vector2(40, -20)):
		err = "화면 이동량 %s != (40, -20) (드래그량 / 배율)" % moved
	elif not main.panel.is_open:
		err = "드래그 후 패널이 닫힘"
	main.queue_free()
	return err


func test_drag_is_ignored_when_not_zoomed() -> String:
	var main := _make_main()
	await _wait()
	main.pan_camera(Vector2(-200, 0))
	var err := "" if main.camera.offset == Vector2.ZERO else "대기 상태에서 화면이 움직임"
	main.queue_free()
	return err


func test_drag_is_clamped_to_map_bounds() -> String:
	var main := _make_main()
	main.select_character(_unit(main, "돌격수"))
	await _wait()
	main.pan_camera(Vector2(100000, 100000))
	var bounds: Rect2 = main.map.get_bounds()
	var rect := Rect2(main.map.global_position + bounds.position, bounds.size)
	var center: Vector2 = main.camera.position + main.camera.offset
	var err := ""
	if not center.is_equal_approx(rect.position):
		err = "화면 중앙 %s 이 맵 왼쪽 위 %s 에서 멈추지 않음" % [center, rect.position]
	main.queue_free()
	return err


func test_pan_resets_on_reselect_and_deselect() -> String:
	var main := _make_main()
	main.select_character(_unit(main, "돌격수"))
	await _wait()
	main.pan_camera(Vector2(-90, 0))
	main.select_character(_unit(main, "사수"))
	await _wait()
	var err := ""
	if main.camera.offset.length() > 0.01:
		err = "다른 캐릭터 선택 후 화면 이동이 남음 %s" % main.camera.offset
	main.pan_camera(Vector2(-90, 0))
	main.deselect()
	await _wait()
	if err == "" and (main.camera.offset.length() > 0.01 or not is_equal_approx(main.camera.zoom.x, 1.0)):
		err = "선택 해제 후 화면 원위치 안 됨 offset %s zoom %s" % [main.camera.offset, main.camera.zoom]
	main.queue_free()
	return err


func test_map_drag_does_not_click() -> String:
	var main := _make_main()
	var map: HexMap = main.map
	var clicks: Array = []
	var drags: Array = []
	map.tile_clicked.connect(func(h: Vector2i, b: MouseButton) -> void: clicks.append(h))
	map.map_dragged.connect(func(d: Vector2) -> void: drags.append(d))
	var p := Vector2(400, 300)
	# 짧은 클릭(임계값 미만 흔들림) → 뗄 때 클릭 1회
	map._unhandled_input(_mouse_button(p, true))
	map._input(_mouse_motion(p + Vector2(3, 0), Vector2(3, 0)))
	var err := ""
	if not clicks.is_empty():
		err = "누르는 순간 클릭이 발생함"
	map._input(_mouse_button(p + Vector2(3, 0), false))
	if err == "" and (clicks.size() != 1 or not drags.is_empty()):
		err = "짧은 클릭: 클릭 %d회, 드래그 %d회" % [clicks.size(), drags.size()]
	# 드래그 → 클릭 없음, 이동량 전달
	clicks.clear()
	map._unhandled_input(_mouse_button(p, true))
	map._input(_mouse_motion(p + Vector2(20, 0), Vector2(20, 0)))
	map._input(_mouse_motion(p + Vector2(30, 5), Vector2(10, 5)))
	map._input(_mouse_button(p + Vector2(30, 5), false))
	if err == "" and not clicks.is_empty():
		err = "드래그 후 클릭이 발생함"
	elif err == "" and drags != [Vector2(20, 0), Vector2(10, 5)]:
		err = "드래그 이동량 %s" % [drags]
	main.queue_free()
	return err


func test_select_opens_status_panel_and_centers_character() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	main.select_character(warrior)
	await _wait()
	var left: StatusPanel = main.status_panel
	var view: Vector2 = main.get_viewport_rect().size
	var err := ""
	var screen: Vector2 = main.get_viewport().get_canvas_transform() * warrior.global_position
	if not left.is_open or not left.visible:
		err = "왼쪽 패널이 열리지 않음"
	elif absf(left.position.x) > 1.0:
		err = "왼쪽 패널 위치 %f" % left.position.x
	elif not left.size.is_equal_approx(main.panel.size):
		err = "왼쪽 패널 크기 %s != 오른쪽 %s" % [left.size, main.panel.size]
	elif left.character != warrior or main.panel.character != warrior:
		err = "양쪽 패널이 선택 캐릭터를 보이지 않음"
	elif screen.distance_to(view / 2.0) > 1.0:
		err = "캐릭터 화면 위치 %s 가 중앙 %s 아님" % [screen, view / 2.0]
	elif main.info_label.visible or main.build_label.visible or main.title_label.visible:
		err = "선택 중 왼쪽 글자가 보임"
	main.deselect()
	await _wait()
	if err == "" and (left.is_open or left.visible):
		err = "선택 해제 후 왼쪽 패널이 닫히지 않음"
	elif err == "" and not (main.info_label.visible and main.build_label.visible and main.title_label.visible):
		err = "선택 해제 후 왼쪽 글자가 다시 보이지 않음"
	main.queue_free()
	return err


func test_action_button_closes_status_panel() -> String:
	var main := _make_main()
	main.select_character(_unit(main, "돌격수"))
	await _wait()
	main.begin_action(main.selected.actions[0])
	await _wait()
	var err := ""
	if main.status_panel.is_open or main.status_panel.visible:
		err = "대상 지정 중 왼쪽 패널이 열려 있음"
	elif not main.build_label.visible:
		err = "대상 지정 중 빌드 번호가 숨겨짐"
	main.queue_free()
	return err


## R-021: 왼쪽 = 캐릭터 정보(이름·능력치·장비), 오른쪽 = 전투·조작(명령·행동 버튼).
func test_panels_split_status_and_controls() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	main.select_character(warrior)
	var status: StatusPanel = main.status_panel
	var control: ActionPanel = main.panel
	var err := ""
	if not status.find_children("*", "Button", true, false).is_empty():
		err = "왼쪽 패널에 버튼이 있음"
	elif not status.get_info_text().contains("HP 13/13") or not status.get_info_text().contains("충돌력 6"):
		err = "왼쪽 능력치: %s" % status.get_info_text()
	elif not status.get_slot_texts()[1].contains("톱날검 — 베기"):
		err = "왼쪽 장비: %s" % [status.get_slot_texts()]
	elif control.get_action_button("slash") == null or control.get_action_button("move") == null:
		err = "오른쪽 행동 버튼 없음"
	elif control.find_children("Slot*", "Label", true, false).size() > 0 or control.find_children("InfoLabel", "", true, false).size() > 0:
		err = "오른쪽 패널에 스테이터스가 있음"
	elif control.get_node_or_null("%Commands/NoOrderLabel") == null:
		err = "명령 없음 표시 없음"
	# 명령 접수 → 오른쪽에 접수된 명령
	if err == "":
		main.select_character(warrior)
		main.begin_action(warrior.get_action("move"))
		main.choose_target(HexGrid.neighbors(warrior.tile)[0])
		main.select_character(warrior)
		if control.get_order_label() == null or control.get_node_or_null("%Commands/NoOrderLabel") != null:
			err = "오른쪽 접수된 명령 표시"
	# 무력화: 왼쪽 상태 줄, 오른쪽 안내·버튼 없음
	if err == "":
		var archer := _unit(main, "사수")
		archer.set_total_hp(0)
		main.select_character(archer)
		if not status.get_state_text().contains("무력화 (9페이즈 뒤 제거)"):
			err = "왼쪽 무력화 상태: '%s'" % status.get_state_text()
		elif not control.get_note_text().contains("무력화됨") or control.get_action_button("move") != null:
			err = "오른쪽 무력화 안내/버튼"
	# 적: 오른쪽에 예정된 행동, 명령 없음 표시는 없음
	if err == "":
		main.select_character(_unit(main, "유적 파수기"))
		if control.get_plan_label() == null or control.get_node_or_null("%Commands/NoOrderLabel") != null:
			err = "적 선택 시 오른쪽 예정 행동"
		elif status.get_state_text() != "":
			err = "적 상태 줄이 보임"
	main.queue_free()
	return err
