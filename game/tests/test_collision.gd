extends GameTest
## I-001 캐릭터 충돌: 겹침 해소 계산(순수 함수) + 게임 연결(UI, 실행, 제거) 테스트.
## 방향 (axial): E(1,0) NE(1,-1) NW(0,-1) W(-1,0) SW(-1,1) SE(0,1)


## 맵 중앙 근처 기준 칸 (offset 5,4 — GameTest.O 와 다름)
var MID := HexGrid.offset_to_axial(5, 4)


## 12×9 직사각형 맵 타일 집합.
func _tiles(cols: int = 12, rows: int = 9) -> Dictionary:
	var t := {}
	for r in rows:
		for c in cols:
			t[HexGrid.offset_to_axial(c, r)] = true
	return t


## units: 이름 → [시작 칸, 기본 충돌력], orders: 이름 → 대상 칸, seed: 랜덤 선택 시드 (고정해서 재현)
func _resolve(units: Dictionary, orders: Dictionary, tiles: Dictionary = {}, seed: int = 1) -> Dictionary:
	var start := {}
	var power := {}
	for k in units:
		start[k] = units[k][0]
		power[k] = units[k][1]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return CollisionResolver.resolve(start, orders, power, tiles if not tiles.is_empty() else _tiles(), rng)


## 여러 시드로 반복 실행해 결과(캐릭터 → 위치, 제거면 null)를 모은다. 반환: 결과 문자열 → 횟수
func _outcomes(units: Dictionary, orders: Dictionary, watch: Array, runs: int = 60) -> Dictionary:
	var seen := {}
	for seed in runs:
		var r := _resolve(units, orders, {}, seed)
		var parts := []
		for k in watch:
			parts.append("%s=%s" % [k, r.positions.get(k, "제거")])
		var key := ", ".join(parts)
		seen[key] = seen.get(key, 0) + 1
	return seen


func _expect(result: Dictionary, expected: Dictionary, removed: Array = []) -> String:
	var pos: Dictionary = result.positions
	for k in expected:
		if not pos.has(k):
			return "%s 가 제거됨 (기대 위치 %s)" % [k, expected[k]]
		if pos[k] != expected[k]:
			return "%s 위치 %s != 기대 %s" % [k, pos[k], expected[k]]
	var got: Array = result.removed
	if got.size() != removed.size():
		return "제거 목록 %s != 기대 %s" % [got, removed]
	for k in removed:
		if not k in got:
			return "제거 목록 %s 에 %s 없음" % [got, k]
	return ""


func _count(result: Dictionary, type: String) -> int:
	return result.events.filter(func(e: Dictionary) -> bool: return e.type == type).size()


# --- 계산 규칙 -------------------------------------------------------------

func test_arrival_stronger_pushes_original_forward() -> String:
	# 돌격수(5+2=7) → 서 있는 유적 파수기(3) 칸. 유적 파수기은 돌격수 진입 방향(E)으로 1칸
	var r := _resolve({ "돌격수": [MID + W, 5], "유적 파수기": [MID, 3] }, { "돌격수": MID })
	var err := _expect(r, { "돌격수": MID, "유적 파수기": MID + E })
	if err == "" and _count(r, "overlap") != 1:
		err = "겹침 이벤트 %d" % _count(r, "overlap")
	return err


func test_arrival_weaker_goes_back_to_start() -> String:
	# 사수(2+2=4) → 바위 갑각수(6) 칸. 바위 갑각수가 주인, 사수는 출발 칸으로
	var r := _resolve({ "사수": [MID + W, 2], "바위 갑각수": [MID, 6] }, { "사수": MID })
	return _expect(r, { "사수": MID + W, "바위 갑각수": MID })


func test_tie_with_original_original_wins() -> String:
	# 도착(1+2=3) vs 원래(3) 동점 → 원래 캐릭터 승
	var r := _resolve({ "A": [MID + W, 1], "B": [MID, 3] }, { "A": MID })
	return _expect(r, { "A": MID + W, "B": MID })


