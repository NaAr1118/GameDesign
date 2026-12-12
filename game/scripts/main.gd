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

var _camera_tween: Tween
## 수리 장비 선택 창 (UI 레이어에 코드로 추가) / 창을 연 대상 아군
var gear_picker: GearPicker
var repair_target: Character
## 태엽 다이얼 (UI 레이어에 코드로 추가, I-010)
var phase_dial: PhaseDial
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
	if OS.has_feature("web"):  # 주소 뒤 ?seed=N → 난수 고정 (재현·검증용)
		var search: Variant = JavaScriptBridge.eval("window.location.search", true)
		var fixed := parse_seed(search if search is String else "")
		if fixed >= 0:
			turns.set_seed(fixed)
		turns.security_bonus = parse_security(search if search is String else "")  # ?security=N (I-011)
	hint_label.visible = false
	for u in START_UNITS:
		var ch := Character.create(u.name, u.team)
		map.place_character(ch, HexGrid.offset_to_axial(u.col, u.row))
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
	_start_enemy_phase()


# --- 상태 전환 (테스트에서도 직접 호출) ----------------------------------

func select_character(ch: Character) -> void:
	if selected and selected != ch:
		selected.selected = false
	selected = ch
	ch.selected = true
	pending_action = null
	target_tiles.clear()
	map.clear_highlights()
	hint_label.visible = false
	state = State.SELECTED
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
	if action is DetectAction and (action as DetectAction).is_wide():
		# 광역 탐지 (I-011): 대상 지정 없이 바로 접수 + 범위를 잠깐 초록으로
		var wide := action as DetectAction
		map.flash_tiles(wide.area_tiles(selected.tile), map.repair_line_color)
		turns.set_order(Order.new(selected, action, selected.tile))
		deselect()
		return
	pending_action = action
	target_tiles = tiles
	state = State.TARGETING
	map.set_highlights(tiles, action is AttackAction, action is RepairAction or action is DetectAction)
	_set_side_panels(false)
	_hint_base = "%s: 대상 칸을 선택하세요   (범위 밖 클릭 / 우클릭 / ESC: 취소)" % action.display_name
	if action is RepairAction:
		_hint_base = "%s: 수리할 아군을 선택하세요   (범위 밖 클릭 / 우클릭 / ESC: 취소)" % action.display_name
	elif action is DetectAction:
		_hint_base = "%s: 탐지할 적을 선택하세요   (범위 밖 클릭 / 우클릭 / ESC: 취소)" % action.display_name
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
	if state not in [State.TARGETING, State.CHOOSING_SLOT] or not hex in target_tiles:
		return
	if pending_action is RepairAction:
		open_gear_picker(map.get_character_at(hex))
		return
	var target_char: Character = null
	if pending_action is AttackAction and (pending_action as AttackAction).is_object():
		target_char = map.get_character_at(hex)
	elif pending_action is DetectAction:
		target_char = map.get_character_at(hex)
	turns.set_order(Order.new(selected, pending_action, hex, target_char))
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
	else:
		turn_label.text = phase_text(false)
		await phase_dial.unwind_to(turns.remaining_phases())
	state = State.IDLE
	_refresh_execute_button()
	_start_enemy_phase()


## 정보 패널의 보안 줄 (I-011): 적만 `보안 2`, 탐지 중이면 `보안 2 → 0 (탐지)`.
func security_text(ch: Character) -> String:
	if ch.team != Character.Team.ENEMY:
		return ""
	var base := turns.base_security(ch)
	if turns.is_detected(ch):
		return "보안 %d → %d (탐지)" % [base, turns.security_level(ch)]
	return "보안 %d" % base


## 보안 단계별 예정 행동 글자 (I-011)
const HIDDEN_TARGET := " — 대상 숨김"
const UNKNOWN_SIGN := "? (%d페이즈 후)"
const UNKNOWN_PLAN := "알 수 없음"
const DANGER_TEXT := "%s %s (대상 미상)"

## 화면 위 표시 `턴 N · 페이즈 s/9 · 명령 단계` (executing 이면 `수행 단계`).
func phase_text(executing: bool) -> String:
	return PHASE_TEXT % [turns.turn, turns.phase, TurnManager.PHASES_PER_TURN,
			EXECUTE_STAGE if executing else COMMAND_STAGE]


## 페이즈 시작: 충전 중이 아닌 적의 명령을 정해 맵에 보라색으로 공개 (0.2초 페이드인).
func _start_enemy_phase() -> void:
	turns.plan_enemy_phase(map)
	_show_enemy_plans(true)
	_refresh_charges()


