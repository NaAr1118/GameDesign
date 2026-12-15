class_name RigidStepAction
extends MoveAction
## 게걸음 (I-017 2부, 강체형 거대 생명체 — 거대 게의 다리): 충전 3페이즈. 중심을 거리 0~3 칸으로 곧장 옮기고
## (사이 칸 무시), 도착할 때 향할 방향 6개 중 하나를 고른다 (Order.facing). 도착 모양 전체가 맵 안이어야 하고,
## 지금 위치·방향 그대로는 안 된다 (거리 0 이면 제자리 회전). 마지막 페이즈 이동 처리에서 모든 칸이 '도착'.
## 기획: design/systems/giant.md

const STEP_CHARGE := 3
const STEP_RANGE := 3
## 착지 연출 (모양 전체가 미끄러지며 돌아감)
const STEP_SEC := 0.5
## 방향 이름 (Order.describe, HexGrid.DIRECTIONS 순)
const DIR_NAMES := ["동", "북동", "북서", "서", "남서", "남동"]

var max_range := STEP_RANGE


func _init() -> void:
	super()
	id = "rigid_step"
	display_name = "게걸음"
	description = "충전 3페이즈: 중심을 거리 0~3 칸으로 옮기며 방향을 고름 (모양 그대로 착지, 밀림 방향 무작위) · 도약"
	move_type = "leap"
	charge_steps = STEP_CHARGE
	preview = "rigid"


## 갈 수 있는 [중심, 방향] 목록: 거리 0~3 × 6방향 중 모양 전체가 맵 안이고 지금 (중심, 방향) 이 아닌 것.
func targets(map: HexMap, core: GiantPart) -> Array:
	var result: Array = []
	for t in map.get_tiles():
		if HexGrid.distance(t, core.tile) > max_range:
			continue
		for f in 6:
			if t == core.tile and f == core.facing:
				continue
			if core.fits(map, t, f):
				result.append([t, f])
	return result


## 목표 중심 칸들 (중복 없음).
func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not actor is GiantPart:
		return result
	for tf: Array in targets(map, actor as GiantPart):
		if not tf[0] in result:
			result.append(tf[0])
	return result


func execute(map: HexMap, actor: Character, target: Vector2i) -> void:
	if actor is GiantPart:
		await execute_rigid(map, actor as GiantPart, target, (actor as GiantPart).facing)


## 모든 칸을 새 모양 칸으로 동시에 (점유는 겹침 허용 — 충돌 해소는 CollisionPlayer).
func execute_rigid(map: HexMap, core: GiantPart, center: Vector2i, facing: int) -> void:
	var goals := core.shape_cells(center, facing)
	var last: Tween = null
	for m: GiantPart in goals:
		var tw := map.move_character(m, goals[m], STEP_SEC, true)
		if tw:
			last = tw
	core.facing = facing
	core.refresh_bands()
	if last:
		await last.finished
	core.refresh_bands()
