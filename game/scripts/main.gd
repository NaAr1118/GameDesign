extends Node2D
## 메인 씬: 헥사 맵 배치, 캐릭터 선택 → 정보 패널 → 명령 접수 → 명령 실행(페이즈) 흐름 관리.
## 한 턴 = 9페이즈 (I-010). 화면 위 `턴 N · 페이즈 s/9 · 명령 단계` + 태엽 다이얼.
## 기획: design/GDD.md, design/systems/selection.md, design/systems/turn.md

enum State {
	IDLE,       ## 선택 없음
	SELECTED,   ## 캐릭터 선택됨: 확대 + 정보 패널
	TARGETING,  ## 행동 대상 칸 선택 중: 확대 해제 + 대상 칸 하이라이트
	CHOOSING_SLOT,  ## 수리 대상 아군의 장비 선택 창이 열림 (I-008)
	BUSY,       ## 명령 실행 / 턴 배너 중: 입력 무시
	GAME_OVER,  ## 승부가 남: 모든 입력 무시 (새로고침으로 다시 시작)
}

## 결과 배너 문구
const OUTCOME_TITLES := {
	TurnManager.Outcome.VICTORY: "승리!",
	TurnManager.Outcome.DEFEAT: "패배",
	TurnManager.Outcome.DRAW: "무승부",
}
const RESULT_SUBTITLE := "%d턴 · 새로고침하면 다시 시작"
## 공격 대상 지정 중 아군이 있는 칸에 마우스를 올렸을 때 안내 문구에 덧붙임
const FRIENDLY_FIRE_HINT := "아군이 맞을 수 있습니다"
## 행군 대상 지정 안내 (I-018)
const PATH_HINT := "%s: 경로를 한 칸씩 고르세요 (최대 %d칸, 마지막 칸 다시 클릭 = 여기까지)   (범위 밖 클릭 / 우클릭 / ESC: 취소)"
## 무력화된 아군 선택 시 패널 안내 (I-007)
const INCAP_NOTE := "무력화됨 — %d페이즈 안에 수리하지 않으면 제거"
## 충전 중인 아군 선택 시 패널 안내 (I-010)
const CHARGE_NOTE := "충전 중: %s (%d/%d) — 명령할 수 없음"
## 남은 페이즈에 들어가지 않는 행동 버튼의 툴팁 (I-010)
const SHORT_TOOLTIP := "남은 페이즈 부족"
## 화면 위 턴·페이즈 표시
const PHASE_TEXT := "턴 %d · 페이즈 %d/%d · %s"
## 승부가 난 뒤 화면 위 표시 (단계 없음)
const PHASE_END_TEXT := "턴 %d · 페이즈 %d/%d"
const COMMAND_STAGE := "명령 단계"
const EXECUTE_STAGE := "수행 단계"
## 태엽 다이얼 위치: 화면 위 가운데에서 오른쪽으로 (px)
const DIAL_OFFSET := Vector2(190, 14)

## 암초 융기 징후 글자 (I-014)

## 선택 시 화면 확대 배율
const SELECT_ZOOM := 1.5
const CAMERA_DURATION := 0.35

## 시작 배치 (offset 좌표 col,row → 이름, 팀)
const START_UNITS := [
	{ "name": "돌격수", "team": Character.Team.PLAYER, "col": 2, "row": 3 },
	{ "name": "사수", "team": Character.Team.PLAYER, "col": 1, "row": 5 },
	{ "name": "척탄수", "team": Character.Team.PLAYER, "col": 2, "row": 6 },
	{ "name": "정비공", "team": Character.Team.PLAYER, "col": 1, "row": 4 },
	{ "name": "관측수", "team": Character.Team.PLAYER, "col": 1, "row": 3 },
	{ "name": "유적 파수기", "team": Character.Team.ENEMY, "col": 9, "row": 2 },
	{ "name": "바위 갑각수", "team": Character.Team.ENEMY, "col": 9, "row": 5 },
	{ "name": "유적 수복기", "team": Character.Team.ENEMY, "col": 10, "row": 4 },
]

var state: State = State.IDLE
var selected: Character
var pending_action: CharacterAction
var target_tiles: Array[Vector2i] = []
## 행군 대상 지정 중 고른 경로 (I-018, 출발 칸 제외)
var pending_path: Array[Vector2i] = []

var _camera_tween: Tween
## 수리 장비 선택 창 (UI 레이어에 코드로 추가) / 창을 연 대상 아군
var gear_picker: GearPicker
var repair_target: Character
## 태엽 다이얼 (UI 레이어에 코드로 추가, I-010)
var phase_dial: PhaseDial
## 암초 융기 징후 글자 (I-014, 보안 2단계 예고)
## 시작 시 환경 배너 (I-014). 테스트(GameTest)는 add_child 전에 false
var play_intro := true
var _hint_base := ""