func test_arrivals_tie_no_owner_both_back() -> String:
	# 사수(4)와 척탄수(4)가 같은 빈 칸으로 → 주인 없음, 각자 출발 칸으로
	var r := _resolve({ "사수": [MID + W, 2], "척탄수": [MID + E, 2] }, { "사수": MID, "척탄수": MID })
	return _expect(r, { "사수": MID + W, "척탄수": MID + E })


func test_arrivals_stronger_owner_pushes_other_in_owner_direction() -> String:
	# 돌격수(7) W→MID, 사수(4) NW 쪽에서 → MID. 돌격수가 주인, 사수는 돌격수 진입 방향(E)으로
	var r := _resolve({ "돌격수": [MID + W, 5], "사수": [MID + NW, 2] }, { "돌격수": MID, "사수": MID })
	return _expect(r, { "돌격수": MID, "사수": MID + E })


func test_second_try_random_side() -> String:
	# 앞(E) 바위 갑각수에 막힘 → 2차: 양옆(SE / NE) 중 랜덤. 둘 다 비었으면 두 결과가 모두 나와야 함
	var units := { "돌격수": [MID + W, 5], "유적 파수기": [MID, 3], "바위 갑각수1": [MID + E, 6] }
	var seen := _outcomes(units, { "돌격수": MID }, ["유적 파수기"])
	var se := "유적 파수기=%s" % (MID + SE)
	var ne := "유적 파수기=%s" % (MID + NE)
	if seen.size() != 2 or not seen.has(se) or not seen.has(ne):
		return "양옆 랜덤 결과가 SE/NE 둘 다 나오지 않음: %s" % seen
	return ""


func test_second_try_blocked_side_then_nearest_empty() -> String:
	# 앞(E) 바위 갑각수1, 오른쪽 앞(SE) 바위 갑각수2: 랜덤으로 SE 를 고르면 부딪힌 뒤(3차) 가장 가까운 빈 칸 NE.
	# NE 를 고르면 바로 NE. → 위치는 항상 NE, 막힘은 1번 또는 2번 (둘 다 나와야 함)
	var units := { "돌격수": [MID + W, 5], "유적 파수기": [MID, 3], "바위 갑각수1": [MID + E, 6], "바위 갑각수2": [MID + SE, 6] }
	var bumps := {}
	for seed in 60:
		var r := _resolve(units, { "돌격수": MID }, {}, seed)
		var err := _expect(r, { "유적 파수기": MID + NE, "바위 갑각수2": MID + SE })
		if err != "":
			return "시드 %d: %s" % [seed, err]
		bumps[_count(r, "bump")] = true
	if bumps.keys().size() != 2 or not bumps.has(1) or not bumps.has(2):
		return "막힘 횟수 분포 %s (1, 2 기대)" % bumps.keys()
	return ""


func test_front_weaker_pushed_in_chain() -> String:
	# 1차는 앞: 앞(E) 사수(2) < 유적 파수기(3) → 유적 파수기이 들어가고 사수가 E 로 연쇄 밀림
	var r := _resolve({ "돌격수": [MID + W, 5], "유적 파수기": [MID, 3], "사수": [MID + E, 2] }, { "돌격수": MID })
	return _expect(r, { "돌격수": MID, "유적 파수기": MID + E, "사수": MID + E + E })


func test_second_try_pushes_weaker_side() -> String:
	# 앞(E) 바위 갑각수에 막힘 → 2차 랜덤으로 고른 옆 칸에 약한 캐릭터 → 밀어내고 들어감 (그 캐릭터는 같은 방향으로 연쇄)
	var units := { "돌격수": [MID + W, 5], "유적 파수기": [MID, 3], "바위 갑각수": [MID + E, 6], "사수1": [MID + SE, 2], "사수2": [MID + NE, 2] }
	var seen := _outcomes(units, { "돌격수": MID }, ["유적 파수기", "사수1", "사수2"])
	var a := "유적 파수기=%s, 사수1=%s, 사수2=%s" % [MID + SE, MID + SE + SE, MID + NE]
	var b := "유적 파수기=%s, 사수1=%s, 사수2=%s" % [MID + NE, MID + SE, MID + NE + NE]
	if seen.size() != 2 or not seen.has(a) or not seen.has(b):
		return "결과 %s" % seen
	return ""


