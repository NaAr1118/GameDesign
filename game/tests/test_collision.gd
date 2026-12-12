extends Node
## I-001 캐릭터 충돌: 겹침 해소 계산(순수 함수) + 게임 연결(UI, 실행, 제거) 테스트.
## 방향 (axial): E(1,0) NE(1,-1) NW(0,-1) W(-1,0) SW(-1,1) SE(0,1)

const E := Vector2i(1, 0)
const NE := Vector2i(1, -1)
const NW := Vector2i(0, -1)
const W := Vector2i(-1, 0)
const SW := Vector2i(-1, 1)
const SE := Vector2i(0, 1)

## 맵 중앙 근처 기준 칸 (offset 5,4)
var O := HexGrid.offset_to_axial(5, 4)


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
	# 전사(5+2=7) → 서 있는 고블린(3) 칸. 고블린은 전사 진입 방향(E)으로 1칸
	var r := _resolve({ "전사": [O + W, 5], "고블린": [O, 3] }, { "전사": O })
	var err := _expect(r, { "전사": O, "고블린": O + E })
	if err == "" and _count(r, "overlap") != 1:
		err = "겹침 이벤트 %d" % _count(r, "overlap")
	return err


func test_arrival_weaker_goes_back_to_start() -> String:
	# 궁수(2+2=4) → 오크(6) 칸. 오크가 주인, 궁수는 출발 칸으로
	var r := _resolve({ "궁수": [O + W, 2], "오크": [O, 6] }, { "궁수": O })
	return _expect(r, { "궁수": O + W, "오크": O })


func test_tie_with_original_original_wins() -> String:
	# 도착(1+2=3) vs 원래(3) 동점 → 원래 캐릭터 승
	var r := _resolve({ "A": [O + W, 1], "B": [O, 3] }, { "A": O })
	return _expect(r, { "A": O + W, "B": O })


func test_arrivals_tie_no_owner_both_back() -> String:
	# 궁수(4)와 마법사(4)가 같은 빈 칸으로 → 주인 없음, 각자 출발 칸으로
	var r := _resolve({ "궁수": [O + W, 2], "마법사": [O + E, 2] }, { "궁수": O, "마법사": O })
	return _expect(r, { "궁수": O + W, "마법사": O + E })


func test_arrivals_stronger_owner_pushes_other_in_owner_direction() -> String:
	# 전사(7) W→O, 궁수(4) NW 쪽에서 → O. 전사가 주인, 궁수는 전사 진입 방향(E)으로
	var r := _resolve({ "전사": [O + W, 5], "궁수": [O + NW, 2] }, { "전사": O, "궁수": O })
	return _expect(r, { "전사": O, "궁수": O + E })


func test_second_try_random_side() -> String:
	# 앞(E) 오크에 막힘 → 2차: 양옆(SE / NE) 중 랜덤. 둘 다 비었으면 두 결과가 모두 나와야 함
	var units := { "전사": [O + W, 5], "고블린": [O, 3], "오크1": [O + E, 6] }
	var seen := _outcomes(units, { "전사": O }, ["고블린"])
	var se := "고블린=%s" % (O + SE)
	var ne := "고블린=%s" % (O + NE)
	if seen.size() != 2 or not seen.has(se) or not seen.has(ne):
		return "양옆 랜덤 결과가 SE/NE 둘 다 나오지 않음: %s" % seen
	return ""


func test_second_try_blocked_side_then_nearest_empty() -> String:
	# 앞(E) 오크1, 오른쪽 앞(SE) 오크2: 랜덤으로 SE 를 고르면 부딪힌 뒤(3차) 가장 가까운 빈 칸 NE.
	# NE 를 고르면 바로 NE. → 위치는 항상 NE, 막힘은 1번 또는 2번 (둘 다 나와야 함)
	var units := { "전사": [O + W, 5], "고블린": [O, 3], "오크1": [O + E, 6], "오크2": [O + SE, 6] }
	var bumps := {}
	for seed in 60:
		var r := _resolve(units, { "전사": O }, {}, seed)
		var err := _expect(r, { "고블린": O + NE, "오크2": O + SE })
		if err != "":
			return "시드 %d: %s" % [seed, err]
		bumps[_count(r, "bump")] = true
	if bumps.keys().size() != 2 or not bumps.has(1) or not bumps.has(2):
		return "막힘 횟수 분포 %s (1, 2 기대)" % bumps.keys()
	return ""


