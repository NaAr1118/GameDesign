class_name CollisionResolver
extends RefCounted
## 캐릭터 충돌(겹침 해소) 계산 — 순수 함수(난수는 인자로 받음). 화면·노드를 건드리지 않는다.
##
## 입력: 시작 위치, 이동 명령 대상, 기본 충돌력, 맵 타일 집합
## 출력: 최종 위치, 제거 목록, 연출 이벤트 목록 (CollisionPlayer 가 재생)
##
## 1단계 이동: 모든 이동이 동시에 끝까지 진행 (막힘 없음 → 자리 교환·회전 이동은 겹치지 않음)
## 2단계 겹침 해소: 2명 이상인 칸을 offset (행, 열) 순으로 하나씩 해소. 칸 하나 = 연쇄 하나.
## 기획: design/systems/collision.md

## 이동 명령으로 도착한 칸에 있는 동안 받는 충돌력 보너스
const ARRIVAL_BONUS := 2
## 연쇄 하나 안에서 이 횟수만큼 충돌하면 필드에서 제거
const REMOVE_HITS := 5
## 방향 회전 (밀림 방향 기준): HexGrid.DIRECTIONS 는 화면 기준 반시계 방향 순서이므로 -1 이 시계 방향(오른쪽).
## 2차 시도 후보: 오른쪽 앞(시계 60°), 왼쪽 앞(반시계 60°) — 이 중 랜덤
const SIDE_TURNS: Array[int] = [-1, 1]
## 3차 이상 빈 칸 탐색: 원래 방향에 가까운 순. 같은 묶음 안의 두 칸은 랜덤 순서
const NEAR_GROUPS: Array = [[0], [-1, 1], [-2, 2], [3]]

var _tiles: Dictionary
var _rng: RandomNumberGenerator
var _start: Dictionary   # key → Vector2i
var _base: Dictionary    # key → int
var _pos: Dictionary     # key → Vector2i (제거되면 빠짐)
var _occ: Dictionary     # Vector2i → Array[key]
var _arrived: Dictionary # key → 도착 칸 (이동 명령으로 도착했고 아직 밀리지 않음)
var _hits: Dictionary    # key → 이번 연쇄의 충돌 횟수
var _removed: Array = []
var _events: Array = []
var _hit_log: Array = []  # 연쇄별 마지막 충돌 횟수
var _chain := 0
var _fixed: Dictionary = {}  # key → true: 고정 — 충돌력은 보통 비교, 져서 밀려나야 하면 제거 (I-013, I-017 새 고정 규칙)
var _fixed_hp: Dictionary = {}  # 고정 key → 남은 체력 (제거시킨 승자가 받는 피해)
var _crash: Dictionary = {}  # key → 충돌 1회마다 상대에게 주는 피해 (I-013)
var _crash_log: Array = []   # [{ target, source, amount, chain }]
var _front: Dictionary = {}  # 사슬 (I-017 거대 생명체): 뒤 부위 key → 앞 부위 key
var _rear: Dictionary = {}   # 앞 부위 key → 뒤 부위 key
var _depth := 0              # 사슬 처리 재귀 깊이 (무한 반복 방지)
var _rigid: Dictionary = {}  # 강체 (I-017 2부): 칸 key → 생명체 id (모양 전체가 함께 밀림)
var _entry: Dictionary = {}  # 강체 칸 key → 이번 이동의 진입 방향 (게걸음)
var _rigid_pushed: Dictionary = {}  # 이번 연쇄에서 이미 밀린 강체 생명체 id → true (두 번째부터 버팀)
var _bash_wins: Array = []   # 새 밀치기에서 이긴 [공격자, 대상]
var _pre_arrived: Dictionary = {}  # 이번 페이즈에 먼저 도착해 그 칸에 있는 key → 칸 (I-019, 도착 보너스 유지)
## 사슬 처리 재귀 한도 (넘으면 그 자리에서 멈춤)
const CHAIN_DEPTH_LIMIT := 40


