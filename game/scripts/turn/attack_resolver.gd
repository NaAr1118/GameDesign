class_name AttackResolver
extends RefCounted
## 공격 판정 — 순수 함수. 이동·충돌 해소가 끝난 위치에서 모든 공격을 판정한다.
## 1) 오브젝트 지정형은 대상 캐릭터(현재 칸)에, 타일 지정형은 지정 칸(범위형은 중심+인접 6칸)의 모든 캐릭터에 피해.
##    무력화된(살아 있는 장비가 없는) 캐릭터는 맞지 않음. 아무도 맞지 않으면 빗나감 (범위형은 중심 칸에만 표시)
## 2) 피해는 공격자 현재 칸 (행, 열) 순으로 하나씩 적용 (I-007):
##    피해 = max(최소, 기술 피해 − 살아 있는 지속 장비의 감소) → 살아 있는 장비 중 무작위 1개에,
##    넘치는 만큼은 다른 살아 있는 장비 중 무작위 1개에 이어서. 남은 장비가 없으면 소멸
## 3) 수리 (I-008): 모든 수리를 동시에 — 같은 장비에 여러 수리면 합산, 최대 체력까지. 파괴된 장비도 복구
## 4) 피해와 수리를 모두 적용한 뒤 모든 장비가 파괴된 캐릭터 → 무력화 목록 (제거하지 않음).
##    무력화였다가 장비가 살아난 캐릭터 → 해제 목록
## 5) 맞은 대상의 밀침 목록 (공격자 접수 칸 (행, 열) 순). 방향 = 지금 공격자 칸 → 지금 대상 칸 (맞은 칸)
## 거대 생명체 (I-017 2부): alias {칸 key: 부위 대표 key} — 맞은 칸의 key 를 대표로 바꿔 판정하고, 한 공격은 한 부위(대표)에
##    최대 1회. 공격의 exclude: [key] 는 맞지 않음 (내려찍기의 자기 몸). target_cells: [key] 가 있으면 오브젝트 대상은
##    그 칸들 중 공격자와 가장 가까운 칸을 맞힘 (여러 칸 부위)
##    → CollisionResolver.resolve_pushes 로 처리
## 사거리 취소는 미리 AttackTracker 로 걸러서 넘긴다 (여기서는 사거리를 보지 않음).
## 기획: design/systems/combat.md