@onready var map: HexMap = $HexMap
@onready var camera: Camera2D = $Camera
@onready var panel: ActionPanel = $UI/ActionPanel  ## 오른쪽: 전투 · 조작
@onready var status_panel: StatusPanel = $UI/StatusPanel  ## 왼쪽: 캐릭터 정보
@onready var title_label: Label = $UI/Title
@onready var build_label: Label = $UI/BuildLabel
@onready var info_label: Label = $UI/InfoLabel
@onready var hint_label: Label = $UI/HintLabel
@onready var turns: TurnManager = $TurnManager
@onready var execute_button: Button = $UI/ExecuteButton
@onready var turn_label: Label = $UI/TurnLabel
@onready var turn_banner: TurnBanner = $UI/TurnBanner


func _ready() -> void:
	build_label.text = BuildInfo.read()
	var reefs: Array[Vector2i] = []
	var reefrise: Array[int] = []
	var eel: Array[int] = []
	var crab: Array[int] = []
	var equips: Array = []
	if GiantPart.spawn_default:
		eel = [GiantPart.EEL_START.x, GiantPart.EEL_START.y, GiantPart.EEL_FACING]
		crab = [GiantPart.CRAB_START.x, GiantPart.CRAB_START.y, GiantPart.CRAB_FACING]
	if OS.has_feature("web"):  # 주소 뒤 ?seed=N → 난수 고정 (재현·검증용)
		var search: Variant = JavaScriptBridge.eval("window.location.search", true)
		var query := search as String if search is String else ""
		var fixed := parse_seed(query)
		if fixed >= 0:
			turns.set_seed(fixed)
		turns.security_bonus = parse_security(query)  # ?security=N (I-011)
		reefs = parse_reefs(query)  # ?reef=열,행;열,행 (I-013)
		if query.contains("env=off") or query.contains("uprising=0"):  # 환경 특성 끔 (I-014)
			turns.environment_enabled = false
		reefrise = parse_reefrise(query)  # ?reefrise=열,행,잠복 (I-014 검증용)
		if query.contains("eel=off"):  # 거대 생명체 끔 (I-017)
			eel = []
		elif not parse_eel(query).is_empty():  # ?eel=열,행,방향 (I-017 검증용)
			eel = parse_eel(query)
		if query.contains("crab=off"):  # 거대 게 끔 (I-017 2부)
			crab = []
		elif not parse_crab(query).is_empty():  # ?crab=열,행,방향 (중심 칸, I-017 2부 검증용)
			crab = parse_crab(query)
		turns.order_override = parse_order(query)  # ?order=이름,이름 (I-019 처리 순서 고정)
		equips = parse_equip(query)  # ?equip=이름:장비id (I-018 시험용)
	hint_label.visible = false
	for u in START_UNITS:
		var ch := Character.create(u.name, u.team)
		map.place_character(ch, HexGrid.offset_to_axial(u.col, u.row))
	if not eel.is_empty():  # 거대 생명체 (I-017): 심해 장어
		GiantPart.create_eel(Character.Team.ENEMY).place_on(map, HexGrid.offset_to_axial(eel[0], eel[1]), eel[2])
	if not crab.is_empty():  # 거대 생명체 강체형 (I-017 2부): 거대 게
		GiantPart.create_crab(Character.Team.ENEMY).place_rigid(map, HexGrid.offset_to_axial(crab[0], crab[1]), crab[2])
	for pair: Array in equips:
		for ch in map.get_characters():
			if ch.display_name == pair[0]:
				ch.replace_move_gear(pair[1])
	for hex in reefs:
		place_structure("reef", hex)
	map.hovered_tile_changed.connect(_on_hovered_tile_changed)
	map.tile_clicked.connect(_on_tile_clicked)
	map.map_dragged.connect(pan_camera)
	gear_picker = GearPicker.new()
	$UI.add_child(gear_picker)
	gear_picker.slot_chosen.connect(choose_slot)
	phase_dial = PhaseDial.new()
	phase_dial.name = "PhaseDial"
	$UI.add_child(phase_dial)
	phase_dial.anchor_left = 0.5
	phase_dial.anchor_right = 0.5
	phase_dial.offset_left = DIAL_OFFSET.x
	phase_dial.offset_top = DIAL_OFFSET.y
	phase_dial.offset_right = DIAL_OFFSET.x + phase_dial.size.x
	phase_dial.offset_bottom = DIAL_OFFSET.y + phase_dial.size.y
	# 암초 융기 징후 글자 (I-014): 화면 위 턴 표시 아래
	turn_label.text = phase_text(false)
	panel.action_pressed.connect(begin_action)
	panel.close_pressed.connect(deselect)
	turns.orders_changed.connect(_on_orders_changed)
	turns.character_removed.connect(_on_character_removed)
	execute_button.pressed.connect(execute_orders)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_center_map()
	camera.position = _overview_camera_position()
	_on_orders_changed()
	panel.prewarm(map.get_characters()[0])
	status_panel.prewarm(map.get_characters()[0])
	turn_banner.prewarm()
	CollisionPlayer.prewarm(map)
	DetectPlayer.prewarm(map)
	AttackPlayer.prewarm(map)
	gear_picker.prewarm(map.get_characters()[0])
	_prewarm_execute_button()
	turns.environment_changed.connect(_on_environment_changed)
	# 1턴 환경 특성 (I-014): 고정 사건(?reefrise) 또는 무작위
	if reefrise.size() == 3 and turns.environment_enabled:
		turns.force_reef_event(map, HexGrid.offset_to_axial(reefrise[0], reefrise[1]), reefrise[2])
	else:
		turns.start_turn_environment(map)
	_start_enemy_phase()
	if play_intro and turns.reef_event:
		_play_intro()