## start: key → 시작 칸, targets: key → 이동 대상 칸 (명령 있는 캐릭터만),
## power: key → 기본 충돌력, tiles: 맵 타일 집합 (Vector2i → 아무 값).
## key 는 아무 값이나 가능 (게임에서는 Character, 테스트에서는 문자열).
## 반환: { "positions": {key: Vector2i}, "removed": [key], "events": [Dictionary],
##        "hits": [연쇄별 {key: 충돌 횟수}] (연쇄가 끝났을 때의 횟수, 테스트·디버그용),
##        "arrived": {key: 칸} (끝났을 때 아직 도착 칸에 있어 보너스를 받는 캐릭터) }
## 이벤트 (모두 "chain" 포함):
##   overlap {tile, chars}         겹친 칸의 전원 충돌 (①)
##   clash   {char, other, from, to} X 가 Y 를 이김 (곧이어 slide)
##   bump    {char, other, from, to, wall} 막힘 (I-002 부터 벽 충돌은 없음 → wall 은 항상 false)
##   slide   {char, from, to}       1칸 밀려 이동
##   remove  {char}                 충돌 5회 → 제거
##   crumble {char, by}             고정 오브젝트가 져서 밀려나야 함 → 제거 (I-017 새 고정 규칙, by = 승자 또는 null)
##   bash    {char, other, from, to, win} 새 밀치기 (resolve_pushes): 공격자가 대상 칸에 들어가 충돌 후 제자리로
## rng: 밀림 방향의 랜덤 선택용. 없으면 매번 새로 섞은 난수 (테스트는 시드를 고정해 넘긴다).
## effects (I-013 오브젝트 지속 효과): { "fixed": {key: true}, "crash": {key: 피해}, "fixed_hp": {key: 남은 체력} }
##   고정 — 충돌력은 보통 비교 (I-017 새 고정 규칙). 이기면 그 자리, 져서 밀려나야 하면 밀리지 않고 **제거**되고
##          이긴 쪽이 남은 체력만큼 피해 (crash 기록에 crumble: true, 그 충돌의 보통 충돌 피해는 없음). 충돌 횟수로 제거되지 않음
##   충돌 피해 — 충돌 1회마다 상대에게 피해. 결과의 "crash": [{ target, source, amount, chain }] (적용은 공격 판정 때)
## effects.chain (I-017 거대 생명체, 사슬형): { 뒤 부위 key: 앞 부위 key }. 같은 생명체 부위끼리는 충돌하지 않고
##   ① 휘어지는 밀림 (앞 부위 이웃 칸 중 밀림 방향에 가까운 칸) ② 따라오기 (앞 부위가 떠난 칸으로) ③ 양보 (앞 부위가 들어오면 비켜남).
##   사슬 부위는 충돌 횟수로 제거되지 않는다. 기획: design/systems/giant.md
## effects.rigid (I-017 2부, 강체형): { 칸 key: 생명체 id }, effects.entry_dir: { 칸 key: 진입 방향 }.
##   지면 모양 전체가 같은 방향으로 1칸 (맵 밖이면 양옆 앞, 안 되면 버팀). 한 연쇄에 한 번만 밀리고 그다음은 버팀
##   (그 칸의 상대가 대신 반대 방향으로 밀림). 새 칸의 상대와는 충돌 1회 후 상대가 밀림
## effects.arrived (I-019 처리 순서): { key: 칸 } — 이번 페이즈 앞 차례에 이동으로 도착해 아직 그 칸에 있는 key.
##   이번 계산에서 움직이지 않으면 시작부터 도착 상태 (+2). 진입 방향은 effects.entry_dir 로 함께 넘긴다
static func resolve(start: Dictionary, targets: Dictionary, power: Dictionary, tiles: Dictionary,
		rng: RandomNumberGenerator = null, effects: Dictionary = {}) -> Dictionary:
	var r := CollisionResolver.new()
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	r._rng = rng
	r._set_effects(effects)
	return r._resolve(start, targets, power, tiles)


## 새 밀치기 (I-017): 겹침 없는 배치에서 pushes 를 순서대로, 하나당 연쇄 하나.
## 공격자가 대상 칸에 들어가 **충돌 1회** (양쪽 충돌 횟수 1, 충돌 피해) → 공격자는 언제나 제자리.
## 비교: 공격자 기본 충돌력 + ARRIVAL_BONUS vs 대상 충돌력 (동점이면 대상 승).
## 이기면 대상이 방향대로 밀림 (사슬·강체 규칙, 고정이면 제거 + 공격자가 남은 체력 피해) → 결과 "bash_wins": [[공격자, 대상]].
## positions: key → 칸, arrived: key → 이동 명령으로 도착한 칸 (그 칸에 있으면 충돌력 보너스),
## pushes: [[대상 key, 방향 인덱스, 공격자 key]]. 대상·공격자가 없으면 건너뜀. 반환 형식은 resolve 와 같음 (+ bash_wins).
static func resolve_pushes(positions: Dictionary, arrived: Dictionary, pushes: Array, power: Dictionary,
		tiles: Dictionary, rng: RandomNumberGenerator = null, effects: Dictionary = {}) -> Dictionary:
	var r := CollisionResolver.new()
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	r._rng = rng
	r._set_effects(effects)
	r._tiles = tiles
	r._start = positions
	r._base = power
	for key in positions:
		r._pos[key] = positions[key]
		r._add(key, positions[key])
		if arrived.has(key) and arrived[key] == positions[key]:
			r._arrived[key] = arrived[key]
	for p: Array in pushes:
		var key: Variant = p[0]
		var attacker: Variant = p[2] if p.size() > 2 else null
		if not r._pos.has(key) or attacker == null or not r._pos.has(attacker):
			continue
		r._chain += 1
		r._hits.clear()
		r._rigid_pushed.clear()
		r._bash(attacker, key, int(p[1]))
		r._hit_log.append(r._hits.duplicate())
	return r._result()


