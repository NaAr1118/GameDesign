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


## 이 행동으로 지정할 수 있는 대상 타일 목록.
func get_target_tiles(_map: HexMap, _actor: Character) -> Array[Vector2i]:
	return []


## 행동 장비가 파괴되지 않았고(I-007) 대상 칸이 하나 이상 있으면 사용 가능.
func can_use(map: HexMap, actor: Character) -> bool:
	return actor.can_use_action(self) and not get_target_tiles(map, actor).is_empty()


## 행동 실행 (애니메이션이 끝날 때까지 await 가능).
func execute(_map: HexMap, _actor: Character, _target: Vector2i) -> void:
	pass