## 게임 시작 직후 환경 배너만 (1턴은 턴 배너 없음, I-014). 배너 중 입력 막힘.
func _play_intro() -> void:
	state = State.BUSY
	_refresh_execute_button()
	map.set_uprisings([])
	await turn_banner.play_environment(ReefUprising.BANNER_TEXT % turns.turn)
	_refresh_hazard(true)
	state = State.IDLE
	_refresh_execute_button()


# --- 상태 전환 (테스트에서도 직접 호출) ----------------------------------

func select_character(ch: Character) -> void:
	ch = ch.giant_head()  # 거대 생명체: 어느 부위를 눌러도 생명체(머리) 선택 (I-017)
	if selected and selected != ch:
		selected.selected = false
	selected = ch
	ch.selected = true
	pending_action = null
	target_tiles.clear()
	map.clear_highlights()
	hint_label.visible = false
	state = State.SELECTED
	if ch.is_structure():
		# 구조물 (I-013): 정보 패널(왼쪽)만 — 행동 버튼·확대 없음
		status_panel.show_character(ch)
		panel.slide_out()
		status_panel.slide_in()
		for label: Label in [title_label, info_label, build_label]:
			label.visible = false
		_update_scan_preview(ch.tile)  # 요격기 (I-015): 선택 중에도 요격 범위 미리보기
		_move_camera(_overview_camera_position(), 1.0)
		return
	_refresh_panel()
	_set_side_panels(true)
	_move_camera(focus_camera_position(ch.global_position, get_viewport_rect().size,
			SELECT_ZOOM, SlidePanel.WIDTH_RATIO, SlidePanel.WIDTH_RATIO), SELECT_ZOOM)


func deselect() -> void:
	if selected:
		selected.selected = false
	selected = null
	pending_action = null
	target_tiles.clear()
	map.clear_highlights()
	map.hide_area_preview()
	map.hide_scan_preview()
	map.hide_path_preview()
	pending_path.clear()
	gear_picker.close()
	repair_target = null
	hint_label.visible = false
	state = State.IDLE
	_set_side_panels(false)
	_move_camera(_overview_camera_position(), 1.0)
	_refresh_execute_button()


## 행동 버튼: 기존 명령 취소, 확대 해제, 패널 닫기, 대상 칸 표시.
func begin_action(action: CharacterAction) -> void:
	if state != State.SELECTED or not _can_command(selected):
		return
	if not selected.can_use_action(action) or not turns.fits_in_turn(action):
		return  # 장비 파괴됨 / 남은 페이즈 부족
	var tiles := action.get_target_tiles(map, selected)
	if tiles.is_empty():
		return
	# 명령은 '행동 버튼을 누른 시점'에 취소된다 (대상 지정을 취소해도 되살아나지 않음)
	var had_order := turns.get_order(selected) != null
	turns.cancel_order(selected)
	pending_action = action
	target_tiles = tiles
	pending_path.clear()
	state = State.TARGETING
	map.set_highlights(tiles, action is AttackAction, action is RepairAction or action is DetectAction or action is InstallAction)
	_set_side_panels(false)
	_hint_base = "%s: 대상 칸을 선택하세요   (범위 밖 클릭 / 우클릭 / ESC: 취소)" % action.display_name
	if action is RepairAction:
		_hint_base = "%s: 수리할 아군을 선택하세요   (범위 밖 클릭 / 우클릭 / ESC: 취소)" % action.display_name
	elif action is DetectAction:
		_hint_base = "%s: 탐지할 중심 칸을 선택하세요   (범위 밖 클릭 / 우클릭 / ESC: 취소)" % action.display_name
	elif action is InstallAction:
		_hint_base = "%s: 설치할 빈 칸을 선택하세요   (범위 밖 클릭 / 우클릭 / ESC: 취소)" % action.display_name
	elif action is PathMoveAction:  # I-018 행군
		_hint_base = PATH_HINT % [action.display_name, (action as PathMoveAction).max_steps]
	elif action is DashAction:  # I-018 돌진
		_hint_base = "%s: 방향을 고르세요 (인접 칸)   (범위 밖 클릭 / 우클릭 / ESC: 취소)" % action.display_name
	if had_order:
		_hint_base += "\n기존 명령은 취소되었습니다"
	hint_label.text = _hint_base
	hint_label.visible = true
	map.refresh_hover()
	_refresh_execute_button()
	_move_camera(_overview_camera_position(), 1.0)


