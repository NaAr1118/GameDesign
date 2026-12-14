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
## 구조물(I-013)은 '가장 가까운 아군'이 아니고, 구조물이 선 칸은 이동·도약 목적지 후보에서 뺀다.
## 아군 구조물(요격기, I-015)은 캐릭터 다음 순위의 공격 대상 — 사거리 안에 아군 캐릭터가 없으면 공격,
## 와해꾼의 도약 착지도 아군 캐릭터 칸이 없으면 아군 구조물 칸. 중립 구조물(암초)은 무시
## 위 ①②③ 은 청소부(기본) 규칙. 역할별 규칙 (I-012):
##   와해꾼: ① 공격(사거리 1 절단) ② 도약으로 아군 칸에 착지 — 충돌력 낮은 → 가까운 → (행, 열)
##           ③ 가장 가까운 아군까지 거리를 가장 많이 줄이는 도약 칸 (빈 칸 우선) ④ 대기
##   수선인: ① 사거리 안 손상된 동료 수복 ② 손상된 동료에게 한 칸 ③ 가장 가까운 동료 곁으로 (인접하면 대기). 공격 안 함
##   거대 게 (강체형, I-017 2부): ① 범위에 아군이 가장 많이 드는 칸에 집게 내려찍기 ② 집게가 가장 가까운 아군에
##           다가가는 게걸음 (중심·방향) ③ 대기 — _rigid_order
## 결정 순서: 적이 선 칸 (행, 열) 순. 기획: design/systems/enemy_ai.md


## remaining: 남은 페이즈 수 (이번 페이즈 포함), busy: 충전 중이라 새로 정하지 않는 적 (키).
## 반환: 적 → Order (대기면 null). 무력화되지 않고 busy 가 아닌 모든 적이 키로 들어감.
static func decide(map: HexMap, remaining: int = TurnManager.PHASES_PER_TURN, busy: Dictionary = {}) -> Dictionary:
	var players: Array[Character] = []
	var enemies: Array[Character] = []
	var all_enemies: Array[Character] = []
	var structure_tiles := {}
	var player_structures: Array[Character] = []
	for ch in map.get_characters():
		if ch.is_structure():
			structure_tiles[ch.tile] = true
			if ch.team == Character.Team.PLAYER:
				player_structures.append(ch)
		elif ch.team == Character.Team.PLAYER:
			if not ch.is_incapacitated():
				players.append(ch)
		else:
			all_enemies.append(ch)
			if not ch.is_incapacitated() and not busy.has(ch) and ch.giant_head() == ch:
				enemies.append(ch)  # 거대 생명체(I-017)는 머리만 결정 (몸통·꼬리 칸은 적 칸으로만)
	enemies.sort_custom(func(a: Character, b: Character) -> bool:
		return CollisionResolver._hex_before(a.tile, b.tile))
	var enemy_tiles := {}  # 무력화된 적 칸도 포함 (이동 후보·범위 회피)
	for e in all_enemies:
		enemy_tiles[e.tile] = true
	var blocked := enemy_tiles.duplicate()  # 이동·도약 목적지에서 뺄 칸: 적 + 구조물 (I-013)
	blocked.merge(structure_tiles)
	var taken := {}
	var plans := {}
	for e in enemies:
		var order: Order = null
		if e is GiantPart and (e as GiantPart).is_rigid():
			plans[e] = _rigid_order(map, e, players, enemy_tiles, blocked, taken, remaining)
			continue
		if e is GiantPart:
			plans[e] = _giant_order(map, e, players, blocked, taken, remaining)
			if plans[e] and (plans[e] as Order).action is MoveAction:
				taken[(plans[e] as Order).target] = true
			continue
		match e.role:
			"disruptor":
				order = _attack_order(e, players, enemy_tiles, remaining)
				if order == null:
					order = _attack_order(e, player_structures, enemy_tiles, remaining)
				if order == null:
					order = _leap_order(map, e, players, blocked, taken, player_structures)
			"mender":
				order = _mender_order(map, e, all_enemies, players, blocked, taken)
			_:
				order = _attack_order(e, players, enemy_tiles, remaining)
				if order == null:
					order = _attack_order(e, player_structures, enemy_tiles, remaining)
				if order == null:
					order = _move_order(map, e, players, blocked, taken)
		if order and order.action is MoveAction:
			taken[order.target] = true
		plans[e] = order
	return plans


