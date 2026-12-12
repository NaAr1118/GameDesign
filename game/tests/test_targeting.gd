extends Node
## 행동 대상 지정 유형 (I-006): 오브젝트 지정형 / 타일 지정형·범위형, 실행 중 사거리 재계산·취소.

const E := Vector2i(1, 0)
const W := Vector2i(-1, 0)
const NE := Vector2i(1, -1)
const SE := Vector2i(0, 1)
const SW := Vector2i(-1, 1)
const O := Vector2i(5, 4)
const P := Character.Team.PLAYER
const X := Character.Team.ENEMY


func _make_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	TestFixtures.classic(main)  # I-012 이전 배치 (돌격수 톱날검 등)
	# 예고 표시 규칙(보안 0단계) 테스트 — 모든 적을 완전 공개로 (I-011 보안 단계는 test_security.gd)
	main.turns.security_bonus = -Character.MAX_SECURITY
	main._start_enemy_phase()
	return main


## 맵을 비우고 [이름, 팀, 칸, (장비)] 만 둔다. 적 계획은 지운다 (적은 대기).
func _setup(main: Node2D, units: Array) -> Dictionary:
	var map: HexMap = main.map
	for ch in map.get_characters():
		map.remove_character(ch)
		ch.free()
	var by_name := {}
	for u: Array in units:
		var ch := Character.create(u[0], u[1])
		TestFixtures.classic_unit(ch)
		if u.size() > 3:
			ch.set_equipment(u[3])
		map.place_character(ch, u[2])
		by_name[u[0]] = ch
	main.turns.clear_enemy_plans()
	return by_name


func _g(durs: Array, reds: Array = []) -> Array:
	var list: Array = []
	for i in durs.size():
		list.append({ "id": "boots", "dur": durs[i], "red": reds[i] if i < reds.size() else 0 })
	return list


func _sum(a: Array) -> int:
	var t := 0
	for v: int in a:
		t += v
	return t


func _execute(main: Node2D) -> void:
	main.execute_orders()
	while main.state == main.State.BUSY:
		await get_tree().process_frame


func _obj(attacker: String, target: String, mn: int, mx: int) -> Dictionary:
	return { "attacker": attacker, "kind": "object", "target": target, "tile": Vector2i.ZERO, "min": mn, "max": mx }


func _tile(attacker: String, tile: Vector2i, mn: int, mx: int) -> Dictionary:
	return { "attacker": attacker, "kind": "tile", "target": null, "tile": tile, "min": mn, "max": mx }


func _slide(ch: String, to: Vector2i) -> Dictionary:
	return { "type": "slide", "char": ch, "from": Vector2i.ZERO, "to": to, "chain": 1 }


func _cancels(r: Dictionary) -> Array:
	return r.events.filter(func(e: Dictionary) -> bool: return e.type == "cancel")


# --- 기술 분류 / 대상 지정 ------------------------------------------------

func test_skill_target_kinds() -> String:
	var expect := { "slash": ["object", 0], "shield_bash": ["object", 0], "shoot": ["object", 0],
			"fireball": ["tile", 1], "pinch": ["object", 0], "cut": ["object", 0] }
	for id: String in Equipment.CATALOG:
		var e := Equipment.make(id)
		if not e.action is AttackAction:
			continue
		var a := e.action as AttackAction
		var got := ["object" if a.is_object() else "tile", a.area]
		if got != expect[a.id]:
			return "%s 유형 %s" % [a.id, got]
	if not (Equipment.make("boots").action is MoveAction):
		return "이동이 증기 부츠 행동이 아님"
	var fb := Equipment.make("staff").action as AttackAction
	var sw := Equipment.make("sword").action as AttackAction
	if not fb.description.contains("대상: 칸 지정 · 범위 1") or not sw.description.contains("대상: 캐릭터 지정"):
		return "툴팁 유형 표시: %s / %s" % [fb.description, sw.description]
	return ""