## 대상 지정 취소 → 선택 완전 해제.
func cancel_targeting() -> void:
	if state == State.TARGETING:
		deselect()


## 대상 칸 확정 → 명령 접수 (실행은 '명령 실행' 버튼에서). 수리는 장비 선택 창을 연다.
func choose_target(hex: Vector2i) -> void:
	if pending_action is PathMoveAction and state == State.TARGETING:
		_choose_path_tile(hex)
		return
	if state not in [State.TARGETING, State.CHOOSING_SLOT] or not hex in target_tiles:
		return
	if pending_action is DashAction:  # 돌진 (I-018): 방향 = 지금 칸 → 고른 인접 칸, 경로 = 그 방향 칸들
		var dash := pending_action as DashAction
		var o := Order.new(selected, dash, hex)
		o.facing = CollisionResolver.direction_index(selected.tile, hex)
		o.path = dash.dash_path(map, selected.tile, o.facing)
		turns.set_order(o)
		deselect()
		return
	if pending_action is RepairAction:
		open_gear_picker(map.get_character_at(hex))
		return
	var target_char: Character = null
	if pending_action is AttackAction and (pending_action as AttackAction).is_object():
		target_char = map.get_character_at(hex)
	turns.set_order(Order.new(selected, pending_action, hex, target_char))
	deselect()


## 행군 경로 고르기 (I-018): 하이라이트 칸을 누르면 경로에 추가 (최대 칸 수면 접수), 경로 마지막 칸을 다시 누르면 그 길이로 접수.
func _choose_path_tile(hex: Vector2i) -> void:
	var pm := pending_action as PathMoveAction
	if not pending_path.is_empty() and hex == pending_path[pending_path.size() - 1]:
		_accept_path()
		return
	if not hex in target_tiles:
		return
	pending_path.append(hex)
	if pending_path.size() >= pm.max_steps:
		_accept_path()
		return
	target_tiles = pm.next_tiles(map, selected, pending_path)
	map.set_highlights(target_tiles)
	map.show_path_preview(pending_path)
	if target_tiles.is_empty():
		_accept_path()


func _accept_path() -> void:
	var o := Order.new(selected, pending_action, pending_path[pending_path.size() - 1])
	o.path = pending_path.duplicate()
	turns.set_order(o)
	deselect()


## 수리 대상 아군의 장비 선택 창을 연다 (그 캐릭터 옆).
func open_gear_picker(ch: Character) -> void:
	if ch == null:
		return
	repair_target = ch
	state = State.CHOOSING_SLOT
	gear_picker.open(ch, ch.get_global_transform_with_canvas().origin)


## 장비 선택 창에서 장비를 고름 → 수리 명령 접수.
func choose_slot(slot: int) -> void:
	if state != State.CHOOSING_SLOT or repair_target == null:
		return
	var order := Order.new(selected, pending_action, repair_target.tile, repair_target)
	order.slot = slot
	turns.set_order(order)
	deselect()


## 장비 선택 창 닫고 대상 지정 단계로 (우클릭 / ESC / 창 밖 클릭).
func back_to_targeting() -> void:
	if state != State.CHOOSING_SLOT:
		return
	gear_picker.close()
	repair_target = null
	state = State.TARGETING