## 와해꾼 ②③: 도약 (I-012). 아군 칸에 착지할 수 있으면 충돌력 낮은 → 가까운 → (행, 열) 아군의 칸.
## 아니면 가장 가까운 아군까지 거리가 가장 짧아지는 칸 (현재보다 가까워져야 함, 빈 칸 우선, 동률은 (행, 열)).
static func _leap_order(map: HexMap, e: Character, players: Array[Character], enemy_tiles: Dictionary,
		taken: Dictionary, structures: Array[Character] = []) -> Order:
	var leap := e.get_action("leap")
	if leap == null or not e.can_use_action(leap) or (players.is_empty() and structures.is_empty()):
		return null
	var tiles := leap.get_target_tiles(map, e)
	var victims: Array[Character] = []
	for group: Array[Character] in [players, structures]:  # 아군 캐릭터 칸 우선, 없으면 아군 구조물 칸 (I-015)
		for p in group:
			if p.tile in tiles and not taken.has(p.tile):
				victims.append(p)
		if not victims.is_empty():
			break
	if not victims.is_empty():
		victims.sort_custom(func(a: Character, b: Character) -> bool:
			if a.collision_power != b.collision_power:
				return a.collision_power < b.collision_power
			var da := HexGrid.distance(e.tile, a.tile)
			var db := HexGrid.distance(e.tile, b.tile)
			if da != db:
				return da < db
			return CollisionResolver._hex_before(a.tile, b.tile))
		return Order.new(e, leap, victims[0].tile)
	var player_tiles := {}
	for p in players:
		player_tiles[p.tile] = true
	var current := _nearest(e.tile, players)
	var best: Variant = null
	var best_key := []
	for hex in tiles:
		if enemy_tiles.has(hex) or taken.has(hex):
			continue
		var d := _nearest(hex, players)
		if d >= current:
			continue
		var key := [d, 1 if player_tiles.has(hex) else 0]
		if best == null or key < best_key or (key == best_key and CollisionResolver._hex_before(hex, best)):
			best = hex
			best_key = key
	return Order.new(e, leap, best) if best != null else null


## 수선인 (I-012): 손상된 동료(같은 편, 자신·무력화 포함) 수복 → 다가가기 → 동료 곁으로. 아군을 공격하지 않는다.
static func _mender_order(map: HexMap, e: Character, allies: Array[Character], players: Array[Character],
		enemy_tiles: Dictionary, taken: Dictionary) -> Order:
	var mend: RepairAction = null
	for a in e.usable_actions():
		if a is RepairAction:
			mend = a
			break
	var damaged: Array[Character] = []
	for c in allies:
		if c.equipment.any(func(q: Equipment) -> bool: return q.durability < q.max_durability):
			damaged.append(c)
	damaged.sort_custom(func(a: Character, b: Character) -> bool: return _mend_before(e, a, b))
	if mend:
		for c in damaged:
			if mend.in_range(e, e.tile, c, c.tile):
				var order := Order.new(e, mend, c.tile, c)
				order.slot = mend_slot(c)
				return order
	if not damaged.is_empty():
		return _step_toward(map, e, damaged[0].tile, enemy_tiles, taken, players)
	var others := allies.filter(func(c: Character) -> bool: return c != e)
	if others.is_empty():
		return null
	others.sort_custom(func(a: Character, b: Character) -> bool:
		var da := HexGrid.distance(e.tile, a.tile)
		var db := HexGrid.distance(e.tile, b.tile)
		return da < db if da != db else CollisionResolver._hex_before(a.tile, b.tile))
	if HexGrid.distance(e.tile, others[0].tile) <= 1:
		return null  # 이미 곁에 있음 → 대기
	return _step_toward(map, e, others[0].tile, enemy_tiles, taken, players)