func test_third_try_nearest_empty_first() -> String:
	# 앞·양옆 모두 강함 → 2차에서 한쪽에 부딪힘 → 3차: 가까운 순(앞 → 양옆 앞 → 양옆 뒤 → 뒤)
	# 오른쪽 뒤(SW) 강함, 왼쪽 뒤(NW) 빈 칸, 뒤(W, 돌격수 출발 칸) 빈 칸 → 더 가까운 NW
	var units := { "돌격수": [MID + W, 5], "유적 파수기": [MID, 3],
			"바위 갑각수1": [MID + E, 6], "바위 갑각수2": [MID + SE, 6], "바위 갑각수3": [MID + NE, 6], "바위 갑각수4": [MID + SW, 6] }
	for seed in 30:
		var r := _resolve(units, { "돌격수": MID }, {}, seed)
		var err := _expect(r, { "유적 파수기": MID + NW })
		if err == "" and _count(r, "bump") != 2:
			err = "막힘 %d번 != 2 (앞 + 옆 하나)" % _count(r, "bump")
		if err != "":
			return "시드 %d: %s" % [seed, err]
	return ""


func test_pinned_character_removed_on_fifth_hit() -> String:
	# 갇힘: 유적 파수기 주변 6칸이 모두 강한 캐릭터 (뒤 = 돌격수 출발 칸은 바위 갑각수Z 가 들어와 채움)
	# 1(겹침) + 1(앞) + 1(2차 옆) + 2(3차 랜덤 캐릭터) = 5회째 제거 — 시드와 관계없이 항상
	var units := { "돌격수": [MID + W, 5], "바위 갑각수Z": [MID + W + W, 6], "유적 파수기": [MID, 3],
			"바위 갑각수1": [MID + E, 6], "바위 갑각수2": [MID + SE, 6], "바위 갑각수3": [MID + NE, 6], "바위 갑각수4": [MID + SW, 6], "바위 갑각수5": [MID + NW, 6] }
	for seed in 30:
		var r := _resolve(units, { "돌격수": MID, "바위 갑각수Z": MID + W }, {}, seed)
		var err := _expect(r, { "돌격수": MID, "바위 갑각수Z": MID + W, "바위 갑각수1": MID + E }, ["유적 파수기"])
		if err == "" and _count(r, "bump") != 4:
			err = "막힘 %d번 != 4" % _count(r, "bump")
		if err == "":
			var first: Vector2i = r.events.filter(func(e: Dictionary) -> bool: return e.type == "bump")[0].to
			if first != MID + E:
				err = "첫 충돌이 앞이 아님: %s" % first
		if err == "" and r.events.back().type != "remove":
			err = "마지막 이벤트가 제거가 아님"
		if err != "":
			return "시드 %d: %s" % [seed, err]
	return ""


func test_third_try_random_character_win_pushes_it() -> String:
	# 빈 칸 없음: 주변 5칸 강함 + 오른쪽 뒤(SW)에 약한 척탄수(1) → 3차는 인접 캐릭터 중 랜덤.
	# 척탄수를 고르면 이겨서 들어가고 척탄수가 SW 로 연쇄 밀림, 아니면 부딪힘 → 5회째 제거.
	var units := { "돌격수": [MID + W, 5], "바위 갑각수Z": [MID + W + W, 6], "유적 파수기": [MID, 3],
			"바위 갑각수1": [MID + E, 6], "바위 갑각수2": [MID + SE, 6], "바위 갑각수3": [MID + NE, 6], "척탄수": [MID + SW, 1], "바위 갑각수5": [MID + NW, 6] }
	var seen := _outcomes(units, { "돌격수": MID, "바위 갑각수Z": MID + W }, ["유적 파수기", "척탄수"])
	var win := "유적 파수기=%s, 척탄수=%s" % [MID + SW, MID + SW + SW]
	var lose := "유적 파수기=제거, 척탄수=%s" % (MID + SW)
	for k in seen:
		if k != win and k != lose:
			return "허용되지 않은 결과: %s" % k
	if not seen.has(win) or not seen.has(lose):
		return "두 결과(이김/제거)가 모두 나오지 않음: %s" % seen
	return ""


