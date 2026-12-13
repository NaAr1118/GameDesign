class_name DetectAction
extends CharacterAction
## 탐지 (I-011, 관측수). 적의 보안 단계를 낮춰 예고를 드러낸다. 1페이즈 보조 행동.
##   광역 탐지(증기 레이더): 자기 중심 반경 RADIUS 안의 적 전부 보안 −1. 대상 지정 없음 (버튼을 누르면 바로 접수)
##   정밀 탐지(망원 조준경): 오브젝트 지정형 — 사거리 min~max 의 적 1명, 보안 0 으로. 사거리 재계산·취소는 공격과 같음
## 처리 시점: 수행 단계의 공격 처리와 같은 때 (그 순간의 현재 위치). 효과는 다음 페이즈 명령 단계부터 보인다.
## 기획: design/systems/security.md

enum Mode { WIDE, FOCUS }

const WIDE_RADIUS := 4
const FOCUS_MIN := 1
const FOCUS_MAX := 6

var mode: Mode = Mode.WIDE
var radius: int = WIDE_RADIUS
var min_range: int = FOCUS_MIN
var max_range: int = FOCUS_MAX


func _init(p_mode: Mode = Mode.WIDE) -> void:
	mode = p_mode
	preview = "detect"
	if mode == Mode.WIDE:
		id = "detect_wide"
		display_name = "광역 탐지"
		description = "자신 중심 반경 %d칸 안의 적 전부 보안 단계 −1 (다음 페이즈부터, 그 적의 행동이 끝날 때까지)\n대상 지정 없음 — 누르면 바로 명령" % radius
	else:
		id = "detect_focus"
		display_name = "정밀 탐지"
		description = "거리 %d~%d칸의 적 1명 보안 단계 0 (다음 페이즈부터, 그 적의 행동이 끝날 때까지)\n대상: 캐릭터 지정" % [
				min_range, max_range]


func is_wide() -> bool:
	return mode == Mode.WIDE


## 광역: 자기 칸 하나 (바로 접수). 정밀: 사거리 안 적이 선 칸.
func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if is_wide():
		result.append(actor.tile)
		return result
	for ch in map.get_characters():
		if ch.team != actor.team and not ch.is_structure():
			var d := HexGrid.distance(actor.tile, ch.tile)
			if d >= min_range and d <= max_range:
				result.append(ch.tile)
	return result


## 광역 탐지 범위 칸 (맵 밖 포함 — 그리는 쪽에서 거름).
func area_tiles(center: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dq in range(-radius, radius + 1):
		for dr in range(maxi(-radius, -dq - radius), mini(radius, -dq + radius) + 1):
			result.append(center + Vector2i(dq, dr))
	return result
