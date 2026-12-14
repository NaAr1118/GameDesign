class_name Equipment
extends RefCounted
## 장비 하나: 행동 장비(행동 1개를 줌) 또는 지속 장비(착용 중 효과).
## 목록·수치는 CATALOG 에서 조정 (임시값). 기획: design/systems/combat.md

enum Kind { ACTION, PASSIVE }

## id → 정의. hp: 장비 체력 (I-007). action: [행동 id, 이름, 최소 사거리, 최대 사거리, 피해, 밀침, 대상 유형("object"/"tile"), 범위, 충전 페이즈 수(I-010)]
## (이동은 "move", 도약은 "leap", 게걸음은 "rigid_step", 수리는 "repair", 적 수복은 "mend", 탐지는 "detect_wide" / "detect_focus", 요격기 설치는 "install_turret")
## role (I-012): 장비를 쓸 수 있는 역할군 — "common" 공용(이동·방어구), 그 밖은 역할 전용 (Character.ROLE_NAMES 의 키)
## 시험용 이동 장비 (I-018, 아무에게도 기본 지급하지 않음 — `?equip=이름:장비id`)
const TREK_STEPS := 2
const DASH_DISTANCE := 2
const DASH_BREACH := 2

const CATALOG := {
	"boots": { "name": "증기 부츠", "hp": 2, "action": "move", "role": "common" },
	"sword": { "name": "톱날검", "hp": 3, "action": ["slash", "베기", 1, 1, 4, false, "object", 0, 2], "role": "sweeper" },
	"shield": { "name": "황동 방패", "hp": 4, "action": ["shield_bash", "방패 밀치기", 1, 1, 1, true, "object", 0, 1], "role": "disruptor" },
	"bow": { "name": "증기 소총", "hp": 2, "action": ["shoot", "사격", 2, 3, 3, false, "object", 0, 2], "role": "sweeper" },
	"staff": { "name": "소이탄 투척기", "hp": 2, "action": ["fireball", "소이탄", 1, 2, 4, false, "tile", 1, 3], "role": "sweeper" },
	"leather": { "name": "가죽 비행복", "hp": 3, "damage_reduction": 1, "desc": "받는 피해 -1 (최소 1)", "role": "common" },
	"iron": { "name": "황동 흉갑", "hp": 4, "collision_bonus": 1, "desc": "충돌력 +1", "role": "common" },
	"repair_kit": { "name": "수리 도구", "hp": 2, "action": "repair", "role": "mender" },
	# 탐지 (I-011, 관측수)
	"radar": { "name": "증기 레이더", "hp": 2, "action": "detect_wide", "role": "watcher" },
	"scope": { "name": "망원 조준경", "hp": 2, "action": "detect_focus", "role": "watcher" },
	# 와해꾼 이동기 (I-012): 거리 1~2 칸으로 곧장 도약
	"leap_boots": { "name": "도약 부츠", "hp": 3, "action": "leap", "role": "disruptor" },
	# 이동 유형 시험용 (I-018): 행군 = 여러 칸 일반 이동, 돌진
	"trek_boots": { "name": "행군 장화", "hp": 3, "action": "path_move", "role": "common" },
	"dash_legs": { "name": "돌진 다리", "hp": 3, "action": "dash", "role": "common" },
	# 주시자 설치물 (I-015): 인접 빈 칸에 요격기 설치 (충전 2)
	"turret_kit": { "name": "요격기 키트", "hp": 2, "action": "install_turret", "role": "watcher" },
	# 적 전용 — 몸 부위·기계 부품 (I-009). 효과는 대응하는 아군 장비와 같고 이름만 다름
	"walker_legs": { "name": "보행 다리", "hp": 2, "action": "move", "role": "common" },
	"cutter_arm": { "name": "절단 팔", "hp": 3, "action": ["cut", "절단", 1, 1, 2, false, "object", 0, 1], "role": "disruptor" },
	"legs": { "name": "다리", "hp": 2, "action": "move", "role": "common" },
	"claw": { "name": "집게", "hp": 3, "action": ["pinch", "집게질", 1, 1, 7, false, "object", 0, 3], "role": "sweeper" },
	"rock_shell": { "name": "바위 껍질", "hp": 4, "collision_bonus": 1, "desc": "충돌력 +1", "role": "common" },
	"leap_legs": { "name": "도약 다리", "hp": 2, "action": "leap", "role": "disruptor" },
	"mend_arm": { "name": "수복 팔", "hp": 2, "action": "mend", "role": "mender" },
	# 거대 생명체 부위 (I-017, 심해 장어) — 부위마다 노드가 따로라 장비 = 그 부위 1개
	"eel_head": { "name": "머리", "hp": 6, "action": ["bite", "물기", 1, 1, 5, false, "object", 0, 2], "role": "sweeper" },
	"eel_body": { "name": "몸통", "hp": 5, "desc": "", "role": "common" },
	"eel_tail": { "name": "꼬리", "hp": 4, "desc": "", "role": "common" },
	# 거대 생명체 (I-017 2부, 거대 게 — 강체형). 여러 칸 부위는 칸 노드들이 같은 장비 인스턴스를 공유
	"crab_shell": { "name": "갑피", "hp": 10, "damage_reduction": 2, "collision_bonus": 3, "desc": "충돌력 +3 · 갑피 피해 -2", "role": "common" },
	"crab_claw": { "name": "집게", "hp": 6, "action": ["claw_slam", "집게 내려찍기", 1, 2, 4, false, "tile", 1, 2], "role": "sweeper" },
	"crab_legs": { "name": "다리", "hp": 6, "action": "rigid_step", "role": "common" },
	# 구조물 부위 (I-013) — fixed: 밀리지 않음, crash_damage: 충돌 1회마다 상대에게 피해, weathering: 페이즈 종료마다 체력 −N
	"reef_body": { "name": "몸체", "hp": 5, "fixed": true, "crash_damage": 2, "weathering": 1, "desc": "고정 · 충돌 피해 2 · 풍화", "role": "common" },
	# intercept: [거리, 피해] — 페이즈 종료 시 거리 1~N 의 적 1명에게 자동 피해 (I-015)
	"intercept_system": { "name": "자동 요격 시스템", "hp": 2, "intercept": [2, 2], "desc": "페이즈 종료 시 거리 1~2 적 1명에게 피해 2", "role": "common" },
}