## 돌진 (I-018): mover 가 path 의 칸을 차례로 (방향 dir). 칸마다 상대가 있으면 충돌 1회 —
## 돌진자 기본 충돌력 + bonus > 상대 충돌력 (고정 포함, 동점은 상대 승) 이면 승리.
##   이김 (마지막 칸이 아님): 상대는 그 자리, 돌파 피해 (effects.breach) 기록, 돌진자는 그 칸을 지나 계속
##   이김 (마지막 칸): 돌진자가 들어가고 상대가 dir 로 밀림 (고정이면 제거, 강체·사슬 규칙 그대로) + 돌파 피해
##   짐: 돌진 종료 — 돌진자가 그 칸에 들어간 것으로 보고 반대 방향으로 밀림 (밀림 절차)
## 결과 형식은 resolve 와 같음 (crash 에 돌파 피해 { target, source, amount, breach: true }). 끝까지 가면 마지막 칸 '도착'.
static func resolve_dash(start: Dictionary, mover: Variant, path: Array, dir: int, power: Dictionary, tiles: Dictionary,
		rng: RandomNumberGenerator = null, effects: Dictionary = {}, bonus: int = 3) -> Dictionary:
	var r := CollisionResolver.new()
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	r._rng = rng
	r._set_effects(effects)
	r._tiles = tiles
	r._start = start
	r._base = power
	for key in start:
		r._pos[key] = start[key]
		r._add(key, start[key])
		if r._pre_arrived.get(key) == start[key] and key != mover:
			r._arrived[key] = start[key]
	r._chain = 1
	var breach := int(effects.get("breach", 0))
	var from: Vector2i = r._pos[mover]
	for i in path.size():
		var c: Vector2i = path[i]
		var last := i == path.size() - 1
		var others := r._others_at(c, mover)
		if others.is_empty():
			r._move(mover, c)
			r._emit({ "type": "slide", "char": mover, "from": from, "to": c })
			from = c
			continue
		var o: Variant = others[0]
		r._hit(mover)
		r._hit(o)
		var win := int(power[mover]) + bonus > r._power(o)
		if win:
			r._emit({ "type": "clash", "char": mover, "other": o, "from": from, "to": c })
			if not (last and r._fixed.has(o)):
				r._crash_hit(mover, o)
			if breach > 0:
				r._crash_log.append({ "target": o, "source": mover, "amount": breach, "chain": r._chain, "breach": true })
			r._move(mover, c)
			r._emit({ "type": "slide", "char": mover, "from": from, "to": c })
			from = c
			if last:
				r._arrived.erase(o)
				if r._fixed.has(o):
					r._crumble(o, mover)
				else:
					r._push(o, dir)
		else:
			r._emit({ "type": "bump", "char": mover, "other": o, "from": from, "to": c, "wall": false })
			r._crash_hit(mover, o)
			r._crash_hit(o, mover)
			r._move(mover, c)
			r._push(mover, posmod(dir + 3, 6))
			break
	if r._pos.has(mover) and not path.is_empty() and r._pos[mover] == path[path.size() - 1]:
		r._arrived[mover] = r._pos[mover]
	r._hit_log.append(r._hits.duplicate())
	return r._result()


## 명령 접수 상태의 충돌 예상 칸 (`!` 마커). 반환: 칸 → 그 칸에 모일 예상 인원.
## ① 같은 칸으로 향하는 이동이 2개 이상, ② 대상 칸에 명령 없는 캐릭터가 있음.
## 명령이 있는(떠날 예정인) 캐릭터의 칸은 세지 않는다 → 자리 교환은 표시 안 함.
static func predict_overlaps(start: Dictionary, targets: Dictionary) -> Dictionary:
	var arrivals := {}
	for key in targets:
		var t: Vector2i = targets[key]
		arrivals[t] = arrivals.get(t, 0) + 1
	var staying := {}
	for key in start:
		if not targets.has(key):
			staying[start[key]] = true
	var result := {}
	for t: Vector2i in arrivals:
		var n: int = arrivals[t] + (1 if staying.has(t) else 0)
		if n >= 2:
			result[t] = n
	return result


## 두 인접 칸 사이 방향 인덱스 (HexGrid.DIRECTIONS). 인접하지 않으면 -1.
static func direction_index(from: Vector2i, to: Vector2i) -> int:
	return HexGrid.DIRECTIONS.find(to - from)


## 진입 방향 (I-012 도약): 인접하면 정확한 방향, 멀면(거리 2 도약) 화면상 각도가 가장 가까운 방향
## (정확히 두 방향 사이면 앞 인덱스). 같은 칸이면 -1.
static func approx_direction(from: Vector2i, to: Vector2i) -> int:
	var exact := direction_index(from, to)
	if exact >= 0 or from == to:
		return exact
	var v := HexGrid.axial_to_pixel(to - from, 1.0).normalized()
	var best := -1
	var best_dot := -INF
	for i in HexGrid.DIRECTIONS.size():
		var dot := v.dot(HexGrid.axial_to_pixel(HexGrid.DIRECTIONS[i], 1.0).normalized())
		if dot > best_dot + 0.0001:
			best_dot = dot
			best = i
	return best