## 머리 위 충전 표지 `충전 n/N` (아군 명령·적 계획 모두).
func _refresh_charges() -> void:
	for ch in map.get_characters():
		var o := turns.get_any_order(ch)
		if ch.team == Character.Team.ENEMY and turns.security_level(ch) >= 2:
			o = null  # 보안 2·3단계: 충전 표지도 숨김 (I-011)
		ch.set_charge(o.charge_text() if o else "")


## 적 예정 행동 표시: 보라 화살표·선(맵) + 머리 위 표지. 계획이 바뀌었을 때만 다시 그림.
## 보안 단계(I-011)에 따라: 0 = 전부, 1 = 대상 숨김(선 대신 위험 범위, 표지는 기술 이름), 2 = 표지 `? N`, 3 = 없음.
func _show_enemy_plans(fade := false) -> void:
	var moves := []
	var attacks := []
	var danger := {}
	for o in turns.get_enemy_orders():
		var level := turns.security_level(o.actor)
		if level == 0:
			if o.action.preview == "arrow":
				moves.append(move_line(o))
			elif o.action.preview == "attack":
				attacks.append(attack_line(o))
			elif o.action.preview == "repair":  # 적 수복 (I-012): 보라 선 + 대상 링
				attacks.append([o.actor.tile, o.target_tile(), "object", 0])
		elif level == 1:
			for t in danger_tiles(o):
				danger[t] = true
	var lines := { "moves": moves, "attacks": attacks, "danger": danger.keys() }
	var changed := fade or lines != map.get_enemy_order_lines()
	if changed:
		map.set_enemy_orders(moves, attacks, fade, danger.keys())
	for ch in map.get_characters():
		if ch.team != Character.Team.ENEMY:
			continue
		var intent := intent_text(ch)
		if fade or intent != ch.get_intent():
			ch.set_intent(intent, fade)
		ch.set_detected(turns.is_detected(ch) and state != State.BUSY)  # 탐지 결과는 다음 페이즈 명령 단계부터


## 보안 1단계 적의 위험 범위: 그 공격 기술로 지금 위치에서 닿는 칸 (범위형은 범위까지). 공격이 아니면 없음.
func danger_tiles(o: Order) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not o.action is AttackAction:
		return result
	var a := o.action as AttackAction
	var seen := {}
	for t in map.get_tiles():
		if a.in_range(o.actor.tile, t):
			var covered: Array[Vector2i] = [t]
			if a.area > 0:
				covered = a.area_tiles(t)
			for u in covered:
				if map.has_tile(u) and not seen.has(u):
					seen[u] = true
					result.append(u)
	return result


## 머리 위 예정 행동 표지 (보안 단계별). 계획이 없으면(무력화) "".
func intent_text(ch: Character) -> String:
	if not turns.has_enemy_plan(ch):
		return ""
	var o := turns.get_enemy_plan(ch)
	match turns.security_level(ch):
		0, 1:
			return o.action.display_name if o else "대기"
		2:
			return "? %d" % remaining_of(o)
	return ""


## 효과까지 남은 페이즈 (이번 페이즈에 끝나면 1, 대기도 1).
static func remaining_of(o: Order) -> int:
	return 1 if o == null else o.charge_total - o.charge_step + 1


## 플레이어에게 보이는 적 예정 행동 설명 (호버·패널, 보안 단계별, I-011).
func visible_plan_text(ch: Character) -> String:
	var o := turns.get_enemy_plan(ch)
	match turns.security_level(ch):
		0:
			return plan_text(o)
		1:
			if o == null:
				return "대기"
			var text := o.action.display_name
			if o.is_charge():
				text += " (충전 %d/%d)" % [o.charge_step, o.charge_total]
			return text + HIDDEN_TARGET
		2:
			return UNKNOWN_SIGN % remaining_of(o)
	return UNKNOWN_PLAN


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


## 맵에 그릴 이동 명령: [출발 칸, 도착 칸] (도약이면 세 번째 값 "leap" — 화살표 머리에 호 표시, I-012).
static func move_line(o: Order) -> Array:
	if o.action is LeapAction:
		return [o.actor.tile, o.target, "leap"]
	return [o.actor.tile, o.target]


## 맵에 그릴 공격 명령: [공격자 칸, 대상 칸(오브젝트면 대상 캐릭터의 칸), 유형, 범위].
static func attack_line(o: Order) -> Array:
	var a := o.action as AttackAction
	return [o.actor.tile, o.target_tile(), "object" if a.is_object() else "tile", a.area]