var id: String
var display_name: String
## 쓸 수 있는 역할군 (I-012, "common" = 공용)
var role: String = "common"
var kind: Kind
var description: String
var action: CharacterAction
var damage_reduction := 0
var collision_bonus := 0
## 구조물 부위의 지속 효과 (I-013): 고정(밀리지 않음), 충돌 피해(충돌 1회마다 상대에게)
var fixed := false
var crash_damage := 0
var weathering := 0  # 지속 부위: 페이즈 종료마다 이 부위 체력 −N (I-013 풍화)
## 자동 요격 (I-015): 페이즈 종료 시 거리 1~intercept_range 의 적 1명에게 intercept_damage (0 이면 없음)
var intercept_range := 0
var intercept_damage := 0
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
	e.role = d.get("role", "common")
	e.durability = e.max_durability
	if d.has("action"):
		e.kind = Kind.ACTION
		if d.action is String and d.action == "move":
			e.action = MoveAction.new()
		elif d.action is String and d.action == "leap":
			e.action = LeapAction.new()
		elif d.action is String and d.action == "repair":
			e.action = RepairAction.new()
		elif d.action is String and d.action == "mend":
			e.action = RepairAction.new(1, 2, 2, "mend", "수복")
		elif d.action is String and d.action == "detect_wide":
			e.action = DetectAction.new(DetectAction.Mode.WIDE)
		elif d.action is String and d.action == "detect_focus":
			e.action = DetectAction.new(DetectAction.Mode.FOCUS)
		elif d.action is String and d.action == "install_turret":
			e.action = InstallAction.new()
		elif d.action is String and d.action == "rigid_step":
			e.action = RigidStepAction.new()
		elif d.action is String and d.action == "path_move":
			e.action = PathMoveAction.new(TREK_STEPS)
		elif d.action is String and d.action == "dash":
			e.action = DashAction.new(DASH_DISTANCE, DASH_BREACH)
		else:
			var a: Array = d.action
			var kind := AttackAction.TargetKind.OBJECT if a[6] == "object" else AttackAction.TargetKind.TILE
			e.action = AttackAction.new(a[0], a[1], a[2], a[3], a[4], a[5], kind, a[7], a[8])
		e.description = e.action.description
	else:
		e.kind = Kind.PASSIVE
		e.damage_reduction = d.get("damage_reduction", 0)
		e.collision_bonus = d.get("collision_bonus", 0)
		e.fixed = d.get("fixed", false)
		e.crash_damage = d.get("crash_damage", 0)
		e.weathering = d.get("weathering", 0)
		if d.has("intercept"):
			e.intercept_range = d.intercept[0]
			e.intercept_damage = d.intercept[1]
		e.description = d.get("desc", "")
	return e