func test_trapped_moves_into_tile_when_blocker_removed() -> String:
	# 구석 c(0,0): 보스(9, 원래) 가 주인, 진 캐릭터는 각자 출발 칸 쪽으로 밀림.
	# 척탄수Y(4): 앞(c+SE) W(2+2) 막힘 → 2차 옆은 c+E 뿐, Z(1+2) < 4 → 밀어내고 들어감 (Y 3회)
	# 사수L(3): 앞(c+E) Y 막힘(Y 4회) → 2차 옆 c+SE 의 W 막힘 → 3차 랜덤 캐릭터: Y 를 고르면 Y 5회 제거 → 빈 c+E 로 이동
	var c := HexGrid.offset_to_axial(0, 0)
	var units := {
		"보스": [c, 9], "척탄수Y": [c + SE, 4], "W": [c + SE + SE, 2], "사수L": [c + E, 3], "Z": [c + E + E, 1],
	}
	var orders := { "척탄수Y": c, "W": c + SE, "사수L": c, "Z": c + E }
	var seen := _outcomes(units, orders, ["사수L", "척탄수Y", "Z"])
	var moved := "사수L=%s, 척탄수Y=제거, Z=%s" % [c + E, c + E + E]
	if not seen.has(moved):
		return "막던 캐릭터가 제거된 뒤 그 칸으로 이동하는 결과가 없음: %s" % seen
	return ""


func test_off_map_excluded_no_wall_hits() -> String:
	# 구석 (0,0): 유적 파수기이 W 로 밀림 → 앞·양옆 맵 밖(2차 후보 없음) → 3차: 양옆 뒤 중 맵 안은 SE 뿐 (벽 충돌 없음)
	var corner := HexGrid.offset_to_axial(0, 0)
	var r := _resolve({ "돌격수": [corner + E, 5], "유적 파수기": [corner, 3] }, { "돌격수": corner })
	var err := _expect(r, { "돌격수": corner, "유적 파수기": corner + SE })
	if err == "" and _count(r, "bump") != 0:
		err = "벽/캐릭터 충돌 %d번 != 0" % _count(r, "bump")
	if err == "" and r.hits[0].get("유적 파수기", 0) != 1:
		err = "유적 파수기 충돌 횟수 %s != 1 (겹침만)" % r.hits[0]
	return err


func test_even_row_left_edge_not_removed() -> String:
	# 짝수 행 왼쪽 끝 (0,4): 앞·양옆 맵 밖 → 3차: 양옆 뒤(NE / SE) 중 랜덤 빈 칸. 제거되지 않고 벽 충돌 없음
	var edge := HexGrid.offset_to_axial(0, 4)
	var seen := _outcomes({ "돌격수": [edge + E, 5], "유적 파수기": [edge, 3] }, { "돌격수": edge }, ["유적 파수기"])
	var ne := "유적 파수기=%s" % (edge + NE)
	var se := "유적 파수기=%s" % (edge + SE)
	if seen.size() != 2 or not seen.has(ne) or not seen.has(se):
		return "결과 %s (NE/SE 둘 다 기대)" % seen
	return ""


func test_front_off_map_random_side_without_collision() -> String:
	# 홀수 행 왼쪽 끝 (0,3): 앞(W) 맵 밖 → 충돌 없이 2차: 양옆(NW / SW) 중 랜덤
	var edge := HexGrid.offset_to_axial(0, 3)
	var units := { "돌격수": [edge + E, 5], "유적 파수기": [edge, 3] }
	var seen := _outcomes(units, { "돌격수": edge }, ["유적 파수기"])
	if seen.size() != 2 or not seen.has("유적 파수기=%s" % (edge + NW)) or not seen.has("유적 파수기=%s" % (edge + SW)):
		return "결과 %s (NW/SW 둘 다 기대)" % seen
	for seed in 10:
		if _count(_resolve(units, { "돌격수": edge }, {}, seed), "bump") != 0:
			return "시드 %d: 충돌 이벤트 발생" % seed
	return ""


