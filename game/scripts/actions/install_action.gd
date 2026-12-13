class_name InstallAction
extends CharacterAction
## 요격기 설치 (I-015, 주시자 — 요격기 키트). 타일 지정형: 인접 1칸 중 오브젝트가 없는 칸 (명령할 때만 검사).
## 충전 2페이즈 — 마지막 페이즈 수행 단계의 이동 처리와 동시에 그 칸에 요격기 생성 (겹치면 충돌로 해소).
## 충전 중에는 타일 지정형 사거리 재계산 (설치자가 밀려 그 칸과 거리 1 이 아니게 되면 취소).
## 설치자마다 1대 — 새 요격기가 생기는 순간 그 설치자의 예전 요격기는 사라진다 (TurnManager).
## 기획: design/systems/roles.md

const RANGE := 1
const CHARGE := 2

var structure_kind := "turret"
var max_range := RANGE


func _init() -> void:
	id = "install_turret"
	display_name = "요격기 설치"
	charge_steps = CHARGE
	preview = "install"
	description = "인접한 빈 칸에 요격기 설치 (충전 %d페이즈 — 마지막 페이즈 이동 때 생성)\n요격기: 페이즈 종료마다 거리 1~2 적 1명에게 피해 2 · 설치자마다 1대\n대상: 칸 지정" % CHARGE


## 인접 칸 중 맵 안이고 오브젝트가 없는 칸.
func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for hex in HexGrid.neighbors(actor.tile):
		if map.is_free(hex):
			result.append(hex)
	return result