func test_front_weaker_pushed_in_chain() -> String:
	# 1차는 앞: 앞(E) 궁수(2) < 고블린(3) → 고블린이 들어가고 궁수가 E 로 연쇄 밀림
	var r := _resolve({ "전사": [O + W, 5], "고블린": [O, 3], "궁수": [O + E, 2] }, { "전사": O })
	return _expect(r, { "전사": O, "고블린": O + E, "궁수": O + E + E })


func test_second_try_pushes_weaker_side() -> String:
	# 앞(E) 오크에 막힘 → 2차 랜덤으로 고른 옆 칸에 약한 캐릭터 → 밀어내고 들어감 (그 캐릭터는 같은 방향으로 연쇄)
	var units := { "전사": [O + W, 5], "고블린": [O, 3], "오크": [O + E, 6], "궁수1": [O + SE, 2], "궁수2": [O + NE, 2] }
	var seen := _outcomes(units, { "전사": O }, ["고블린", "궁수1", "궁수2"])
	var a := "고블린=%s, 궁수1=%s, 궁수2=%s" % [O + SE, O + SE + SE, O + NE]
	var b := "고블린=%s, 궁수1=%s, 궁수2=%s" % [O + NE, O + SE, O + NE + NE]
	if seen.size() != 2 or not seen.has(a) or not seen.has(b):
		return "결과 %s" % seen
	return ""


func test_third_try_nearest_empty_first() -> String:
	# 앞·양옆 모두 강함 → 2차에서 한쪽에 부딪힘 → 3차: 가까운 순(앞 → 양옆 앞 → 양옆 뒤 → 뒤)
	# 오른쪽 뒤(SW) 강함, 왼쪽 뒤(NW) 빈 칸, 뒤(W, 전사 출발 칸) 빈 칸 → 더 가까운 NW
	var units := { "전사": [O + W, 5], "고블린": [O, 3],
			"오크1": [O + E, 6], "오크2": [O + SE, 6], "오크3": [O + NE, 6], "오크4": [O + SW, 6] }
	for seed in 30:
		var r := _resolve(units, { "전사": O }, {}, seed)
		var err := _expect(r, { "고블린": O + NW })
		if err == "" and _count(r, "bump") != 2:
			err = "막힘 %d번 != 2 (앞 + 옆 하나)" % _count(r, "bump")
		if err != "":
			return "시드 %d: %s" % [seed, err]
	return ""


func test_pinned_character_removed_on_fifth_hit() -> String:
	# 갇힘: 고블린 주변 6칸이 모두 강한 캐릭터 (뒤 = 전사 출발 칸은 오크Z 가 들어와 채움)
	# 1(겹침) + 1(앞) + 1(2차 옆) + 2(3차 랜덤 캐릭터) = 5회째 제거 — 시드와 관계없이 항상
	var units := { "전사": [O + W, 5], "오크Z": [O + W + W, 6], "고블린": [O, 3],
			"오크1": [O + E, 6], "오크2": [O + SE, 6], "오크3": [O + NE, 6], "오크4": [O + SW, 6], "오크5": [O + NW, 6] }
	for seed in 30:
		var r := _resolve(units, { "전사": O, "오크Z": O + W }, {}, seed)
		var err := _expect(r, { "전사": O, "오크Z": O + W, "오크1": O + E }, ["고블린"])
		if err == "" and _count(r, "bump") != 4:
			err = "막힘 %d번 != 4" % _count(r, "bump")
		if err == "":
			var first: Vector2i = r.events.filter(func(e: Dictionary) -> bool: return e.type == "bump")[0].to
			if first != O + E:
				err = "첫 충돌이 앞이 아님: %s" % first
		if err == "" and r.events.back().type != "remove":
			err = "마지막 이벤트가 제거가 아님"
		if err != "":
			return "시드 %d: %s" % [seed, err]
	return ""


