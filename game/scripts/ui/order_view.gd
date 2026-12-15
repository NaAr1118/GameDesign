class_name OrderView
extends RefCounted
## 명령·적 계획을 화면에 보일 글자와 선 데이터로 바꾸는 순수 함수 모음 (main.gd 에서 분리, 화면 변화 없음).
## 적 정보는 보안 단계(I-011)에 따라 보이는 만큼만: 0 = 전부, 1 = 대상 숨김(위험 범위), 2 = `?` (시기 숨김, I-016), 3 = 없음.
## 기획: design/systems/selection.md, design/systems/security.md

## 보안 단계별 예정 행동 글자 (I-011)
const HIDDEN_TARGET := " — 대상 숨김"
const UNKNOWN_SIGN := "? (시기 모름)"  # 2단계: 시기도 숨김 (I-016)
const UNKNOWN_PLAN := "알 수 없음"
const DANGER_TEXT := "%s (대상 미상)"
## 암초 융기 (I-014)
const HAZARD_ZONE := "암초 융기 위험 구역 (시기·위치 모름)"
const HAZARD_ZONE_FOUND := "암초 융기 위험 구역 (위치 확인됨)"
const HAZARD_EXACT := "암초 융기 예정 (%d페이즈 후)"
const HAZARD_NOW := "암초 융기 예정 (이번 페이즈)"


# --- 맵에 그릴 선 -----------------------------------------------------------

## 맵에 그릴 이동 명령: [출발 칸, 도착 칸] (도약이면 세 번째 값 "leap" — 화살표 머리에 호 표시, I-012).
## 행군·돌진 (I-018): [출발 칸, 마지막 칸, "path"/"dash", 경로 칸 목록].
static func move_line(o: Order) -> Array:
	if not o.path.is_empty() and (o.action is PathMoveAction or o.action is DashAction):
		return [o.actor.tile, o.path[o.path.size() - 1], "dash" if o.action is DashAction else "path", o.path.duplicate()]
	return _plain_move_line(o)


static func _plain_move_line(o: Order) -> Array:
	if o.action is LeapAction:
		return [o.actor.tile, o.target, "leap"]
	return [o.actor.tile, o.target]


## 맵에 그릴 게걸음 (I-017 2부): [지금 중심, 목표 중심, 목표 모양 칸 목록, 목표 앞 칸].
static func rigid_line(o: Order) -> Array:
	var g := o.actor as GiantPart
	var cells: Array = g.shape_cells(o.target, o.facing).values()
	return [o.actor.tile, o.target, cells, o.target + HexGrid.DIRECTIONS[o.facing]]


## 맵에 그릴 공격 명령: [공격자 칸, 대상 칸(오브젝트면 대상 캐릭터의 칸), 유형, 범위].
static func attack_line(o: Order) -> Array:
	var a := o.action as AttackAction
	return [o.actor.tile, o.target_tile(), "object" if a.is_object() else "tile", a.area]


## 아군 명령의 맵 표시: { moves, attacks, repairs } (HexMap.set_order_arrows 입력).
static func player_lines(orders: Array[Order]) -> Dictionary:
	var moves := []
	var attacks := []
	var repairs := []
	var installs := []
	var scans := []
	for order in orders:
		if order.action.preview == "arrow":
			moves.append(move_line(order))
		elif order.action.preview == "attack":
			attacks.append(attack_line(order))
		elif order.action.preview == "repair":
			repairs.append([order.actor.tile, order.target_tile()])
		elif order.action.preview == "detect":  # 탐지 (I-016): 관측수 → 중심 칸 초록 선 + 스캔 범위 초록 테두리
			repairs.append([order.actor.tile, order.target])
			scans.append([order.target, (order.action as DetectAction).radius])
		elif order.action.preview == "install":  # 요격기 설치 (I-015): 대상 칸 초록 점선 육각
			installs.append(order.target)
	return { "moves": moves, "attacks": attacks, "repairs": repairs, "installs": installs, "scans": scans }


## 적 계획의 맵 표시 (보안 단계별): { moves, attacks, danger } (HexMap.set_enemy_orders 입력).
## 0단계 = 보라 화살표·선, 1단계 = 선 대신 위험 범위 칸, 2·3단계 = 없음.
static func enemy_lines(map: HexMap, turns: TurnManager) -> Dictionary:
	var moves := []
	var attacks := []
	var danger := {}
	for o in turns.get_enemy_orders():
		var level := turns.security_level(o.actor)
		if level == 0:
			if o.action.preview == "arrow":
				moves.append(move_line(o))
			elif o.action.preview == "rigid":  # 게걸음 (I-017 2부): 목표 모양 점선 + 화살표 + 앞 방향 눈금
				moves.append(rigid_line(o))
			elif o.action.preview == "attack":
				attacks.append(attack_line(o))
			elif o.action.preview == "repair":  # 적 수복 (I-012): 보라 선 + 대상 링
				attacks.append([o.actor.tile, o.target_tile(), "object", 0])
		elif level == 1:
			for t in danger_tiles(map, o):
				danger[t] = true
	return { "moves": moves, "attacks": attacks, "danger": danger.keys() }


