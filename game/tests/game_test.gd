class_name GameTest
extends Node
## 게임 테스트 공용 바탕: test_*.gd 는 `extends GameTest` 로 아래 상수·도우미를 같이 쓴다.
## (이 파일은 test_ 로 시작하지 않아 실행기가 테스트로 돌리지 않는다.)
## 파일마다 다른 점은 _init() 에서 설정값(classic / reveal_all / setup_plans)만 바꾼다.

## 헥스 6방향 (axial)
const E := Vector2i(1, 0)
const NE := Vector2i(1, -1)
const NW := Vector2i(0, -1)
const W := Vector2i(-1, 0)
const SW := Vector2i(-1, 1)
const SE := Vector2i(0, 1)
## 맵 안쪽 기준 칸 (axial)
const O := Vector2i(5, 4)
const P := Character.Team.PLAYER
const X := Character.Team.ENEMY

## _setup 뒤 적 계획: KEEP = 그대로, CLEAR = 지움(적은 대기), REPLAN = 새 배치로 다시 세움
enum Plans { KEEP, CLEAR, REPLAN }

## 게임 난수 시드 (테스트 재현용)
const TEST_SEED := 20261214

## I-012 역할군 이전 배치 (classic_units) 로 시작할지 — 이동·베기·충돌을 다루던 기존 시나리오용
var classic := false
## 모든 적을 보안 0단계로 (예고 표시 규칙 테스트, I-011 보안 단계 자체는 test_security.gd)
var reveal_all := false
var setup_plans := Plans.CLEAR
## 환경 특성 (I-014 암초 융기) 을 켤지 — 기본은 끔 (무작위 암초가 다른 시나리오를 흔들지 않게). 환경 테스트만 true
var environment := false
## 기본 맵의 심해 장어 (I-017 거대 생명체) 를 둘지 — 기본은 뺌 (기존 시나리오를 흔들지 않게). 거대 생명체 테스트만 true
var giant := false


# --- 메인 씬 -------------------------------------------------------------

func _make_main() -> Node2D:
	TurnManager.environment_default = environment
	GiantPart.spawn_default = giant
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	main.play_intro = false  # 시작 환경 배너 건너뜀 (상태 BUSY 방지)
	add_child(main)
	main.turns.set_seed(TEST_SEED)  # 처리 순서표·충돌 무작위를 테스트마다 같게 (I-019)
	TurnManager.environment_default = true
	GiantPart.spawn_default = true
	if classic:
		classic_units(main)
	if reveal_all:
		main.turns.security_bonus = -Character.MAX_SECURITY
		main._start_enemy_phase()
	return main


## 맵을 비우고 [이름, 팀, 칸, (장비 id 목록|null), (보안)] 만 둔다 → 이름 → 캐릭터.
## classic 이면 장비를 따로 주지 않은 돌격수·유적 파수기는 예전 장비. 적 계획은 setup_plans 대로.
func _setup(main: Node2D, units: Array) -> Dictionary:
	var map: HexMap = main.map
	for ch in map.get_characters():
		map.remove_character(ch)
		ch.free()
	var by_name := {}
	for u: Array in units:
		var ch := Character.create(u[0], u[1])
		if classic:
			classic_unit(ch)
		if u.size() > 3 and u[3] != null:
			ch.set_equipment(u[3])
		if u.size() > 4:
			ch.security = u[4]
		map.place_character(ch, u[2])
		by_name[u[0]] = ch
	match setup_plans:
		Plans.CLEAR:
			main.turns.clear_enemy_plans()
		Plans.REPLAN:
			main._start_enemy_phase()
	main._on_orders_changed()
	return by_name


## 심해 장어 (I-017) 를 머리 칸·향한 방향으로 배치 → 머리. 적 계획은 그대로 (setup_plans 와 무관).
func _eel(main: Node2D, head_hex: Vector2i, facing: int = 3) -> GiantPart:
	var g := GiantPart.create_eel(X)
	if not g.place_on(main.map, head_hex, facing):
		push_error("장어 배치 실패 %s" % head_hex)
	main._on_orders_changed()
	return g


## 거대 게 (I-017 2부, 강체형) 를 중심 칸·향한 방향으로 배치 → 핵심(중심 갑피). 적 계획은 그대로.
func _crab(main: Node2D, center: Vector2i, facing: int = 3) -> GiantPart:
	var g := GiantPart.create_crab(X)
	if not g.place_rigid(main.map, center, facing):
		push_error("거대 게 배치 실패 %s" % center)
	main._on_orders_changed()
	return g


## 처리 순서 고정 (I-019): 이 행동자들(이름, 거대 생명체는 생명체 이름)을 그 순서로 맨 앞에.
func _force_order(main: Node2D, names: Array) -> void:
	main.turns.order_override.assign(names)


func _unit(main: Node2D, unit_name: String) -> Character:
	for ch in main.map.get_characters():
		if ch.display_name == unit_name:
			return ch
	return null


## '명령 실행' 한 번 (한 페이즈) — 연출이 끝날 때까지 대기.
func _execute(main: Node2D) -> void:
	main.execute_orders()
	while main.state == main.State.BUSY:
		await get_tree().process_frame


## n 페이즈 진행 (충전 행동이 효과를 낼 때까지, I-010). 페이즈마다 적 계획을 지워 적은 그 자리에 둔다.
func _execute_phases(main: Node2D, n: int) -> void:
	for k in n:
		if main.turns.is_game_over():
			return
		main.turns.clear_enemy_plans()
		await _execute(main)


func _wait(sec: float = 0.5) -> void:
	await get_tree().create_timer(sec).timeout


# --- 계산 입력 -----------------------------------------------------------

func _far(col: int, row: int) -> Vector2i:
	return HexGrid.offset_to_axial(col, row)


## AttackResolver gear 입력: 슬롯 체력 목록 (+ 슬롯별 피해 감소).
func _g(durs: Array, reds: Array = []) -> Array:
	var list: Array = []
	for i in durs.size():
		list.append({ "id": "boots", "dur": durs[i], "red": reds[i] if i < reds.size() else 0 })
	return list


func _sum(a: Array) -> int:
	var t := 0
	for v: int in a:
		t += v
	return t


# --- I-012 이전 배치 -----------------------------------------------------

## 돌격수 = 증기 부츠·톱날검·황동 방패·황동 흉갑, 유적 파수기 = 보행 다리·톱날검(청소부 AI), 유적 수복기 없음.
## 역할군 자체는 test_roles.gd.
static func classic_units(main: Node) -> void:
	var map: HexMap = main.map
	for ch: Character in map.get_characters():
		if ch.display_name == "유적 수복기":
			map.remove_character(ch)
			ch.free()
		else:
			classic_unit(ch)
	main.turns.clear_enemy_plans()
	main._start_enemy_phase()


## 한 캐릭터를 예전 장비로 (돌격수·유적 파수기만).
static func classic_unit(ch: Character) -> void:
	match ch.display_name:
		"돌격수":
			ch.set_equipment(["boots", "sword", "shield", "iron"])
		"유적 파수기":
			ch.set_equipment(["walker_legs", "sword"])
			ch.role = "sweeper"
