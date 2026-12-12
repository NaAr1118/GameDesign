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


func _init(p_actor: Character, p_action: CharacterAction, p_target: Vector2i,
		p_target_character: Character = null) -> void:
	actor = p_actor
	action = p_action
	target = p_target
	origin = p_actor.tile
	target_character = p_target_character


## 대상 캐릭터를 따라가는 명령인지 (오브젝트 지정형 공격 · 수리).
func is_object() -> bool:
	return (action is AttackAction and (action as AttackAction).is_object()) or action is RepairAction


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


func describe() -> String:
	if is_object() and is_instance_valid(target_character):
		var e := slot_equipment()
		if e:
			return "%s → %s (%s)" % [action.display_name, target_character.display_name, e.display_name]
		return "%s → %s" % [action.display_name, target_character.display_name]
	var off := HexGrid.axial_to_offset(target)
	return "%s → (%d, %d)" % [action.display_name, off.x, off.y]