## 수복 대상 우선순위: 무력화 → 파괴된 장비가 있는 → 잃은 체력 큰 → 가까운 → (행, 열).
static func _mend_before(e: Character, a: Character, b: Character) -> bool:
	if a.is_incapacitated() != b.is_incapacitated():
		return a.is_incapacitated()
	var ba := a.equipment.any(func(q: Equipment) -> bool: return q.is_broken())
	var bb := b.equipment.any(func(q: Equipment) -> bool: return q.is_broken())
	if ba != bb:
		return ba
	var la := a.max_hp - a.hp
	var lb := b.max_hp - b.hp
	if la != lb:
		return la > lb
	var da := HexGrid.distance(e.tile, a.tile)
	var db := HexGrid.distance(e.tile, b.tile)
	if da != db:
		return da < db
	return CollisionResolver._hex_before(a.tile, b.tile)


## 수복할 장비 슬롯: 파괴된 행동 장비 → 파괴된 장비 → 잃은 체력 큰 장비 → 슬롯 순.
static func mend_slot(c: Character) -> int:
	var best := -1
	var best_key := []
	for i in c.equipment.size():
		var q := c.equipment[i]
		var lost := q.max_durability - q.durability
		if lost <= 0:
			continue
		var key := [0 if q.is_broken() and q.kind == Equipment.Kind.ACTION else 1, 0 if q.is_broken() else 1, -lost]
		if best < 0 or key < best_key:
			best = i
			best_key = key
	return best


## 목표 칸 쪽으로 한 칸 (가까워지는 인접 칸, 아군·적이 선 칸과 다른 적이 고른 칸 제외, 동률은 (행, 열)). 없으면 대기.
static func _step_toward(map: HexMap, e: Character, goal: Vector2i, enemy_tiles: Dictionary, taken: Dictionary,
		players: Array[Character]) -> Order:
	var move := e.get_action("move")
	if move == null or not e.can_use_action(move):
		return null
	var player_tiles := {}
	for p in players:
		player_tiles[p.tile] = true
	var current := HexGrid.distance(e.tile, goal)
	var best: Variant = null
	var best_d := current
	for hex in HexGrid.neighbors(e.tile):
		if not map.has_tile(hex) or enemy_tiles.has(hex) or taken.has(hex) or player_tiles.has(hex):
			continue
		var d := HexGrid.distance(hex, goal)
		if d < best_d or (d == best_d and best != null and CollisionResolver._hex_before(hex, best)):
			best = hex
			best_d = d
	return Order.new(e, move, best) if best != null else null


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


## 거대 생명체 (I-017, 심해 장어): ① 머리 앞쪽 3칸에 아군 캐릭터 → 물기 (HP 낮은 → (행, 열))
## ② 헤엄: 이동 가능 칸 중 가장 가까운 아군까지 거리 최소 → (행, 열) (가까워지지 않아도 됨). 적·구조물 칸, 다른 적이 고른 칸 제외
## ③ 대기
static func _giant_order(map: HexMap, head: GiantPart, players: Array[Character], blocked: Dictionary,
		taken: Dictionary, remaining: int) -> Order:
	var front := head.front_tiles(map)
	var targets := players.filter(func(p: Character) -> bool: return p.tile in front)
	targets.sort_custom(func(a: Character, b: Character) -> bool:
		if a.hp != b.hp:
			return a.hp < b.hp
		return CollisionResolver._hex_before(a.tile, b.tile))
	if not targets.is_empty():
		for a in head.usable_actions():
			if a is AttackAction and a.charge_steps <= remaining:
				var t: Character = targets[0]
				return Order.new(head, a, t.tile, t if (a as AttackAction).is_object() else null)
	if head.swim == null or not head.can_use_action(head.swim) or players.is_empty():
		return null
	var best: Variant = null
	var best_d := 1 << 30
	for hex in head.swim_tiles(map):
		if blocked.has(hex) or taken.has(hex):
			continue
		var d := _nearest(hex, players)
		if best == null or d < best_d or (d == best_d and CollisionResolver._hex_before(hex, best)):
			best = hex
			best_d = d
	return Order.new(head, head.swim, best) if best != null else null


