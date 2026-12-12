class_name AttackTracker
extends RefCounted
## 실행 중 사거리 재계산 (I-006) — 순수 함수. 공격자·대상이 새 칸에 도착할 때마다 즉시 사거리를 다시 재고,
## 벗어나면 그 공격을 취소한다. 취소는 영구 (다시 사거리 안에 들어와도 되살아나지 않음).
##   오브젝트 지정형: 공격자 현재 칸 ↔ 대상 현재 칸. 대상이 제거되면 취소
##   타일 지정형:     공격자 현재 칸 ↔ 지정 칸 (범위형도 중심 칸만)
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
	for e: Dictionary in events:
		out.append(e)
		match e.type:
			"slide":
				pos[e.char] = e.to
				_check(pos, attacks, cancelled, out, e.char)
			"remove":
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
		if moved != null and a.attacker != moved and not (object and a.target == moved):
			continue
		if not pos.has(a.attacker):
			continue
		var ok := true
		if a.kind == "self":
			ok = true  # 자기 중심 (광역 탐지): 위치와 무관
		elif object:
			ok = pos.has(a.target) and _in_range(pos[a.attacker], pos[a.target], a)
		else:
			ok = _in_range(pos[a.attacker], a.tile, a)
		if not ok:
			cancelled[i] = true
			out.append({ "type": "cancel", "char": a.attacker, "index": i })


static func _in_range(from: Vector2i, to: Vector2i, a: Dictionary) -> bool:
	var d := HexGrid.distance(from, to)
	return d >= int(a.min) and d <= int(a.max)
