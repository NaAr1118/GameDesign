class_name AttackResolver
extends RefCounted
## 공격 판정 — 순수 함수. 이동·충돌 해소가 끝난 위치에서 모든 공격을 동시에 판정한다.
## 1) 지정 칸에 있는 캐릭터가 피해 (비면 빗나감) — 피해는 공격마다 감소 적용 후 합산
## 2) HP 0 이하 → 동시 제거
## 3) 살아남은 대상의 밀침 목록 (공격자 접수 칸 (행, 열) 순) → CollisionResolver.resolve_pushes 로 처리
## 기획: design/systems/combat.md


## positions: key → 칸 (살아 있는 캐릭터. 없는 공격자의 공격은 취소)
## attacks: [{ attacker, origin: 접수 칸, tile: 지정 칸, damage, push: bool }]
## hp: key → 현재 HP, reduction: key → 받는 피해 감소, min_damage: 피해 최솟값
## 반환: { "hits": [{ attacker, tile, target (key 또는 null = 빗나감), amount }],
##         "hp": key → 판정 후 HP (맞은 캐릭터만), "killed": [key] (칸 (행, 열) 순),
##         "pushes": [[key, 방향 인덱스]] }
static func resolve(positions: Dictionary, attacks: Array, hp: Dictionary, reduction: Dictionary,
		min_damage: int = Character.MIN_DAMAGE) -> Dictionary:
	var at := {}  # 칸 → key
	for key in positions:
		at[positions[key]] = key
	var hits: Array = []
	var new_hp := {}
	var valid: Array = []
	for a: Dictionary in attacks:
		if not positions.has(a.attacker):
			continue  # 공격 전에 제거됨 → 취소
		valid.append(a)
		var target: Variant = at.get(a.tile)
		var amount := 0
		if target != null:
			amount = maxi(min_damage, int(a.damage) - int(reduction.get(target, 0)))
			new_hp[target] = int(new_hp.get(target, hp.get(target, 0))) - amount
		hits.append({ "attacker": a.attacker, "tile": a.tile, "target": target, "amount": amount })
	var killed: Array = []
	for key in new_hp:
		if new_hp[key] <= 0:
			killed.append(key)
	killed.sort_custom(func(x: Variant, y: Variant) -> bool:
		return CollisionResolver._hex_before(positions[x], positions[y]))
	valid.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return CollisionResolver._hex_before(x.origin, y.origin))
	var pushes: Array = []
	for a: Dictionary in valid:
		var target: Variant = at.get(a.tile)
		if not a.get("push", false) or target == null or target in killed:
			continue
		var dir := CollisionResolver.direction_index(a.origin, a.tile)
		if dir >= 0:
			pushes.append([target, dir])
	return { "hits": hits, "hp": new_hp, "killed": killed, "pushes": pushes }