## 거대 게 (강체형, I-017 2부):
## ① 집게 내려찍기 (충전이 남은 페이즈에 들어가고 집게가 살아 있음): 가장 가까운 집게 칸에서 거리 1~2 인 맵 안 칸 중
##    범위 7칸에 아군 캐릭터(무력화·구조물 제외)가 가장 많이 드는 칸. 범위에 다른 적(자기 몸 제외)이 들면 제외.
##    동률 → 범위 안 아군의 최저 HP 가 낮은 → (행, 열). 아군이 하나라도 들어야 함
## ② 게걸음 (충전 3 이 남은 페이즈에 들어가고 다리가 살아 있음): 가장 가까운 아군(지금 중심에서) 을 정하고,
##    갈 수 있는 (중심, 방향) 중 모양이 다른 적 칸·구조물 칸·다른 적이 고른 칸과 겹치지 않는 것.
##    점수: 그 아군과 가장 가까운 집게 칸의 거리 → 앞 칸(집게 사이)과 그 아군의 거리 → 중심 (행, 열) → 방향
## ③ 대기
static func _rigid_order(map: HexMap, core: GiantPart, players: Array[Character], enemy_tiles: Dictionary,
		blocked: Dictionary, taken: Dictionary, remaining: int) -> Order:
	var mine := {}
	for c in core.cells():
		mine[c.tile] = true
	var slam: AttackAction = null
	var step: RigidStepAction = null
	for a in core.actions:
		if not core.can_use_action(a):
			continue
		if a is AttackAction and a.charge_steps <= remaining:
			slam = a
		elif a is RigidStepAction and a.charge_steps <= remaining:
			step = a
	if slam != null and not players.is_empty():
		var claws := core.action_cells(slam)
		var best: Variant = null
		var best_key := []
		for t in map.get_tiles():
			var d := 1 << 30
			for c in claws:
				d = mini(d, HexGrid.distance(c.tile, t))
			if d < slam.min_range or d > slam.max_range:
				continue
			var area := slam.area_tiles(t)
			if area.any(func(h: Vector2i) -> bool: return enemy_tiles.has(h) and not mine.has(h)):
				continue  # 범위에 다른 적
			var hit := players.filter(func(p: Character) -> bool: return p.tile in area)
			if hit.is_empty():
				continue
			var low := 1 << 30
			for p: Character in hit:
				low = mini(low, p.hp)
			var key := [-hit.size(), low]
			if best == null or key < best_key or (key == best_key and CollisionResolver._hex_before(t, best)):
				best = t
				best_key = key
		if best != null:
			return Order.new(core, slam, best)
	if step == null or players.is_empty():
		return null
	var target: Character = null
	for p in players:
		var dp := HexGrid.distance(core.tile, p.tile)
		if target == null or dp < HexGrid.distance(core.tile, target.tile) \
				or (dp == HexGrid.distance(core.tile, target.tile) and CollisionResolver._hex_before(p.tile, target.tile)):
			target = p
	var claw_rels: Array[int] = []
	for c in core.cells():
		if c.part_name == "집게":
			claw_rels.append(c.shape_rel)
	var best_tf: Array = []
	var best_score := []
	for tf: Array in step.targets(map, core):
		var cells := core.shape_cells(tf[0], tf[1])
		var ok := true
		for t: Vector2i in cells.values():
			if (blocked.has(t) and not mine.has(t)) or taken.has(t):
				ok = false
				break
		if not ok:
			continue
		var dc := 1 << 30
		for rel in claw_rels:
			dc = mini(dc, HexGrid.distance(tf[0] + HexGrid.DIRECTIONS[posmod(tf[1] + rel, 6)], target.tile))
		var front: Vector2i = tf[0] + HexGrid.DIRECTIONS[tf[1]]
		var off := HexGrid.axial_to_offset(tf[0])
		var score := [dc, HexGrid.distance(front, target.tile), off.y, off.x, tf[1]]
		if best_tf.is_empty() or score < best_score:
			best_tf = tf
			best_score = score
	if best_tf.is_empty():
		return null
	var order := Order.new(core, step, best_tf[0])
	order.facing = best_tf[1]
	for t: Vector2i in core.shape_cells(best_tf[0], best_tf[1]).values():
		taken[t] = true
	return order


static func _nearest(hex: Vector2i, players: Array[Character]) -> int:
	var m := 1 << 30
	for p in players:
		m = mini(m, HexGrid.distance(hex, p.tile))
	return m
