class_name DetectAction
extends CharacterAction
## 탐지 (I-011, 관측수 / I-016 지점 스캔). 중심 칸을 골라 그 둘레를 스캔해 적의 보안 단계를 낮춘다. 1페이즈 보조 행동.
##   광역 탐지(증기 레이더): 타일 지정형 — 관측수로부터 거리 0~2 의 중심 칸, 반경 3 안 적 전부 보안 −1
##   정밀 탐지(망원 조준경): 타일 지정형 — 관측수로부터 거리 1~3 의 중심 칸, 반경 1 안 적 전부 보안 0
## 처리 시점: 수행 단계의 공격 처리와 같은 때 (그 순간의 현재 위치). 효과는 다음 페이즈 명령 단계부터 보인다.
## 취소: 타일 지정형 규칙 — 관측수가 새 칸에 도착할 때마다 중심 칸과의 거리를 다시 잼.
## 기획: design/systems/security.md

enum Mode { WIDE, FOCUS }

const WIDE_MIN := 0
const WIDE_MAX := 2
const WIDE_RADIUS := 3
const FOCUS_MIN := 1
const FOCUS_MAX := 3
const FOCUS_RADIUS := 1

var mode: Mode = Mode.WIDE
var radius: int = WIDE_RADIUS
var min_range: int = WIDE_MIN
var max_range: int = WIDE_MAX


func _init(p_mode: Mode = Mode.WIDE) -> void:
	mode = p_mode
	preview = "detect"
	if mode == Mode.WIDE:
		id = "detect_wide"
		display_name = "광역 탐지"
		min_range = WIDE_MIN
		max_range = WIDE_MAX
		radius = WIDE_RADIUS
		description = "거리 %d~%d칸의 중심 칸을 골라 반경 %d칸 안의 적 전부 보안 단계 −1 (다음 페이즈부터, 그 적의 행동이 끝날 때까지)\n대상: 칸 지정" % [
				min_range, max_range, radius]
	else:
		id = "detect_focus"
		display_name = "정밀 탐지"
		min_range = FOCUS_MIN
		max_range = FOCUS_MAX
		radius = FOCUS_RADIUS
		description = "거리 %d~%d칸의 중심 칸을 골라 반경 %d칸 안의 적 전부 보안 단계 0 (다음 페이즈부터, 그 적의 행동이 끝날 때까지)\n대상: 칸 지정" % [
				min_range, max_range, radius]


func is_wide() -> bool:
	return mode == Mode.WIDE


func in_range(from: Vector2i, to: Vector2i) -> bool:
	var d := HexGrid.distance(from, to)
	return d >= min_range and d <= max_range


## 맵 안 칸 중 관측수로부터 거리 min~max (무엇이 있든 상관없음).
func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for t in HexGrid.range_tiles(actor.tile, max_range):
		if map.has_tile(t) and in_range(actor.tile, t):
			result.append(t)
	return result


## 스캔 범위 칸 (맵 밖 포함 — 쓰는 쪽에서 거름).
func area_tiles(center: Vector2i) -> Array[Vector2i]:
	return HexGrid.range_tiles(center, radius)