func test_third_try_random_character_win_pushes_it() -> String:
	# 빈 칸 없음: 주변 5칸 강함 + 오른쪽 뒤(SW)에 약한 마법사(1) → 3차는 인접 캐릭터 중 랜덤.
	# 마법사를 고르면 이겨서 들어가고 마법사가 SW 로 연쇄 밀림, 아니면 부딪힘 → 5회째 제거.
	var units := { "전사": [O + W, 5], "오크Z": [O + W + W, 6], "고블린": [O, 3],
			"오크1": [O + E, 6], "오크2": [O + SE, 6], "오크3": [O + NE, 6], "마법사": [O + SW, 1], "오크5": [O + NW, 6] }
	var seen := _outcomes(units, { "전사": O, "오크Z": O + W }, ["고블린", "마법사"])
	var win := "고블린=%s, 마법사=%s" % [O + SW, O + SW + SW]
	var lose := "고블린=제거, 마법사=%s" % (O + SW)
	for k in seen:
		if k != win and k != lose:
			return "허용되지 않은 결과: %s" % k
	if not seen.has(win) or not seen.has(lose):
		return "두 결과(이김/제거)가 모두 나오지 않음: %s" % seen
	return ""


func test_trapped_moves_into_tile_when_blocker_removed() -> String:
	# 구석 c(0,0): 보스(9, 원래) 가 주인, 진 캐릭터는 각자 출발 칸 쪽으로 밀림.
	# 마법사Y(4): 앞(c+SE) W(2+2) 막힘 → 2차 옆은 c+E 뿐, Z(1+2) < 4 → 밀어내고 들어감 (Y 3회)
	# 궁수L(3): 앞(c+E) Y 막힘(Y 4회) → 2차 옆 c+SE 의 W 막힘 → 3차 랜덤 캐릭터: Y 를 고르면 Y 5회 제거 → 빈 c+E 로 이동
	var c := HexGrid.offset_to_axial(0, 0)
	var units := {
		"보스": [c, 9], "마법사Y": [c + SE, 4], "W": [c + SE + SE, 2], "궁수L": [c + E, 3], "Z": [c + E + E, 1],
	}
	var orders := { "마법사Y": c, "W": c + SE, "궁수L": c, "Z": c + E }
	var seen := _outcomes(units, orders, ["궁수L", "마법사Y", "Z"])
	var moved := "궁수L=%s, 마법사Y=제거, Z=%s" % [c + E, c + E + E]
	if not seen.has(moved):
		return "막던 캐릭터가 제거된 뒤 그 칸으로 이동하는 결과가 없음: %s" % seen
	return ""


func test_off_map_excluded_no_wall_hits() -> String:
	# 구석 (0,0): 고블린이 W 로 밀림 → 앞·양옆 맵 밖(2차 후보 없음) → 3차: 양옆 뒤 중 맵 안은 SE 뿐 (벽 충돌 없음)
	var corner := HexGrid.offset_to_axial(0, 0)
	var r := _resolve({ "전사": [corner + E, 5], "고블린": [corner, 3] }, { "전사": corner })
	var err := _expect(r, { "전사": corner, "고블린": corner + SE })
	if err == "" and _count(r, "bump") != 0:
		err = "벽/캐릭터 충돌 %d번 != 0" % _count(r, "bump")
	if err == "" and r.hits[0].get("고블린", 0) != 1:
		err = "고블린 충돌 횟수 %s != 1 (겹침만)" % r.hits[0]
	return err


func test_even_row_left_edge_not_removed() -> String:
	# 짝수 행 왼쪽 끝 (0,4): 앞·양옆 맵 밖 → 3차: 양옆 뒤(NE / SE) 중 랜덤 빈 칸. 제거되지 않고 벽 충돌 없음
	var edge := HexGrid.offset_to_axial(0, 4)
	var seen := _outcomes({ "전사": [edge + E, 5], "고블린": [edge, 3] }, { "전사": edge }, ["고블린"])
	var ne := "고블린=%s" % (edge + NE)
	var se := "고블린=%s" % (edge + SE)
	if seen.size() != 2 or not seen.has(ne) or not seen.has(se):
		return "결과 %s (NE/SE 둘 다 기대)" % seen
	return ""


func test_front_off_map_random_side_without_collision() -> String:
	# 홀수 행 왼쪽 끝 (0,3): 앞(W) 맵 밖 → 충돌 없이 2차: 양옆(NW / SW) 중 랜덤
	var edge := HexGrid.offset_to_axial(0, 3)
	var units := { "전사": [edge + E, 5], "고블린": [edge, 3] }
	var seen := _outcomes(units, { "전사": edge }, ["고블린"])
	if seen.size() != 2 or not seen.has("고블린=%s" % (edge + NW)) or not seen.has("고블린=%s" % (edge + SW)):
		return "결과 %s (NW/SW 둘 다 기대)" % seen
	for seed in 10:
		if _count(_resolve(units, { "전사": edge }, {}, seed), "bump") != 0:
			return "시드 %d: 충돌 이벤트 발생" % seed
	return ""