func test_hits_reset_per_chain() -> String:
	# 연쇄 1 (칸 MID): 돌격수1 이 위(NW)에서 들어와 유적 파수기을 SE 로 → 바위 갑각수1 막힘 → 2차 옆(SW 바위 갑각수2 / E 빈 칸) → 결국 E (유적 파수기 2~3회)
	# 연쇄 2 (칸 MID+2E): 보스(8+2)가 들어와 돌격수2 를 W 로 → 돌격수2(5) 가 유적 파수기을 W 로 밀어냄
	#   → 유적 파수기 앞(MID) 돌격수1(7) 막힘 → 2차 옆(NW 빈 칸 / SW 바위 갑각수1) → 결국 NW. 연쇄 2 의 횟수는 2~3 (누적 아님)
	var units := {
		"돌격수1": [MID + NW, 5], "유적 파수기": [MID, 3], "바위 갑각수1": [MID + SE, 6], "바위 갑각수2": [MID + SW, 6],
		"돌격수2": [MID + E + E, 5], "보스": [MID + E + E + E, 8],
	}
	for seed in 30:
		var r := _resolve(units, { "돌격수1": MID, "보스": MID + E + E }, {}, seed)
		var err := _expect(r, { "돌격수1": MID, "유적 파수기": MID + E + NW, "돌격수2": MID + E, "보스": MID + E + E,
				"바위 갑각수1": MID + SE, "바위 갑각수2": MID + SW })
		if err == "" and r.hits.size() != 2:
			err = "연쇄 수 %d != 2" % r.hits.size()
		if err == "":
			var h1: int = r.hits[0].get("유적 파수기", 0)
			var h2: int = r.hits[1].get("유적 파수기", 0)
			if h1 < 2 or h1 > 3 or h2 < 2 or h2 > 3:
				err = "연쇄별 유적 파수기 충돌 횟수 %d / %d (각각 2~3 기대)" % [h1, h2]
		if err != "":
			return "시드 %d: %s" % [seed, err]
	return ""


func test_swap_and_rotation_no_collision() -> String:
	var r := _resolve({ "돌격수": [MID, 5], "사수": [MID + E, 2] }, { "돌격수": MID + E, "사수": MID })
	var err := _expect(r, { "돌격수": MID + E, "사수": MID })
	if err == "" and not r.events.is_empty():
		err = "자리 교환에서 충돌 이벤트 발생"
	if err != "":
		return err
	# 회전: A→B, B→C, C→A (세 칸이 서로 인접)
	var a := MID
	var b := MID + E
	var c := MID + NE
	r = _resolve({ "A": [a, 2], "B": [b, 2], "C": [c, 2] }, { "A": b, "B": c, "C": a })
	err = _expect(r, { "A": b, "B": c, "C": a })
	if err == "" and not r.events.is_empty():
		err = "회전 이동에서 충돌 이벤트 발생"
	return err


func test_random_always_terminates_one_per_tile() -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1118
	var tiles := _tiles(6, 5)
	var tile_list := tiles.keys()
	for iter in 400:
		tile_list.shuffle()
		var n := rng.randi_range(2, 14)
		var start := {}
		var power := {}
		var targets := {}
		for i in n:
			start[i] = tile_list[i]
			power[i] = rng.randi_range(1, 7)
			if rng.randf() < 0.8:
				var options: Array = HexGrid.neighbors(tile_list[i]).filter(func(h: Vector2i) -> bool: return tiles.has(h))
				targets[i] = options[rng.randi_range(0, options.size() - 1)]
		var r := CollisionResolver.resolve(start, targets, power, tiles, rng)
		var seen := {}
		for k in r.positions:
			var hex: Vector2i = r.positions[k]
			if seen.has(hex):
				return "반복 %d: 칸 %s 에 2명 이상" % [iter, hex]
			if not tiles.has(hex):
				return "반복 %d: 맵 밖 위치 %s" % [iter, hex]
			seen[hex] = true
		if r.positions.size() + r.removed.size() != n:
			return "반복 %d: 캐릭터 수 불일치" % iter
		if r.events.size() > n * CollisionResolver.REMOVE_HITS * 6:
			return "반복 %d: 이벤트가 너무 많음 %d" % [iter, r.events.size()]
	return ""


