class_name HexMesh
## 여러 육각형을 '메시 하나'로 묶어 만드는 도우미.
## 웹(Compatibility 렌더러)에서는 draw_polygon/draw_polyline 이 도형마다 그리기 호출을 따로 쓰므로,
## 타일처럼 많은 도형은 메시 하나로 합쳐 그리기 호출 1회로 그린다.

var _verts := PackedVector2Array()
var _colors := PackedColorArray()
var _unit := HexGrid.corners(1.0)


## 채워진 육각형 (삼각형 6개, 중심 기준 부채꼴)
func add_fill(center: Vector2, radius: float, color: Color) -> void:
	for i in 6:
		_tri(center, center + _unit[i] * radius, center + _unit[(i + 1) % 6] * radius, color)


## 육각형 테두리 (outer~inner 사이의 띠)
func add_ring(center: Vector2, outer: float, inner: float, color: Color) -> void:
	for i in 6:
		var j := (i + 1) % 6
		var o1 := center + _unit[i] * outer
		var o2 := center + _unit[j] * outer
		var i1 := center + _unit[i] * inner
		var i2 := center + _unit[j] * inner
		_tri(o1, o2, i2, color)
		_tri(o1, i2, i1, color)


func is_empty() -> bool:
	return _verts.is_empty()


func vertex_count() -> int:
	return _verts.size()


func build() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if _verts.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_COLOR] = _colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _tri(a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	_verts.append_array([a, b, c])
	_colors.append_array([color, color, color])
