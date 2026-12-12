extends Node
## 컨셉 · 명칭 교체 (I-009): 화면에 나오는 캐릭터·장비·기술 이름이 새 이름이고, 적은 부위·부품 장비를 쓴다.

const OLD_NAMES := ["전사", "궁수", "마법사", "고블린", "오크", "장화", "검", "방패", "활", "지팡이",
		"화염구", "가죽 갑옷", "철갑"]


func _has_old(text: String) -> String:
	for old: String in OLD_NAMES:
		if text == old:
			return old
	return ""


func test_start_units_use_new_names() -> String:
	var main_script: GDScript = load("res://scripts/main.gd")
	var names: Array = main_script.START_UNITS.map(func(u: Dictionary) -> String: return u.name)
	var expected := ["돌격수", "사수", "척탄수", "정비공", "관측수", "유적 파수기", "바위 갑각수", "유적 수복기"]
	for n: String in expected:
		if not names.has(n):
			return "시작 배치에 %s 없음: %s" % [n, names]
	if names.size() != expected.size():
		return "시작 배치 %s" % [names]
	return ""


func test_no_old_names_in_equipment_or_actions() -> String:
	for id: String in Equipment.CATALOG:
		var e := Equipment.make(id)
		var old := _has_old(e.display_name)
		if old == "" and e.action != null:
			old = _has_old(e.action.display_name)
			if old == "" and e.action.description.contains("화염구"):
				old = "화염구"
		if old != "":
			return "%s 에 옛 이름 %s" % [id, old]
	if (Equipment.make("staff").action as AttackAction).display_name != "소이탄":
		return "지팡이 행동 이름이 소이탄이 아님"
	return ""


func test_enemy_parts_same_effects_as_ally_gear() -> String:
	# 집게(집게질)는 I-010 에서 따로 조정 (3페이즈, 피해 7) → 아래에서 따로 확인
	var pairs := { "walker_legs": "boots", "legs": "boots", "rock_shell": "iron" }
	for id: String in pairs:
		var e := Equipment.make(id)
		var base := Equipment.make(pairs[id])
		if e.max_durability != base.max_durability or e.kind != base.kind or e.collision_bonus != base.collision_bonus:
			return "%s 수치가 %s 와 다름" % [id, pairs[id]]
		if e.action is AttackAction:
			var a := e.action as AttackAction
			var b := base.action as AttackAction
			if [a.min_range, a.max_range, a.damage, a.push, a.area] != [b.min_range, b.max_range, b.damage, b.push, b.area]:
				return "%s 행동 수치가 %s 와 다름" % [id, pairs[id]]
		elif (e.action == null) != (base.action == null):
			return "%s 행동 유무가 다름" % id
	var claw := Equipment.make("claw").action as AttackAction
	var arm := Equipment.make("cutter_arm").action as AttackAction
	if claw.display_name != "집게질" or arm.display_name != "절단":
		return "적 행동 이름 %s / %s" % [claw.display_name, arm.display_name]
	# 절단 팔은 I-012 에서 와해꾼 견제 공격 (절단: 사거리 1, 피해 2, 1페이즈)
	if [claw.min_range, claw.max_range, claw.damage, claw.charge_steps] != [1, 1, 7, 3] or [arm.min_range, arm.max_range, arm.damage, arm.charge_steps] != [1, 1, 2, 1]:
		return "집게질/절단 팔 수치: 집게질 %d~%d 피해 %d 충전 %d" % [claw.min_range, claw.max_range, claw.damage, claw.charge_steps]
	return ""