func test_predict_overlaps_marks() -> String:
	var start := { "돌격수": MID, "사수": MID + E + E, "유적 파수기": MID + E + NE, "바위 갑각수": MID + W + W }
	# 돌격수·사수 → MID+E (화살표 2개), 바위 갑각수 → 유적 파수기 없는 칸... 유적 파수기(명령 없음) 칸으로 이동
	var targets := { "돌격수": MID + E, "사수": MID + E, "바위 갑각수": MID + W }
	var p := CollisionResolver.predict_overlaps(start, targets)
	if p.get(MID + E, 0) != 2:
		return "같은 칸 화살표 2개 → 마커 없음: %s" % p
	if p.size() != 1:
		return "빈 칸 이동에 마커: %s" % p
	targets = { "바위 갑각수": MID + E + NE }  # 명령 없는 유적 파수기 칸 (거리 무시, 표시 규칙만)
	p = CollisionResolver.predict_overlaps(start, targets)
	if p.get(MID + E + NE, 0) != 2:
		return "명령 없는 캐릭터 칸 → 마커 없음: %s" % p
	# 자리 교환·떠날 예정인 칸은 표시 안 함
	p = CollisionResolver.predict_overlaps(start, { "돌격수": MID + E + NE, "유적 파수기": MID })
	if not p.is_empty():
		return "자리 교환에 마커: %s" % p
	return ""


# --- 게임 연결 -------------------------------------------------------------

## 관측수(I-011, 돌격수 W 칸)를 맵 구석으로 — 돌격수 옆 칸을 쓰는 테스트용.
func _move_observer_away(main: Node2D) -> void:
	main.map.place_character(_unit(main, "관측수"), HexGrid.offset_to_axial(0, 8))


func _order_move(main: Node2D, ch: Character, target: Vector2i) -> void:
	main.select_character(ch)
	main.begin_action(ch.actions[0])
	main._on_tile_clicked(target, MOUSE_BUTTON_LEFT)


func test_collision_power_values_and_display() -> String:
	var main := _make_main()
	var expected := { "돌격수": 6, "사수": 2, "척탄수": 2, "유적 파수기": 3, "바위 갑각수": 7 }  # 황동 흉갑 +1 반영 (I-004)
	var err := ""
	for n in expected:
		if _unit(main, n).collision_power != expected[n]:
			err = "%s 충돌력 %d != %d" % [n, _unit(main, n).collision_power, expected[n]]
	var warrior := _unit(main, "돌격수")
	main.select_character(warrior)
	if err == "" and not main.status_panel.get_info_text().contains("충돌력 6 (이동 시 +2)"):
		err = "정보 패널: %s" % main.status_panel.get_info_text()
	main.deselect()
	main._on_hovered_tile_changed(warrior.tile, true)
	if err == "" and not main.info_label.text.contains("· 충돌력 6"):
		err = "호버: %s" % main.info_label.text
	main.queue_free()
	return err


func test_click_character_in_range_gives_order() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	var goblin := _unit(main, "유적 파수기")
	main.map.place_character(goblin, warrior.tile + E)
	main.select_character(warrior)
	main.begin_action(warrior.actions[0])
	var err := ""
	if not goblin.tile in main.map.get_highlights():
		err = "적이 있는 인접 칸이 하이라이트되지 않음"
	main._on_tile_clicked(goblin.tile, MOUSE_BUTTON_LEFT)
	if err == "":
		var order: Order = main.turns.get_order(warrior)
		if order == null or order.target != goblin.tile:
			err = "범위 안 캐릭터 클릭이 명령 접수가 아님"
		elif main.selected == goblin:
			err = "범위 안 캐릭터가 선택됨"
	main.queue_free()
	return err


