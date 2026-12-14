extends Node
## 웹 검증 도구(tools/verify_web.js)용 질의 창구 (autoload: WebDebug). 웹 빌드에서만 동작.
## 플레이어용 기능이 아님. 매 프레임 하는 일 없음 (질의가 올 때만 계산).
##   window.godotReady = true          — 메인 씬 준비 + 시작 prewarm 이 끝남
##   window.godotQuery(kind, argJson)   — 결과 JSON 문자열을 window.godotResult 에 기록 (동기)
##     "tile"   [열, 행]   → [x, y]  타일 중심의 화면(브라우저) 좌표
##     "unit"   "이름"     → [x, y]  캐릭터의 화면 좌표
##     "button" "글자"     → [x, y]  화면 안에 보이는 버튼 중 글자가 같거나(우선) 포함하는 버튼 중심
##     "state"             → { state, turn, orders, outcome, units: { 이름: [열, 행] }, hp: { 이름: HP }, structures: [[열, 행, 체력]], hazard: { zone, detected, remaining } 또는 null }
##     "arrange" {이름: [열, 행] 또는 null, "심해 장어": [열, 행, 방향] 또는 null (I-017 생명체 전체)} → 배치 변경 (null = 맵에서 뺌) + 적 명령 다시 결정. 검증 시나리오 준비용, 대기 상태에서만
##                                         → 바뀐 state (실패 시 null)
##   찾지 못하면 null.
## 기획: design/systems/debug_tools.md

const READY_FRAMES := 10  ## 메인 씬의 prewarm(2프레임) 이 끝날 때까지 여유

var _callback: JavaScriptObject


func _ready() -> void:
	if not OS.has_feature("web"):
		return
	_callback = JavaScriptBridge.create_callback(_on_query)
	var window := JavaScriptBridge.get_interface("window")
	window.godotQuery = _callback
	for i in READY_FRAMES:
		await get_tree().process_frame
	window.godotReady = true


func _on_query(args: Array) -> void:
	var kind := str(args[0]) if args.size() > 0 else ""
	var arg: Variant = JSON.parse_string(str(args[1])) if args.size() > 1 else null
	JavaScriptBridge.get_interface("window").godotResult = JSON.stringify(query(kind, arg))


## 질의 처리. scene 을 주면 그 메인 씬을 대상으로 (테스트용), 없으면 현재 씬.
func query(kind: String, arg: Variant, scene: Node = null) -> Variant:
	var main := scene if scene else get_tree().current_scene
	if main == null or not "map" in main:
		return null
	var map: HexMap = main.map
	match kind:
		"tile":
			if not arg is Array or arg.size() < 2:
				return null
			var hex := HexGrid.offset_to_axial(int(arg[0]), int(arg[1]))
			return _point(map.get_global_transform_with_canvas() * map.tile_to_local(hex))
		"unit":
			for ch in map.get_characters():
				if ch.display_name == str(arg):
					return _point(ch.get_global_transform_with_canvas() * Vector2.ZERO)
			return null
		"button":
			var b := _find_button(main, str(arg))
			if b == null:
				return null
			return _point(b.get_global_transform_with_canvas() * (b.size / 2.0))
		"state":
			var units := {}
			var hp := {}
			var structures: Array = []  # [[열, 행, 체력]] (행, 열) 순 (I-013)
			for ch in map.get_characters():
				var off := HexGrid.axial_to_offset(ch.tile)
				var key := ch.display_name
				if ch.is_structure():  # 구조물은 같은 이름이 여럿 → `암초(5,4)` (I-013)
					key = "%s(%d,%d)" % [ch.display_name, off.x, off.y]
				units[key] = [off.x, off.y]
				hp[key] = ch.hp
				if ch.is_structure():
					structures.append([off.x, off.y, ch.hp])
			structures.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1] or (a[1] == b[1] and a[0] < b[0]))
			return {
				"state": main.State.keys()[main.state],
				"turn": main.turns.turn,
				"phase": main.turns.phase,
				"outcome": TurnManager.Outcome.keys()[main.turns.outcome],
				"orders": main.turns.order_count(),
				"units": units,
				"hp": hp,
				"structures": structures,
				"hazard": _hazard(main.turns),
				"order": main.turns.last_queue,  # 마지막 페이즈 처리 순서표 (I-019)
			}
		"arrange":
			if not arg is Dictionary or main.state != main.State.IDLE:
				return null
			var by_name := {}
			for ch in map.get_characters():
				by_name[ch.display_name] = ch
				if ch is GiantPart and (ch as GiantPart).is_head():
					by_name[(ch as GiantPart).creature_name] = ch  # 거대 생명체 이름 → 머리 (I-017)
			for n: String in arg:
				var ch: Character = by_name.get(n)
				if ch == null:
					return null
				var to: Variant = arg[n]
				if ch is GiantPart and n == (ch as GiantPart).creature_name:
					# 거대 생명체 전체: null = 모두 뺌, [열, 행, 방향] = 머리 기준 재배치
					var g := ch as GiantPart
					for m in g.cells():
						map.remove_character(m)
					if to == null:
						for m in g.cells():
							m.queue_free()
						continue
					var hex := HexGrid.offset_to_axial(int(to[0]), int(to[1]))
					var f: int = int(to[2]) if to.size() > 2 else g.facing
					if not (g.place_rigid(map, hex, f) if g.is_rigid() else g.place_on(map, hex, f)):
						return null  # 강체형은 [중심 열, 행, 방향] (I-017 2부)
					continue
				if to == null:
					map.remove_character(ch)
					ch.queue_free()
				else:
					if not map.place_character(ch, HexGrid.offset_to_axial(int(to[0]), int(to[1]))):
						return null  # 이미 다른 캐릭터가 있는 칸
			main._on_orders_changed()
			main._start_enemy_phase()  # 바뀐 배치로 적 명령을 다시 정함
			return query("state", null, scene)
	return null


func _find_button(root: Node, text: String) -> Button:
	var partial: Button = null
	var view := get_viewport().get_visible_rect()
	for n in root.find_children("*", "Button", true, false):
		var b := n as Button
		# 숨었거나 화면 밖(닫힌 슬라이드 패널)의 버튼은 제외
		if not b.is_visible_in_tree() or not view.encloses(b.get_global_rect()):
			continue
		if b.text == text:
			return b
		if partial == null and b.text.contains(text):
			partial = b
	return partial


func _point(viewport_pos: Vector2) -> Array:
	var p := get_viewport().get_final_transform() * viewport_pos
	return [roundi(p.x), roundi(p.y)]


## 암초 융기 사건 (I-014): { zone: 칸 수, detected, remaining } 또는 null.
static func _hazard(turns: TurnManager) -> Variant:
	var ev := turns.reef_event
	if ev == null:
		return null
	return { "zone": ev.zone.size(), "detected": ev.detected, "remaining": ev.remaining() }