# --- 내부 ---------------------------------------------------------------

func _set_effects(effects: Dictionary) -> void:
	_fixed = effects.get("fixed", {})
	_crash = effects.get("crash", {})
	_fixed_hp = effects.get("fixed_hp", {})
	_pre_arrived = effects.get("arrived", {})
	_rigid = effects.get("rigid", {})
	_entry = effects.get("entry_dir", {})
	_front = effects.get("chain", {})
	_rear = {}
	for r in _front:
		_rear[_front[r]] = r


func _resolve(start: Dictionary, targets: Dictionary, power: Dictionary, tiles: Dictionary) -> Dictionary:
	_tiles = tiles
	_start = start
	_base = power
	# 1단계: 모든 이동이 끝까지 진행
	for key in start:
		var hex: Vector2i = start[key]
		if targets.has(key) and targets[key] != hex:
			hex = targets[key]
			_arrived[key] = hex
		elif _pre_arrived.get(key) == hex:
			_arrived[key] = hex  # 앞 차례에 도착해 아직 그 칸 (I-019)
		_pos[key] = hex
		_add(key, hex)
	# 2단계: 겹친 칸을 (행, 열) 순으로 해소
	var stacked: Array = []
	for hex: Vector2i in _occ:
		if _occ[hex].size() >= 2:
			stacked.append(hex)
	stacked.sort_custom(_hex_before)
	for hex: Vector2i in stacked:
		if _occ.has(hex) and _occ[hex].size() >= 2:
			_resolve_tile(hex)
			_hit_log.append(_hits.duplicate())
	return _result()


func _result() -> Dictionary:
	var arrived := {}
	for key in _arrived:
		if _is_arrival(key):
			arrived[key] = _arrived[key]
	return { "positions": _pos.duplicate(), "removed": _removed.duplicate(), "events": _events.duplicate(),
			"hits": _hit_log.duplicate(), "arrived": arrived, "crash": _crash_log.duplicate(),
			"bash_wins": _bash_wins.duplicate() }


func _resolve_tile(tile: Vector2i) -> void:
	_chain += 1
	_hits.clear()
	_rigid_pushed.clear()
	var group: Array = _occ[tile].duplicate()
	# 사슬 (I-017): 앞 부위가 같은 칸에 있는 뒤 부위는 충돌에서 빠지고, 해소 뒤 양보한다
	var yielders: Array = group.filter(func(k: Variant) -> bool:
		return group.any(func(o: Variant) -> bool: return o != k and _ahead(o, k)))
	group = group.filter(func(k: Variant) -> bool: return not k in yielders)
	if group.size() >= 2:
		_resolve_group(tile, group)
	yielders.sort_custom(func(a: Variant, b: Variant) -> bool: return _ahead(a, b))
	for k in yielders:
		if _pos.has(k) and _pos[k] == tile and _occ.get(tile, []).size() >= 2:
			var f: Variant = _front[k]
			var d := approx_direction(_start[f], tile) if _start.has(f) else -1
			_yield(k, d if d >= 0 else _rng.randi_range(0, 5))


func _resolve_group(tile: Vector2i, group: Array) -> void:
	_emit({ "type": "overlap", "tile": tile, "chars": group.duplicate() })
	for key in group:
		_hit(key)  # 첫 충돌이므로 제거될 수 없음
	# ② 칸 주인: 충돌력 최고 1명. 동점이면 원래 캐릭터, 도착끼리 동점이면 주인 없음
	var ranked := group.duplicate()
	ranked.sort_custom(_stronger)
	var owner: Variant = null
	var top = ranked[0]
	if _power(top) > _power(ranked[1]) or not _is_arrival(top):
		owner = top
	for a in group:  # 충돌 피해 (I-013): 겹친 전원이 서로 한 번씩 부딪힘 (부서지는 고정 → 주인은 남은 체력 피해로 대신)
		for b in group:
			if a != b and not (a == owner and _fixed.has(b)):
				_crash_hit(a, b)
	# ③ 진 캐릭터의 밀림 방향
	var owner_dir := -1
	if owner != null and _is_arrival(owner):
		owner_dir = _entry_dir(owner, tile)
	# ④ 처리 순서: 기본 충돌력 높은 순 → 출발 칸 (행, 열) 순
	var losers := group.filter(func(k: Variant) -> bool: return k != owner)
	losers.sort_custom(_loser_before)
	for key in losers:
		if not _pos.has(key) or _pos[key] != tile:
			continue  # 앞선 연쇄로 이미 제거·이동됨
		if _fixed.has(key):
			_crumble(key, owner)  # 새 고정 규칙: 져서 밀려나야 하는 고정 → 제거
			continue
		var dir := owner_dir
		if dir < 0:
			# 자기 진입 방향의 반대 (출발 칸 쪽). 강체 칸은 게걸음 진입 방향의 반대
			dir = posmod(int(_entry[key]) + 3, 6) if _entry.has(key) else approx_direction(tile, _start[key])
		if dir < 0 and _rigid.has(key) and _pos.has(_rigid[key]) and _pos[_rigid[key]] != tile:
			dir = approx_direction(tile, _pos[_rigid[key]])  # 제자리 겹침의 강체: 몸 중심 쪽으로 (그 칸을 비우도록)
		if dir < 0:
			dir = _rng.randi_range(0, 5)  # 제자리에서 겹침 (그 칸에 암초가 솟음 등, I-014): 무작위 방향
		_arrived.erase(key)
		_push(key, dir)


