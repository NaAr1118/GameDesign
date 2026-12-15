class_name ActionQueue
extends RefCounted
## 처리 순서표 (I-019) — 순수 계산. 수행 단계 시작에 1회, 이번 페이즈에 효과가 나는 행동들의 처리 순서를 정한다.
## ① 무작위 섞기 → ② 토큰 높은 순 안정 정렬 (같은 값은 ①의 무작위 순서) → ③ 같은 행동의 조각은 그 행동이 차지한
##    자리 안에서 조각 순서대로 → ④ 재배치: 2번째 자리부터 끝까지 한 번 훑으며, 각 행동이 바로 앞 행동에 도전
##    (토큰 뽑기 draw 에서 이기면 자리 교환, 같은 행동의 조각끼리는 건너뜀).
## 고정 순서(forced, 행동자 이름 목록): 그 행동자의 항목을 그 순서로 맨 앞에 (조각은 연속), 나머지는 위 규칙.
## 기획: design/systems/turn.md (처리 순서표)

## 토큰 기본값 · 이동 유형 행동 가산 (임시값)
const BASE_TOKEN := 1
const MOVE_TOKEN_BONUS := 1


## entries: [{ key, name: 행동자 이름, tokens: int, group: 같은 행동 묶음 id, piece: 조각 번호 (0부터) }]
## rng: randi_range(lo, hi) 가 있는 난수 (RandomNumberGenerator, 테스트는 가짜도 가능).
## 반환: { order: [항목], log: [{ challenger, defender, won }] } — log 의 challenger·defender 는 항목의 key.
static func build(entries: Array, rng: Variant, forced: Array = []) -> Dictionary:
	var head: Array = []
	var rest: Array = []
	if not forced.is_empty():
		for n in forced:
			for e: Dictionary in entries:
				if e.get("name", "") == n and not e in head:
					head.append(e)
		for e: Dictionary in entries:
			if not e in head:
				rest.append(e)
	else:
		rest = entries.duplicate()
	head = _group_pieces(head)
	# ① 무작위 섞기 (Fisher–Yates)
	for i in range(rest.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Variant = rest[i]
		rest[i] = rest[j]
		rest[j] = t
	# ② 토큰 높은 순 안정 정렬 (삽입 정렬 — 같은 값은 섞인 순서 유지)
	for i in range(1, rest.size()):
		var cur: Dictionary = rest[i]
		var k := i - 1
		while k >= 0 and int(rest[k].tokens) < int(cur.tokens):
			rest[k + 1] = rest[k]
			k -= 1
		rest[k + 1] = cur
	# ③ 같은 행동의 조각: 그 행동이 차지한 자리들에 조각 순서대로
	rest = _group_pieces(rest)
	# ④ 재배치: 바로 앞 행동에 도전 (한 번 훑기)
	var log: Array = []
	for i in range(1, rest.size()):
		var front: Dictionary = rest[i - 1]
		var back: Dictionary = rest[i]
		if front.get("group") == back.get("group"):
			continue
		var won := draw(int(front.tokens), int(back.tokens), rng)
		log.append({ "challenger": back.key, "defender": front.key, "won": won })
		if won:
			rest[i - 1] = back
			rest[i] = front
	return { "order": head + rest, "log": log }


## 토큰 뽑기: 앞 토큰 a, 뒤(도전자) 토큰 b. 주머니 = 앞 1 + max(0, a−b) 개, 뒤 1 + max(0, b−a) 개 → 하나 뽑기.
## 뒤가 이기면 true. (I-020 영웅의 기상이 나중에 여기에 '패배 → 승리' 를 끼운다)
static func draw(front_tokens: int, back_tokens: int, rng: Variant) -> bool:
	var pf := 1 + maxi(0, front_tokens - back_tokens)
	var pb := 1 + maxi(0, back_tokens - front_tokens)
	return int(rng.randi_range(0, pf + pb - 1)) >= pf


## 뒤(도전자)가 이길 확률: (1 + max(0, b−a)) / (2 + |a−b|).
static func win_chance(front_tokens: int, back_tokens: int) -> float:
	return float(1 + maxi(0, back_tokens - front_tokens)) / float(2 + absi(front_tokens - back_tokens))


## 같은 group 의 항목들을 그 group 이 차지한 자리들에 piece 순서대로 다시 놓는다.
static func _group_pieces(list: Array) -> Array:
	var slots := {}  # group → [자리]
	for i in list.size():
		var g: Variant = list[i].get("group")
		if not slots.has(g):
			slots[g] = []
		slots[g].append(i)
	var result := list.duplicate()
	for g in slots:
		var idx: Array = slots[g]
		if idx.size() < 2:
			continue
		var items: Array = idx.map(func(i: int) -> Dictionary: return list[i])
		items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("piece", 0)) < int(b.get("piece", 0)))
		for k in idx.size():
			result[idx[k]] = items[k]
	return result