## 보안 1단계 적의 위험 범위: 그 공격 기술로 지금 위치에서 닿는 칸 (범위형은 범위까지). 공격이 아니면 없음.
static func danger_tiles(map: HexMap, o: Order) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not o.action is AttackAction:
		return result
	var a := o.action as AttackAction
	var froms: Array[Vector2i] = [o.actor.tile]
	if o.actor is GiantPart and (o.actor as GiantPart).is_rigid():  # 강체형 (I-017 2부): 행동 부위의 칸들 기준
		froms = []
		for c in (o.actor as GiantPart).action_cells(a):
			froms.append(c.tile)
	elif o.actor is GiantPart:  # 거대 생명체 (I-017): 물기 위험 범위 = 머리 앞쪽 3칸
		return (o.actor as GiantPart).front_tiles(map)
	var seen := {}
	for t in map.get_tiles():
		if froms.any(func(f: Vector2i) -> bool: return a.in_range(f, t)):
			var covered: Array[Vector2i] = [t]
			if a.area > 0:
				covered = a.area_tiles(t)
			for u in covered:
				if map.has_tile(u) and not seen.has(u):
					seen[u] = true
					result.append(u)
	return result


## 암초 융기 사건의 맵 표시 (I-014, HexMap.set_uprisings 입력). 위험 구역은 항상 (중심에 `암초?`),
## 감지되면 실제 칸 진한 테두리 + `암초 N` + 눈 아이콘.
static func hazard_items(turns: TurnManager) -> Array:
	var ev := turns.reef_event
	if ev == null:
		return []
	var items: Array = []
	var center_label := "" if ev.detected and ev.center == ev.tile else "암초?"
	items.append({ "exact": null, "area": ev.zone.duplicate(), "label_at": ev.center, "text": center_label, "eye": false })
	if ev.detected:
		items.append({ "exact": ev.tile, "area": [], "label_at": ev.tile, "text": "암초 %d" % ev.remaining(), "eye": true })
	return items


# --- 글자 -------------------------------------------------------------------

## 정보 패널의 보안 줄 (I-011): 적만 `보안 2`, 탐지 중이면 `보안 2 → 0 (탐지)`.
static func security_text(turns: TurnManager, ch: Character) -> String:
	if ch.team != Character.Team.ENEMY:
		return ""
	var base := turns.base_security(ch)
	if turns.is_detected(ch):
		return "보안 %d → %d (탐지)" % [base, turns.security_level(ch)]
	return "보안 %d" % base


## 효과까지 남은 페이즈 (이번 페이즈에 끝나면 1, 대기도 1).
static func remaining_of(o: Order) -> int:
	return 1 if o == null else o.charge_total - o.charge_step + 1


## 머리 위 예정 행동 표지 (보안 단계별). 계획이 없으면(무력화) "".
static func intent_text(turns: TurnManager, ch: Character) -> String:
	if ch.giant_head() != ch or not turns.has_enemy_plan(ch):  # 거대 생명체: 표지는 머리만 (I-017)
		return ""
	var o := turns.get_enemy_plan(ch)
	match turns.security_level(ch):
		0, 1:
			return o.action.display_name if o else "대기"
		2:
			return "?"  # 시기 숨김 (I-016), 대기도 `?`
	return ""


## 적 예정 행동 설명: `베기 → (열, 행) 피해 3`, `이동 → (열, 행)`, `대기`.
## names = false 면 대상 캐릭터 이름 대신 칸 (호버, R-039).
static func plan_text(o: Order, names := true) -> String:
	if o == null:
		return "대기"
	var text := o.describe(names)
	if o.action is AttackAction:
		text += " 피해 %d" % (o.action as AttackAction).damage
	if o.is_charge():
		text += " (%d페이즈 중 %d)" % [o.charge_total, o.charge_step]
	return text