## 밀림 절차 (R-013): key 가 방향 dir 로 1칸 밀린다. 맵 밖 칸은 언제나 후보에서 제외 (벽 충돌 없음).
## 1차 시도: 앞 — 빈 칸이면 이동, 약한 캐릭터면 밀어내고 들어감, 아니면 막힘(양쪽 1회)
## 2차 시도: 양옆(오른쪽 앞·왼쪽 앞) 중 맵 안인 쪽에서 **랜덤** 하나 — 1차와 같은 방식으로 시도
## 3차 이상: 인접 6칸 중 빈 칸을 원래 방향에 가까운 순(같은 거리 두 칸은 랜덤)으로 → 없으면
##           인접 캐릭터 중 **랜덤** 하나와 충돌. 이기면 들어가고 그 캐릭터가 연쇄로 밀림, 지면 다시 고름 (5회째 제거)
func _push(key: Variant, dir: int) -> void:
	if _fixed.has(key):
		_crumble(key, null)  # 고정은 밀리지 않고 제거 (승자를 아는 곳은 미리 _crumble 을 부름)
	elif _rigid.has(key):
		_rigid_push(_rigid[key], dir, _pos[key])
	elif _front.has(key) and _pos.has(_front[key]):
		_chain_push(key, dir)
	else:
		_free_push(key, dir)


## 사슬이 아닌(또는 머리·끊긴) 부위의 밀림 = 지금 규칙.
func _free_push(key: Variant, dir: int) -> void:
	var from: Vector2i = _pos[key]
	# 1차: 앞
	if _try_step(key, from, dir):
		return
	# 2차: 양옆 중 랜덤
	var sides: Array[int] = []
	for turn in SIDE_TURNS:
		var di := posmod(dir + turn, 6)
		if _tiles.has(from + HexGrid.DIRECTIONS[di]):
			sides.append(di)
	if not sides.is_empty():
		if _try_step(key, from, sides[_rng.randi_range(0, sides.size() - 1)]):
			return
	# 3차 이상
	while true:
		var empty := _nearest_empty(key, from, dir)
		if empty >= 0:
			_step_into_empty(key, from, empty)
			return
		var occupied: Array[int] = []
		for di in 6:
			var hex: Vector2i = from + HexGrid.DIRECTIONS[di]
			if _tiles.has(hex) and not _others_at(hex, key).is_empty():
				occupied.append(di)
		if occupied.is_empty():
			_remove(key)  # 갈 곳도 부딪힐 캐릭터도 없음 (사실상 발생 안 함)
			return
		var pick := occupied[_rng.randi_range(0, occupied.size() - 1)]
		var to: Vector2i = from + HexGrid.DIRECTIONS[pick]
		if _collide(key, _others_at(to, key)[0], from, to, pick):
			return


## 방향 di 로 한 칸 시도. 끝났으면(이동·이김·제거) true, 막혔거나 맵 밖이면 false.
## 막은 캐릭터가 그 충돌로 제거되어 칸이 비면 그 칸으로 이동한다.
func _try_step(key: Variant, from: Vector2i, di: int) -> bool:
	var to: Vector2i = from + HexGrid.DIRECTIONS[di]
	if not _tiles.has(to):
		return false
	var others := _others_at(to, key)
	if others.is_empty():
		_step_into_empty(key, from, di)
		return true
	if _collide(key, others[0], from, to, di):
		return true
	if _others_at(to, key).is_empty():
		_step_into_empty(key, from, di)
		return true
	return false


func _step_into_empty(key: Variant, from: Vector2i, di: int) -> void:
	var to: Vector2i = from + HexGrid.DIRECTIONS[di]
	_move(key, to)
	_emit({ "type": "slide", "char": key, "from": from, "to": to })
	_after_move(key, from)


## 인접 6칸 중 빈 칸 (맵 안) 을 원래 방향 dir 에 가까운 순으로: 앞 → 양옆 앞 → 양옆 뒤 → 뒤.
## 같은 거리의 두 칸은 랜덤 순서. 해소 전 겹친 칸은 빈 칸이 아님. 없으면 -1.
func _nearest_empty(key: Variant, from: Vector2i, dir: int) -> int:
	for group in NEAR_GROUPS:
		var turns: Array = group.duplicate()
		if turns.size() == 2 and _rng.randi_range(0, 1) == 1:
			turns.reverse()
		for turn: int in turns:
			var di := posmod(dir + turn, 6)
			var hex: Vector2i = from + HexGrid.DIRECTIONS[di]
			if _tiles.has(hex) and _others_at(hex, key).is_empty():
				return di
	return -1


