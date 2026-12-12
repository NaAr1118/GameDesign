class_name Equipment
extends RefCounted
## 장비 하나: 행동 장비(행동 1개를 줌) 또는 지속 장비(착용 중 효과).
## 목록·수치는 CATALOG 에서 조정 (임시값). 기획: design/systems/combat.md

enum Kind { ACTION, PASSIVE }

## id → 정의. action: [행동 id, 이름, 최소 사거리, 최대 사거리, 피해, 밀침, 대상 유형("object"/"tile"), 범위]
## (이동은 "move")
const CATALOG := {
	"boots": { "name": "장화", "action": "move" },
	"sword": { "name": "검", "action": ["slash", "베기", 1, 1, 3, false, "object", 0] },
	"shield": { "name": "방패", "action": ["shield_bash", "방패 밀치기", 1, 1, 1, true, "object", 0] },
	"bow": { "name": "활", "action": ["shoot", "사격", 2, 3, 2, false, "object", 0] },
	"staff": { "name": "지팡이", "action": ["fireball", "화염구", 1, 2, 2, false, "tile", 1] },
	"leather": { "name": "가죽 갑옷", "damage_reduction": 1, "desc": "받는 피해 -1 (최소 1)" },
	"iron": { "name": "철갑", "collision_bonus": 1, "desc": "충돌력 +1" },
}

var id: String
var display_name: String
var kind: Kind
var description: String
var action: CharacterAction
var damage_reduction := 0
var collision_bonus := 0


## 장비 만들기. 없는 id 면 null.
static func make(p_id: String) -> Equipment:
	if not CATALOG.has(p_id):
		return null
	var d: Dictionary = CATALOG[p_id]
	var e := Equipment.new()
	e.id = p_id
	e.display_name = d.name
	if d.has("action"):
		e.kind = Kind.ACTION
		if d.action is String and d.action == "move":
			e.action = MoveAction.new()
		else:
			var a: Array = d.action
			var kind := AttackAction.TargetKind.OBJECT if a[6] == "object" else AttackAction.TargetKind.TILE
			e.action = AttackAction.new(a[0], a[1], a[2], a[3], a[4], a[5], kind, a[7])
		e.description = e.action.description
	else:
		e.kind = Kind.PASSIVE
		e.damage_reduction = d.get("damage_reduction", 0)
		e.collision_bonus = d.get("collision_bonus", 0)
		e.description = d.get("desc", "")
	return e
