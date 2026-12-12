class_name AttackAction
extends CharacterAction
## 공격 기술: 사거리 안의 '칸'을 지정. 실행은 이동·충돌 해소 뒤 TurnManager 가 한꺼번에 판정한다
## (AttackResolver). 이 행동 자체는 execute 에서 아무것도 움직이지 않는다.
## 기획: design/systems/combat.md

var min_range: int = 1
var max_range: int = 1
var damage: int = 1
## 살아남은 대상을 공격 방향으로 1칸 밀침
var push := false


func _init(p_id: String, p_name: String, p_min: int, p_max: int, p_damage: int, p_push := false) -> void:
	id = p_id
	display_name = p_name
	min_range = p_min
	max_range = p_max
	damage = p_damage
	push = p_push
	preview = "attack"
	var dist := "인접 1칸" if p_max == 1 else "거리 %d~%d칸" % [p_min, p_max]
	description = "%s의 칸 공격 (피해 %d)%s — 이동·충돌 후 판정" % [dist, p_damage,
			", 대상을 1칸 밀침" if p_push else ""]


func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for hex in map.get_tiles():
		var d := HexGrid.distance(actor.tile, hex)
		if d >= min_range and d <= max_range:
			result.append(hex)
	return result