## key 가 방향 di 의 칸(to)에 있는 y(그 칸의 대표)와 충돌 (양쪽 1회).
## 이기면 그 칸에 들어가고 원래 있던 캐릭터(들)가 같은 방향으로 연쇄 밀림 → true.
## key 가 제거돼도 true (밀림 끝). 막히면 false (y 가 제거됐을 수 있음).
func _collide(key: Variant, y: Variant, from: Vector2i, to: Vector2i, di: int) -> bool:
	var x_dead := _hit(key)
	var y_dead := _hit(y)
	var win := int(_base[key]) > _power(y)
	if not (win and _fixed.has(y)):  # 부서지는 고정의 충돌 피해 대신 남은 체력 피해 (_crumble)
		_crash_hit(key, y)
	_crash_hit(y, key)
	if win:
		_emit({ "type": "clash", "char": key, "other": y, "from": from, "to": to })
		if y_dead:
			_remove(y)
		if x_dead:
			_remove(key)
			return true
		_move(key, to)
		_emit({ "type": "slide", "char": key, "from": from, "to": to })
		var rest := _others_at(to, key)
		rest.sort_custom(_loser_before)
		for r in rest:
			if _pos.has(r) and _pos[r] == to:
				_arrived.erase(r)
				if _fixed.has(r):
					_crumble(r, key)
				else:
					_push(r, di)
		if _pos.has(key) and _pos[key] == to:
			_after_move(key, from)
		return true
	_emit({ "type": "bump", "char": key, "other": y, "from": from, "to": to, "wall": false })
	if y_dead:
		_remove(y)
	if x_dead:
		_remove(key)
		return true
	return false


## 칸의 캐릭터들 (key 와 같은 생명체 부위 제외 — I-017), 대표(충돌력 높은 순 → 원래 캐릭터 → 출발 칸 순) 먼저.
func _others_at(hex: Vector2i, key: Variant) -> Array:
	var others: Array = _occ.get(hex, []).filter(func(k: Variant) -> bool: return k != key and not _same(k, key))
	others.sort_custom(_stronger)
	return others


func _power(key: Variant) -> int:
	var p: int = _base[key]
	if _is_arrival(key):
		p += ARRIVAL_BONUS
	return p


func _is_arrival(key: Variant) -> bool:
	return _arrived.has(key) and _pos.has(key) and _arrived[key] == _pos[key]


## 충돌 1회. 제거 횟수에 도달하면 true (고정 오브젝트는 제거되지 않음).
func _hit(key: Variant) -> bool:
	_hits[key] = _hits.get(key, 0) + 1
	return _hits[key] >= REMOVE_HITS and not _fixed.has(key) and not _in_chain(key) and not _rigid.has(key)


## 충돌 피해 (I-013): victim 이 source 와 한 번 부딪힘 → source 의 충돌 피해만큼 기록.
func _crash_hit(victim: Variant, source: Variant) -> void:
	var amount := int(_crash.get(source, 0))
	if amount > 0:
		_crash_log.append({ "target": victim, "source": source, "amount": amount, "chain": _chain })


func _remove(key: Variant) -> void:
	_drop(key, _pos[key])
	_pos.erase(key)
	_arrived.erase(key)
	_removed.append(key)
	_emit({ "type": "remove", "char": key })


func _move(key: Variant, to: Vector2i) -> void:
	_drop(key, _pos[key])
	_pos[key] = to
	_add(key, to)


func _add(key: Variant, hex: Vector2i) -> void:
	if not _occ.has(hex):
		_occ[hex] = []
	_occ[hex].append(key)


func _drop(key: Variant, hex: Vector2i) -> void:
	var list: Array = _occ.get(hex, [])
	list.erase(key)
	if list.is_empty():
		_occ.erase(hex)


func _emit(e: Dictionary) -> void:
	e["chain"] = _chain
	_events.append(e)


## 충돌력 높은 순 → 원래 캐릭터 우선 → 출발 칸 (행, 열) 순.
func _stronger(a: Variant, b: Variant) -> bool:
	if _power(a) != _power(b):
		return _power(a) > _power(b)
	if _is_arrival(a) != _is_arrival(b):
		return not _is_arrival(a)
	if _fixed.has(a) != _fixed.has(b):
		return _fixed.has(a)  # 같은 칸에서 시작한 동점(융기 암초와 그 칸의 오브젝트) → 고정이 원래 있던 쪽
	return _hex_before(_start[a], _start[b])


## 진 캐릭터 처리 순서: 기본 충돌력 높은 순 → 출발 칸 (행, 열) 순.
func _loser_before(a: Variant, b: Variant) -> bool:
	if int(_base[a]) != int(_base[b]):
		return int(_base[a]) > int(_base[b])
	return _hex_before(_start[a], _start[b])


# --- 사슬 (I-017 거대 생명체) ------------------------------------------

func _in_chain(key: Variant) -> bool:
	return _front.has(key) or _rear.has(key)


