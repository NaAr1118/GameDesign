class_name EnemyAI
extends RefCounted
## 적 행동 결정 (예고형) — 페이즈 시작 시, 충전 중이 아닌 적마다 명령 1개 또는 대기. 결정적 (난수 없음).
## 남은 페이즈에 들어가지 않는 충전 기술은 후보에서 뺀다 (I-010).
## ① 공격: 공격 기술 사거리 안에 아군이 있으면 — 대상 아군: 가까운 → HP 낮은 → (행, 열),
##    기술: 그 아군에게 닿는 것 중 피해 큰 → 슬롯 순. 오브젝트 지정형은 그 아군 캐릭터, 타일 지정형은 그 아군의 칸.
##    범위형은 범위에 자신·다른 적이 들어가는 중심이면 쓰지 않음
## ② 이동: 인접 칸 중 가장 가까운 아군까지의 거리가 가장 짧아지는 칸 (현재보다 가까워져야 함).
##    제외: 맵 밖, 적이 서 있는 칸, 다른 적이 이미 고른 칸. 동률은 (행, 열) 순. 아군 칸은 허용(돌진)
## ③ 대기
## 무력화된(I-007) 적은 계획 없음, 무력화된 아군은 대상·'가장 가까운 아군'에서 제외. 파괴된 장비의 행동은 후보에서 제외
## 결정 순서: 적이 선 칸 (행, 열) 순. 기획: design/systems/enemy_ai.md


## remaining: 남은 페이즈 수 (이번 페이즈 포함), busy: 충전 중이라 새로 정하지 않는 적 (키).
## 반환: 적 → Order (대기면 null). 무력화되지 않고 busy 가 아닌 모든 적이 키로 들어감.
static func decide(map: HexMap, remaining: int = TurnManager.PHASES_PER_TURN, busy: Dictionary = {}) -> Dictionary:
	var players: Array[Character] = []
	var enemies: Array[Character] = []
	var all_enemies: Array[Character] = []
	for ch in map.get_characters():
		if ch.team == Character.Team.PLAYER:
			if not ch.is_incapacitated():
				players.append(ch)
		else:
			all_enemies.append(ch)
			if not ch.is_incapacitated() and not busy.has(ch):
				enemies.append(ch)
	enemies.sort_custom(func(a: Character, b: Character) -> bool:
		return CollisionResolver._hex_before(a.tile, b.tile))
	var enemy_tiles := {}  # 무력화된 적 칸도 포함 (이동 후보·범위 회피)
	for e in all_enemies:
		enemy_tiles[e.tile] = true
	var taken := {}
	var plans := {}
	for e in enemies:
		var order := _attack_order(e, players, enemy_tiles, remaining)
		if order == null:
			order = _move_order(map, e, players, enemy_tiles, taken)
			if order:
				taken[order.target] = true
		plans[e] = order
	return plans


static func _attack_order(e: Character, players: Array[Character], enemy_tiles: Dictionary,
		remaining: int = TurnManager.PHASES_PER_TURN) -> Order:
	var sorted := players.duplicate()
	sorted.sort_custom(func(a: Character, b: Character) -> bool:
		var da := HexGrid.distance(e.tile, a.tile)
		var db := HexGrid.distance(e.tile, b.tile)
		if da != db:
			return da < db
		if a.hp != b.hp:
			return a.hp < b.hp
		return CollisionResolver._hex_before(a.tile, b.tile))
	for p: Character in sorted:
		var best: AttackAction = null
		for a in e.usable_actions():  # 슬롯 순 → 같은 피해면 앞 슬롯 유지
			if a is AttackAction:
				var atk := a as AttackAction
				if atk.charge_steps > remaining:
					continue  # 턴 안에 끝나지 않음
				if not atk.in_range(e.tile, p.tile) or (best != null and atk.damage <= best.damage):
					continue
				if atk.area > 0 and atk.area_tiles(p.tile).any(func(t: Vector2i) -> bool: return enemy_tiles.has(t)):
					continue  # 범위에 자신·다른 적
				best = atk
		if best:
			return Order.new(e, best, p.tile, p if best.is_object() else null)
	return null


static func _move_order(map: HexMap, e: Character, players: Array[Character], enemy_tiles: Dictionary,
		taken: Dictionary) -> Order:
	var move := e.get_action("move")
	if move == null or not e.can_use_action(move) or players.is_empty():
		return null
	var current := _nearest(e.tile, players)
	var best := Vector2i.ZERO
	var best_d := current
	for hex in HexGrid.neighbors(e.tile):
		if not map.has_tile(hex) or enemy_tiles.has(hex) or taken.has(hex):
			continue
		var d := _nearest(hex, players)
		if d < best_d or (d == best_d and d < current and CollisionResolver._hex_before(hex, best)):
			best = hex
			best_d = d
	if best_d >= current:
		return null  # 다가갈 수 없음 → 대기
	return Order.new(e, move, best)


static func _nearest(hex: Vector2i, players: Array[Character]) -> int:
	var m := 1 << 30
	for p in players:
		m = mini(m, HexGrid.distance(hex, p.tile))
	return m