func test_object_targeting_only_characters_and_records_target() -> String:
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O], ["유적 파수기", X, O + E], ["바위 갑각수", X, O + NE * 3]])
	main.select_character(u["돌격수"])
	main.begin_action(u["돌격수"].get_action("slash"))
	var err := ""
	if main.map.get_highlights() != [O + E]:
		err = "베기 하이라이트: %s (캐릭터 칸만이어야 함)" % [main.map.get_highlights()]
	main._on_tile_clicked(O + W, MOUSE_BUTTON_LEFT)  # 빈 칸 = 범위 밖 → 취소
	if err == "" and main.turns.get_order(u["돌격수"]) != null:
		err = "빈 칸에 오브젝트 공격이 접수됨"
	main.select_character(u["돌격수"])
	main.begin_action(u["돌격수"].get_action("slash"))
	main._on_tile_clicked(O + E, MOUSE_BUTTON_LEFT)
	var o: Order = main.turns.get_order(u["돌격수"])
	if err == "" and (o == null or o.target_character != u["유적 파수기"]):
		err = "대상 캐릭터가 기록되지 않음"
	elif err == "" and o.describe() != "베기 → 유적 파수기":
		err = "설명: %s" % o.describe()
	main.queue_free()
	return err


# --- 사거리 재계산 (순수 계산) ---------------------------------------------

func test_object_follows_target_in_range_cancels_when_out() -> String:
	var start := { "돌격수": O, "유적 파수기": O + E }
	# 유적 파수기이 이동 단계에서 NE 칸으로 (돌격수와 여전히 인접) → 유지
	var r := AttackTracker.track(start, { "유적 파수기": O + NE }, [], [_obj("돌격수", "유적 파수기", 1, 1)])
	if not r.cancelled.is_empty():
		return "인접한데 취소됨"
	# 2칸 떨어진 곳으로 → 도착 순간 취소 (이벤트 맨 앞 = 이동 단계)
	r = AttackTracker.track(start, { "유적 파수기": O + E * 2 }, [], [_obj("돌격수", "유적 파수기", 1, 1)])
	if r.cancelled.size() != 1 or _cancels(r).size() != 1 or r.events[0].type != "cancel":
		return "사거리 이탈 취소: %s" % [r.events]
	return ""


func test_cancel_at_exact_push_step_and_permanent() -> String:
	# 밀림 한 걸음마다: 유적 파수기이 밀려 거리 2 (취소) → 다시 인접으로 돌아와도 취소 유지
	var start := { "돌격수": O, "유적 파수기": O + E }
	var events := [{ "type": "overlap", "tile": O + E, "chars": [], "chain": 1 },
			_slide("유적 파수기", O + E * 2), _slide("유적 파수기", O + E)]
	var r := AttackTracker.track(start, {}, events, [_obj("돌격수", "유적 파수기", 1, 1)])
	var idx := -1
	for i in r.events.size():
		if r.events[i].type == "cancel":
			idx = i
			break
	if idx != 2:
		return "취소 위치: %d (첫 밀림 직후여야 함) %s" % [idx, r.events]
	if _cancels(r).size() != 1 or r.cancelled.size() != 1:
		return "다시 들어와 취소가 풀림/중복: %s" % [r.events]
	return ""


func test_object_target_removed_cancels() -> String:
	var start := { "돌격수": O, "유적 파수기": O + E }
	var r := AttackTracker.track(start, {}, [{ "type": "remove", "char": "유적 파수기", "chain": 1 }],
			[_obj("돌격수", "유적 파수기", 1, 1)])
	if r.cancelled.size() != 1 or _cancels(r).size() != 1:
		return "대상 제거 후 취소 안 됨: %s" % [r.events]
	# 공격자 제거는 글자 없이 취소
	r = AttackTracker.track(start, {}, [{ "type": "remove", "char": "돌격수", "chain": 1 }],
			[_obj("돌격수", "유적 파수기", 1, 1)])
	if r.cancelled.size() != 1 or not _cancels(r).is_empty():
		return "공격자 제거: %s" % [r.events]
	return ""


func test_tile_attack_cancels_when_attacker_pushed_out() -> String:
	var start := { "척탄수": O }
	var t := O + E * 2
	# 밀려 지정 칸까지 거리 3 → 취소
	var r := AttackTracker.track(start, {}, [_slide("척탄수", O + W)], [_tile("척탄수", t, 1, 2)])
	if r.cancelled.size() != 1:
		return "타일형: 사거리 밖인데 유지"
	# 지정 칸의 캐릭터가 떠나도 칸은 그대로 → 유지
	r = AttackTracker.track({ "척탄수": O, "유적 파수기": t }, { "유적 파수기": t + E * 3 }, [], [_tile("척탄수", t, 1, 2)])
	if not r.cancelled.is_empty():
		return "타일형: 대상이 떠났는데 취소됨"
	return ""