## positions: key → 칸 (필드의 캐릭터. 없는 공격자의 공격은 취소)
## attacks: [{ attacker, origin: 접수 칸, tile: 지정 칸, damage, push: bool,
##            kind: "object"/"tile" (없으면 tile), target: 대상 key (오브젝트), area: 0/1 }]
## gear: key → 슬롯 순 장비 [{ "id", "dur": 현재 체력, "max": 최대 체력, "red": 피해 감소 }] (파괴된 장비는 dur 0)
## rng_seed: 피해 분배 난수 시드 (같은 시드 → 같은 결과)
## 반환: { "hits": [{ attacker, tile, target (key 또는 null = 빗나감), amount, broken: [파괴된 장비 id] }],
##         "gear": key → 판정 후 슬롯 순 체력 [int] (맞은 캐릭터만),
##         "disabled": [이번에 무력화된 key] (칸 (행, 열) 순), "revived": [무력화가 풀린 key],
##         "repairs": [{ target, slot, amount: 실제 회복량, restored: 파괴됐던 장비가 살아났는지 }] (장비별 합산),
##         "pushes": [[대상 key, 방향 인덱스, 공격자 key]] } (새 밀치기 — CollisionResolver.resolve_pushes)
## repairs: [{ actor, target, slot, amount }] (수리 명령. 수리자나 대상이 없으면 무시)
static func resolve(positions: Dictionary, attacks: Array, gear: Dictionary, rng_seed: int,
		min_damage: int = Character.MIN_DAMAGE, repairs: Array = [], alias: Dictionary = {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var at := {}  # 칸 → key
	for key in positions:
		at[positions[key]] = key
	var dur := {}  # key → [int] (슬롯 순, 진행 중 체력)
	for key in gear:
		var list: Array = []
		for g: Dictionary in gear[key]:
			list.append(int(g.dur))
		dur[key] = list
	var alive_before := {}
	for key in dur:
		alive_before[key] = not _alive(dur[key]).is_empty()
	var valid: Array = []
	for a: Dictionary in attacks:
		if not positions.has(a.attacker):
			continue  # 공격 전에 제거됨 → 취소
		if a.get("kind", "tile") == "object" and not positions.has(a.target):
			continue  # 대상이 없음 → 취소
		valid.append(a)
	# 피해 적용 순서: 공격자 현재 칸 (행, 열) 순 (파괴·감소 상태가 순서에 따라 달라짐)
	var apply := range(valid.size())
	apply.sort_custom(func(x: int, y: int) -> bool:
		return CollisionResolver._hex_before(positions[valid[x].attacker], positions[valid[y].attacker]))
	var hits: Array = []
	var touched := {}
	var victims := {}  # 공격 인덱스 → 맞은 대상 (밀침용, 단일 대상만)
	for i: int in apply:
		var a: Dictionary = valid[i]
		var tiles: Array[Vector2i] = []
		if a.get("kind", "tile") == "object":
			tiles.append(_object_tile(positions, a))
		else:
			tiles.append(a.tile)
			if int(a.get("area", 0)) >= 1:
				tiles.append_array(HexGrid.neighbors(a.tile))
		var any := false
		var hit_owners := {}  # 한 공격은 한 부위(대표)에 최대 1회 (I-017)
		var excluded := {}
		for x in a.get("exclude", []):
			excluded[alias.get(x, x)] = true
		for t in tiles:
			var target: Variant = at.get(t)
			if target != null:
				target = alias.get(target, target)
			if target == null or excluded.has(target) or hit_owners.has(target):
				continue
			if not dur.has(target) or _alive(dur[target]).is_empty():
				continue  # 빈 칸 / 무력화된 캐릭터는 맞지 않음
			hit_owners[target] = true
			any = true
			var amount := maxi(min_damage, int(a.damage) - _reduction(gear[target], dur[target]))
			var broken := _distribute(dur[target], amount, rng)
			var ids: Array = []
			for s: int in broken:
				ids.append(gear[target][s].id)
			touched[target] = true
			hits.append({ "attacker": a.attacker, "tile": t, "target": target, "amount": amount, "broken": ids })
			if tiles.size() == 1:
				victims[i] = [target, t]
		if not any and not a.get("crash", false):  # 충돌 피해(I-013)가 무력화된 대상에 닿으면 조용히 끝
			hits.append({ "attacker": a.attacker, "tile": tiles[0], "target": null, "amount": 0, "broken": [] })
	# 수리: 피해 뒤 동시에 (장비별 합산 → 최대까지)
	var heal := {}  # [key, slot] → 합산 회복량
	for rp: Dictionary in repairs:
		if not positions.has(rp.actor) or not positions.has(rp.target) or not dur.has(rp.target):
			continue
		var slot := int(rp.slot)
		if slot < 0 or slot >= (dur[rp.target] as Array).size():
			continue
		var k := [rp.target, slot]
		heal[k] = int(heal.get(k, 0)) + int(rp.amount)
	var repaired: Array = []
	for k: Array in heal:
		var key: Variant = k[0]
		var slot: int = k[1]
		var g: Dictionary = gear[key][slot]
		var before := int(dur[key][slot])
		var after := mini(int(g.get("max", before)), before + int(heal[k]))
		dur[key][slot] = after
		touched[key] = true
		repaired.append({ "target": key, "slot": slot, "amount": after - before, "restored": before <= 0 and after > 0 })
	var new_gear := {}
	var disabled: Array = []
	var revived: Array = []
	for key in touched:
		new_gear[key] = dur[key]
		var alive_now := not _alive(dur[key]).is_empty()
		if alive_before[key] and not alive_now:
			disabled.append(key)
		elif not alive_before[key] and alive_now:
			revived.append(key)
	disabled.sort_custom(func(x: Variant, y: Variant) -> bool:
		return CollisionResolver._hex_before(positions[x], positions[y]))
	var order := range(valid.size())
	order.sort_custom(func(x: int, y: int) -> bool:
		return CollisionResolver._hex_before(valid[x].origin, valid[y].origin))
	var pushes: Array = []
	for i: int in order:
		var a: Dictionary = valid[i]
		var v: Variant = victims.get(i)
		if not a.get("push", false) or v == null:
			continue
		var dir := CollisionResolver.direction_index(positions[a.attacker], v[1])
		if dir >= 0:
			pushes.append([v[0], dir, a.attacker])
	return { "hits": hits, "gear": new_gear, "disabled": disabled, "revived": revived, "repairs": repaired,
			"pushes": pushes }


## 오브젝트 지정형이 맞히는 칸: 대상 칸. target_cells 가 있으면 그 칸들 중 공격자와 가장 가까운 칸 (같으면 (행, 열) 순).
static func _object_tile(positions: Dictionary, a: Dictionary) -> Vector2i:
	var best: Vector2i = positions[a.target]
	var from: Vector2i = positions[a.attacker]
	for c in a.get("target_cells", []):
		if not positions.has(c):
			continue
		var t: Vector2i = positions[c]
		var d := HexGrid.distance(from, t)
		var bd := HexGrid.distance(from, best)
		if d < bd or (d == bd and CollisionResolver._hex_before(t, best)):
			best = t
	return best


## 피해를 살아 있는 장비에 무작위로 나눠 깎는다 (dur 를 직접 바꿈). 반환: 이번에 파괴된 슬롯 인덱스.
static func _distribute(dur: Array, amount: int, rng: RandomNumberGenerator) -> Array:
	var broken: Array = []
	var left := amount
	while left > 0:
		var alive := _alive(dur)
		if alive.is_empty():
			break  # 남은 장비 없음 → 소멸
		var s: int = alive[rng.randi_range(0, alive.size() - 1)]
		var take := mini(left, int(dur[s]))
		dur[s] = int(dur[s]) - take
		left -= take
		if dur[s] <= 0:
			broken.append(s)
	return broken


static func _alive(dur: Array) -> Array:
	var result: Array = []
	for i in dur.size():
		if int(dur[i]) > 0:
			result.append(i)
	return result


## 지금 살아 있는 지속 장비의 피해 감소 합.
static func _reduction(slots: Array, dur: Array) -> int:
	var r := 0
	for i in slots.size():
		if int(dur[i]) > 0:
			r += int(slots[i].get("red", 0))
	return r


## 캐릭터의 장비 상태 → gear 입력 형식.
static func gear_of(ch: Character) -> Array:
	var list: Array = []
	for e in ch.equipment:
		list.append({ "id": e.id, "dur": maxi(0, e.durability), "max": e.max_durability, "red": e.damage_reduction })
	return list


## 판정 후 슬롯 체력으로 계산한 충돌력 (파괴된 지속 장비 제외 — 같은 턴 밀침 단계에 반영).
static func power_after(ch: Character, dur: Array) -> int:
	var p := ch.base_collision_power
	for i in ch.equipment.size():
		if i < dur.size() and int(dur[i]) > 0:
			p += ch.equipment[i].collision_bonus
	return p