## 사슬의 맨 앞 (머리). 사슬이 아니면 자신.
func _creature(key: Variant) -> Variant:
	var k: Variant = key
	var n := 0
	while _front.has(k) and n < 16:
		k = _front[k]
		n += 1
	return k


func _same(a: Variant, b: Variant) -> bool:
	if _rigid.has(a) and _rigid.has(b):
		return _rigid[a] == _rigid[b]
	return _in_chain(a) and _in_chain(b) and _creature(a) == _creature(b)


## a 가 b 보다 앞 부위인지 (같은 사슬).
func _ahead(a: Variant, b: Variant) -> bool:
	var k: Variant = b
	var n := 0
	while _front.has(k) and n < 16:
		k = _front[k]
		if k == a:
			return true
		n += 1
	return false


## 부위가 from 에서 지금 칸으로 옮긴 뒤: 그 칸의 뒤 부위는 양보(③), 떨어진 뒤 부위는 따라오기(②).
func _after_move(key: Variant, from: Vector2i) -> void:
	if not _in_chain(key) or not _pos.has(key) or _depth > CHAIN_DEPTH_LIMIT:
		return
	_depth += 1
	var to: Vector2i = _pos[key]
	var di := approx_direction(from, to)
	for m: Variant in _occ.get(to, []).duplicate():
		if m != key and _ahead(key, m) and _pos.has(m) and _pos[m] == to:
			_yield(m, di)
	if _occ.get(to, []).any(func(m: Variant) -> bool: return _ahead(m, key)):
		_free_push(key, di if di >= 0 else _rng.randi_range(0, 5))  # 앞 부위 칸에 들어옴 (끊긴 사슬) → 다시 비켜남
	_follow(key, from)
	_depth -= 1


## ② 따라오기: key 의 뒤 부위가 key 와 이웃이 아니면 key 가 떠난 칸(from)으로. 막으면 충돌, 지면 제자리.
func _follow(key: Variant, from: Vector2i) -> void:
	var r: Variant = _rear.get(key)
	if r == null or not _pos.has(r) or not _pos.has(key):
		return
	var rp: Vector2i = _pos[r]
	if HexGrid.distance(rp, _pos[key]) <= 1 or HexGrid.distance(rp, from) != 1:
		return  # 이웃이거나 (같은 칸은 양보가 처리), 이미 끊긴 사슬
	_arrived.erase(r)
	var di := direction_index(rp, from)
	var foes := _others_at(from, r)
	if foes.is_empty():
		_step_into_empty(r, rp, di)
	elif not _collide(r, foes[0], rp, from, di) and _pos.has(r) and _others_at(from, r).is_empty():
		_step_into_empty(r, rp, di)


## ③ 양보: 앞 부위가 들어온 뒤 부위 r 이 충돌 연출 없이 ① 규칙으로 비켜남.
func _yield(r: Variant, dir: int) -> void:
	_arrived.erase(r)
	_push(r, dir)


## ① 휘어지는 밀림: 인접 칸 중 앞 부위 칸의 이웃(앞 부위 칸 제외)을 밀림 방향에 가까운 순으로.
## 빈 칸 → 이동, 다른 오브젝트 → 충돌(이기면 들어감). 모두 실패하면 그 칸을 비켜야 할 때만 지금 규칙(사슬 끊김), 아니면 버팀.
func _chain_push(key: Variant, dir: int) -> void:
	if _depth > CHAIN_DEPTH_LIMIT:
		return
	_depth += 1
	var from: Vector2i = _pos[key]
	var fpos: Vector2i = _pos[_front[key]]
	var done := false
	for group in NEAR_GROUPS:
		var turns: Array = group.duplicate()
		if turns.size() == 2 and _rng.randi_range(0, 1) == 1:
			turns.reverse()
		for turn: int in turns:
			var di := posmod(dir + turn, 6)
			var hex: Vector2i = from + HexGrid.DIRECTIONS[di]
			if not _tiles.has(hex) or hex == fpos or HexGrid.distance(hex, fpos) != 1:
				continue
			if _occ.get(hex, []).any(func(m: Variant) -> bool: return _ahead(m, key)):
				continue  # 더 앞 부위가 있는 칸
			if _try_step(key, from, di):
				done = true
				break
		if done:
			break
	if not done and _pos.has(key) and _pos[key] == from and _occ.get(from, []).size() >= 2:
		_free_push(key, dir)  # 비켜야 하는데 후보 없음 → 사슬 끊김
	_depth -= 1


# --- 새 고정 규칙 · 새 밀치기 · 강체 (I-017 2부) -------------------------

## 진입 방향: 강체 칸은 effects.entry_dir (게걸음), 그 밖은 출발 칸 → 지금 칸의 근사 방향. 없으면 -1.
func _entry_dir(key: Variant, tile: Vector2i) -> int:
	if _entry.has(key):
		return int(_entry[key])
	return approx_direction(_start[key], tile)


