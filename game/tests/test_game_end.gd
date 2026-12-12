extends Node
## 승리 / 패배 (I-003): 판정 함수, 제거 즉시 판정·연출 중단, 종료 상태 입력 차단.

const E := Vector2i(1, 0)
const W := Vector2i(-1, 0)
const NE := Vector2i(1, -1)
const NW := Vector2i(0, -1)
const SW := Vector2i(-1, 1)
const SE := Vector2i(0, 1)

const P := Character.Team.PLAYER
const X := Character.Team.ENEMY


func _make_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	return main


func _chars(teams: Array) -> Array[Character]:
	var result: Array[Character] = []
	for t: Character.Team in teams:
		result.append(Character.create("바위 갑각수", t))
	return result


func _free_all(list: Array) -> void:
	for ch: Character in list:
		if is_instance_valid(ch):
			ch.free()


func test_judge_outcomes() -> String:
	var cases := [
		[[P, X], TurnManager.Outcome.NONE],
		[[P, P], TurnManager.Outcome.VICTORY],
		[[X], TurnManager.Outcome.DEFEAT],
		[[], TurnManager.Outcome.DRAW],
	]
	for c: Array in cases:
		var list := _chars(c[0])
		var got := TurnManager.judge(list)
		_free_all(list)
		if got != c[1]:
			return "%s → %s (기대 %s)" % [c[0], TurnManager.Outcome.keys()[got],
					TurnManager.Outcome.keys()[c[1]]]
	return ""


## 맵을 비우고 지정 캐릭터만 둔다: [이름, 팀, 칸] 목록 → 이름 → 캐릭터.
func _setup(main: Node2D, units: Array) -> Dictionary:
	var map: HexMap = main.map
	for ch in map.get_characters():
		map.remove_character(ch)
		ch.free()
	var by_name := {}
	for u: Array in units:
		var ch := Character.create(u[0], u[1])
		map.place_character(ch, u[2])
		by_name[u[0]] = ch
	return by_name


func test_player_stops_after_deciding_removal() -> String:
	var main := _make_main()
	var a := HexGrid.offset_to_axial(5, 4)
	var u := _setup(main, [["돌격수", P, a], ["유적 파수기", X, a + E]])
	var warrior: Character = u["돌격수"]
	var goblin: Character = u["유적 파수기"]
	var player := CollisionPlayer.new(main.map)
	var calls := [0]
	player.stop_check = func() -> bool:
		calls[0] += 1
		return TurnManager.judge(main.map.get_characters()) != TurnManager.Outcome.NONE
	await player.play([
		{ "type": "remove", "char": goblin },
		{ "type": "slide", "char": warrior, "from": a, "to": a + E },
	])
	var err := ""
	if calls[0] != 1:
		err = "판정 호출 %d회" % calls[0]
	elif warrior.tile != a or warrior.position != main.map.tile_to_local(a):
		err = "승부 후 남은 연출(밀림)이 재생됨"
	main.queue_free()
	return err


func test_simultaneous_removal_judged_once_as_draw() -> String:
	var main := _make_main()
	var a := HexGrid.offset_to_axial(5, 4)
	var u := _setup(main, [["돌격수", P, a], ["유적 파수기", X, a + E]])
	var player := CollisionPlayer.new(main.map)
	var results := []
	player.stop_check = func() -> bool:
		var o := TurnManager.judge(main.map.get_characters())
		results.append(o)
		return o != TurnManager.Outcome.NONE
	await player.play([
		{ "type": "remove", "char": u["돌격수"] },
		{ "type": "remove", "char": u["유적 파수기"] },
	])
	var err := ""
	if results != [TurnManager.Outcome.DRAW]:
		err = "연속 제거 판정: %s (기대: 둘 다 지운 뒤 무승부 1회)" % [results]
	main.queue_free()
	return err


## 희생자(victim)를 6방향 모두 막힌 칸에 몰아넣어 깔리게 하는 배치.
## 공격자(attacker)가 희생자 칸으로, 보충(filler)이 공격자 출발 칸으로 이동.
func _pin_scenario(main: Node2D, victim: Array, wall_team: Character.Team) -> Dictionary:
	var a := HexGrid.offset_to_axial(5, 4)
	var units := [victim + [a], ["공격", wall_team, a + W], ["보충", wall_team, a + W + W]]
	for d: Vector2i in [E, NE, NW, SE, SW]:
		units.append(["벽%s" % d, wall_team, a + d])
	var u := _setup(main, units)
	for ch: Character in u.values():
		ch.collision_power = 6
	u[victim[0]].collision_power = victim[2] if victim.size() > 2 else 2
	var turns: TurnManager = main.turns
	turns.set_order(Order.new(u["공격"], u["공격"].actions[0], a))
	turns.set_order(Order.new(u["보충"], u["보충"].actions[0], a + W))
	return u


