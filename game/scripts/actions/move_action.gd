class_name MoveAction
extends CharacterAction
## 이동: 인접한 빈 타일 1칸으로 이동한다.
## 기획: design/systems/actions.md

const MOVE_DURATION := 0.25

var move_range: int = 1


func _init() -> void:
	id = "move"
	display_name = "이동"
	description = "인접한 빈 칸 1칸으로 이동"


func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for hex in HexGrid.neighbors(actor.tile):
		if map.is_free(hex):
			result.append(hex)
	return result


func execute(map: HexMap, actor: Character, target: Vector2i) -> void:
	var tween := map.move_character(actor, target, MOVE_DURATION)
	if tween:
		await tween.finished