## 고정 오브젝트 제거 (져서 밀려나야 함). 이긴 쪽(winner)이 남은 체력만큼 피해 — 승자가 없으면 피해 없음.
func _crumble(fixed: Variant, winner: Variant) -> void:
	if not _pos.has(fixed):
		return
	var hp := int(_fixed_hp.get(fixed, 0))
	if winner != null and hp > 0:
		_crash_log.append({ "target": winner, "source": fixed, "amount": hp, "chain": _chain, "crumble": true })
	_drop(fixed, _pos[fixed])
	_pos.erase(fixed)
	_arrived.erase(fixed)
	_removed.append(fixed)
	_emit({ "type": "crumble", "char": fixed, "by": winner })


## 새 밀치기 한 건: 충돌 1회 (양쪽 횟수 1). 이기면 대상이 dir 로 밀림 (고정이면 제거).
func _bash(attacker: Variant, target: Variant, dir: int) -> void:
	var from: Vector2i = _pos[attacker]
	var to: Vector2i = _pos[target]
	_hit(attacker)
	_hit(target)
	var win := int(_base[attacker]) + ARRIVAL_BONUS > _power(target)
	if not (win and _fixed.has(target)):
		_crash_hit(attacker, target)
	_crash_hit(target, attacker)
	_emit({ "type": "bash", "char": attacker, "other": target, "from": from, "to": to, "win": win })
	if not win:
		return
	_bash_wins.append([attacker, target])
	_arrived.erase(target)
	if _fixed.has(target):
		_crumble(target, attacker)
	else:
		_push(target, dir)


## 강체 생명체 group 의 모든 칸 key (맵에 있는 것).
func _rigid_cells(group: Variant) -> Array:
	var result: Array = []
	for k in _rigid:
		if _rigid[k] == group and _pos.has(k):
			result.append(k)
	return result


## 강체 밀림: 모양 전체가 dir 로 1칸 (맵 밖이면 양옆 앞 무작위 순). 이번 연쇄에서 이미 밀렸거나 갈 곳이 없으면
## 버팀 — vacate 칸(밀려야 했던 칸)의 다른 오브젝트들을 반대 방향으로 민다.
func _rigid_push(group: Variant, dir: int, vacate: Vector2i) -> void:
	var cells := _rigid_cells(group)
	var pick := -1
	if not _rigid_pushed.has(group):
		var tries: Array[int] = [dir]
		var sides: Array[int] = [posmod(dir - 1, 6), posmod(dir + 1, 6)]
		if _rng.randi_range(0, 1) == 1:
			sides.reverse()
		tries.append_array(sides)
		for d in tries:
			if cells.all(func(k: Variant) -> bool: return _tiles.has(_pos[k] + HexGrid.DIRECTIONS[d])):
				pick = d
				break
	if pick < 0:
		_brace(group, vacate, posmod(dir + 3, 6))
		return
	_rigid_pushed[group] = true
	var froms := {}
	for k in cells:
		froms[k] = _pos[k]
		_drop(k, _pos[k])
		_arrived.erase(k)
	for k in cells:
		_pos[k] = froms[k] + HexGrid.DIRECTIONS[pick]
		_add(k, _pos[k])
		_emit({ "type": "slide", "char": k, "from": froms[k], "to": _pos[k], "batch": group })  # 모양 전체가 동시에
	# 새 칸의 상대: 충돌 1회 후 상대가 같은 방향으로 밀림 (강체는 이 연쇄에서 다시 밀리지 않음)
	for k in cells:
		if not _pos.has(k):
			continue
		for o in _others_at(_pos[k], k):
			if not _pos.has(o) or _pos[o] != _pos[k]:
				continue
			_hit(k)
			var o_dead := _hit(o)
			_emit({ "type": "clash", "char": k, "other": o, "from": froms[k], "to": _pos[k] })
			if _fixed.has(o):
				_crash_hit(o, k)
				_crumble(o, k)
				continue
			_crash_hit(k, o)
			_crash_hit(o, k)
			_arrived.erase(o)
			if o_dead:
				_remove(o)
			else:
				_push(o, pick)


## 버팀: 강체는 제자리, vacate 칸의 다른 오브젝트들이 dir 로 대신 밀린다 (상대가 대신 진 것 — 고정이면 제거되고
## 그 칸의 강체 칸이 남은 체력 피해).
func _brace(group: Variant, vacate: Vector2i, dir: int) -> void:
	var mine: Variant = null
	for o in _occ.get(vacate, []):
		if _rigid.get(o) == group:
			mine = o
	for o in _occ.get(vacate, []).duplicate():
		if _rigid.get(o) == group or not _pos.has(o) or _pos[o] != vacate:
			continue
		if _fixed.has(o):
			_crumble(o, mine)
			continue
		_arrived.erase(o)
		if _depth > CHAIN_DEPTH_LIMIT:
			return
		_depth += 1
		_push(o, dir)
		_depth -= 1


static func _hex_before(a: Vector2i, b: Vector2i) -> bool:
	var oa := HexGrid.axial_to_offset(a)
	var ob := HexGrid.axial_to_offset(b)
	if oa.y != ob.y:
		return oa.y < ob.y
	return oa.x < ob.x