func test_warning_marker_and_hover_update() -> String:
	var main := _make_main()
	_move_observer_away(main)
	var warrior := _unit(main, "돌격수")
	var goblin := _unit(main, "유적 파수기")
	main.map.place_character(goblin, warrior.tile + E)
	_order_move(main, warrior, goblin.tile)
	var err := ""
	var warns: Dictionary = main.map.get_collision_warnings()
	if warns.get(goblin.tile, 0) != 2:
		err = "명령 없는 캐릭터 칸에 `!` 없음: %s" % warns
	main._on_hovered_tile_changed(goblin.tile, true)
	if err == "" and not main.info_label.text.contains("충돌 예상 (2명)"):
		err = "호버에 충돌 예상 없음: %s" % main.info_label.text
	# 행동 버튼으로 기존 명령 취소 → 마커 사라짐
	main.select_character(warrior)
	main.begin_action(warrior.actions[0])
	if err == "" and not main.map.get_collision_warnings().is_empty():
		err = "명령 취소 후 마커가 남음"
	# 다른 칸으로 교체 → 마커 없음
	main._on_tile_clicked(warrior.tile + W, MOUSE_BUTTON_LEFT)
	if err == "" and not main.map.get_collision_warnings().is_empty():
		err = "빈 칸으로 교체 후 마커가 남음"
	main.queue_free()
	return err


func test_execute_pushes_and_turn_advances_after_effects() -> String:
	var main := _make_main()
	var warrior := _unit(main, "돌격수")
	var goblin := _unit(main, "유적 파수기")
	var start := warrior.tile
	main.map.place_character(goblin, start + E)
	_order_move(main, warrior, goblin.tile)
	_force_order(main, ["돌격수"])  # I-019: 돌격수 차례가 맨 앞
	main.execute_orders()
	await get_tree().create_timer(0.1).timeout  # 연출 도중 (R-041: 결과는 계산 때 바로 확정, 화면은 뒤따름)
	var err := ""
	if warrior.tile != start + E:
		err = "결과가 바로 확정되지 않음 (돌격수 칸 %s)" % warrior.tile
	elif goblin.position != main.map.tile_to_local(start + E):
		err = "밀리는 연출이 이동 연출보다 먼저 시작됨"
	elif main.turns.turn != 1:
		err = "연출 중 턴이 넘어감"
	while main.state == main.State.BUSY:
		await get_tree().process_frame
	if err == "":
		# 돌격수의 첫 행동은 도약 (I-018: 밀림 방향 무작위) → 유적 파수기는 이웃 칸 어딘가로
		if warrior.tile != start + E or HexGrid.distance(goblin.tile, start + E) != 1:
			err = "결과 위치: 돌격수 %s 유적 파수기 %s" % [warrior.tile, goblin.tile]
		elif goblin.position != main.map.tile_to_local(goblin.tile):
			err = "유적 파수기 화면 위치가 칸과 다름"
		elif main.turns.turn != 1 or main.turns.phase != 2:
			err = "페이즈가 넘어가지 않음"
	main.queue_free()
	return err


func test_removed_character_gone_everywhere() -> String:
	var main := _make_main()
	_move_observer_away(main)
	var map: HexMap = main.map
	var warrior := _unit(main, "돌격수")
	var goblin := _unit(main, "유적 파수기")
	var orc := _unit(main, "바위 갑각수")
	var a := warrior.tile + E
	map.place_character(goblin, a)
	# 유적 파수기 주변 6칸을 강한 캐릭터로 막는다 (바위 갑각수 + 추가 바위 갑각수 5). 돌격수는 두 칸 밖에서 도약 (I-019: 이동은 하나씩)
	map.place_character(orc, a + E)
	var w_from := warrior.tile
	map.place_character(warrior, a + W * 2)
	for d in [SE, NE, SW, NW, W]:
		var extra := Character.create("바위 갑각수", Character.Team.ENEMY)
		map.place_character(extra, a + d)
	main.turns.clear_enemy_plans()
	main.turns.set_order(Order.new(warrior, warrior.get_action("leap"), a))
	await _execute(main)
	var err := ""
	var names := map.get_characters().map(func(c: Character) -> String: return c.display_name)
	if is_instance_valid(goblin) and goblin.is_inside_tree():
		err = "유적 파수기 노드가 남아 있음"
	elif "유적 파수기" in names:
		err = "맵 점유 목록에 남아 있음"
	elif map.get_character_at(a) != warrior:
		err = "돌격수가 칸을 차지하지 않음"
	elif main.turns.last_result.removed.size() != 1:
		err = "제거 수 %d" % main.turns.last_result.removed.size()
	main._on_hovered_tile_changed(a, true)
	if err == "" and main.info_label.text.contains("유적 파수기"):
		err = "호버에 제거된 캐릭터 표시"
	main.queue_free()
	return err


