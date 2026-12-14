class_name PathMoveAction
extends MoveAction
## 행군 (I-018, 여러 칸 일반 이동 — 시험용 장비 `행군 장화`): 인접 칸을 차례로 최대 max_steps 칸 고른 경로 (Order.path).
## 처리 순서표에는 칸마다 조각 하나 (조각 = 1칸 일반 이동). 다음 조각 차례에 직전 조각 칸에 없으면(밀려남) 중단.
## 기획: design/systems/actions.md

var max_steps := 2


func _init(p_steps := 2) -> void:
	super()
	id = "path_move"
	display_name = "행군"
	max_steps = p_steps
	description = "인접 칸을 차례로 최대 %d칸 이동 (칸마다 따로 처리, 도중에 밀려나면 중단) · 일반 이동" % p_steps


## 경로의 다음 칸 후보: 경로 마지막 칸(없으면 지금 칸)의 인접 맵 안 칸 중 출발 칸·경로에 없는 칸.
func next_tiles(map: HexMap, actor: Character, path: Array) -> Array[Vector2i]:
	var from: Vector2i = path[path.size() - 1] if not path.is_empty() else actor.tile
	var result: Array[Vector2i] = []
	for hex in HexGrid.neighbors(from):
		if map.has_tile(hex) and hex != actor.tile and not hex in path:
			result.append(hex)
	return result
