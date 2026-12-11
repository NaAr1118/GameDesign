extends Node
## HexGrid 좌표 수학 테스트.

func test_pixel_round_trip() -> String:
	for q in range(-5, 6):
		for r in range(-5, 6):
			var hex := Vector2i(q, r)
			var p := HexGrid.axial_to_pixel(hex, 36.0)
			# 중심에서 약간 벗어난 점도 같은 타일이어야 함
			for off in [Vector2.ZERO, Vector2(10, 5), Vector2(-12, -8)]:
				var back := HexGrid.pixel_to_axial(p + off, 36.0)
				if back != hex:
					return "%s + %s → %s" % [hex, off, back]
	return ""


func test_distance() -> String:
	if HexGrid.distance(Vector2i(0, 0), Vector2i(0, 0)) != 0:
		return "같은 타일 거리 != 0"
	for n in HexGrid.neighbors(Vector2i(2, -1)):
		if HexGrid.distance(Vector2i(2, -1), n) != 1:
			return "이웃 거리 != 1: %s" % n
	if HexGrid.distance(Vector2i(0, 0), Vector2i(3, -1)) != 3:
		return "(0,0)-(3,-1) 거리 != 3"
	return ""


func test_neighbors_are_adjacent_in_pixels() -> String:
	var expected := HexGrid.SQRT3 * 36.0  # 이웃 중심 간 거리
	for n in HexGrid.neighbors(Vector2i.ZERO):
		var d := HexGrid.axial_to_pixel(n, 36.0).length()
		if absf(d - expected) > 0.01:
			return "이웃 %s 거리 %f != %f" % [n, d, expected]
	return ""


func test_offset_round_trip() -> String:
	for row in 9:
		for col in 12:
			var back := HexGrid.axial_to_offset(HexGrid.offset_to_axial(col, row))
			if back != Vector2i(col, row):
				return "(%d,%d) → %s" % [col, row, back]
	return ""
