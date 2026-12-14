class_name DashAction
extends MoveAction
## 돌진 (I-018, 시험용 장비 `돌진 다리`): 인접 칸으로 방향을 고르면 그 방향으로 distance 칸 (맵 끝에서 잘림).
## 칸마다 충돌 (돌진자 충돌력 + CHARGE_BONUS): 이기면 상대는 그 자리 + 돌파 피해 후 계속, 마지막 칸에서 이기면 상대 밀림,
## 지면 즉시 멈추고 그 칸에서 반대 방향으로 밀려남 — CollisionResolver.resolve_dash. 기획: design/systems/actions.md

## 돌진 중 충돌력 보너스 (도착 보너스 +2 대신)
const CHARGE_BONUS := 3

var distance := 2
var breach_damage := 2


func _init(p_distance := 2, p_breach := 2) -> void:
	super()
	id = "dash"
	display_name = "돌진"
	distance = p_distance
	breach_damage = p_breach
	move_type = "dash"
	description = "방향을 골라 %d칸 돌진 (칸마다 충돌, 충돌력 +%d: 이기면 지나가며 돌파 피해 %d, 지면 멈추고 밀려남) · 돌진" % [
			p_distance, CHARGE_BONUS, p_breach]


## 방향 고르기: 인접 맵 안 칸.
func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for hex in HexGrid.neighbors(actor.tile):
		if map.has_tile(hex):
			result.append(hex)
	return result


## from 에서 방향 dir 로 distance 칸 (맵 밖에서 잘림).
func dash_path(map: HexMap, from: Vector2i, dir: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if dir < 0:
		return result
	var c := from
	for k in distance:
		c += HexGrid.DIRECTIONS[dir]
		if not map.has_tile(c):
			break
		result.append(c)
	return result
