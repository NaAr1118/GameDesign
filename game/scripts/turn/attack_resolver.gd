class_name AttackResolver
extends RefCounted
## 공격 판정 — 순수 함수. 이동·충돌 해소가 끝난 위치에서 모든 공격을 동시에 판정한다.
## 1) 오브젝트 지정형은 대상 캐릭터(현재 칸)에, 타일 지정형은 지정 칸(범위형은 중심+인접 6칸)의 모든 캐릭터에 피해.
##    아무도 없으면 빗나감 (범위형은 중심 칸에만 표시). 피해는 공격마다 감소 적용 후 합산
## 2) HP 0 이하 → 동시 제거
## 3) 살아남은 대상의 밀침 목록 (공격자 접수 칸 (행, 열) 순). 방향 = 지금 공격자 칸 → 지금 대상 칸
##    → CollisionResolver.resolve_pushes 로 처리
## 사거리 취소는 미리 AttackTracker 로 걸러서 넘긴다 (여기서는 사거리를 보지 않음).
## 기획: design/systems/combat.md


## positions: key → 칸 (살아 있는 캐릭터. 없는 공격자의 공격은 취소)
## attacks: [{ attacker, origin: 접수 칸, tile: 지정 칸, damage, push: bool,
##            kind: "object"/"tile" (없으면 tile), target: 대상 key (오브젝트), area: 0/1 }]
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
	var victims := {}  # 공격 → 맞은 대상 (밀침용, 단일 대상만)
	for a: Dictionary in attacks:
		if not positions.has(a.attacker):
			continue  # 공격 전에 제거됨 → 취소
		var tiles: Array[Vector2i] = []
		if a.get("kind", "tile") == "object":
			if not positions.has(a.target):
				continue  # 대상이 없음 → 취소
			tiles.append(positions[a.target])
		else:
			tiles.append(a.tile)
			if int(a.get("area", 0)) >= 1:
				tiles.append_array(HexGrid.neighbors(a.tile))
		valid.append(a)
		var any := false
		for t in tiles:
			var target: Variant = at.get(t)
			if target == null:
				continue
			any = true
			var amount := maxi(min_damage, int(a.damage) - int(reduction.get(target, 0)))
			new_hp[target] = int(new_hp.get(target, hp.get(target, 0))) - amount
			hits.append({ "attacker": a.attacker, "tile": t, "target": target, "amount": amount })
			if tiles.size() == 1:
				victims[valid.size() - 1] = target
		if not any:
			hits.append({ "attacker": a.attacker, "tile": tiles[0], "target": null, "amount": 0 })
	var killed: Array = []
	for key in new_hp:
		if new_hp[key] <= 0:
			killed.append(key)
	killed.sort_custom(func(x: Variant, y: Variant) -> bool:
		return CollisionResolver._hex_before(positions[x], positions[y]))
	var order := range(valid.size())
	order.sort_custom(func(x: int, y: int) -> bool:
		return CollisionResolver._hex_before(valid[x].origin, valid[y].origin))
	var pushes: Array = []
	for i: int in order:
		var a: Dictionary = valid[i]
		var target: Variant = victims.get(i)
		if not a.get("push", false) or target == null or target in killed:
			continue
		var dir := CollisionResolver.direction_index(positions[a.attacker], positions[target])
		if dir >= 0:
			pushes.append([target, dir])
	return { "hits": hits, "hp": new_hp, "killed": killed, "pushes": pushes }
