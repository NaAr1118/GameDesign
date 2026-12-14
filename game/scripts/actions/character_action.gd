class_name CharacterAction
extends RefCounted
## 캐릭터가 수행할 수 있는 행동의 공통 형태.
## 새 행동(공격, 스킬 등)은 이 클래스를 상속해 get_target_tiles / execute 를 구현한다.
## 기획: design/systems/actions.md

var id: String = ""
var display_name: String = ""
var description: String = ""
## 명령 접수 상태에서 맵에 표시할 미리보기 방식. "arrow": 캐릭터 → 대상 칸 화살표
var preview: String = ""
## 충전 페이즈 수 (I-010): 명령한 페이즈부터 이 수만큼의 페이즈를 차지하고, 마지막 페이즈 수행 단계에서 효과가 난다.
## 1 = 그 페이즈에 바로 수행. 2 이상 = 그동안 '충전 중' (명령 불가, 사거리 재계산 계속)
var charge_steps: int = 1
## 이동 유형 (I-018): "" = 이동 아님, "normal" 일반 이동, "leap" 도약, "dash" 돌진
var move_type := ""
const TYPE_NAMES := { "normal": "일반 이동", "leap": "도약", "dash": "돌진" }


## 처리 순서표의 토큰 (I-019): 기본 1, 이동 유형 행동 +1.
func order_tokens() -> int:
	return ActionQueue.BASE_TOKEN + (ActionQueue.MOVE_TOKEN_BONUS if move_type != "" else 0)


## 이동 유형 이름 (`일반 이동` / `도약` / `돌진`), 이동이 아니면 "".
func type_text() -> String:
	return TYPE_NAMES.get(move_type, "")


## 행동 버튼 글자: 충전 2페이즈 이상이면 `사격 (2페이즈)`.
func button_text() -> String:
	return display_name if charge_steps <= 1 else "%s (%d페이즈)" % [display_name, charge_steps]


## 이 행동으로 지정할 수 있는 대상 타일 목록.
func get_target_tiles(_map: HexMap, _actor: Character) -> Array[Vector2i]:
	return []


## 행동 장비가 파괴되지 않았고(I-007) 대상 칸이 하나 이상 있으면 사용 가능.
func can_use(map: HexMap, actor: Character) -> bool:
	return actor.can_use_action(self) and not get_target_tiles(map, actor).is_empty()


## 행동 실행 (애니메이션이 끝날 때까지 await 가능).
func execute(_map: HexMap, _actor: Character, _target: Vector2i) -> void:
	pass