## '명령 실행' 버튼: 수행 단계 → 다이얼 한 칸 풀림 → 다음 페이즈의 명령 단계.
## 턴이 바뀌면(페이즈 9 다음) 턴 배너 + 태엽 감기.
func execute_orders() -> void:
	if state in [State.TARGETING, State.CHOOSING_SLOT, State.BUSY, State.GAME_OVER]:
		return
	if state == State.SELECTED:
		deselect()
	state = State.BUSY
	_refresh_execute_button()
	turn_label.text = phase_text(true)
	var old_turn := turns.turn
	await turns.execute_phase(map)
	if turns.is_game_over():
		await _end_game()
		return
	map.refresh_hover()
	if turns.turn != old_turn:
		await phase_dial.unwind_to(0)
		turn_label.text = phase_text(false)
		phase_dial.wind_up()  # 배너와 함께 감김
		await turn_banner.play(turns.turn)
		if turns.reef_event:  # 환경 배너 (I-014)
			await turn_banner.play_environment(ReefUprising.BANNER_TEXT % turns.turn)
	else:
		turn_label.text = phase_text(false)
		await phase_dial.unwind_to(turns.remaining_phases())
	state = State.IDLE
	_refresh_execute_button()
	_start_enemy_phase()


## 화면 위 표시 `턴 N · 페이즈 s/9 · 명령 단계` (executing 이면 `수행 단계`).
func phase_text(executing: bool) -> String:
	return PHASE_TEXT % [turns.turn, turns.phase, TurnManager.PHASES_PER_TURN,
			EXECUTE_STAGE if executing else COMMAND_STAGE]


## 페이즈 시작: 충전 중이 아닌 적의 명령을 정해 맵에 보라색으로 공개 (0.2초 페이드인).
func _start_enemy_phase() -> void:
	turns.plan_enemy_phase(map)
	_show_enemy_plans(true)
	_refresh_charges()
	_refresh_hazard(turns.phase == 1)


## 암초 융기 표시 (I-014): 위험 구역 + 감지되면 실제 칸·`암초 N`·눈. 명령 단계 시작에만 갱신 (감지는 다음 명령 단계부터 보임).
func _refresh_hazard(fade := false) -> void:
	map.set_uprisings(OrderView.hazard_items(turns), fade)


## 융기(사건 끝) → 위험 구역 표시를 바로 지움. 새 사건은 명령 단계 시작에 표시.
func _on_environment_changed() -> void:
	if turns.reef_event == null and not map.get_uprisings().is_empty():
		map.set_uprisings([])


## 머리 위 충전 표지 `충전 n/N` (아군 명령·적 계획 모두).
func _refresh_charges() -> void:
	for ch in map.get_characters():
		var o := turns.get_any_order(ch)
		if ch.team == Character.Team.ENEMY and turns.security_level(ch) >= 2:
			o = null  # 보안 2·3단계: 충전 표지도 숨김 (I-011)
		ch.set_charge(o.charge_text() if o else "")


## 적 예정 행동 표시: 보라 화살표·선(맵) + 머리 위 표지. 계획이 바뀌었을 때만 다시 그림.
## 보안 단계(I-011)별로 보이는 만큼만 — OrderView.enemy_lines / intent_text.
func _show_enemy_plans(fade := false) -> void:
	var lines := OrderView.enemy_lines(map, turns)
	if fade or lines != map.get_enemy_order_lines():
		map.set_enemy_orders(lines.moves, lines.attacks, fade, lines.danger)
	for ch in map.get_characters():
		if ch.team != Character.Team.ENEMY:
			continue
		var intent := OrderView.intent_text(turns, ch)
		if fade or intent != ch.get_intent():
			ch.set_intent(intent, fade)
		ch.set_detected(turns.is_detected(ch) and state != State.BUSY and ch.giant_head() == ch)  # 탐지 결과는 다음 페이즈 명령 단계부터


## 구조물(I-013)을 칸에 놓는다. 맵 밖·오브젝트가 있는 칸이면 놓지 않고 null.
func place_structure(kind: String, hex: Vector2i, team: Character.Team = Character.Team.NEUTRAL) -> Structure:
	if not map.is_free(hex):
		return null
	var s := Structure.make(kind, team)
	map.place_character(s, hex)
	return s


## 주소 검색 문자열에서 `reef=5,4;6,2` (offset 열,행 목록, I-013) → axial 칸 목록. 없으면 빈 목록.
static func parse_reefs(search: String) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var re := RegEx.create_from_string("[?&]reef=([0-9,;]+)")
	var m := re.search(search)
	if m == null:
		return result
	for pair in m.get_string(1).split(";", false):
		var xy := pair.split(",", false)
		if xy.size() == 2:
			result.append(HexGrid.offset_to_axial(int(xy[0]), int(xy[1])))
	return result


## 주소 검색 문자열에서 `reefrise=열,행,잠복` (I-014 검증용 고정 사건). 없거나 형식이 틀리면 [].
static func parse_reefrise(search: String) -> Array[int]:
	var result: Array[int] = []
	var m := RegEx.create_from_string("[?&]reefrise=(\\d+),(\\d+),(\\d+)").search(search)
	if m:
		for i in range(1, 4):
			result.append(int(m.get_string(i)))
	return result


