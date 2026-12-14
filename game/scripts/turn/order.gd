class_name Order
extends RefCounted
## 접수된 명령 하나: 누가(actor) 어떤 행동(action)을 어느 칸(target)에.
## 오브젝트 지정형 공격이면 target_character 가 대상 캐릭터 (target 은 접수 시 그 캐릭터의 칸).
## 기획: design/systems/turn.md

var actor: Character
var action: CharacterAction
var target: Vector2i
## 접수 시점의 행동자 칸 (처리 순서 기준)
var origin: Vector2i
var target_character: Character
## 수리 명령의 대상 장비 슬롯 (그 외 -1)
var slot := -1
## 충전 (I-010): 이 명령이 차지하는 페이즈 수와, 이번 페이즈가 그중 몇 번째인지 (1부터).
## charge_step == charge_total 인 페이즈의 수행 단계에서 효과가 난다. 그 전 페이즈는 준비만
var charge_total := 1
var charge_step := 1
## 게걸음 (I-017 2부): 도착할 때 향할 방향 (HexGrid.DIRECTIONS 인덱스, 그 밖의 행동은 -1)
var facing := -1
## 여러 칸 이동 (I-018): 행군 = 고른 경로 (출발 칸 제외), 돌진 = 명령 때 그 방향의 칸들 (맵 끝에서 잘림)
var path: Array[Vector2i] = []


func _init(p_actor: Character, p_action: CharacterAction, p_target: Vector2i,
		p_target_character: Character = null) -> void:
	actor = p_actor
	action = p_action
	target = p_target
	origin = p_actor.tile
	target_character = p_target_character
	charge_total = maxi(1, p_action.charge_steps)


## 대상 캐릭터를 따라가는 명령인지 (오브젝트 지정형 공격 · 수리).
func is_object() -> bool:
	return (action is AttackAction and (action as AttackAction).is_object()) or action is RepairAction


## 이번 페이즈 수행 단계에서 효과가 나는지 (충전 마지막 페이즈 또는 1페이즈 행동).
func fires_now() -> bool:
	return charge_step >= charge_total


## 이전 페이즈부터 충전 중이라 바꿀 수 없는 명령인지 (충전 2번째 페이즈 이상).
func is_locked() -> bool:
	return charge_step >= 2


## 충전 행동인지 (2페이즈 이상).
func is_charge() -> bool:
	return charge_total >= 2


## 머리 위 표지 `충전 1/2` (충전 행동이 아니면 "").
func charge_text() -> String:
	if not is_charge():
		return ""
	var word := "설치" if action is InstallAction else "충전"  # 요격기 설치 (I-015): `설치 1/2`
	return "%s %d/%d" % [word, charge_step, charge_total]


## 다음 페이즈로 넘김: 충전 단계 +1, 처리 순서 기준 칸을 지금 칸으로.
func advance() -> void:
	charge_step += 1
	if is_instance_valid(actor):
		origin = actor.tile


## 수리 명령: 대상 장비 (없으면 null).
func slot_equipment() -> Equipment:
	if action is RepairAction and is_instance_valid(target_character) and slot >= 0 \
			and slot < target_character.equipment.size():
		return target_character.equipment[slot]
	return null


## 맵에 그릴 대상 칸: 오브젝트면 대상 캐릭터의 현재 칸.
func target_tile() -> Vector2i:
	if is_object() and is_instance_valid(target_character):
		return target_character.tile
	return target


## names = false 면 캐릭터 이름 대신 대상의 칸 (호버 정보 줄 — 이름은 선택 시 정보 창에서만, R-039).
func describe(names := true) -> String:
	if action is DetectAction:
		var off0 := HexGrid.axial_to_offset(target)
		return "%s → (%d, %d) 반경 %d" % [action.display_name, off0.x, off0.y, (action as DetectAction).radius]
	if is_object() and is_instance_valid(target_character) and names:
		var e := slot_equipment()
		if e:
			return "%s → %s (%s)" % [action.display_name, target_character.display_name, e.display_name]
		return "%s → %s" % [action.display_name, target_character.display_name]
	var off := HexGrid.axial_to_offset(target_tile())
	if action is PathMoveAction and not path.is_empty():  # `행군 → (3, 4) (2칸)`
		var last := HexGrid.axial_to_offset(path[path.size() - 1])
		return "%s → (%d, %d) (%d칸)" % [action.display_name, last.x, last.y, path.size()]
	if action is DashAction:  # `돌진 → 동 (4, 3)`
		var d := facing if facing >= 0 else CollisionResolver.direction_index(origin, target)
		var end := HexGrid.axial_to_offset(path[path.size() - 1] if not path.is_empty() else target)
		return "%s → %s (%d, %d)" % [action.display_name, RigidStepAction.DIR_NAMES[maxi(0, d)], end.x, end.y]
	if slot_equipment():
		return "%s → (%d, %d) (%s)" % [action.display_name, off.x, off.y, slot_equipment().display_name]
	if action is RigidStepAction and facing >= 0:  # `게걸음 → (6, 4) · 서`
		return "%s → (%d, %d) · %s" % [action.display_name, off.x, off.y, RigidStepAction.DIR_NAMES[facing]]
	return "%s → (%d, %d)" % [action.display_name, off.x, off.y]
