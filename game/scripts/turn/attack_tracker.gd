class_name AttackTracker
extends RefCounted
## 실행 중 사거리 재계산 (I-006) — 순수 함수. 공격자·대상이 새 칸에 도착할 때마다 즉시 사거리를 다시 재고,
## 벗어나면 그 공격을 취소한다. 취소는 영구 (다시 사거리 안에 들어와도 되살아나지 않음).
##   오브젝트 지정형: 공격자 현재 칸 ↔ 대상 현재 칸. 대상이 제거되면 취소
##   타일 지정형:     공격자 현재 칸 ↔ 지정 칸 (범위형도 중심 칸만)
##   여러 칸 (I-017 2부): attacker_cells / target_cells: [key] 가 있으면 그 칸들 중 가장 가까운 칸 기준
## '새 칸 도착' = 이동 단계의 도착(모든 이동이 동시에 도착) + 충돌 해소의 slide 한 걸음마다.
## 공격자가 제거되면 조용히 취소 (글자 없음).
## 기획: design/systems/combat.md


## start: key → 시작 칸, moves: key → 이동 대상 칸, events: CollisionResolver 이벤트,
## attacks: [{ attacker, kind: "object"/"tile", target (key, 오브젝트만), tile, min, max }]
## 반환: { "events": 취소 이벤트 {type: "cancel", char: 공격자, index} 를 일어난 자리에 끼운 이벤트 목록,
##         "cancelled": { 공격 index: true } }
static func track(start: Dictionary, moves: Dictionary, events: Array, attacks: Array) -> Dictionary:
	var pos := start.duplicate()
	for key in moves:
		if pos.has(key):
			pos[key] = moves[key]
	var cancelled := {}
	var out: Array = []
	# 이동 단계: 모두 동시에 도착 → 전원 검사
	_check(pos, attacks, cancelled, out, null)
	for k in events.size():
		var e: Dictionary = events[k]
		out.append(e)
		match e.type:
			"slide":
				pos[e.char] = e.to
				if e.has("batch"):  # 강체 모양 전체 이동 (I-017): 묶음의 마지막 칸까지 옮긴 뒤 한 번에 검사
					var nxt: Variant = events[k + 1] if k + 1 < events.size() else null
					if nxt is Dictionary and nxt.type == "slide" and nxt.get("batch") == e.batch:
						continue
					_check(pos, attacks, cancelled, out, null)
				else:
					_check(pos, attacks, cancelled, out, e.char)
			"remove", "crumble":
				pos.erase(e.char)
				for i in attacks.size():
					if not cancelled.has(i) and attacks[i].attacker == e.char:
						cancelled[i] = true  # 공격자 제거: 글자 없이 취소
				_check(pos, attacks, cancelled, out, e.char)
	return { "events": out, "cancelled": cancelled }


## moved 가 null 이면 모든 공격, 아니면 moved 가 공격자이거나 (오브젝트) 대상인 공격만 검사.
static func _check(pos: Dictionary, attacks: Array, cancelled: Dictionary, out: Array, moved: Variant) -> void:
	for i in attacks.size():
		if cancelled.has(i):
			continue
		var a: Dictionary = attacks[i]
		var object: bool = a.kind == "object"
		if moved != null and a.attacker != moved and not (object and a.target == moved) \
				and not moved in a.get("attacker_cells", []) and not moved in a.get("target_cells", []):
			continue
		if not pos.has(a.attacker):
			continue
		var froms := _cells(pos, a.attacker, a.get("attacker_cells", []))
		var ok := true
		if object:
			ok = pos.has(a.target) and _any_in_range(froms, _cells(pos, a.target, a.get("target_cells", [])), a)
		else:
			ok = _any_in_range(froms, [a.tile], a)
		if not ok:
			cancelled[i] = true
			out.append({ "type": "cancel", "char": a.attacker, "index": i })


## key 의 칸들: cells 가 있으면 그 key 들의 지금 칸, 없으면 key 의 칸 하나.
static func _cells(pos: Dictionary, key: Variant, cells: Array) -> Array:
	var result: Array = []
	for c in cells:
		if pos.has(c):
			result.append(pos[c])
	if result.is_empty() and pos.has(key):
		result.append(pos[key])
	return result


## 가장 가까운 칸 쌍의 거리로 사거리 판정.
static func _any_in_range(froms: Array, tos: Array, a: Dictionary) -> bool:
	var best := 1 << 30
	for f: Vector2i in froms:
		for t: Vector2i in tos:
			best = mini(best, HexGrid.distance(f, t))
	return best >= int(a.min) and best <= int(a.max)


static func _in_range(from: Vector2i, to: Vector2i, a: Dictionary) -> bool:
	var d := HexGrid.distance(from, to)
	return d >= int(a.min) and d <= int(a.max)
