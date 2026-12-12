class_name Equipment
extends RefCounted
## 장비 하나: 행동 장비(행동 1개를 줌) 또는 지속 장비(착용 중 효과).
## 목록·수치는 CATALOG 에서 조정 (임시값). 기획: design/systems/combat.md

enum Kind { ACTION, PASSIVE }

## id → 정의. hp: 장비 체력 (I-007). action: [행동 id, 이름, 최소 사거리, 최대 사거리, 피해, 밀침, 대상 유형("object"/"tile"), 범위, 충전 페이즈 수(I-010)]
## (이동은 "move", 수리는 "repair", 탐지는 "detect_wide" / "detect_focus")
const CATALOG := {
	"boots": { "name": "증기 부츠", "hp": 2, "action": "move" },
	"sword": { "name": "톱날검", "hp": 3, "action": ["slash", "베기", 1, 1, 4, false, "object", 0, 2] },
	"shield": { "name": "황동 방패", "hp": 4, "action": ["shield_bash", "방패 밀치기", 1, 1, 1, true, "object", 0, 1] },
	"bow": { "name": "증기 소총", "hp": 2, "action": ["shoot", "사격", 2, 3, 3, false, "object", 0, 2] },
	"staff": { "name": "소이탄 투척기", "hp": 2, "action": ["fireball", "소이탄", 1, 2, 4, false, "tile", 1, 3] },
	"leather": { "name": "가죽 비행복", "hp": 3, "damage_reduction": 1, "desc": "받는 피해 -1 (최소 1)" },
	"iron": { "name": "황동 흉갑", "hp": 4, "collision_bonus": 1, "desc": "충돌력 +1" },
	"repair_kit": { "name": "수리 도구", "hp": 2, "action": "repair" },
	# 탐지 (I-011, 관측수)
	"radar": { "name": "증기 레이더", "hp": 2, "action": "detect_wide" },
	"scope": { "name": "망원 조준경", "hp": 2, "action": "detect_focus" },
	# 적 전용 — 몸 부위·기계 부품 (I-009). 효과는 대응하는 아군 장비와 같고 이름만 다름
	"walker_legs": { "name": "보행 다리", "hp": 2, "action": "move" },
	"cutter_arm": { "name": "절단 팔", "hp": 3, "action": ["slash", "베기", 1, 1, 4, false, "object", 0, 2] },
	"legs": { "name": "다리", "hp": 2, "action": "move" },
	"claw": { "name": "집게", "hp": 3, "action": ["pinch", "집게질", 1, 1, 7, false, "object", 0, 3] },
	"rock_shell": { "name": "바위 껍질", "hp": 4, "collision_bonus": 1, "desc": "충돌력 +1" },
}

var id: String
var display_name: String
var kind: Kind
var description: String
var action: CharacterAction
var damage_reduction := 0
var collision_bonus := 0
## 장비 체력 (I-007). 0 이 되면 파괴 — 행동·지속 효과를 잃음
var max_durability := 1
var durability := 1


func is_broken() -> bool:
	return durability <= 0


## 장비 만들기. 없는 id 면 null.
static func make(p_id: String) -> Equipment:
	if not CATALOG.has(p_id):
		return null
	var d: Dictionary = CATALOG[p_id]
	var e := Equipment.new()
	e.id = p_id
	e.display_name = d.name
	e.max_durability = d.get("hp", 1)
	e.durability = e.max_durability
	if d.has("action"):
		e.kind = Kind.ACTION
		if d.action is String and d.action == "move":
			e.action = MoveAction.new()
		elif d.action is String and d.action == "repair":
			e.action = RepairAction.new()
		elif d.action is String and d.action == "detect_wide":
			e.action = DetectAction.new(DetectAction.Mode.WIDE)
		elif d.action is String and d.action == "detect_focus":
			e.action = DetectAction.new(DetectAction.Mode.FOCUS)
		else:
			var a: Array = d.action
			var kind := AttackAction.TargetKind.OBJECT if a[6] == "object" else AttackAction.TargetKind.TILE
			e.action = AttackAction.new(a[0], a[1], a[2], a[3], a[4], a[5], kind, a[7], a[8])
		e.description = e.action.description
	else:
		e.kind = Kind.PASSIVE
		e.damage_reduction = d.get("damage_reduction", 0)
		e.collision_bonus = d.get("collision_bonus", 0)
		e.description = d.get("desc", "")
	return e
