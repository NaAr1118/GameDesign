extends Node2D
## 메인 씬: 헥사 맵을 화면 중앙에 배치하고 초기 캐릭터를 놓는다.
## 기획: design/GDD.md

## 시작 배치 (offset 좌표 col,row → 이름, 팀)
const START_UNITS := [
	{ "name": "전사", "team": Character.Team.PLAYER, "col": 2, "row": 3 },
	{ "name": "궁수", "team": Character.Team.PLAYER, "col": 1, "row": 5 },
	{ "name": "마법사", "team": Character.Team.PLAYER, "col": 2, "row": 6 },
	{ "name": "고블린", "team": Character.Team.ENEMY, "col": 9, "row": 2 },
	{ "name": "오크", "team": Character.Team.ENEMY, "col": 9, "row": 5 },
]

@onready var map: HexMap = $HexMap
@onready var build_label: Label = $UI/BuildLabel
@onready var info_label: Label = $UI/InfoLabel


func _ready() -> void:
	build_label.text = BuildInfo.read()
	for u in START_UNITS:
		var ch := Character.create(u.name, u.team)
		map.place_character(ch, HexGrid.offset_to_axial(u.col, u.row))
	map.hovered_tile_changed.connect(_on_hovered_tile_changed)
	get_viewport().size_changed.connect(_center_map)
	_center_map()


func _center_map() -> void:
	var view := get_viewport_rect().size
	var bounds := map.get_bounds()
	map.position = (view - bounds.size) / 2.0 - bounds.position + Vector2(0, 10)


func _on_hovered_tile_changed(hex: Vector2i, has_tile: bool) -> void:
	if not has_tile:
		info_label.text = ""
		return
	var off := HexGrid.axial_to_offset(hex)
	var text := "타일 (%d, %d)" % [off.x, off.y]
	var ch := map.get_character_at(hex)
	if ch:
		text += " · %s (%s)" % [ch.display_name, "아군" if ch.team == Character.Team.PLAYER else "적"]
	info_label.text = text