func _execute(main: Node2D) -> void:
	main.execute_orders()
	while main.state == main.State.BUSY:
		await get_tree().process_frame


func test_last_enemy_removed_victory_and_input_blocked() -> String:
	var main := _make_main()
	var u := _pin_scenario(main, ["유적 파수기", X], P)
	var turns: TurnManager = main.turns
	var turn_signals := [0]
	turns.turn_changed.connect(func(_t: int) -> void: turn_signals[0] += 1)
	await _execute(main)
	var err := ""
	if main.state != main.State.GAME_OVER:
		err = "종료 상태가 아님: %s" % main.State.keys()[main.state]
	elif turns.outcome != TurnManager.Outcome.VICTORY:
		err = "결과 %s" % TurnManager.Outcome.keys()[turns.outcome]
	elif turns.turn != 1 or turn_signals[0] != 0:
		err = "게임 종료 후 턴이 넘어감"
	elif main.turn_label.text != "턴 1 · 페이즈 1/9":
		err = "턴 표시 변경: %s" % main.turn_label.text
	if err == "":
		await get_tree().create_timer(TurnBanner.MOVE_IN_SEC + 0.1).timeout
		var banner: TurnBanner = main.turn_banner
		var view := banner.get_viewport_rect().size
		if not banner.visible or banner.get_title() != "승리!":
			err = "결과 배너: %s" % banner.get_title()
		elif banner.get_subtitle() != "1턴 · 새로고침하면 다시 시작":
			err = "보조 문구: %s" % banner.get_subtitle()
		elif absf(banner.position.x - banner.center_x(view)) > 1.0:
			err = "배너가 중앙에 멈추지 않음: x=%.1f" % banner.position.x
	# 입력 차단
	if err == "":
		var wall: Character = u["벽%s" % E]
		main._on_tile_clicked(wall.tile, MOUSE_BUTTON_LEFT)
		if main.selected != null or main.state != main.State.GAME_OVER:
			err = "종료 후 클릭으로 캐릭터가 선택됨"
	if err == "":
		var ev := InputEventAction.new()
		ev.action = "ui_cancel"
		ev.pressed = true
		main._unhandled_input(ev)
		var before: Vector2 = main.camera.offset
		main.pan_camera(Vector2(100, 50))
		if main.state != main.State.GAME_OVER or main.camera.offset != before:
			err = "종료 후 ESC·드래그가 반응함"
	if err == "":
		main._on_hovered_tile_changed(u["벽%s" % E].tile, true)
		if not main.execute_button.disabled:
			err = "명령 실행 버튼이 활성"
		elif main.map.is_input_enabled():
			err = "맵 입력이 켜져 있음"
		elif main.info_label.text != "":
			err = "종료 후 호버 정보 표시: %s" % main.info_label.text
	if err == "":
		await main.execute_orders()
		if turns.turn != 1 or turns.is_executing:
			err = "종료 후 명령 실행이 동작함"
	main.queue_free()
	return err


func test_last_player_removed_defeat() -> String:
	var main := _make_main()
	_pin_scenario(main, ["사수", P], X)
	await _execute(main)
	var err := ""
	if main.turns.outcome != TurnManager.Outcome.DEFEAT:
		err = "결과 %s (기대 DEFEAT)" % TurnManager.Outcome.keys()[main.turns.outcome]
	elif main.state != main.State.GAME_OVER:
		err = "종료 상태가 아님"
	await get_tree().create_timer(TurnBanner.MOVE_IN_SEC + 0.1).timeout
	if err == "" and main.turn_banner.get_title() != "패배":
		err = "배너: %s" % main.turn_banner.get_title()
	main.queue_free()
	return err


func test_no_decision_turn_continues() -> String:
	var main := _make_main()
	var warrior: Character = null
	for ch in main.map.get_characters():
		if ch.display_name == "돌격수":
			warrior = ch
	main.turns.set_order(Order.new(warrior, warrior.actions[0], warrior.tile + E))
	await _execute(main)
	while main.turn_banner.is_playing:
		await get_tree().process_frame
	var err := ""
	if main.turns.outcome != TurnManager.Outcome.NONE or main.state != main.State.IDLE:
		err = "승부 없는 턴이 종료됨"
	elif main.turns.phase != 2 or not main.map.is_input_enabled():
		err = "다음 페이즈 진행 안 됨"
	main.queue_free()
	return err
