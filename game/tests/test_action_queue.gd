extends Node
## 처리 순서표 (I-019) 순수 계산: 정렬·동점 무작위·재배치(토큰 뽑기)·조각 순서·고정 순서.


## 정해진 값을 차례로 돌려주는 가짜 난수 (다 쓰면 lo).
class FakeRng:
	var seq: Array = []

	func randi_range(lo: int, _hi: int) -> int:
		return int(seq.pop_front()) if not seq.is_empty() else lo


func _e(key: String, tokens: int, group: Variant = null, piece := 0) -> Dictionary:
	return { "key": key, "name": key.get_slice("#", 0), "tokens": tokens, "group": group if group != null else key,
			"piece": piece }


func _keys(order: Array) -> Array:
	return order.map(func(e: Dictionary) -> String: return e.key)


func test_queue_sort_and_ties() -> String:
	var entries := [_e("a", 2), _e("b", 1), _e("c", 2), _e("d", 1)]
	var seen := {}
	for s in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var r := ActionQueue.build(entries, rng)
		var rng2 := RandomNumberGenerator.new()
		rng2.seed = s
		if _keys(ActionQueue.build(entries, rng2).order) != _keys(r.order):
			return "같은 시드인데 순서가 다름"
		seen[str(_keys(r.order))] = true
		if r.order.size() != 4:
			return "항목 수 %d" % r.order.size()
	if seen.size() < 3:
		return "시드를 바꿔도 순서가 거의 같음 (%d가지)" % seen.size()
	# 재배치 없이(도전 모두 패) 정렬만: 토큰 2 들이 앞
	var fake := FakeRng.new()
	fake.seq = [0, 0, 0, 0, 0, 0]
	var r2 := ActionQueue.build(entries, fake)
	var tokens: Array = r2.order.map(func(e: Dictionary) -> int: return e.tokens)
	if tokens != [2, 2, 1, 1]:
		return "정렬: %s" % [tokens]
	return ""


func test_queue_example_from_idea() -> String:
	# A2 · B4 · C7 · D3 → 정렬 C-B-D-A → B→C 패 → D→B 승 → A→B 패 = C-D-B-A
	var fake := FakeRng.new()
	fake.seq = [0, 0, 0,  0, 2, 0]  # 섞기 3번 (값 무관 — 토큰이 모두 다름), 도전 3번: 패(0) / 승(2 ≥ 앞 몫 2) / 패
	var r := ActionQueue.build([_e("A", 2), _e("B", 4), _e("C", 7), _e("D", 3)], fake)
	if _keys(r.order) != ["C", "D", "B", "A"]:
		return "순서 %s (기대 C-D-B-A)" % [_keys(r.order)]
	var won: Array = r.log.map(func(l: Dictionary) -> bool: return l.won)
	if won != [false, true, false]:
		return "도전 기록 %s" % [won]
	return ""


func test_draw_probability() -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for c: Array in [[1, 1, 0.5], [2, 1, 1.0 / 3.0], [4, 1, 0.2], [1, 2, 2.0 / 3.0]]:
		var wins := 0
		for k in 10000:
			if ActionQueue.draw(c[0], c[1], rng):
				wins += 1
		var p := wins / 10000.0
		if absf(p - float(c[2])) > 0.02:
			return "앞 %d 뒤 %d: 뒤 승률 %.3f (기대 %.3f)" % [c[0], c[1], p, c[2]]
		if absf(ActionQueue.win_chance(c[0], c[1]) - float(c[2])) > 0.0001:
			return "win_chance %d %d" % [c[0], c[1]]
	return ""


func test_queue_pieces_keep_order() -> String:
	var g := "G"
	var entries := [_e("G#1", 2, g, 0), _e("G#2", 2, g, 1), _e("G#3", 2, g, 2), _e("x", 2), _e("y", 1)]
	for s in 60:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var r := ActionQueue.build(entries, rng)
		var pieces: Array = _keys(r.order).filter(func(k: String) -> bool: return k.begins_with("G#"))
		if pieces != ["G#1", "G#2", "G#3"]:
			return "시드 %d: 조각 순서 %s" % [s, pieces]
		for l: Dictionary in r.log:
			if str(l.challenger).begins_with("G#") and str(l.defender).begins_with("G#"):
				return "조각끼리 도전함"
	return ""


func test_queue_forced_order() -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var entries := [_e("a", 2), _e("b", 1), _e("c", 2), _e("d#1", 1, "D", 0), _e("d#2", 1, "D", 1)]
	var r := ActionQueue.build(entries, rng, ["b", "d"])
	var keys := _keys(r.order)
	if keys.slice(0, 3) != ["b", "d#1", "d#2"]:
		return "고정 순서 %s" % [keys]
	if keys.size() != 5:
		return "항목 수 %d" % keys.size()
	return ""