func test_hits_reset_per_chain() -> String:
	# 연쇄 1 (칸 O): 전사1 이 위(NW)에서 들어와 고블린을 SE 로 → 오크1 막힘 → 2차 옆(SW 오크2 / E 빈 칸) → 결국 E (고블린 2~3회)
	# 연쇄 2 (칸 O+2E): 보스(8+2)가 들어와 전사2 를 W 로 → 전사2(5) 가 고블린을 W 로 밀어냄
	#   → 고블린 앞(O) 전사1(7) 막힘 → 2차 옆(NW 빈 칸 / SW 오크1) → 결국 NW. 연쇄 2 의 횟수는 2~3 (누적 아님)
	var units := {
		"전사1": [O + NW, 5], "고블린": [O, 3], "오크1": [O + SE, 6], "오크2": [O + SW, 6],
		"전사2": [O + E + E, 5], "보스": [O + E + E + E, 8],
	}
	for seed in 30:
		var r := _resolve(units, { "전사1": O, "보스": O + E + E }, {}, seed)
		var err := _expect(r, { "전사1": O, "고블린": O + E + NW, "전사2": O + E, "보스": O + E + E,
				"오크1": O + SE, "오크2": O + SW })
		if err == "" and r.hits.size() != 2:
			err = "연쇄 수 %d != 2" % r.hits.size()
		if err == "":
			var h1: int = r.hits[0].get("고블린", 0)
			var h2: int = r.hits[1].get("고블린", 0)
			if h1 < 2 or h1 > 3 or h2 < 2 or h2 > 3:
				err = "연쇄별 고블린 충돌 횟수 %d / %d (각각 2~3 기대)" % [h1, h2]
		if err != "":
			return "시드 %d: %s" % [seed, err]
	return ""


func test_swap_and_rotation_no_collision() -> String:
	var r := _resolve({ "전사": [O, 5], "궁수": [O + E, 2] }, { "전사": O + E, "궁수": O })
	var err := _expect(r, { "전사": O + E, "궁수": O })
	if err == "" and not r.events.is_empty():
		err = "자리 교환에서 충돌 이벤트 발생"
	if err != "":
		return err
	# 회전: A→B, B→C, C→A (세 칸이 서로 인접)
	var a := O
	var b := O + E
	var c := O + NE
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
	var start := { "전사": O, "궁수": O + E + E, "고블린": O + E + NE, "오크": O + W + W }
	# 전사·궁수 → O+E (화살표 2개), 오크 → 고블린 없는 칸... 고블린(명령 없음) 칸으로 이동
	var targets := { "전사": O + E, "궁수": O + E, "오크": O + W }
	var p := CollisionResolver.predict_overlaps(start, targets)
	if p.get(O + E, 0) != 2:
		return "같은 칸 화살표 2개 → 마커 없음: %s" % p
	if p.size() != 1:
		return "빈 칸 이동에 마커: %s" % p
	targets = { "오크": O + E + NE }  # 명령 없는 고블린 칸 (거리 무시, 표시 규칙만)
	p = CollisionResolver.predict_overlaps(start, targets)
	if p.get(O + E + NE, 0) != 2:
		return "명령 없는 캐릭터 칸 → 마커 없음: %s" % p
	# 자리 교환·떠날 예정인 칸은 표시 안 함
	p = CollisionResolver.predict_overlaps(start, { "전사": O + E + NE, "고블린": O })
	if not p.is_empty():
		return "자리 교환에 마커: %s" % p
	return ""


# --- 게임 연결 -------------------------------------------------------------

func _make_main() -> Node2D:
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	return main


func _unit(main: Node2D, unit_name: String) -> Character:
	for ch in main.map.get_characters():
		if ch.display_name == unit_name:
			return ch
	return null


func _order_move(main: Node2D, ch: Character, target: Vector2i) -> void:
	main.select_character(ch)
	main.begin_action(ch.actions[0])
	main._on_tile_clicked(target, MOUSE_BUTTON_LEFT)