## 주소 검색 문자열에서 `order=이름,이름` (I-019 처리 순서 고정, URL 인코딩된 한글 허용). 없으면 [].
static func parse_order(search: String) -> Array[String]:
	var result: Array[String] = []
	var m := RegEx.create_from_string("[?&]order=([^&]*)").search(search)
	if m:
		for n in m.get_string(1).uri_decode().split(",", false):
			result.append(n.strip_edges())
	return result


## 주소 검색 문자열에서 `equip=이름:장비id;이름:장비id` (I-018 시험용 — 첫 이동 장비 교체). 반환: [[이름, 장비id]].
static func parse_equip(search: String) -> Array:
	var result: Array = []
	var m := RegEx.create_from_string("[?&]equip=([^&]*)").search(search)
	if m:
		for pair in m.get_string(1).uri_decode().split(";", false):
			var kv := pair.split(":")
			if kv.size() == 2:
				result.append([kv[0].strip_edges(), kv[1].strip_edges()])
	return result


## 주소 검색 문자열에서 `crab=열,행,방향` (I-017 2부 검증용 거대 게 중심 칸·향한 방향). 없으면 [].
static func parse_crab(search: String) -> Array[int]:
	var result: Array[int] = []
	var m := RegEx.create_from_string("[?&]crab=(\\d+),(\\d+),([0-5])").search(search)
	if m:
		result = [int(m.get_string(1)), int(m.get_string(2)), int(m.get_string(3))]
	return result


## 주소 검색 문자열에서 `eel=열,행,방향` (I-017 검증용 심해 장어 배치, 방향 = HexGrid.DIRECTIONS 인덱스). 없으면 [].
static func parse_eel(search: String) -> Array[int]:
	var result: Array[int] = []
	var m := RegEx.create_from_string("[?&]eel=(\\d+),(\\d+),([0-5])").search(search)
	if m:
		for i in range(1, 4):
			result.append(int(m.get_string(i)))
	return result


## 주소 검색 문자열에서 `security=N` (음수 가능, I-011 전투 보정). 없으면 0.
static func parse_security(search: String) -> int:
	var re := RegEx.create_from_string("[?&]security=(-?\\d+)")
	var m := re.search(search)
	return int(m.get_string(1)) if m else 0


## 주소 검색 문자열에서 `seed=N` (0 이상 정수). 없으면 -1.
static func parse_seed(search: String) -> int:
	var re := RegEx.create_from_string("[?&]seed=(\\d+)")
	var m := re.search(search)
	return int(m.get_string(1)) if m else -1


## 승부가 남: 입력을 모두 막고 결과 배너를 중앙에 띄운다 (턴 증가·턴 배너 없음).
func _end_game() -> void:
	state = State.GAME_OVER
	turn_label.text = PHASE_END_TEXT % [turns.turn, turns.phase, TurnManager.PHASES_PER_TURN]
	_refresh_execute_button()
	map.set_input_enabled(false)
	info_label.text = ""
	map.set_uprisings([])  # 남은 융기 사건은 무시 (I-014)
	await turn_banner.show_result(OUTCOME_TITLES[turns.outcome], RESULT_SUBTITLE % turns.turn)


# --- 입력 ---------------------------------------------------------------

func _on_tile_clicked(hex: Vector2i, button: MouseButton) -> void:
	match state:
		State.BUSY, State.GAME_OVER:
			return
		State.CHOOSING_SLOT:
			# 다른 수리 대상 아군 좌클릭 → 그 아군의 창 / 그 밖의 클릭·우클릭 → 대상 지정으로 돌아감
			if button == MOUSE_BUTTON_LEFT and hex in target_tiles:
				open_gear_picker(map.get_character_at(hex))
			else:
				back_to_targeting()
		State.TARGETING:
			# 범위 안 좌클릭 → 명령 접수 (캐릭터가 있는 칸이어도) / 범위 밖 캐릭터 좌클릭 → 취소 후 그 캐릭터 선택
			# 그 밖의 좌클릭, 우클릭 → 취소 (선택 해제)
			if button == MOUSE_BUTTON_LEFT and (hex in target_tiles or (not pending_path.is_empty() and hex == pending_path[pending_path.size() - 1])):
				choose_target(hex)
			elif button == MOUSE_BUTTON_LEFT and map.get_character_at(hex):
				var other := map.get_character_at(hex)
				cancel_targeting()
				select_character(other)
			else:
				cancel_targeting()
		_:
			if button == MOUSE_BUTTON_RIGHT:
				if state == State.SELECTED:
					deselect()
				return
			var ch := map.get_character_at(hex)
			if ch:
				select_character(ch)
			elif state == State.SELECTED:
				deselect()


