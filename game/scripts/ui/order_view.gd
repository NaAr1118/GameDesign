class_name OrderView
extends RefCounted
## 명령·적 계획을 화면에 보일 글자와 선 데이터로 바꾸는 순수 함수 모음 (main.gd 에서 분리, 화면 변화 없음).
## 적 정보는 보안 단계(I-011)에 따라 보이는 만큼만: 0 = 전부, 1 = 대상 숨김(위험 범위), 2 = `?` (시기 숨김, I-016), 3 = 없음.
## 기획: design/systems/selection.md, design/systems/security.md

## 보안 단계별 예정 행동 글자 (I-011)
const HIDDEN_TARGET := " — 대상 숨김"
const UNKNOWN_SIGN := "? (시기 모름)"  # 2단계: 시기도 숨김 (I-016)
const UNKNOWN_PLAN := "알 수 없음"
const DANGER_TEXT := "%s %s (대상 미상)"
## 암초 융기 예고 (I-014)
const UPRISING_SIGN := "암초 융기 징후 · %d페이즈 후"
const UPRISING_EXACT := "암초 융기 예정 (%d페이즈 후)"
const UPRISING_DANGER := "암초 융기 위험 (%d페이즈 후, 정확한 칸 모름)"


# --- 맵에 그릴 선 -----------------------------------------------------------

## 맵에 그릴 이동 명령: [출발 칸, 도착 칸] (도약이면 세 번째 값 "leap" — 화살표 머리에 호 표시, I-012).
static func move_line(o: Order) -> Array:
	if o.action is LeapAction:
		return [o.actor.tile, o.target, "leap"]
	return [o.actor.tile, o.target]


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
	var seen := {}
	for t in map.get_tiles():
		if a.in_range(o.actor.tile, t):
			var covered: Array[Vector2i] = [t]
			if a.area > 0:
				covered = a.area_tiles(t)
			for u in covered:
				if map.has_tile(u) and not seen.has(u):
					seen[u] = true
					result.append(u)
	return result


## 암초 융기 예고의 맵 표시 (I-014, HexMap.set_uprisings 입력). 0단계 = 정확한 칸 점선 + `암초 N`,
## 1단계 = 위험 범위 7칸 + 중심에 `암초? N`, 2·3단계 = 맵에 없음.
static func uprising_items(map: HexMap, turns: TurnManager) -> Array:
	var items: Array = []
	for u in turns.uprisings:
		var eye := int(u.mark) >= 0
		match turns.uprising_level(u):
			0:
				items.append({ "exact": u.tile, "area": [], "label_at": u.tile, "text": "암초 %d" % u.left, "eye": eye })
			1:
				items.append({ "exact": null, "area": TurnManager.uprising_area(map, u), "label_at": u.center,
						"text": "암초? %d" % u.left, "eye": eye })
	return items


## 화면 위 징후 글자 (보안 2단계 예고, I-014): `암초 융기 징후 · N페이즈 후` (여럿이면 줄마다). 없으면 "".
static func uprising_sign_text(turns: TurnManager) -> String:
	var lines: Array[String] = []
	for u in turns.uprisings:
		if turns.uprising_level(u) == 2:
			lines.append(UPRISING_SIGN % u.left)
	return "\n".join(lines)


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
	if not turns.has_enemy_plan(ch):
		return ""
	var o := turns.get_enemy_plan(ch)
	match turns.security_level(ch):
		0, 1:
			return o.action.display_name if o else "대기"
		2:
			return "?"  # 시기 숨김 (I-016), 대기도 `?`
	return ""


## 적 예정 행동 설명: `베기 → (열, 행) 피해 3`, `이동 → (열, 행)`, `대기`.
static func plan_text(o: Order) -> String:
	if o == null:
		return "대기"
	var text := o.describe()
	if o.action is AttackAction:
		text += " 피해 %d" % (o.action as AttackAction).damage
	if o.is_charge():
		text += " (%d페이즈 중 %d)" % [o.charge_total, o.charge_step]
	return text


## 플레이어에게 보이는 적 예정 행동 설명 (호버·패널, 보안 단계별, I-011).
static func visible_plan_text(turns: TurnManager, ch: Character) -> String:
	var o := turns.get_enemy_plan(ch)
	match turns.security_level(ch):
		0:
			return plan_text(o)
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
	var text := "%s (%s) · %s" % [s.display_name, s.kind_text(), s.hp_text()]
	var fx := s.effects_text()
	return text + (" · " + fx if fx != "" else " · 충돌력 %d" % s.collision_power)


## 화면 아래 타일 정보 줄 (마우스 아래 칸): 좌표 · 캐릭터 · 명령·충전·예정 · 수리 예정 · 충돌 예상 · 적 공격 예정 · 위험.
static func tile_info(map: HexMap, turns: TurnManager, hex: Vector2i) -> String:
	var off := HexGrid.axial_to_offset(hex)
	var text := "타일 (%d, %d)" % [off.x, off.y]
	var ch := map.get_character_at(hex)
	if ch is Structure:  # 구조물 (I-013): `암초 (구조물) · 몸체 4/6 · 고정 · 충돌 피해 2`
		text += " · %s" % structure_info(ch as Structure)
	elif ch:
		text += " · %s (%s) · %s · %s · 충돌력 %d" % [ch.display_name, ch.team_name(), ch.role_name(), ch.hp_text(),
				ch.collision_power]
		var order := turns.get_order(ch)
		if order:
			text += " · 명령: " + order.describe()
			if order.is_charge():
				text += " · 충전: %s (%d/%d)" % [order.action.display_name, order.charge_step, order.charge_total]
		if turns.has_enemy_plan(ch):
			text += " · 예정: " + visible_plan_text(turns, ch)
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
			dangers.append(DANGER_TEXT % [o.actor.display_name, a.display_name])
		if level != 0:
			continue  # 0단계 적의 공격만 대상 공개
		var center := o.target_tile()
		if a.is_object() or a.area == 0:
			if center == hex:
				threats.append("%s %s (피해 %d)" % [o.actor.display_name, a.display_name, a.damage])
		elif hex in a.area_tiles(center):
			threats.append("%s %s (피해 %d) (범위)" % [o.actor.display_name, a.display_name, a.damage])
	if not threats.is_empty():
		text += " · 적 공격 예정: " + ", ".join(threats)
	if not dangers.is_empty():
		text += " · 위험: " + ", ".join(dangers)
	for u in turns.uprisings:  # 암초 융기 예고 (I-014)
		match turns.uprising_level(u):
			0:
				if u.tile == hex:
					text += " · " + UPRISING_EXACT % u.left
			1:
				if hex in TurnManager.uprising_area(map, u):
					text += " · " + UPRISING_DANGER % u.left
	return text