func _execute(main: Node2D) -> void:
	main.execute_orders()
	while main.state == main.State.BUSY:
		await get_tree().process_frame


func test_collision_power_values_and_display() -> String:
	var main := _make_main()
	var expected := { "전사": 6, "궁수": 2, "마법사": 2, "고블린": 3, "오크": 7 }  # 철갑 +1 반영 (I-004)
	var err := ""
	for n in expected:
		if _unit(main, n).collision_power != expected[n]:
			err = "%s 충돌력 %d != %d" % [n, _unit(main, n).collision_power, expected[n]]
	var warrior := _unit(main, "전사")
	main.select_character(warrior)
	if err == "" and not main.panel._info.text.contains("충돌력 6 (이동 시 +2)"):
		err = "정보 패널: %s" % main.panel._info.text
	main.deselect()
	main._on_hovered_tile_changed(warrior.tile, true)
	if err == "" and not main.info_label.text.contains("· 충돌력 6"):
		err = "호버: %s" % main.info_label.text
	main.queue_free()
	return err


func test_click_character_in_range_gives_order() -> String:
	var main := _make_main()
	var warrior := _unit(main, "전사")
	var goblin := _unit(main, "고블린")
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
	var warrior := _unit(main, "전사")
	var goblin := _unit(main, "고블린")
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
	var warrior := _unit(main, "전사")
	var goblin := _unit(main, "고블린")
	var start := warrior.tile
	main.map.place_character(goblin, start + E)
	_order_move(main, warrior, goblin.tile)
	main.execute_orders()
	await get_tree().create_timer(0.3).timeout  # 이동 직후: 겹쳐 있음
	var err := ""
	if main.map.get_characters_at(start + E).size() != 2:
		err = "이동 단계에서 칸 중심까지 겹치지 않음"
	elif main.turns.turn != 1:
		err = "연출 중 턴이 넘어감"
	while main.state == main.State.BUSY:
		await get_tree().process_frame
	if err == "":
		if warrior.tile != start + E or goblin.tile != start + E + E:
			err = "결과 위치: 전사 %s 고블린 %s" % [warrior.tile, goblin.tile]
		elif goblin.position != main.map.tile_to_local(goblin.tile):
			err = "고블린 화면 위치가 칸과 다름"
		elif main.turns.turn != 2:
			err = "턴이 넘어가지 않음"
	main.queue_free()
	return err


func test_removed_character_gone_everywhere() -> String:
	var main := _make_main()
	var map: HexMap = main.map
	var warrior := _unit(main, "전사")
	var goblin := _unit(main, "고블린")
	var orc := _unit(main, "오크")
	var a := warrior.tile + E
	map.place_character(goblin, a)
	# 고블린 주변 6칸을 강한 캐릭터로 막는다 (오크 + 추가 오크 4). 뒤(전사 출발 칸)는 오크Z 가 이동해 채움
	map.place_character(orc, a + E)
	for d in [SE, NE, SW, NW]:
		var extra := Character.create("오크", Character.Team.ENEMY)
		map.place_character(extra, a + d)
	var orc_z := Character.create("오크Z", Character.Team.ENEMY)
	map.place_character(orc_z, warrior.tile + W)
	main.turns.set_order(Order.new(orc_z, orc_z.actions[0], warrior.tile))
	_order_move(main, warrior, a)
	await _execute(main)
	var err := ""
	var names := map.get_characters().map(func(c: Character) -> String: return c.display_name)
	if is_instance_valid(goblin) and goblin.is_inside_tree():
		err = "고블린 노드가 남아 있음"
	elif "고블린" in names:
		err = "맵 점유 목록에 남아 있음"
	elif map.get_character_at(a) != warrior:
		err = "전사가 칸을 차지하지 않음"
	elif main.turns.last_result.removed.size() != 1:
		err = "제거 수 %d" % main.turns.last_result.removed.size()
	main._on_hovered_tile_changed(a, true)
	if err == "" and main.info_label.text.contains("고블린"):
		err = "호버에 제거된 캐릭터 표시"
	main.queue_free()
	return err


func test_removed_character_order_and_selection_cleared() -> String:
	var main := _make_main()
	var turns: TurnManager = main.turns
	var ch := _unit(main, "궁수")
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