func test_shoot_min_range_cancels_when_target_closes_in() -> String:
	var r := AttackTracker.track({ "사수": O, "바위 갑각수": O + E * 3 }, { "바위 갑각수": O + E * 2 }, [],
			[_obj("사수", "바위 갑각수", 2, 3)])
	if not r.cancelled.is_empty():
		return "거리 2 인데 취소"
	r = AttackTracker.track({ "사수": O, "바위 갑각수": O + E * 2 }, { "바위 갑각수": O + E }, [], [_obj("사수", "바위 갑각수", 2, 3)])
	if r.cancelled.size() != 1:
		return "거리 1 로 다가왔는데 유지 (최소 사거리)"
	return ""


# --- 판정 -----------------------------------------------------------------

func test_fireball_area_hits_all_including_self() -> String:
	var pos := { "척탄수": O, "유적 파수기": O + E, "사수": O + E * 2 + SE, "바위 갑각수": O + E * 3 }
	var atk := { "attacker": "척탄수", "origin": O, "tile": O + E * 2, "damage": 2, "push": false,
			"kind": "tile", "target": null, "area": 1 }
	# 중심 O+2E: 범위 = 중심 + 인접 → 유적 파수기(O+E), 사수(O+2E+SE), 바위 갑각수(O+3E). 척탄수(O)는 거리 2 → 밖
	var gear := { "척탄수": _g([2, 2]), "유적 파수기": _g([2, 3]), "사수": _g([2, 2, 3], [0, 0, 1]), "바위 갑각수": _g([2, 3, 4]) }
	var r := AttackResolver.resolve(pos, [atk], gear, 3)
	var sums := {}
	for k in r.gear:
		sums[k] = _sum(r.gear[k])
	if sums != { "유적 파수기": 3, "사수": 6, "바위 갑각수": 7 }:
		return "범위 피해: %s" % sums
	# 중심 O+E (거리 1): 범위에 자신 포함 → 자신도 피해
	atk.tile = O + E
	r = AttackResolver.resolve(pos, [atk], gear, 3)
	if _sum(r.gear.get("척탄수", [])) != 2:
		return "자신 피해 없음: %s" % r.gear
	# 빈 범위 → 중심 칸에 빗나감 1개
	atk.tile = O + SE * 4
	r = AttackResolver.resolve(pos, [atk], {}, 3)
	if r.hits.size() != 1 or r.hits[0].target != null or r.hits[0].tile != O + SE * 4:
		return "빈 범위 빗나감: %s" % [r.hits]
	return ""


func test_shield_push_direction_from_current_positions() -> String:
	# 접수 때는 W 쪽에서(origin O+W) 노렸지만 지금 공격자는 O+SW, 대상은 O → 방향 = SW→O = NE
	var pos := { "돌격수": O + SW, "바위 갑각수": O }
	var atk := { "attacker": "돌격수", "origin": O + W, "tile": O, "damage": 1, "push": true,
			"kind": "object", "target": "바위 갑각수", "area": 0 }
	var r := AttackResolver.resolve(pos, [atk], { "돌격수": _g([2]), "바위 갑각수": _g([2, 3, 4]) }, 1)
	var ne := HexGrid.DIRECTIONS.find(NE)
	if r.pushes != [["바위 갑각수", ne]]:
		return "밀침: %s (기대 [[바위 갑각수, %d]])" % [r.pushes, ne]
	return ""


# --- 게임 연결 -------------------------------------------------------------

func test_execute_object_follow_and_cancel_text() -> String:
	# 돌격수가 유적 파수기 베기. 유적 파수기(적, 증기 부츠)이 이번 턴 돌격수 옆 다른 칸으로 → 따라가서 명중
	var main := _make_main()
	var u := _setup(main, [["돌격수", P, O], ["유적 파수기", X, O + E, ["boots", "sword"]], ["사수", P, O + W * 4]])
	main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("slash"), O + E, u["유적 파수기"]))
	main.turns.set_order(Order.new(u["유적 파수기"], u["유적 파수기"].get_action("move"), O + NE))
	await _execute(main)  # 페이즈 1: 베기 준비, 유적 파수기 이동 (따라감)
	main.turns.clear_enemy_plans()
	await _execute(main)  # 페이즈 2: 베기 효과 (피해 4)
	var err := ""
	if u["유적 파수기"].hp != 1:
		err = "따라가서 명중하지 않음: 유적 파수기 HP %d" % u["유적 파수기"].hp
	while main.turn_banner.is_playing:
		await get_tree().process_frame
	# 유적 파수기이 2칸 떨어지면 취소 → 피해 없음, 취소 이벤트
	if err == "":
		u = _setup(main, [["돌격수", P, O], ["유적 파수기", X, O + E, ["boots", "sword"]], ["사수", P, O + W * 4]])
		main.turns.set_order(Order.new(u["돌격수"], u["돌격수"].get_action("slash"), O + E, u["유적 파수기"]))
		main.turns.set_order(Order.new(u["유적 파수기"], u["유적 파수기"].get_action("move"), O + E * 2))
		await _execute(main)
		var cancels: Array = main.turns.last_result.events.filter(func(e: Dictionary) -> bool: return e.type == "cancel")
		if u["유적 파수기"].hp != 5:
			err = "사거리 밖인데 맞음: HP %d" % u["유적 파수기"].hp
		elif cancels.size() != 1 or cancels[0].char != u["돌격수"]:
			err = "취소 이벤트: %s" % [cancels]
	main.queue_free()
	return err