## 확대(선택) 상태에서 좌클릭 드래그 → 확대 배율은 그대로 두고 화면만 이동.
## 드래그는 카메라 offset 을 바꾸며(position/zoom 트윈과 독립), 화면 중앙은 맵 범위 밖으로 나가지 않는다.
## offset 은 다른 캐릭터 선택·선택 해제 등 카메라가 다시 움직일 때 0 으로 돌아간다.
func pan_camera(screen_delta: Vector2) -> void:
	if state != State.SELECTED:
		return
	camera.offset = _clamp_pan(camera.offset - screen_delta / camera.zoom.x)


func _clamp_pan(offset: Vector2) -> Vector2:
	var bounds := map.get_bounds()
	var rect := Rect2(map.global_position + bounds.position, bounds.size)
	var center := (camera.position + offset).clamp(rect.position, rect.end)
	return center - camera.position


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if state == State.CHOOSING_SLOT:
			back_to_targeting()
		elif state == State.TARGETING:
			cancel_targeting()
		elif state == State.SELECTED:
			deselect()


# --- 패널 / 카메라 -----------------------------------------------------

func _can_command(ch: Character) -> bool:
	return ch != null and ch.team == Character.Team.PLAYER and not ch.is_incapacitated() \
			and not turns.is_charging(ch)


func _refresh_panel() -> void:
	if selected.is_structure():
		status_panel.show_character(selected)
		return
	var usable := {}
	var reasons := {}
	var note := ""
	for action in selected.actions:
		usable[action.id] = _can_command(selected) and action.can_use(map, selected) and turns.fits_in_turn(action)
		if selected.can_use_action(action) and not turns.fits_in_turn(action):
			reasons[action.id] = SHORT_TOOLTIP
	if selected.team != Character.Team.PLAYER:
		note = "적 캐릭터에게는 명령할 수 없습니다."
	elif selected.is_incapacitated():
		note = INCAP_NOTE % selected.incap_left
	elif turns.is_charging(selected):
		var c := turns.get_order(selected)
		note = CHARGE_NOTE % [c.action.display_name, c.charge_step, c.charge_total]
	elif selected.actions.is_empty():
		note = "행동 장비가 없어 명령할 수 없습니다."
	var order := turns.get_order(selected)
	var plan := OrderView.visible_plan_text(turns, selected) if turns.has_enemy_plan(selected) else ""
	panel.show_character(selected, usable, note, order.describe() if order else "", plan, reasons)
	status_panel.show_character(selected, OrderView.security_text(turns, selected))


func _on_orders_changed() -> void:
	var lines := OrderView.player_lines(turns.get_orders())
	map.set_order_arrows(lines.moves, turns.predict_collisions(map), lines.attacks, lines.repairs, lines.installs, lines.scans)
	_show_enemy_plans()
	_refresh_charges()
	map.refresh_hover()
	_refresh_execute_button()


## 충돌로 제거된 캐릭터: 선택 중이었으면 해제 (명령은 TurnManager 가 지움).
func _on_character_removed(ch: Character) -> void:
	if selected == ch:
		selected = null
		if state != State.BUSY:
			deselect()


## 첫 명령 때 끊김 방지: 시작 시 실행 버튼의 숫자 글자들과 화살표를 미리 그려 둔다.
func _prewarm_execute_button() -> void:
	map.prewarm_arrows()
	execute_button.modulate.a = 0.01
	execute_button.text = "명령 실행 (0123456789)"
	# I-010: 화면 위 표시의 `수행 단계`·숫자, 머리 위 `충전 n/N` 글자 — 거의 투명한 임시 글자로 (표시는 그대로)
	var probes: Array[Label] = []
	for pair: Array in [[turn_label.get_theme_font_size("font_size"), EXECUTE_STAGE + COMMAND_STAGE + " 턴페이즈·/0123456789"],
			[Character.INTENT_FONT_SIZE, "충전설치 0123456789/?"],
			[HexMap.UPRISING_FONT_SIZE, "암초? 0123456789"]]:
		var probe := Label.new()
		probe.add_theme_font_size_override("font_size", pair[0])
		probe.text = pair[1]
		probe.modulate.a = 0.01
		probe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		turn_label.get_parent().add_child(probe)
		probes.append(probe)
	await get_tree().process_frame
	await get_tree().process_frame
	execute_button.modulate.a = 1.0
	for probe in probes:
		probe.queue_free()
	_refresh_execute_button()


func _refresh_execute_button() -> void:
	execute_button.text = "명령 실행 (%d)" % turns.order_count()
	execute_button.disabled = state in [State.TARGETING, State.CHOOSING_SLOT, State.BUSY, State.GAME_OVER]