func test_removed_character_order_and_selection_cleared() -> String:
	var main := _make_main()
	var turns: TurnManager = main.turns
	var ch := _unit(main, "사수")
	turns.set_order(Order.new(ch, ch.actions[0], ch.tile + E))
	main.select_character(ch)
	turns._on_character_removed(ch)
	var err := ""
	if turns.get_order(ch) != null:
		err = "제거된 캐릭터의 명령이 남음"
	elif main.selected != null or main.state != main.State.IDLE:
		err = "제거된 캐릭터가 선택된 채로 남음"
	main.queue_free()
	return err


## I-017 사슬 규칙 (순수 계산): 머리 H·몸통 B·꼬리 T 가 MID 에서 동쪽으로 한 줄 (왼쪽을 봄).
func test_resolver_chain_pure() -> String:
	var E := Vector2i(1, 0)
	var W := Vector2i(-1, 0)
	var chain := { "chain": { "B": "H", "T": "B" } }
	var power := { "H": 6, "B": 6, "T": 6, "F": 20 }
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	# ③ 양보 + ② 따라오기: 머리가 서쪽으로 헤엄 (몸통·꼬리 따라옴) → 센 F 에 져서 뒤로 → 몸통 양보, 꼬리 양보
	var start := { "H": MID, "B": MID + E, "T": MID + E * 2, "F": MID + W }
	var targets := { "H": MID + W, "B": MID, "T": MID + E }
	var r := CollisionResolver.resolve(start, targets, power, _tiles(), rng, chain)
	var err := _expect(r, { "H": MID, "B": MID + E, "T": MID + E * 2, "F": MID + W })
	if err != "":
		return "머리 밀림: " + err
	for e: Dictionary in r.events:
		if e.type in ["clash", "bump"] and e.char in ["H", "B", "T"] and e.other in ["H", "B", "T"]:
			return "같은 생명체끼리 충돌 이벤트: %s" % [e]
		if e.type == "overlap" and (e.chars as Array).filter(func(k: String) -> bool: return k in ["H", "B", "T"]).size() > 1:
			return "같은 생명체끼리 겹침 이벤트: %s" % [e]
	# ① 휘어지는 밀림: 꼬리를 북동쪽으로 밀침 → 몸통 이웃을 유지하는 칸 (MID + (2,-1))
	# (새 밀치기 — 밀치는 쪽은 충돌력 20 인 F, 멀리 둠)
	var pos := { "H": MID, "B": MID + E, "T": MID + E * 2, "F": MID + W * 4 }
	r = CollisionResolver.resolve_pushes(pos, {}, [["T", 1, "F"]], power, _tiles(), rng, chain)
	err = _expect(r, { "H": MID, "B": MID + E, "T": MID + Vector2i(2, -1) })
	if err != "":
		return "꼬리 밀침: " + err
	# 몸통을 북동쪽으로 밀침 → 머리 이웃 (MID + (1,-1)), 꼬리는 몸통이 떠난 칸으로 따라옴
	r = CollisionResolver.resolve_pushes(pos, {}, [["B", 1, "F"]], power, _tiles(), rng, chain)
	err = _expect(r, { "H": MID, "B": MID + Vector2i(1, -1), "T": MID + E })
	if err != "":
		return "몸통 밀침: " + err
	# 머리를 북쪽(NW)으로 밀침 → 몸통이 머리가 떠난 칸으로, 꼬리가 몸통이 떠난 칸으로
	r = CollisionResolver.resolve_pushes(pos, {}, [["H", 2, "F"]], power, _tiles(), rng, chain)
	err = _expect(r, { "H": MID + Vector2i(0, -1), "B": MID, "T": MID + E })
	if err != "":
		return "머리 밀침: " + err
	return ""
