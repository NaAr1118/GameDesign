class_name MoveAction
extends CharacterAction
## 이동: 인접한 타일 1칸으로 이동한다. 캐릭터가 있는 칸도 대상 (겹침은 실행 후 충돌로 해소).
## 기획: design/systems/actions.md

const MOVE_DURATION := 0.25

var move_range: int = 1


func _init() -> void:
	id = "move"
	display_name = "이동"
	description = "인접한 칸 1칸으로 이동 (캐릭터가 있으면 충돌) · 일반 이동"
	move_type = "normal"
	preview = "arrow"


func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for hex in HexGrid.neighbors(actor.tile):
		if map.has_tile(hex):
			result.append(hex)
	return result


func execute(map: HexMap, actor: Character, target: Vector2i) -> void:
	# 일제 실행 1단계: 다른 캐릭터가 있어도 칸 중심까지 이동 (겹침은 CollisionPlayer 가 해소)
	var tween := map.move_character(actor, target, MOVE_DURATION, true)
	if tween:
		await tween.finished
