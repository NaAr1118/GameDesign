class_name CollisionResolver
extends RefCounted
## 캐릭터 충돌(겹침 해소) 계산 — 순수 함수. 화면·노드를 건드리지 않는다.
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
## 밀림 시도 순서: 앞, 오른쪽 앞(시계 방향 60°), 왼쪽 앞(반시계 방향 60°).
## HexGrid.DIRECTIONS 는 화면 기준 반시계 방향 순서이므로 -1 이 시계 방향.
const TRY_TURNS: Array[int] = [0, -1, 1]

var _tiles: Dictionary
var _start: Dictionary   # key → Vector2i
var _base: Dictionary    # key → int
var _pos: Dictionary     # key → Vector2i (제거되면 빠짐)
var _occ: Dictionary     # Vector2i → Array[key]
var _arrived: Dictionary # key → 도착 칸 (이동 명령으로 도착했고 아직 밀리지 않음)
var _hits: Dictionary    # key → 이번 연쇄의 충돌 횟수
var _removed: Array = []
var _events: Array = []
var _chain := 0


## start: key → 시작 칸, targets: key → 이동 대상 칸 (명령 있는 캐릭터만),
## power: key → 기본 충돌력, tiles: 맵 타일 집합 (Vector2i → 아무 값).
## key 는 아무 값이나 가능 (게임에서는 Character, 테스트에서는 문자열).
## 반환: { "positions": {key: Vector2i}, "removed": [key], "events": [Dictionary] }
## 이벤트 (모두 "chain" 포함):
##   overlap {tile, chars}         겹친 칸의 전원 충돌 (①)
##   clash   {char, other, from, to} X 가 Y 를 이김 (곧이어 slide)
##   bump    {char, other, from, to, wall} 막힘 (other 는 벽이면 null)
##   slide   {char, from, to}       1칸 밀려 이동
##   remove  {char}                 충돌 5회 → 제거
static func resolve(start: Dictionary, targets: Dictionary, power: Dictionary, tiles: Dictionary) -> Dictionary:
	var r := CollisionResolver.new()
	return r._resolve(start, targets, power, tiles)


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


# --- 내부 ---------------------------------------------------------------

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
	return { "positions": _pos.duplicate(), "removed": _removed.duplicate(), "events": _events.duplicate() }


func _resolve_tile(tile: Vector2i) -> void:
	_chain += 1
	_hits.clear()
	var group: Array = _occ[tile].duplicate()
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
	# ③ 진 캐릭터의 밀림 방향
	var owner_dir := -1
	if owner != null and _is_arrival(owner):
		owner_dir = direction_index(_start[owner], tile)
	# ④ 처리 순서: 기본 충돌력 높은 순 → 출발 칸 (행, 열) 순
	var losers := group.filter(func(k: Variant) -> bool: return k != owner)
	losers.sort_custom(_loser_before)
	for key in losers:
		if not _pos.has(key) or _pos[key] != tile:
			continue  # 앞선 연쇄로 이미 제거·이동됨
		var dir := owner_dir
		if dir < 0:
			dir = direction_index(tile, _start[key])  # 자기 진입 방향의 반대 (출발 칸 쪽)
		if dir < 0:
			dir = 0  # 안전장치: 원래 캐릭터끼리 겹치는 일은 없음
		_arrived.erase(key)
		_push(key, dir)


## 밀림 절차: key 가 방향 dir 로 1칸 밀린다.
func _push(key: Variant, dir: int) -> void:
	var from: Vector2i = _pos[key]
	while true:
		for turn in TRY_TURNS:
			var di := posmod(dir + turn, 6)
			var to: Vector2i = from + HexGrid.DIRECTIONS[di]
			if not _tiles.has(to):
				# 맵 밖: 벽 충돌 (밀리는 캐릭터만 1회)
				var dead := _hit(key)
				_emit({ "type": "bump", "char": key, "other": null, "from": from, "to": to, "wall": true })
				if dead:
					_remove(key)
					return
				continue
			var others: Array = _occ.get(to, []).filter(func(k: Variant) -> bool: return k != key)
			if others.is_empty():
				_move(key, to)
				_emit({ "type": "slide", "char": key, "from": from, "to": to })
				return
			others.sort_custom(_stronger)
			var y = others[0]
			var x_dead := _hit(key)
			var y_dead := _hit(y)
			if int(_base[key]) > _power(y):
				# 이김: 그 칸에 들어가고, 원래 있던 캐릭터(들)는 같은 방향으로 연쇄 밀림
				_emit({ "type": "clash", "char": key, "other": y, "from": from, "to": to })
				if y_dead:
					_remove(y)
				if x_dead:
					_remove(key)
					return
				_move(key, to)
				_emit({ "type": "slide", "char": key, "from": from, "to": to })
				var rest: Array = _occ.get(to, []).filter(func(k: Variant) -> bool: return k != key)
				rest.sort_custom(_loser_before)
				for r in rest:
					if _pos.has(r) and _pos[r] == to:
						_arrived.erase(r)
						_push(r, di)
				return
			# 막힘 → 다음 방향
			_emit({ "type": "bump", "char": key, "other": y, "from": from, "to": to, "wall": false })
			if y_dead:
				_remove(y)
			if x_dead:
				_remove(key)
				return


func _power(key: Variant) -> int:
	var p: int = _base[key]
	if _is_arrival(key):
		p += ARRIVAL_BONUS
	return p


func _is_arrival(key: Variant) -> bool:
	return _arrived.has(key) and _pos.has(key) and _arrived[key] == _pos[key]


## 충돌 1회. 제거 횟수에 도달하면 true.
func _hit(key: Variant) -> bool:
	_hits[key] = _hits.get(key, 0) + 1
	return _hits[key] >= REMOVE_HITS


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
	return _hex_before(_start[a], _start[b])


## 진 캐릭터 처리 순서: 기본 충돌력 높은 순 → 출발 칸 (행, 열) 순.
func _loser_before(a: Variant, b: Variant) -> bool:
	if int(_base[a]) != int(_base[b]):
		return int(_base[a]) > int(_base[b])
	return _hex_before(_start[a], _start[b])


static func _hex_before(a: Vector2i, b: Vector2i) -> bool:
	var oa := HexGrid.axial_to_offset(a)
	var ob := HexGrid.axial_to_offset(b)
	if oa.y != ob.y:
		return oa.y < ob.y
	return oa.x < ob.x
