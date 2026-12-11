class_name HexMap
extends Node2D
## 직사각형 헥사 타일맵. 타일 그리기, 좌표 변환, 캐릭터 배치(점유) 관리.
## 기획: design/systems/hex_map.md

signal hovered_tile_changed(hex: Vector2i, has_tile: bool)

@export var columns: int = 12
@export var rows: int = 9
@export var hex_size: float = 36.0

@export var tile_color_a := Color(0.27, 0.42, 0.30)
@export var tile_color_b := Color(0.31, 0.47, 0.33)
@export var outline_color := Color(0.12, 0.18, 0.13)
@export var hover_color := Color(1.0, 1.0, 1.0, 0.25)

var _tiles: Dictionary[Vector2i, bool] = {}
var _occupants: Dictionary[Vector2i, Character] = {}
var _hovered := Vector2i(999999, 999999)
var _corners: PackedVector2Array

@onready var characters_root: Node2D = $Characters


func _ready() -> void:
	generate()


func generate() -> void:
	_tiles.clear()
	_corners = HexGrid.corners(hex_size)
	for row in rows:
		for col in columns:
			_tiles[HexGrid.offset_to_axial(col, row)] = true
	queue_redraw()


func has_tile(hex: Vector2i) -> bool:
	return _tiles.has(hex)


func tile_count() -> int:
	return _tiles.size()


func get_tiles() -> Array[Vector2i]:
	return _tiles.keys()


func tile_to_local(hex: Vector2i) -> Vector2:
	return HexGrid.axial_to_pixel(hex, hex_size)


func local_to_tile(p: Vector2) -> Vector2i:
	return HexGrid.pixel_to_axial(p, hex_size)


## 맵 전체가 차지하는 영역 (로컬 좌표).
func get_bounds() -> Rect2:
	var rect := Rect2()
	var first := true
	var half := Vector2(HexGrid.SQRT3 / 2.0 * hex_size, hex_size)
	for hex in _tiles:
		var c := tile_to_local(hex)
		var r := Rect2(c - half, half * 2.0)
		rect = r if first else rect.merge(r)
		first = false
	return rect


# --- 캐릭터 배치 -------------------------------------------------------

func get_character_at(hex: Vector2i) -> Character:
	return _occupants.get(hex)


func is_free(hex: Vector2i) -> bool:
	return has_tile(hex) and not _occupants.has(hex)


## 캐릭터를 타일에 놓는다. 맵 밖이거나 이미 다른 캐릭터가 있으면 false.
func place_character(ch: Character, hex: Vector2i) -> bool:
	if not is_free(hex):
		return false
	if ch.get_parent() != characters_root:
		if ch.get_parent():
			ch.get_parent().remove_child(ch)
		characters_root.add_child(ch)
	if _occupants.get(ch.tile) == ch:
		_occupants.erase(ch.tile)
	_occupants[hex] = ch
	ch.tile = hex
	ch.position = tile_to_local(hex)
	return true


func remove_character(ch: Character) -> void:
	if _occupants.get(ch.tile) == ch:
		_occupants.erase(ch.tile)
	if ch.get_parent() == characters_root:
		characters_root.remove_child(ch)


func get_characters() -> Array[Character]:
	var result: Array[Character] = []
	result.assign(_occupants.values())
	return result


# --- 입력 / 그리기 -----------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hex := local_to_tile(get_local_mouse_position())
		if hex != _hovered:
			_hovered = hex
			queue_redraw()
			hovered_tile_changed.emit(hex, has_tile(hex))


func _draw() -> void:
	for hex in _tiles:
		var c := tile_to_local(hex)
		var pts := PackedVector2Array()
		for p in _corners:
			pts.append(c + p)
		var shade := tile_color_a if (hex.x + hex.y * 2) % 3 == 0 else tile_color_b
		draw_colored_polygon(pts, shade)
		if hex == _hovered:
			draw_colored_polygon(pts, hover_color)
		pts.append(pts[0])
		draw_polyline(pts, outline_color, 2.0, true)