func test_enemy_ai_object_target_and_area_avoids_allies() -> String:
	var main := _make_main()
	var u := _setup(main, [["검적", X, O, ["sword"]], ["사수", P, O + E]])
	main._start_enemy_phase()
	var o: Order = main.turns.get_enemy_plan(u["검적"])
	var err := ""
	if o == null or o.target_character != u["사수"]:
		err = "오브젝트 기술 대상 캐릭터 없음: %s" % main.plan_text(o)
	# 소이탄 투척기 적: 아군이 거리 2 에 있지만 그 아군 옆에 다른 적 → 범위에 적 포함 → 소이탄 안 씀 (다가감)
	u = _setup(main, [["법적", X, O, ["boots", "staff"]], ["사수", P, O + E * 2], ["옆적", X, O + E * 3, []]])
	main._start_enemy_phase()
	o = main.turns.get_enemy_plan(u["법적"])
	if err == "" and (o == null or o.action.id != "move"):
		err = "범위에 적이 있는데 소이탄: %s" % main.plan_text(o)
	# 옆에 적이 없으면 소이탄
	u = _setup(main, [["법적", X, O, ["boots", "staff"]], ["사수", P, O + E * 2]])
	main._start_enemy_phase()
	o = main.turns.get_enemy_plan(u["법적"])
	if err == "" and (o == null or o.action.id != "fireball" or o.target != O + E * 2):
		err = "소이탄 계획: %s" % main.plan_text(o)
	main.queue_free()
	return err


func test_ui_aim_ring_area_preview_and_hover() -> String:
	var main := _make_main()
	var u := _setup(main, [["척탄수", P, O], ["돌격수", P, O + W * 3], ["유적 파수기", X, O + W * 2]])
	# 범위형 대상 지정 중 마우스 이동 → 범위 미리보기, 범위 안 아군이면 안내
	main.select_character(u["척탄수"])
	main.begin_action(u["척탄수"].get_action("fireball"))
	main._on_hovered_tile_changed(O + E * 2, true)
	var err := ""
	if main.map.get_area_preview() != O + E * 2:
		err = "범위 미리보기: %s" % main.map.get_area_preview()
	main._on_hovered_tile_changed(O + E, true)  # 범위에 척탄수 자신
	if err == "" and not main.hint_label.text.contains(main.FRIENDLY_FIRE_HINT):
		err = "범위 안 아군(자신) 안내 없음"
	main.choose_target(O + E * 2)
	if err == "" and main.map.get_area_preview() != null:
		err = "접수 후 미리보기가 남음"
	if err == "" and main.map.get_attack_lines() != [[O, O + E * 2, "tile", 1]]:
		err = "범위 공격 표시: %s" % [main.map.get_attack_lines()]
	# 오브젝트 → 조준 링 (대상 캐릭터 칸)
	main.select_character(u["돌격수"])
	main.begin_action(u["돌격수"].get_action("slash"))
	main.choose_target(O + W * 2)
	var lines: Array = main.map.get_attack_lines()
	if err == "" and not lines.has([O + W * 3, O + W * 2, "object", 0]):
		err = "조준 링 표시: %s" % [lines]
	# 적 범위 공격 예정 → 범위 안 칸 호버에 (범위)
	main.turns.clear_enemy_plans()
	var enemy: Character = u["유적 파수기"]
	enemy.set_equipment(["staff"])
	main.turns._enemy_plans[enemy] = Order.new(enemy, enemy.get_action("fireball"), O + W)
	main._on_orders_changed()
	main._on_hovered_tile_changed(O, true)
	if err == "" and not main.info_label.text.contains("· 적 공격 예정: 유적 파수기 소이탄 (피해 4) (범위)"):
		err = "범위 호버: %s" % main.info_label.text
	main.queue_free()
	return err