## 적 예정 행동 설명: `베기 → (열, 행) 피해 3`, `이동 → (열, 행)`, `대기`.
static func plan_text(o: Order) -> String:
	if o == null:
		return "대기"
	var text := o.describe()
	if o.action is AttackAction:
		text += " 피해 %d" % (o.action as AttackAction).damage
	if o.is_charge():
		text += " (%d페이즈 중 %d)" % [o.charge_total, o.charge_step]
	return text


## 승부가 남: 입력을 모두 막고 결과 배너를 중앙에 띄운다 (턴 증가·턴 배너 없음).
func _end_game() -> void:
	state = State.GAME_OVER
	turn_label.text = PHASE_END_TEXT % [turns.turn, turns.phase, TurnManager.PHASES_PER_TURN]
	_refresh_execute_button()
	map.set_input_enabled(false)
	info_label.text = ""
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
			if button == MOUSE_BUTTON_LEFT and hex in target_tiles:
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
	var plan := visible_plan_text(selected) if turns.has_enemy_plan(selected) else ""
	panel.show_character(selected, usable, note, order.describe() if order else "", plan, reasons)
	status_panel.show_character(selected, security_text(selected))


func _on_orders_changed() -> void:
	var moves := []
	var attacks := []
	var repairs := []
	for order in turns.get_orders():
		if order.action.preview == "arrow":
			moves.append(move_line(order))
		elif order.action.preview == "attack":
			attacks.append(attack_line(order))
		elif order.action.preview == "repair":
			repairs.append([order.actor.tile, order.target_tile()])
		elif order.action.preview == "detect":  # 탐지 (I-011): 초록 선 + 링, 광역은 자기 둘레 링만
			repairs.append([order.actor.tile, order.target_tile() if order.is_object() else order.actor.tile])
	map.set_order_arrows(moves, turns.predict_collisions(map), attacks, repairs)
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
			[Character.INTENT_FONT_SIZE, "충전 0123456789/?"]]:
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
	var off := HexGrid.axial_to_offset(hex)
	var text := "타일 (%d, %d)" % [off.x, off.y]
	var ch := map.get_character_at(hex)
	if ch:
		text += " · %s (%s) · %s · %s · 충돌력 %d" % [ch.display_name, ch.team_name(), ch.role_name(), ch.hp_text(),
				ch.collision_power]
		var order := turns.get_order(ch)
		if order:
			text += " · 명령: " + order.describe()
			if order.is_charge():
				text += " · 충전: %s (%d/%d)" % [order.action.display_name, order.charge_step, order.charge_total]
		if turns.has_enemy_plan(ch):
			text += " · 예정: " + visible_plan_text(ch)
		var fixes: Array[String] = []
		for o in turns.get_orders():
			var e := o.slot_equipment()
			if e and o.target_character == ch:
				fixes.append("%s +%d" % [e.display_name, (o.action as RepairAction).amount])
		if not fixes.is_empty():
			text += " · 수리 예정: " + ", ".join(fixes)
	var warnings := map.get_collision_warnings()
	if warnings.has(hex):
		text += " · 충돌 예상 (%d명)" % warnings[hex]
	var threats: Array[String] = []
	var dangers: Array[String] = []
	for o in turns.get_enemy_orders():
		if not o.action is AttackAction:
			continue
		var a := o.action as AttackAction
		var level := turns.security_level(o.actor)
		if level == 1 and hex in danger_tiles(o):
			dangers.append(DANGER_TEXT % [o.actor.display_name, a.display_name])
		if level != 0:
			continue  # 0단계 적의 공격만 대상 공개
		var center := o.target_tile()
		if a.is_object() or a.area == 0:
			if center == hex:
				threats.append("%s %s (피해 %d)" % [o.actor.display_name, a.display_name, a.damage])
		elif hex in a.area_tiles(center):
			threats.append("%s %s (피해 %d) (범위)" % [o.actor.display_name, a.display_name, a.damage])
	if not threats.is_empty():
		text += " · 적 공격 예정: " + ", ".join(threats)
	if not dangers.is_empty():
		text += " · 위험: " + ", ".join(dangers)
	info_label.text = text
	_update_friendly_fire_hint(hex)


## 공격 대상 지정 중 사거리 안 아군 칸에 마우스 → 안내 문구에 경고 한 줄.
## 범위형이면 마우스 아래 칸 중심으로 범위 미리보기(주황) + 범위 안 아군 검사.
func _update_friendly_fire_hint(hex: Vector2i) -> void:
	if state != State.TARGETING:
		map.hide_area_preview()
		return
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
