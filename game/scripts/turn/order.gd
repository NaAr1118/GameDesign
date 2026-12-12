class_name Order
extends RefCounted
## 접수된 명령 하나: 누가(actor) 어떤 행동(action)을 어느 칸(target)에.
## 기획: design/systems/turn.md

var actor: Character
var action: CharacterAction
var target: Vector2i
## 접수 시점의 행동자 칸 (공격 밀침 방향·처리 순서 기준)
var origin: Vector2i


func _init(p_actor: Character, p_action: CharacterAction, p_target: Vector2i) -> void:
	actor = p_actor
	action = p_action
	target = p_target
	origin = p_actor.tile


func describe() -> String:
	var off := HexGrid.axial_to_offset(target)
	return "%s → (%d, %d)" % [action.display_name, off.x, off.y]
