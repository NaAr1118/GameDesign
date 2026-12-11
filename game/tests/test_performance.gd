extends Node
## 성능 구조 회귀 테스트: 매 프레임 다시 그리는 작업이 다시 생기지 않도록 확인.

func _make_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	return main


func test_tiles_are_single_mesh() -> String:
	var main := _make_main()
	var map: HexMap = main.map
	var mesh := map.get_tile_mesh()
	var err := ""
	if mesh == null or mesh.get_surface_count() != 1:
		err = "타일이 메시 하나로 묶이지 않음"
	else:
		# 타일당 채우기 6삼각형 + 테두리 12삼각형 = 18삼각형 = 54정점
		var verts: int = mesh.surface_get_array_len(0)
		if verts != map.tile_count() * 54:
			err = "타일 메시 정점 수 %d != %d" % [verts, map.tile_count() * 54]
	if err == "" and map.has_method("_draw"):
		err = "HexMap 에 _draw 가 남아 있음 (매번 전체 다시 그리기)"
	main.queue_free()
	return err


func test_characters_do_not_process_every_frame() -> String:
	var main := _make_main()
	var err := ""
	for ch in main.map.get_characters():
		if ch.is_processing():
			err = "%s 가 매 프레임 _process 를 돎" % ch.display_name
	main.queue_free()
	return err


func test_selection_ring_and_highlight_pulse_use_tweens() -> String:
	var main := _make_main()
	var warrior: Character = main.map.get_characters()[0]
	main.select_character(warrior)
	var err := ""
	if not warrior.is_ring_visible():
		err = "선택 링이 보이지 않음"
	main.begin_action(warrior.actions[0])
	if err == "" and not main.map.is_highlight_pulsing():
		err = "하이라이트 맥동 트윈이 없음"
	main.map.clear_highlights()
	if err == "" and main.map.is_highlight_pulsing():
		err = "하이라이트를 지워도 트윈이 계속 돎"
	main.deselect()
	if err == "" and warrior.is_ring_visible():
		err = "선택 해제 후에도 링이 보임"
	main.queue_free()
	return err
