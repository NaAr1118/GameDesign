extends Node
## HexMap + Character 배치 테스트.

func _make_map() -> HexMap:
	var main := load("res://scenes/main.tscn").instantiate() as Node
	var map: HexMap = main.get_node("HexMap")
	main.remove_child(map)
	main.free()
	add_child(map)
	return map


func test_map_size() -> String:
	var map := _make_map()
	var n := map.tile_count()
	var expected := map.columns * map.rows
	map.queue_free()
	return "" if n == expected else "타일 수 %d != %d" % [n, expected]


func test_map_is_rectangular() -> String:
	var map := _make_map()
	var bounds := map.get_bounds()
	# 각 행의 첫 타일 x 좌표가 짝/홀 행끼리 같아야 직사각형
	var x0 := map.tile_to_local(HexGrid.offset_to_axial(0, 0)).x
	var x2 := map.tile_to_local(HexGrid.offset_to_axial(0, 2)).x
	map.queue_free()
	if not is_equal_approx(x0, x2):
		return "짝수 행 시작 x 불일치 %f / %f" % [x0, x2]
	if bounds.size.x > 1280 or bounds.size.y > 680:
		return "맵이 화면(1280x720)보다 큼: %s" % bounds.size
	return ""


func test_place_character() -> String:
	var map := _make_map()
	var a := Character.create("A", Character.Team.PLAYER)
	var b := Character.create("B", Character.Team.ENEMY)
	var hex := HexGrid.offset_to_axial(3, 3)
	var err := ""
	if not map.place_character(a, hex):
		err = "빈 타일에 배치 실패"
	elif map.get_character_at(hex) != a:
		err = "get_character_at 불일치"
	elif a.position != map.tile_to_local(hex):
		err = "캐릭터 위치가 타일 중심이 아님"
	elif map.place_character(b, hex):
		err = "점유된 타일에 배치됨"
	elif map.place_character(b, Vector2i(100, 100)):
		err = "맵 밖에 배치됨"
	map.queue_free()
	if b.get_parent() == null:
		b.free()
	return err


func test_move_character_frees_old_tile() -> String:
	var map := _make_map()
	var a := Character.create("A", Character.Team.PLAYER)
	var h1 := HexGrid.offset_to_axial(1, 1)
	var h2 := HexGrid.offset_to_axial(2, 1)
	map.place_character(a, h1)
	map.place_character(a, h2)
	var err := ""
	if map.get_character_at(h1) != null:
		err = "이전 타일이 비워지지 않음"
	elif map.get_character_at(h2) != a or a.tile != h2:
		err = "새 타일에 없음"
	elif map.get_characters().size() != 1:
		err = "캐릭터 수 %d" % map.get_characters().size()
	map.queue_free()
	return err


func test_main_scene_places_start_units() -> String:
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var map: HexMap = main.get_node("HexMap")
	var n := map.get_characters().size()
	var expected: int = main.START_UNITS.size() + 3 + 6  # + 심해 장어 3부위 (I-017) + 거대 게 6칸 (I-017 2부)
	main.queue_free()
	return "" if n == expected else "시작 캐릭터 %d != %d" % [n, expected]