## 선택 캐릭터가 '양옆 패널에 가려지지 않은 영역'의 중앙에 오도록 하는 카메라 위치.
## left_ratio / right_ratio: 왼쪽·오른쪽 패널이 가리는 화면 너비 비율. 둘이 같으면 화면 정중앙.
static func focus_camera_position(world: Vector2, view: Vector2, zoom: float,
		left_ratio: float, right_ratio: float) -> Vector2:
	return world + Vector2(view.x * (right_ratio - left_ratio) / 2.0 / zoom, 0.0)


## 선택 시 양옆 패널을 열고, 왼쪽 패널과 겹치는 왼쪽 글자(제목·타일 정보·빌드 번호)는 숨긴다.
func _set_side_panels(open: bool) -> void:
	if open:
		panel.slide_in()
		status_panel.slide_in()
	else:
		panel.slide_out()
		status_panel.slide_out()
	for label: Label in [title_label, info_label, build_label]:
		label.visible = not open


func _overview_camera_position() -> Vector2:
	return get_viewport_rect().size / 2.0


func _move_camera(target: Vector2, zoom: float) -> void:
	if _camera_tween:
		_camera_tween.kill()
	_camera_tween = create_tween().set_parallel()
	_camera_tween.tween_property(camera, "position", target, CAMERA_DURATION) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_camera_tween.tween_property(camera, "zoom", Vector2.ONE * zoom, CAMERA_DURATION) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_camera_tween.tween_property(camera, "offset", Vector2.ZERO, CAMERA_DURATION) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _on_viewport_resized() -> void:
	_center_map()
	if state == State.GAME_OVER:
		turn_banner.recenter()
	if state == State.SELECTED:
		select_character(selected)
	else:
		_move_camera(_overview_camera_position(), 1.0)


func _center_map() -> void:
	var view := get_viewport_rect().size
	var bounds := map.get_bounds()
	map.position = (view - bounds.size) / 2.0 - bounds.position + Vector2(0, 10)


func _on_hovered_tile_changed(hex: Vector2i, has_tile: bool) -> void:
	if not has_tile or state == State.GAME_OVER:
		info_label.text = ""
		_update_friendly_fire_hint(hex)
		return
	info_label.text = OrderView.tile_info(map, turns, hex)
	_update_friendly_fire_hint(hex)


## 탐지 대상 지정 중 사거리 안 칸에 마우스 → 그 칸 중심 스캔 범위 미리보기 (I-016). 그 밖에는 숨김.
## 요격기 (I-015): 마우스 아래(대상 지정 중이 아닐 때) 또는 선택한 요격기의 요격 범위(거리 2)를 같은 초록으로.
func _update_scan_preview(hex: Vector2i) -> void:
	if state == State.TARGETING:
		if pending_action is DetectAction and hex in target_tiles:
			map.show_scan_preview(hex, (pending_action as DetectAction).radius)
		else:
			map.hide_scan_preview()
		return
	var turret := _turret_at(hex)
	if turret == null and state == State.SELECTED and is_instance_valid(selected) and selected is Structure:
		turret = selected
	if turret and turret.intercept_range() > 0:
		map.show_scan_preview(turret.tile, turret.intercept_range())
	else:
		map.hide_scan_preview()


func _turret_at(hex: Vector2i) -> Structure:
	for ch in map.get_characters_at(hex):
		if ch is Structure and (ch as Structure).intercept_range() > 0:
			return ch
	return null


## 공격 대상 지정 중 사거리 안 아군 칸에 마우스 → 안내 문구에 경고 한 줄.
## 범위형이면 마우스 아래 칸 중심으로 범위 미리보기(주황) + 범위 안 아군 검사.
func _update_friendly_fire_hint(hex: Vector2i) -> void:
	_update_scan_preview(hex)
	if state != State.TARGETING:
		map.hide_area_preview()
		return
	if pending_action is DashAction:  # 돌진 (I-018): 마우스 아래 인접 칸 방향의 돌진 칸 미리보기
		if hex in target_tiles:
			map.show_path_preview((pending_action as DashAction).dash_path(map, selected.tile,
					CollisionResolver.direction_index(selected.tile, hex)))
		else:
			map.hide_path_preview()
	var text := _hint_base
	var atk := pending_action as AttackAction
	var tiles: Array[Vector2i] = [hex]
	if atk and atk.area > 0 and hex in target_tiles:
		tiles = atk.area_tiles(hex)
		map.show_area_preview(hex)
	else:
		map.hide_area_preview()
	if atk and hex in target_tiles:
		for t in tiles:
			var ch := map.get_character_at(t)
			if ch and ch.team == Character.Team.PLAYER:
				text += "\n" + FRIENDLY_FIRE_HINT
				break
	hint_label.text = text