## 플레이어에게 보이는 적 예정 행동 설명 (호버·패널, 보안 단계별, I-011).
static func visible_plan_text(turns: TurnManager, ch: Character, names := true) -> String:
	var o := turns.get_enemy_plan(ch)
	match turns.security_level(ch):
		0:
			return plan_text(o, names)
		1:
			if o == null:
				return "대기"
			var text := o.action.display_name
			if o.is_charge():
				text += " (충전 %d/%d)" % [o.charge_step, o.charge_total]
			return text + HIDDEN_TARGET
		2:
			return UNKNOWN_SIGN
	return UNKNOWN_PLAN


## 구조물 호버 글자 (I-013): `암초 (구조물) · 몸체 4/6 · 고정 · 충돌 피해 2`.
static func structure_info(s: Structure) -> String:
	var text := "%s (구조물) · %s" % [s.display_name, s.hp_text()]  # 설치자 이름은 정보 창에서만 (R-039)
	var fx := s.effects_text()
	return text + (" · " + fx if fx != "" else " · 충돌력 %d" % s.collision_power)


## 화면 아래 타일 정보 줄 (마우스 아래 칸): 좌표 · 캐릭터 · 명령·충전·예정 · 수리 예정 · 충돌 예상 · 적 공격 예정 · 위험.
static func tile_info(map: HexMap, turns: TurnManager, hex: Vector2i) -> String:
	var off := HexGrid.axial_to_offset(hex)
	var text := "타일 (%d, %d)" % [off.x, off.y]
	var ch := map.get_character_at(hex)
	if ch is Structure:  # 구조물 (I-013): `암초 (구조물) · 몸체 4/6 · 고정 · 충돌 피해 2`
		text += " · %s" % structure_info(ch as Structure)
	elif ch is GiantPart:  # 거대 생명체 (I-017): `심해 장어 — 몸통 (적) · 몸통 5/5 · 충돌력 6`, 예정은 머리 칸만
		var g := ch as GiantPart
		text += " · %s · %s · 충돌력 %d" % [g.team_name(), g.hp_text(), g.collision_power]  # 이름은 정보 창에서만 (R-039)
		if g.damage_reduction() > 0:  # 갑피 칸 (I-017 2부): `· 피해 −2`
			text += " · 피해 -%d" % g.damage_reduction()
		if g.is_head() and turns.has_enemy_plan(g):
			text += " · 예정: " + visible_plan_text(turns, g, false)
	elif ch:
		text += " · %s · %s · %s · 충돌력 %d" % [ch.team_name(), ch.role_name(), ch.hp_text(),
				ch.collision_power]
		var order := turns.get_order(ch)
		if order:
			text += " · 명령: " + order.describe(false)
			if order.is_charge():
				text += " · 충전: %s (%d/%d)" % [order.action.display_name, order.charge_step, order.charge_total]
		if turns.has_enemy_plan(ch):
			text += " · 예정: " + visible_plan_text(turns, ch, false)
		var fixes: Array[String] = []
		for o in turns.get_orders():
			var e := o.slot_equipment()
			if e and o.target_character == ch:
				fixes.append("%s +%d" % [e.display_name, (o.action as RepairAction).amount])
		if not fixes.is_empty():
			text += " · 수리 예정: " + ", ".join(fixes)
	var warnings := map.get_collision_warnings()
	if warnings.has(hex):
		text += " · 충돌 예상 (%d명)" % warnings[hex]
	var threats: Array[String] = []
	var dangers: Array[String] = []
	for o in turns.get_enemy_orders():
		if not o.action is AttackAction:
			continue
		var a := o.action as AttackAction
		var level := turns.security_level(o.actor)
		if level == 1 and hex in danger_tiles(map, o):
			dangers.append(DANGER_TEXT % a.display_name)
		if level != 0:
			continue  # 0단계 적의 공격만 대상 공개
		var center := o.target_tile()
		if a.is_object() or a.area == 0:
			if center == hex:
				threats.append("%s (피해 %d)" % [a.display_name, a.damage])
		elif hex in a.area_tiles(center):
			threats.append("%s (피해 %d) (범위)" % [a.display_name, a.damage])
	if not threats.is_empty():
		text += " · 적 공격 예정: " + ", ".join(threats)
	if not dangers.is_empty():
		text += " · 위험: " + ", ".join(dangers)
	var ev := turns.reef_event  # 암초 융기 (I-014)
	if ev and hex in ev.zone:
		if not ev.detected:
			text += " · " + HAZARD_ZONE
		elif hex == ev.tile:
			text += " · " + (HAZARD_NOW if ev.remaining() <= 1 else HAZARD_EXACT % ev.remaining())
		else:
			text += " · " + HAZARD_ZONE_FOUND
	return text
