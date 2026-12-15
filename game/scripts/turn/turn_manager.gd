class_name TurnManager
extends Node
## 턴 · 페이즈 진행과 명령 접수 관리 (I-010).
## - 한 턴 = PHASES_PER_TURN(9) 페이즈. 페이즈 = 명령 단계(적 명령 공개 → 명령 접수) + 수행 단계(execute_phase).
## - 캐릭터마다 명령은 최대 1개. 새 명령을 접수하면 기존 명령은 교체된다 (이전 페이즈부터 충전 중인 명령은 바꿀 수 없음).
## - execute_phase(): 처리 순서 = 접수된 이동을 '일제히' 실행 → 겹친 칸을 충돌로 해소 → 공격 판정(장비 피해·수리·무력화·밀침)
##   → 페이즈 종료(충전 취소 검사, 무력화 카운트 감소·제한 시간 제거) → 페이즈 +1 (9 다음은 다음 턴의 페이즈 1).
##   충전 행동(charge_steps ≥ 2)은 마지막 페이즈에만 효과가 나고, 그 전 페이즈에는 사거리만 다시 잰다 (벗어나면 취소).
##   충돌 결과는 실행 전에 CollisionResolver 로 미리 계산하고, 연출은 CollisionPlayer 가 재생한다.
## 기획: design/systems/turn.md

signal orders_changed
## 다음 페이즈로 넘어감 (수행 단계가 끝난 뒤). 턴이 바뀌면 turn_changed 도 함께
signal phase_changed(turn: int, phase: int)
signal turn_changed(turn: int)
## 충돌로 필드에서 제거됨 (노드는 곧 해제됨)
signal character_removed(ch: Character)
## 승부가 남 (한쪽 또는 양쪽 전멸). 이후 실행·턴 증가 없음
signal game_over(outcome: Outcome)

## 승부 결과. NONE = 진행 중
enum Outcome { NONE, VICTORY, DEFEAT, DRAW }

## 한 턴의 페이즈 수
const PHASES_PER_TURN := 9
## 환경 난수 시드 = 게임 시드 + 이 값 (I-014 — 기존 충돌·피해 난수 순서를 바꾸지 않게 따로)
const ENV_SEED_OFFSET := 7919
## 자동 요격 선 번쩍임 시간 (초, I-015)
const INTERCEPT_FLASH_SEC := 0.15
## 새 밀치기에서 이겼을 때 대상에게 더 주는 피해 (I-017, 방패 피해 1 + 이것)
const BASH_WIN_BONUS := 1
## 처리 순서 (I-019): 행동 연출 사이 간격 (초) — 앞 행동 연출이 끝나기 전에 다음 행동 연출이 시작됨 (R-041)
const ACTION_STAGGER := 0.15
## 탐지 연출이 관측수를 붙잡는 시간 (초)
const DETECT_VISUAL_SEC := 0.4
## 융기 연출 시간 (초)
const RISE_SEC := 0.3
## 새 게임의 환경 특성 사용 여부 (테스트는 끔 — GameTest). 게임마다 environment_enabled 로 복사
static var environment_default := true

## 암초 융기 사건이 생기거나 솟았을 때 (I-014)
signal environment_changed

var turn: int = 1
## 이번 턴의 몇 번째 페이즈인지 (1 ~ PHASES_PER_TURN)
var phase: int = 1
var is_executing := false
var outcome: Outcome = Outcome.NONE

var _orders: Dictionary[Character, Order] = {}
## 적의 예정 행동 (턴 시작 시 EnemyAI 가 결정, 플레이어는 바꿀 수 없음). 적 → Order, 대기면 null
var _enemy_plans: Dictionary = {}
var _running := 0
## 마지막 실행의 충돌 계산 결과 (테스트·디버그용)
var last_result: Dictionary = {}
## 마지막 실행의 공격 계산 결과 { attack: AttackResolver 결과, push: 밀침 충돌 결과 } (공격 없으면 {})
var last_attack: Dictionary = {}
## 전투 보정 (I-011): 모든 적의 보안 단계에 더함. 지금 맵 0, 주소 뒤 `?security=N` (테스트)
var security_bonus := 0
## 탐지 표식 (I-011): 적 → { "level": 낮춘 단계, "fresh": 이번 페이즈에 걸렸는지 }.
## 그 적의 현재 행동이 끝날 때까지 (이번 페이즈에 끝나는 행동이면 다음 페이즈에 고르는 행동까지) — _age_marks
var _marks: Dictionary = {}
## 마지막 실행의 탐지 결과 [{ actor, wide, hits: [적] }] (테스트·디버그용)
var last_detect: Array = []
## 게임 난수 (충돌 비켜나기·피해 분배). 시작 시 무작위 시드, set_seed 로 고정 (`?seed=N`, 테스트)
var rng := RandomNumberGenerator.new()
var rng_seed := 0
## 환경 특성 (I-014) 사용 여부. 주소 뒤 `?env=off` 이면 끔
var environment_enabled := environment_default
## 환경 난수 (위험 구역·실제 칸·잠복). set_seed 로 함께 고정
var env_rng := RandomNumberGenerator.new()
## 이번 턴의 암초 융기 사건 (없으면 null)
var reef_event: ReefUprising = null
## 마지막 실행에서 솟은 암초 (테스트·디버그용)
var last_risen: Array[Structure] = []
## 마지막 실행에서 설치된 요격기 / 자동 요격 결과 (AttackResolver 형식 + shots: [[요격기, 대상]], I-015)
var last_installed: Array[Structure] = []
var last_intercept: Dictionary = {}
## 처리 순서 고정 (I-019, 테스트·검증 `?order=`): 행동자 이름(거대 생명체는 생명체 이름) 목록 — 그 순서로 맨 앞에
var order_override: Array[String] = []
## 마지막 페이즈의 처리 순서표 (항목 이름, 행군 조각은 `이름#k`) — 디버그
var last_queue: Array = []
## 이번 페이즈 이동으로 도착한 캐릭터 → { tile, dir } (그 칸에 있는 동안 +2, 진입 방향)
var _phase_arrived: Dictionary = {}
## 아직 차례가 오지 않은(또는 충전 준비 중인) 공격·수리·탐지·설치·게걸음 [{ order, input: AttackTracker 입력 }]
var _pending: Array = []
## 연출 겹침 (R-041): 진행 중인 연출 수, 캐릭터 → 진행 중인 연출 수, 다음 연출을 시작할 수 있는 시각
var _visuals := 0
var _busy: Dictionary = {}
var _next_visual_at := 0.0


func _init() -> void:
	rng.randomize()
	rng_seed = rng.seed


func set_seed(value: int) -> void:
	rng_seed = value
	rng.seed = value
	env_rng.seed = value + ENV_SEED_OFFSET


## 보안 단계 (I-011) — 기본값 + 전투 보정을 0~3 으로 자른 값 (탐지 표식 무시). 아군은 0.
func base_security(ch: Character) -> int:
	ch = ch.giant_head()  # 거대 생명체는 머리 기준 (I-017)
	if ch.team != Character.Team.ENEMY:
		return 0
	return clampi(ch.security + security_bonus, 0, Character.MAX_SECURITY)


## 실제 보안 단계: 기본 단계, 탐지 표식이 있으면 표식 단계 이하로.
func security_level(ch: Character) -> int:
	ch = ch.giant_head()
	var level := base_security(ch)
	if _marks.has(ch):
		level = mini(level, int(_marks[ch].level))
	return level


## 탐지 표식이 있는지 (눈 아이콘·패널 `(탐지)`).
func is_detected(ch: Character) -> bool:
	return _marks.has(ch.giant_head())


## 탐지 표식을 건다: 겹치면 더 낮은 단계. 이번 페이즈 표식 (fresh) — 지금 행동이 끝나도 다음 행동까지 유지.
func mark_detected(ch: Character, level: int) -> void:
	ch = ch.giant_head()
	if _marks.has(ch):
		level = mini(level, int(_marks[ch].level))
	_marks[ch] = { "level": level, "fresh": true }


## 페이즈 종료 시 표식 정리: 이번 페이즈에 걸린 표식은 다음 행동까지 넘기고(fresh 해제),
## 그 밖의 표식은 그 적의 행동이 다음 페이즈로 넘어가지(충전 계속) 않았으면 끝난다. 제거된 적의 표식도 지움.
func _age_marks(map: HexMap) -> void:
	var on_map := map.get_characters()
	for e: Character in _marks.keys():
		if not is_instance_valid(e) or not e in on_map:
			_marks.erase(e)
		elif _marks[e].fresh:
			_marks[e].fresh = false
		elif not _enemy_plans.has(e):
			_marks.erase(e)


## 턴 시작의 환경 처리 (I-014): 암초 융기 사건 1개 (환경 난수). 끔·승부 남이면 없음. 생겼으면 true.
func start_turn_environment(map: HexMap) -> bool:
	reef_event = null
	if environment_enabled and not is_game_over():
		reef_event = ReefUprising.roll(map, env_rng)
	environment_changed.emit()
	return reef_event != null


## 이번 턴 사건을 고정 (검증용 `?reefrise=열,행,잠복`, 테스트): 중심 = 실제 칸 = hex.
func force_reef_event(map: HexMap, hex: Vector2i, latent: int) -> void:
	reef_event = ReefUprising.fixed(map, hex, latent)
	environment_changed.emit()


## 잠복이 끝난 사건의 암초를 실제 칸에 만든다 (이동 처리와 같은 때): 맵에 겹쳐 놓고 크기 0 →
## 충돌 해소는 다른 이동과 함께 ('원래 있던' 고정 오브젝트 → 겹친 오브젝트가 밀리고 충돌 피해).
func _raise_reefs(map: HexMap) -> Array[Structure]:
	var risen: Array[Structure] = []
	if reef_event and reef_event.due():
		var reef := Structure.make("reef")
		map.add_stacked(reef, reef_event.tile)
		reef.scale = Vector2.ZERO
		risen.append(reef)
		reef_event = null
		environment_changed.emit()
	return risen


## 요격기 설치 (I-015): 설치자가 맵에 있고 무력화되지 않았고 대상 칸과 거리 1 이면 그 칸에 요격기를 겹쳐 놓는다 (크기 0).
## 같은 설치자의 예전 요격기는 이 순간 사라진다 (흐려지며). 반환: 새 요격기.
func _install_turrets(map: HexMap, installs: Array[Order], moves: Dictionary) -> Array[Structure]:
	var result: Array[Structure] = []
	var on_map := map.get_characters()
	for o in installs:
		# 생성은 이동과 동시 → 설치자의 이번 도착 칸(이동하지 않으면 지금 칸)과 설치 칸 거리가 1 이어야 함
		var arrive: Vector2i = moves.get(o.actor, o.actor.tile)
		if not o.actor in on_map or o.actor.is_incapacitated() or HexGrid.distance(arrive, o.target) != 1:
			CollisionPlayer.cancel_text(map, o.actor)
			continue
		for ch in on_map:
			if ch is Structure and (ch as Structure).installer == o.actor:
				_retire(map, ch)
		var turret := Structure.make((o.action as InstallAction).structure_kind, o.actor.team)
		turret.installer = o.actor
		turret.set_meta("spawn_from", o.actor.tile)  # 충돌 계산: 설치자 칸 → 설치 칸으로 '도착' (도착 보너스)
		map.add_stacked(turret, o.target)
		turret.scale = Vector2.ZERO
		result.append(turret)
	return result


## 오브젝트를 바로 맵(점유)에서 빼고 흐려지며 사라지게 한다 (교체된 요격기).
func _retire(map: HexMap, ch: Character) -> void:
	map.remove_character(ch)
	_on_character_removed(ch)
	map.effects_root.add_child(ch)
	var tw := ch.create_tween()
	tw.tween_property(ch, "modulate:a", 0.0, AttackPlayer.REMOVE_SEC)
	tw.tween_callback(ch.queue_free)


## 설치 명령의 AttackTracker 입력: 타일 지정형, 사거리 1~1.
static func install_orders(orders: Array[Order]) -> Array:
	var result: Array = []
	for o in orders:
		var a := o.action as InstallAction
		result.append({ "attacker": o.actor, "kind": "tile", "tile": o.target, "min": 1, "max": a.max_range })
	return result


## 자동 요격 (I-015, 페이즈 종료): 요격기들을 (행, 열) 순으로, 각자 현재 칸에서 거리 1~N 안의 무력화되지 않은 적 캐릭터 1명에게 피해.
## 대상: 가까운 → 장비 체력 합 낮은 → (행, 열). 앞 요격기의 피해를 반영해 다음 요격기가 고른다 (무력화된 적은 건너뜀).
## 반환: AttackResolver.resolve 형식 (hits·gear·disabled, 나머지 빈 목록) + shots: [[요격기, 대상]].
static func compute_intercepts(map: HexMap, damage_seed: int) -> Dictionary:
	var positions := {}
	var gear := {}
	for ch in map.get_characters():
		positions[ch] = ch.tile
		gear[ch] = AttackResolver.gear_of(ch)
	var turrets: Array[Structure] = []
	for ch in map.get_characters():
		if ch is Structure and (ch as Structure).intercept_range() > 0:
			turrets.append(ch)
	turrets.sort_custom(func(a: Structure, b: Structure) -> bool: return CollisionResolver._hex_before(a.tile, b.tile))
	var hits: Array = []
	var shots: Array = []
	var touched := {}
	var disabled: Array = []
	var k := 0
	for t in turrets:
		var best: Character = null
		var best_key := []
		for ch in map.get_characters():
			if ch.is_structure() or ch.team == t.team or ch.team == Character.Team.NEUTRAL:
				continue
			var d := HexGrid.distance(t.tile, ch.tile)
			var hp := _alive_sum(gear[ch])
			if d < 1 or d > t.intercept_range() or hp <= 0:
				continue
			var key := [d, hp]
			if best == null or key < best_key or (key == best_key and CollisionResolver._hex_before(ch.tile, best.tile)):
				best = ch
				best_key = key
		if best == null:
			continue
		var res := AttackResolver.resolve(positions, [{ "attacker": t, "origin": t.tile, "tile": best.tile,
				"damage": t.intercept_damage(), "push": false, "kind": "object", "target": best, "area": 0 }],
				gear, damage_seed + k)
		k += 1
		hits.append_array(res.hits)
		shots.append([t, best])
		for key2 in res.gear:
			touched[key2] = true
			var dur: Array = res.gear[key2]
			for i in dur.size():
				gear[key2][i].dur = dur[i]
		disabled.append_array(res.disabled)
	var new_gear := {}
	for ch in touched:
		new_gear[ch] = (gear[ch] as Array).map(func(g: Dictionary) -> int: return int(g.dur))
	return { "hits": hits, "gear": new_gear, "disabled": disabled, "revived": [], "repairs": [], "pushes": [],
			"shots": shots }


static func _alive_sum(slots: Array) -> int:
	var t := 0
	for g: Dictionary in slots:
		t += maxi(0, int(g.dur))
	return t


## 페이즈 종료: 암초 융기 잠복 −1.
func _age_environment() -> void:
	if reef_event:
		reef_event.latent -= 1


## 남은 페이즈 수 (이번 페이즈 포함). 충전 페이즈 수가 이보다 큰 행동은 고를 수 없다.
func remaining_phases() -> int:
	return PHASES_PER_TURN - phase + 1


## 이 행동을 이번 페이즈에 명령할 수 있는지 (턴 안에서 끝나야 함).
func fits_in_turn(action: CharacterAction) -> bool:
	return action.charge_steps <= remaining_phases()


func set_order(order: Order) -> void:
	if is_charging(order.actor):
		return  # 충전 중에는 명령을 받지 않음
	_orders[order.actor] = order
	orders_changed.emit()


func cancel_order(ch: Character) -> void:
	if is_charging(ch):
		return  # 스스로 취소할 수 없음
	if _orders.erase(ch):
		orders_changed.emit()


## 이전 페이즈부터 충전 중인지 (아군·적). 충전 중이면 명령을 받지 않는다.
func is_charging(ch: Character) -> bool:
	var o := get_any_order(ch.giant_head())
	return o != null and o.is_locked()


## 캐릭터의 현재 명령 (아군 명령 또는 적 계획, 없으면 null).
func get_any_order(ch: Character) -> Order:
	var o: Order = _orders.get(ch)
	if o == null and _enemy_plans.has(ch):
		o = _enemy_plans[ch]
	return o


func get_order(ch: Character) -> Order:
	return _orders.get(ch)


func get_orders() -> Array[Order]:
	var result: Array[Order] = []
	result.assign(_orders.values())
	return result


## 아군 명령 수 (`명령 실행 (N)` 표시용 — 적 명령은 세지 않음).
func order_count() -> int:
	return _orders.size()


## 페이즈 시작: 충전 중이 아닌 적의 명령을 정해 공개한다 (승부가 났으면 하지 않음).
## 충전 중인 적의 계획은 그대로 둔다 (위치가 바뀐 낡은 계획은 다시 정함 — 디버그 배치 변경).
func plan_enemy_phase(map: HexMap) -> void:
	if is_game_over():
		_enemy_plans = {}
		orders_changed.emit()
		return
	var kept := {}
	for e in _enemy_plans:
		var o: Order = _enemy_plans[e]
		if o != null and o.is_locked() and has_enemy_plan(e):
			kept[e] = o
	var plans := EnemyAI.decide(map, remaining_phases(), kept)
	for e in kept:
		plans[e] = kept[e]
	_enemy_plans = plans
	orders_changed.emit()


## 적 계획을 직접 정함 (테스트·디버그용). o = null 이면 대기.
func set_enemy_plan(ch: Character, o: Order) -> void:
	_enemy_plans[ch] = o
	orders_changed.emit()


func clear_enemy_plans() -> void:
	_enemy_plans.clear()
	orders_changed.emit()


## 적의 예정 행동. 계획이 있으면 has_enemy_plan(ch) == true 이고 대기면 null.
func get_enemy_plan(ch: Character) -> Order:
	ch = ch.giant_head()
	return _enemy_plans.get(ch) if has_enemy_plan(ch) else null


## 유효한 계획이 있는지. 계획 뒤 위치가 바뀐 적(테스트·디버그 배치 변경)의 낡은 계획은 없는 것으로 본다.
func has_enemy_plan(ch: Character) -> bool:
	ch = ch.giant_head()
	if not _enemy_plans.has(ch):
		return false
	var o: Order = _enemy_plans[ch]
	return o == null or (is_instance_valid(o.actor) and o.actor.tile == o.origin)


## 대기가 아닌 (유효한) 적 명령 목록.
func get_enemy_orders() -> Array[Order]:
	var result: Array[Order] = []
	for o: Order in _enemy_plans.values():
		if o != null and is_instance_valid(o.actor) and o.actor.tile == o.origin:
			result.append(o)
	return result


## 실행될 모든 명령 (아군 + 적).
func get_all_orders() -> Array[Order]:
	var result := get_orders()
	result.append_array(get_enemy_orders())
	return result


## 수행 단계 (I-019 처리 순서): 처리 순서표를 만들고 그 순서대로 행동을 **하나씩 효과 끝까지** 처리 → 페이즈 종료.
## 0. 페이즈 사이 충전 취소 검사 → 1. 효과 페이즈인 행동(firing) / 충전 준비 중(carry) 로 나눔, 사거리 재계산 목록(_pending)
## 2. 암초 융기 (순서표 맨 앞) → 3. 순서표 (ActionQueue) → 4. 차례대로: 이동(충돌 해소·충돌 피해) / 돌진 / 공격(피해·무력화·밀침)
##    / 수리 / 탐지 / 설치. 행동마다 즉시 판정 (승부가 나면 끝) → 5. 페이즈 종료 (풍화 → 자동 요격 → 충전 취소 → 무력화 → 다음 페이즈)
## 충전 중인 명령은 사거리만 재고(벗어나면 취소) 다음 페이즈로 넘어간다 (충전 단계 +1).
func execute_phase(map: HexMap) -> void:
	if is_executing or is_game_over():
		return
	is_executing = true
	# 페이즈 사이에 장비가 파괴되었거나 무력화된 캐릭터의 충전 명령은 먼저 취소 (I-010)
	for o in get_all_orders():
		if o.is_locked() and (o.actor.is_incapacitated() or not o.actor.can_use_action(o.action)):
			CollisionPlayer.cancel_text(map, o.actor)
			_orders.erase(o.actor)
			_enemy_plans.erase(o.actor)
	var orders := get_all_orders()
	var player_orders := get_orders()
	_orders.clear()
	_enemy_plans.clear()
	orders_changed.emit()
	var firing: Array[Order] = []
	var carry: Array[Order] = []
	for o in orders:
		if o.fires_now():
			firing.append(o)
		else:
			carry.append(o)
	_pending = []
	for o in firing + carry:
		var inp := tracker_input(o)
		if not inp.is_empty():
			_pending.append({ "order": o, "input": inp })
	_phase_arrived = {}
	last_result = { "events": [], "positions": {}, "removed": [], "arrived": {}, "crash": [], "cancelled": {} }
	last_attack = {}
	last_detect = []
	last_installed = []
	last_risen = []
	# 페이즈 시작 위치에서 사거리 확인 (충전 중 페이즈 사이에 벗어난 것)
	var cancel_events := _track(_positions(map), {}, [])
	for e: Dictionary in cancel_events:
		CollisionPlayer.cancel_text(map, e.char)
	# 2. 암초 융기 (I-014): 순서표 맨 앞
	_visuals = 0
	_busy = {}
	_next_visual_at = 0.0
	map.visual_only = true  # 연출은 화면만 — 칸 점유·체력은 계산 때 바로 확정 (R-041 연출 겹침)
	last_risen = _raise_reefs(map)
	if not last_risen.is_empty():
		await _run_spawn(map, last_risen, {})
		if is_game_over():
			await _finish_visuals(map)
			_end_game()
			return
	# 3. 처리 순서표
	var queue := ActionQueue.build(build_queue(firing), rng, order_override)
	last_queue = []
	for e: Dictionary in queue.order:
		last_queue.append(e.key)
	# 4. 차례대로 — 결과는 차례대로 바로 확정하고, 연출은 앞 연출이 끝나기 전에 ACTION_STAGGER 간격으로 겹쳐 시작
	var active := _active_count(map)
	for e: Dictionary in queue.order:
		var o: Order = e.group
		if not _turn_ok(map, o, int(e.piece)):
			continue
		if o.action is DashAction:
			await _run_dash(map, o)
		elif o.action is MoveAction:
			await _run_move(map, o, int(e.piece))
		elif o.action is AttackAction:
			await _run_attack(map, o)
		elif o.action is RepairAction:
			await _run_repair(map, o)
		elif o.action is DetectAction:
			var found := apply_detects(map, [o] as Array[Order])
			last_detect.append_array(found)
			if not found.is_empty():
				await _schedule([o.actor], func() -> void:
					DetectPlayer.play(map, found)
					await get_tree().create_timer(DETECT_VISUAL_SEC).timeout)
		elif o.action is InstallAction:
			var t := _install_turrets(map, [o] as Array[Order], {})
			last_installed.append_array(t)
			if not t.is_empty():
				var spawns := {}
				for s in t:
					spawns[s] = s.get_meta("spawn_from")
				await _run_spawn(map, t, spawns, [o.actor])
		if not is_game_over() and _active_count(map) != active:  # 즉시 판정: 제거·무력화가 생겼을 때
			outcome = judge(map.get_characters())
		active = _active_count(map)
		if is_game_over():
			await _finish_visuals(map)
			_end_game()
			return
	await _finish_visuals(map)
	# 5. 페이즈 종료: 구조물 풍화 (I-013) → 구조물 제거 → 자동 요격 (I-015) → 무력화 판정 → 승패
	if weather(map):
		await _remove_broken_structures(map)
	last_intercept = compute_intercepts(map, rng.randi())
	if not (last_intercept.hits as Array).is_empty():
		for shot: Array in last_intercept.shots:  # 요격기 → 대상 노란 선 번쩍임 (0.15초)
			map.flash_line(shot[0].tile, shot[1].tile, map.intercept_color, INTERCEPT_FLASH_SEC)
		await AttackPlayer.new(map).play(last_intercept)
		if not (last_intercept.disabled as Array).is_empty():
			outcome = judge(map.get_characters())
		if is_game_over():
			_end_game()
			return
	# 충전 취소 (I-010): 사거리 이탈, 장비 파괴·무력화·제거된 캐릭터의 충전, 제거된 대상을 노린 충전
	var alive_carry: Array[Order] = []
	for o in carry:
		if not (last_result.cancelled as Dictionary).has(o):
			alive_carry.append(o)
	alive_carry = _cancel_broken_charges(map, alive_carry)
	await _end_turn_incapacitated(map)
	if is_game_over():
		_end_game()
		return
	_carry_over(map, alive_carry, player_orders)
	_age_marks(map)
	_age_environment()
	phase += 1
	var new_turn := phase > PHASES_PER_TURN
	if new_turn:
		phase = 1
		turn += 1
		start_turn_environment(map)  # 새 턴의 암초 융기 사건 (I-014)
	is_executing = false
	phase_changed.emit(turn, phase)
	if new_turn:
		turn_changed.emit(turn)


# --- 처리 순서 (I-019) ------------------------------------------------------

## 순서표 항목: 행동마다 1개, 행군(여러 칸 일반 이동)은 칸마다 조각. 토큰 = 행동의 order_tokens().
func build_queue(firing: Array[Order]) -> Array:
	var entries: Array = []
	for o in firing:
		var n := o.actor.giant_head().display_name
		if o.actor.giant_head() is GiantPart:
			n = (o.actor.giant_head() as GiantPart).creature_name
		var pieces := 1
		if o.action is PathMoveAction:
			pieces = maxi(1, o.path.size())
		for k in pieces:
			entries.append({ "key": n if pieces == 1 else "%s#%d" % [n, k + 1], "name": n,
					"tokens": o.action.order_tokens(), "group": o, "piece": k })
	return entries


## 사거리 재계산 입력 (AttackTracker 형식): 공격·수리·탐지·설치, 충전 중인 게걸음(목표 중심 거리). 없으면 {}.
static func tracker_input(o: Order) -> Dictionary:
	if o.action is AttackAction:
		return attack_orders([o] as Array[Order])[0]
	if o.action is RepairAction:
		return repair_orders([o] as Array[Order])[0]
	if o.action is DetectAction:
		return detect_orders([o] as Array[Order])[0]
	if o.action is InstallAction:
		return install_orders([o] as Array[Order])[0]
	if o.action is RigidStepAction and not o.fires_now():
		return { "attacker": o.actor, "kind": "tile", "tile": o.target, "min": 0,
				"max": (o.action as RigidStepAction).max_range }
	return {}


## 차례 시작 검사: 행동자가 없으면 조용히 건너뜀, 무력화·장비 파괴·오브젝트 대상 제거면 `취소`.
## 사거리 재계산으로 이미 취소된 행동, 직전 조각 칸에 없는 행군(밀려남 → 중단)은 건너뜀.
func _turn_ok(map: HexMap, o: Order, piece: int) -> bool:
	var on_map := map.get_characters()
	if not is_instance_valid(o.actor) or not o.actor in on_map:
		return false
	if o.actor.is_incapacitated() or not o.actor.can_use_action(o.action):
		CollisionPlayer.cancel_text(map, o.actor)
		return false
	if o.is_object() and (not is_instance_valid(o.target_character) or not o.target_character in on_map):
		CollisionPlayer.cancel_text(map, o.actor)
		return false
	if not tracker_input(o).is_empty():
		var p := _pending_index(o)
		if p < 0:
			return false  # 이미 사거리 밖으로 취소됨
		_pending.remove_at(p)
		var t := AttackTracker.track(_positions(map), {}, [], [tracker_input(o)])
		if t.cancelled.has(0):  # 그 순간 위치로 사거리 확인
			(last_result.cancelled as Dictionary)[o] = true
			CollisionPlayer.cancel_text(map, o.actor)
			return false
	if o.action is PathMoveAction and piece >= 1 and o.actor.tile != o.path[piece - 1]:
		return false  # 행군 중 밀려남 → 남은 조각 중단
	return true


func _pending_index(o: Order) -> int:
	for i in _pending.size():
		if _pending[i].order == o:
			return i
	return -1


## 사거리 재계산 (I-006): 행동 하나의 충돌 이벤트마다 아직 차례가 오지 않은 행동을 재고, 벗어난 것은 영구 취소.
## 반환: 취소 이벤트를 끼운 이벤트 목록.
func _track(start: Dictionary, moves: Dictionary, events: Array) -> Array:
	var inputs: Array = []
	for p: Dictionary in _pending:
		inputs.append(p.input)
	var t := AttackTracker.track(start, moves, events, inputs)
	var keep: Array = []
	for i in _pending.size():
		if t.cancelled.has(i):
			(last_result.cancelled as Dictionary)[_pending[i].order] = true
		else:
			keep.append(_pending[i])
	_pending = keep
	return t.events


## 승패에 세는 (맵에 있고 무력화되지 않은, 구조물이 아닌) 캐릭터 수 — 바뀌었을 때만 판정.
static func _active_count(map: HexMap) -> int:
	var n := 0
	for ch in map.get_characters():
		if not ch.is_structure() and not ch.is_incapacitated():
			n += 1
	return n


static func _positions(map: HexMap) -> Dictionary:
	var pos := {}
	for ch in map.get_characters():
		pos[ch] = ch.tile
	return pos


## 앞 차례에 도착해 아직 그 칸에 있는 캐릭터 → 칸 / 진입 방향 (CollisionResolver effects).
func _arrived_effects(effects: Dictionary, moving: Dictionary) -> void:
	var arrived := {}
	var entry: Dictionary = effects.get("entry_dir", {})
	for ch in _phase_arrived:
		if moving.has(ch) or not is_instance_valid(ch) or ch.tile != _phase_arrived[ch].tile:
			continue
		arrived[ch] = _phase_arrived[ch].tile
		if not entry.has(ch) and int(_phase_arrived[ch].dir) >= 0:
			entry[ch] = _phase_arrived[ch].dir
	effects["arrived"] = arrived
	effects["entry_dir"] = entry


## 결과의 도착 상태로 _phase_arrived 갱신 (밀려난 캐릭터는 빠짐).
func _update_arrived(res: Dictionary, start: Dictionary, entry: Dictionary) -> void:
	var next := {}
	for ch in res.get("arrived", {}):
		var dir: int = int(entry[ch]) if entry.has(ch) else (int(_phase_arrived[ch].dir) if _phase_arrived.has(ch)
				else CollisionResolver.approx_direction(start.get(ch, res.arrived[ch]), res.arrived[ch]))
		next[ch] = { "tile": res.arrived[ch], "dir": dir }
	_phase_arrived = next


## 이번 페이즈 도착 칸 (compute_attacks 의 arrived 인자).
func _arrived_tiles() -> Dictionary:
	var result := {}
	for ch in _phase_arrived:
		if is_instance_valid(ch) and ch.tile == _phase_arrived[ch].tile:
			result[ch] = _phase_arrived[ch].tile
	return result


## 행동 하나의 이동 목표: 1칸 이동·도약 = 목표 칸, 행군 = 그 조각의 칸, 헤엄 = 모든 부위 (뒤 부위는 앞 부위 칸),
## 게걸음 = 모든 칸 노드의 새 모양 칸.
static func move_targets_for(o: Order, piece: int = 0) -> Dictionary:
	var targets := {}
	if o.action is RigidStepAction and o.actor is GiantPart:
		var goals := (o.actor as GiantPart).shape_cells(o.target, o.facing)
		for m in goals:
			targets[m] = goals[m]
	elif o.action is PathMoveAction and not o.path.is_empty():
		targets[o.actor] = o.path[mini(piece, o.path.size() - 1)]
	else:
		targets[o.actor] = o.target
		if o.action is SwimAction and o.actor is GiantPart:
			for part in (o.actor as GiantPart).parts():
				if part.front != null:
					targets[part] = part.front.tile
	return targets


## 이동 행동 하나: 결과 계산 → 칸 점유·충돌 피해를 바로 확정 → 연출(이동 → 겹침 해소 → 충돌 피해) 예약.
## 도약(게걸음 평행 이동 포함)은 진입 방향 무작위 6방향 중 하나 (I-018, 착지마다 한 번).
func _run_move(map: HexMap, o: Order, piece: int) -> void:
	var targets := move_targets_for(o, piece)
	var start := _positions(map)
	var power := {}
	for ch in map.get_characters():
		power[ch] = ch.collision_power
	var effects := object_effects(map)
	var entry := {}
	if o.action.move_type == "leap":
		if o.action is RigidStepAction and o.actor.tile == o.target:
			for m: Character in targets:  # 제자리 회전: 칸마다 중심 → 그 칸
				if targets[m] != m.tile:
					entry[m] = CollisionResolver.direction_index(o.target, targets[m])
		else:
			var d := rng.randi_range(0, 5)
			for m in targets:
				entry[m] = d
	effects["entry_dir"] = entry
	_arrived_effects(effects, targets)
	var res := CollisionResolver.resolve(start, targets, power, map.get_tile_set(), rng, effects)
	var events := _track(start, targets, res.events)
	var old_facing := (o.actor as GiantPart).facing if o.actor is GiantPart else -1
	if o.action is SwimAction and o.actor is GiantPart:  # 헤엄: 먼저 갈 방향을 봄 (몸통이 따라와 이웃이면 몸통 → 머리 방향)
		var sd := CollisionResolver.direction_index(o.actor.tile, o.target)
		if sd >= 0:
			(o.actor as GiantPart).facing = sd
	_merge_result(res, events)
	_apply_positions(map, res)
	if o.action is RigidStepAction and o.actor is GiantPart:
		(o.actor as GiantPart).facing = o.facing
	_update_arrived(res, start, effects.entry_dir)
	var crash := _apply_attack_logic(map, crash_attacks(map, res.crash), "crash")
	await _schedule(_involved(targets.keys(), events, crash.involved), func() -> void:
		await _animate_move(map, o, targets, start, old_facing)
		await CollisionPlayer.new(map).play(events)
		_refresh_giants(res.positions)
		await crash.job.call())


func _animate_move(map: HexMap, o: Order, targets: Dictionary, start: Dictionary, old_facing: int) -> void:
	if o.action is RigidStepAction and o.actor is GiantPart:
		await (o.action as RigidStepAction).execute_rigid(map, o.actor as GiantPart, o.target, o.facing)
	elif o.action is SwimAction and o.actor is GiantPart:
		await (o.action as SwimAction).animate(map, o.actor as GiantPart, start, targets, old_facing)
	else:
		await o.action.execute(map, o.actor, targets[o.actor])


## 돌진 (I-018): 경로(방향은 명령 때, 칸은 지금 칸에서 다시) 를 칸마다 충돌하며 진행 → 충돌 피해·돌파 피해.
func _run_dash(map: HexMap, o: Order) -> void:
	var a := o.action as DashAction
	var dir := o.facing if o.facing >= 0 else CollisionResolver.direction_index(o.origin, o.target)
	var path := a.dash_path(map, o.actor.tile, dir)
	if path.is_empty():
		return
	var start := _positions(map)
	var power := {}
	for ch in map.get_characters():
		power[ch] = ch.collision_power
	var effects := object_effects(map)
	effects["breach"] = a.breach_damage
	_arrived_effects(effects, { o.actor: true })
	var res := CollisionResolver.resolve_dash(start, o.actor, path, dir, power, map.get_tile_set(), rng, effects,
			DashAction.CHARGE_BONUS)
	var events := _track(start, {}, res.events)
	_merge_result(res, events)
	_apply_positions(map, res)
	var entry: Dictionary = effects.entry_dir
	entry[o.actor] = dir
	_update_arrived(res, start, entry)
	var crash := _apply_attack_logic(map, crash_attacks(map, res.crash), "crash")
	await _schedule(_involved([o.actor], events, crash.involved), func() -> void:
		await CollisionPlayer.new(map).play(events)
		await crash.job.call())


## 공격 하나: 피해 → 무력화 → 구조물 제거 → 밀침(새 밀치기) → 밀치기 승리·밀침 충돌 피해. 결과는 바로 확정, 연출은 예약.
func _run_attack(map: HexMap, o: Order) -> void:
	var res := compute_attacks(map, [tracker_input(o)], _arrived_tiles(), rng.randi(), rng)
	_merge_attack(res)
	var hit := _apply_gear(map, res.attack)
	var involved: Array = [o.actor] + hit.involved
	if not (res.attack.disabled as Array).is_empty() or not (res.attack.revived as Array).is_empty():
		outcome = judge(map.get_characters())
	if is_game_over():
		await _schedule(involved, func() -> void:
			await AttackPlayer.new(map).play(res.attack, false)
			await _fade_remove(map, hit.broken))
		return
	var start := _positions(map)
	var events := _track(start, {}, res.push.events)
	var push_res := { "positions": res.push.positions, "removed": res.push.removed }
	_apply_positions(map, push_res)
	var crash := _apply_attack_logic(map, crash_attacks(map, res.push.crash) + bash_attacks(map, res.push.bash_wins),
			"push_crash")
	await _schedule(_involved(involved, events, crash.involved), func() -> void:
		await AttackPlayer.new(map).play(res.attack, false)
		await _fade_remove(map, hit.broken)
		await CollisionPlayer.new(map).play(events)
		_refresh_giants(res.push.positions)
		await crash.job.call())


func _run_repair(map: HexMap, o: Order) -> void:
	var res := compute_attacks(map, [], {}, rng.randi(), rng, [tracker_input(o)])
	_merge_attack(res)
	var hit := _apply_gear(map, res.attack)
	await _schedule([o.actor] + hit.involved, func() -> void:
		await AttackPlayer.new(map).play(res.attack, false))


## 암초 융기·요격기 생성: 크기 0 으로 겹쳐 놓은 것을 겹침 해소 (spawns: 요격기 → 설치자 칸, '도착'으로 계산). 연출 = 솟음 → 충돌.
func _run_spawn(map: HexMap, list: Array, spawns: Dictionary, extra: Array = []) -> void:
	var start := _positions(map)
	var targets := {}
	var power := {}
	for ch in map.get_characters():
		power[ch] = ch.collision_power
		if spawns.has(ch):
			start[ch] = spawns[ch]
			targets[ch] = ch.tile
	var effects := object_effects(map)
	_arrived_effects(effects, targets)
	var res := CollisionResolver.resolve(start, targets, power, map.get_tile_set(), rng, effects)
	var events := _track(start, targets, res.events)
	_merge_result(res, events)
	_apply_positions(map, res)
	_update_arrived(res, start, effects.entry_dir)
	var crash := _apply_attack_logic(map, crash_attacks(map, res.crash), "crash")
	await _schedule(_involved(list + extra, events, crash.involved), func() -> void:
		_running = 0
		for s in list:
			if is_instance_valid(s):
				_running += 1
				_rise(s)
		while _running > 0:
			await get_tree().process_frame
		await CollisionPlayer.new(map).play(events)
		await crash.job.call())


## 피해 공격 목록(충돌 피해·돌파·밀치기 승리)을 판정해 바로 확정. 반환: { job: 연출 Callable, involved: [캐릭터] }.
func _apply_attack_logic(map: HexMap, attacks: Array, label: String) -> Dictionary:
	if attacks.is_empty():
		return { "job": func() -> void: pass, "involved": [] }
	var after := compute_attacks(map, attacks, {}, rng.randi(), rng)
	if label == "push_crash":
		if last_attack.is_empty():
			_merge_attack({ "attack": { "hits": [], "gear": {}, "disabled": [], "revived": [], "repairs": [], "pushes": [] },
					"push": { "events": [], "crash": [], "bash_wins": [], "positions": {}, "removed": [] } })
		last_attack["push_crash"] = after.attack
	var hit := _apply_gear(map, after.attack)
	if not (after.attack.disabled as Array).is_empty():
		outcome = judge(map.get_characters())
	return { "involved": hit.involved, "job": func() -> void:
		await AttackPlayer.new(map).play(after.attack, false)
		await _fade_remove(map, hit.broken) }


## 판정 결과의 장비 체력을 바로 적용 (화면 갱신은 연출 때) + 모든 부위가 손상된 구조물을 맵에서 뺌.
## 반환: { involved: 맞은·수리된 캐릭터, broken: 뺀 구조물 }.
func _apply_gear(map: HexMap, attack: Dictionary) -> Dictionary:
	var involved: Array = []
	for ch: Character in attack.gear:
		if is_instance_valid(ch):
			ch.set_durability(attack.gear[ch], false)
			involved.append(ch)
	var broken: Array = []
	for ch in map.get_characters():
		if ch.is_structure() and ch.is_incapacitated():
			broken.append(ch)
	for ch: Character in broken:
		map.drop_character(ch)
		_on_character_removed(ch)
	return { "involved": involved + broken, "broken": broken }


## 계산 결과의 위치·제거를 맵 점유에 바로 확정 (노드 위치는 연출이 옮김).
func _apply_positions(map: HexMap, res: Dictionary) -> void:
	for ch in res.get("removed", []):
		if is_instance_valid(ch):
			map.drop_character(ch)
			_on_character_removed(ch)
	var on_map := map.get_characters()
	for ch in res.get("positions", {}):
		if is_instance_valid(ch) and ch in on_map and ch.tile != res.positions[ch]:
			map.place_logical(ch, res.positions[ch])
	for ch in on_map:
		if ch is GiantPart and (ch as GiantPart).is_head() and not (ch as GiantPart).is_rigid():
			(ch as GiantPart).core.update_facing_logic()


## 연출이 끝난 뒤 거대 생명체의 띠·방향 다시 그림.
func _refresh_giants(positions: Dictionary) -> void:
	for ch in positions:
		if is_instance_valid(ch) and ch is GiantPart:
			(ch as GiantPart).refresh_bands()


## 맵에서 이미 뺀 오브젝트를 흐리게 지운다 (연출만).
func _fade_remove(map: HexMap, list: Array) -> void:
	if list.is_empty():
		return
	await AttackPlayer.new(map).remove_all(list, false)


## 연출 예약 (R-041): 앞 연출 시작 후 ACTION_STAGGER 가 지났고, 관련 캐릭터의 앞 연출이 모두 끝났으면 시작 (기다리지 않음).
func _schedule(involved: Array, job: Callable) -> void:
	while true:
		var now := Time.get_ticks_msec() / 1000.0
		var free := not involved.any(func(c: Variant) -> bool: return int(_busy.get(c, 0)) > 0)
		if free and now >= _next_visual_at:
			break
		await get_tree().process_frame
	_next_visual_at = Time.get_ticks_msec() / 1000.0 + ACTION_STAGGER
	for c in involved:
		_busy[c] = int(_busy.get(c, 0)) + 1
	_visuals += 1
	_play_job(involved, job)


func _play_job(involved: Array, job: Callable) -> void:
	await job.call()
	for c in involved:
		_busy[c] = int(_busy.get(c, 0)) - 1
		if _busy[c] <= 0:
			_busy.erase(c)
	_visuals -= 1


## 남은 연출이 모두 끝날 때까지 기다린 뒤 맵을 보통 모드로.
func _finish_visuals(map: HexMap) -> void:
	while _visuals > 0:
		await get_tree().process_frame
	map.visual_only = false


## 연출에 관련된 캐릭터: keys + 이벤트의 char·other·chars + extra.
static func _involved(keys: Array, events: Array, extra: Array = []) -> Array:
	var s := {}
	for k in keys + extra:
		s[k] = true
	for e: Dictionary in events:
		for f in ["char", "other"]:
			if e.has(f) and e[f] is Object:
				s[e[f]] = true
		for c in e.get("chars", []):
			s[c] = true
	return s.keys()


## 행동별 충돌 결과를 last_result 에 이어 붙임 (테스트·디버그용).
func _merge_result(res: Dictionary, events: Array) -> void:
	(last_result.events as Array).append_array(events)
	(last_result.removed as Array).append_array(res.removed)
	(last_result.crash as Array).append_array(res.crash)
	last_result.positions = res.positions
	(last_result.arrived as Dictionary).merge(res.arrived, true)


## 행동별 공격 결과를 last_attack 에 이어 붙임 { attack: {hits, gear, disabled, revived, repairs, pushes}, push: {events, crash, bash_wins, positions} }.
func _merge_attack(res: Dictionary) -> void:
	if last_attack.is_empty():
		last_attack = { "attack": { "hits": [], "gear": {}, "disabled": [], "revived": [], "repairs": [], "pushes": [] },
				"push": { "events": [], "crash": [], "bash_wins": [], "positions": {}, "removed": [] } }
	for k in ["hits", "disabled", "revived", "repairs", "pushes"]:
		(last_attack.attack[k] as Array).append_array(res.attack[k])
	(last_attack.attack.gear as Dictionary).merge(res.attack.gear, true)
	for k in ["events", "crash", "bash_wins", "removed"]:
		(last_attack.push[k] as Array).append_array(res.push[k])
	last_attack.push.positions = res.push.positions


## 충전 명령 중 행동자가 무력화되었거나 그 행동의 장비가 파괴된 것은 취소 (`취소` 글자).
## 행동자·오브젝트 대상이 맵에서 사라진 것은 조용히 뺀다.
func _cancel_broken_charges(map: HexMap, carry: Array[Order]) -> Array[Order]:
	var kept: Array[Order] = []
	var on_map := map.get_characters()
	for o in carry:
		if not is_instance_valid(o.actor) or not o.actor in on_map:
			continue
		if o.is_object() and (not is_instance_valid(o.target_character) or not o.target_character in on_map):
			CollisionPlayer.cancel_text(map, o.actor)
			continue
		if o.actor.is_incapacitated() or not o.actor.can_use_action(o.action):
			CollisionPlayer.cancel_text(map, o.actor)
			continue
		kept.append(o)
	return kept


## 살아남은 충전 명령을 다음 페이즈로 넘김 (페이즈 종료 시 제거된 캐릭터 관련은 뺌).
func _carry_over(map: HexMap, carry: Array[Order], player_orders: Array[Order]) -> void:
	var on_map := map.get_characters()
	for o in carry:
		if not is_instance_valid(o.actor) or not o.actor in on_map or o.actor.is_incapacitated():
			continue
		if o.is_object() and (not is_instance_valid(o.target_character) or not o.target_character in on_map):
			continue
		o.advance()
		if o in player_orders:
			_orders[o.actor] = o
		else:
			_enemy_plans[o.actor] = o
	orders_changed.emit()


## 충돌 이벤트 재생. 제거될 때마다 승부 판정 → 승부가 나면 남은 이벤트는 재생하지 않음.
func _play_collisions(map: HexMap, events: Array) -> void:
	var player := CollisionPlayer.new(map)
	player.character_removed.connect(_on_character_removed)
	player.stop_check = func() -> bool:
		outcome = judge(map.get_characters())
		return is_game_over()
	await player.play(events)


## 페이즈 종료: 무력화된 캐릭터의 남은 페이즈 −1 → 0 이 된 캐릭터를 동시에 제거 (0.3초 흐려짐) → 승부 판정.
func _end_turn_incapacitated(map: HexMap) -> void:
	var expired: Array = []
	for ch in map.get_characters():
		if ch.is_giant() and ch.giant_head() != ch:
			continue  # 거대 생명체: 카운트는 머리만, 만료되면 모든 부위 함께 (I-017)
		if ch.is_incapacitated() and not ch.is_structure():
			ch.incap_left -= 1
			if ch.incap_left <= 0:
				expired.append(ch)
				if ch is GiantPart:
					for m in (ch as GiantPart).cells():  # 강체형은 모든 칸 노드 (I-017 2부)
						if m != ch and m.get_parent() == map.characters_root:
							expired.append(m)
			else:
				ch.refresh_state()  # 표지 숫자 갱신
	if expired.is_empty():
		return
	var ap := AttackPlayer.new(map)
	ap.character_removed.connect(_on_character_removed)
	await ap.remove_all(expired)
	outcome = judge(map.get_characters())


## 풍화 (I-013): 구조물의 살아 있는 풍화 부위 체력을 그 값만큼 직접 깎는다 (무작위·감소 없음, 글자 없음).
## 깎인 구조물이 있으면 true.
static func weather(map: HexMap) -> bool:
	var any := false
	for ch in map.get_characters():
		if not ch.is_structure():
			continue
		for e: Equipment in ch.equipment:
			if e.weathering > 0 and not e.is_broken():
				e.durability = maxi(0, e.durability - e.weathering)
				any = true
		ch.refresh_state()
	return any


## 모든 부위가 손상된 구조물(I-013)을 즉시 제거 (0.3초 흐려짐).
func _remove_broken_structures(map: HexMap) -> void:
	var broken: Array = []
	for ch in map.get_characters():
		if ch.is_structure() and ch.is_incapacitated():
			broken.append(ch)
	if broken.is_empty():
		return
	var ap := AttackPlayer.new(map)
	ap.character_removed.connect(_on_character_removed)
	await ap.remove_all(broken)


## 승부가 남: 남은 연출·계산 결과는 적용하지 않음 (_check_result 생략), 턴도 그대로.
func _end_game() -> void:
	is_executing = false
	game_over.emit(outcome)


func is_game_over() -> bool:
	return outcome != Outcome.NONE


## 행동 가능한(필드에 남아 있고 무력화되지 않은) 캐릭터로 승부 판정 (I-007):
## 적 0명 → 승리, 아군 0명 → 패배, 둘 다 0명 → 무승부. 구조물은 세지 않음 (I-013).
static func judge(characters: Array[Character]) -> Outcome:
	var players := 0
	var enemies := 0
	for ch in characters:
		if ch.is_incapacitated() or ch.is_structure() or ch.giant_head() != ch:
			continue  # 거대 생명체는 머리만 셈 (I-017)
		if ch.team == Character.Team.PLAYER:
			players += 1
		else:
			enemies += 1
	if players == 0 and enemies == 0:
		return Outcome.DRAW
	if enemies == 0:
		return Outcome.VICTORY
	if players == 0:
		return Outcome.DEFEAT
	return Outcome.NONE


## 현재 맵 상태와 명령으로 충돌 결과를 계산 (순수 계산, 화면 변화 없음).
## spawns: 이번 페이즈에 생긴 요격기 → 설치자 칸 (I-015). 설치자 칸에서 설치 칸으로 '도착'한 것으로 계산 (도착 +2).
static func compute_collisions(map: HexMap, orders: Array[Order], rng: RandomNumberGenerator = null,
		spawns: Dictionary = {}) -> Dictionary:
	var start := {}
	var power := {}
	var targets := move_targets(orders)
	for ch in map.get_characters():
		start[ch] = ch.tile
		power[ch] = ch.collision_power
		if spawns.has(ch):
			start[ch] = spawns[ch]
			targets[ch] = ch.tile
	var effects := object_effects(map)
	effects["entry_dir"] = rigid_entry_dirs(orders)
	return CollisionResolver.resolve(start, targets, power, map.get_tile_set(), rng, effects)


## 이번 페이즈에 착지하는 게걸음 (I-017 2부) 의 칸별 진입 방향: 옛 중심 → 새 중심의 근사 방향.
## 제자리 회전이면 칸마다 중심 → 그 칸 방향 (중심 칸 자신은 이동 없음).
static func rigid_entry_dirs(orders: Array[Order]) -> Dictionary:
	var result := {}
	for o in orders:
		if not (o.action is RigidStepAction and o.fires_now() and o.actor is GiantPart):
			continue
		var core := o.actor as GiantPart
		var goals := core.shape_cells(o.target, o.facing)
		for m: GiantPart in goals:
			if core.tile != o.target:
				result[m] = CollisionResolver.approx_direction(core.tile, o.target)
			elif goals[m] != m.tile and m.shape_rel != GiantPart.CENTER:
				result[m] = CollisionResolver.direction_index(o.target, goals[m])
	return result


## 오브젝트 지속 효과 (I-013) → CollisionResolver effects 입력: { fixed: {오브젝트: true}, crash: {오브젝트: 피해} }.
static func object_effects(map: HexMap) -> Dictionary:
	var fixed := {}
	var fixed_hp := {}
	var crash := {}
	for ch in map.get_characters():
		if ch.is_fixed():
			fixed[ch] = true
			fixed_hp[ch] = ch.hp
		if ch.crash_damage() > 0:
			crash[ch] = ch.crash_damage()
	var rigid := {}  # 강체형 칸 → 핵심 (I-017 2부)
	for ch in map.get_characters():
		if ch is GiantPart and (ch as GiantPart).is_rigid():
			rigid[ch] = (ch as GiantPart).core
	return { "fixed": fixed, "fixed_hp": fixed_hp, "crash": crash, "chain": chain_links(map), "rigid": rigid }


## 사슬형 거대 생명체의 연결 (I-017) → CollisionResolver effects.chain: { 뒤 부위: 앞 부위 } (둘 다 맵에 있을 때).
static func chain_links(map: HexMap) -> Dictionary:
	var links := {}
	var on_map := map.get_characters()
	for ch in on_map:
		if ch is GiantPart and (ch as GiantPart).front != null and (ch as GiantPart).front in on_map:
			links[ch] = (ch as GiantPart).front
	return links


## 충돌 피해 기록 (I-013) → AttackResolver 공격 입력 (오브젝트 지정형, 밀침 없음). 충돌 1회마다 따로.
## 피해자·원인이 맵에 없으면 뺀다. 무력화된 피해자는 AttackResolver 가 걸러낸다 (맞지 않음).
static func crash_attacks(map: HexMap, crash: Array) -> Array:
	var result: Array = []
	var on_map := map.get_characters()
	for c: Dictionary in crash:
		var victim: Character = c.target
		if not is_instance_valid(victim) or not victim in on_map:
			continue
		# 부서진 고정 오브젝트의 남은 체력 피해 (crumble, I-017): 원인이 이미 사라졌으므로 피해자 자신을 공격자 자리에
		var source: Character = victim
		if not c.get("crumble", false):
			source = c.source
			if not is_instance_valid(source) or not source in on_map:
				continue
		result.append({ "attacker": source, "origin": source.tile, "tile": victim.tile, "damage": int(c.amount),
				"push": false, "kind": "object", "target": victim, "area": 0, "crash": true })
	return result


## 새 밀치기에서 이긴 것 (I-017) → 대상에게 추가 피해 BASH_WIN_BONUS (밀침 뒤 충돌 피해와 함께 판정).
static func bash_attacks(map: HexMap, wins: Array) -> Array:
	var result: Array = []
	var on_map := map.get_characters()
	for w: Array in wins:
		var attacker: Character = w[0]
		var victim: Character = w[1]
		if not is_instance_valid(attacker) or not is_instance_valid(victim) or not attacker in on_map or not victim in on_map:
			continue
		result.append({ "attacker": attacker, "origin": attacker.tile, "tile": victim.tile, "damage": BASH_WIN_BONUS,
				"push": false, "kind": "object", "target": victim, "area": 0, "crash": true })
	return result


## 행동 종류(AttackAction·RepairAction·DetectAction 등)가 같은 명령만 원래 순서대로 고른 목록.
## attack_orders / repair_orders / detect_orders 와 같은 순서라 AttackTracker 취소 번호를 그대로 맞출 수 있다.
static func orders_of(orders: Array[Order], action_type: Script) -> Array[Order]:
	var result: Array[Order] = []
	for o in orders:
		if is_instance_of(o.action, action_type):
			result.append(o)
	return result


## 탐지 명령의 AttackTracker 입력 (I-016): 두 모드 모두 타일 지정형 — 관측수 ↔ 중심 칸 거리 min~max.
static func detect_orders(orders: Array[Order]) -> Array:
	var result: Array = []
	for order in orders:
		var a := order.action as DetectAction
		result.append({ "attacker": order.actor, "kind": "tile", "tile": order.target, "min": a.min_range, "max": a.max_range })
	return result


## 탐지 적용 (I-011 / I-016 지점 스캔): 중심 칸 반경 안 적 전부 — 광역 = 기본 단계 −1 (누적 안 함), 정밀 = 0.
## 행동자가 맵에 없거나 무력화되었으면 무효. 반환: [{ actor, wide, center, tiles: [맵 안 스캔 칸], hits: [적] }]
func apply_detects(map: HexMap, detects: Array[Order]) -> Array:
	var result: Array = []
	var on_map := map.get_characters()
	for o in detects:
		if not is_instance_valid(o.actor) or not o.actor in on_map or o.actor.is_incapacitated():
			continue
		var a := o.action as DetectAction
		var tiles: Array[Vector2i] = []
		for t in a.area_tiles(o.target):
			if map.has_tile(t):
				tiles.append(t)
		var hits: Array[Character] = []
		for part in on_map:
			var ch := part.giant_head()  # 거대 생명체: 어느 부위든 걸리면 생명체(머리) 탐지 (I-017)
			if ch.team != o.actor.team and not ch.is_structure() and part.tile in tiles and not ch in hits:
				hits.append(ch)
				mark_detected(ch, maxi(0, base_security(ch) - 1) if a.is_wide() else 0)
		if reef_event:  # 암초 융기 (I-014): 잠복 ≤ 3 이고 실제 칸이 스캔 범위 안이면 감지
			reef_event.try_detect(tiles)
		result.append({ "actor": o.actor, "wide": a.is_wide(), "center": o.target, "tiles": tiles, "hits": hits })
	return result


## 공격 명령 목록 (AttackTracker / AttackResolver 입력 형식).
## 거대 생명체 (I-017 2부): 강체형 핵심의 공격은 그 행동 부위의 칸들에서 가장 가까운 칸 기준 (attacker_cells)이고
## 자기 몸은 맞지 않음 (exclude). 여러 칸 부위를 노린 오브젝트 지정형은 그 부위의 칸들 (target_cells).
static func attack_orders(orders: Array[Order]) -> Array:
	var result: Array = []
	for order in orders:
		if order.action is AttackAction:
			var a := order.action as AttackAction
			var entry := { "attacker": order.actor, "origin": order.origin, "tile": order.target,
					"damage": a.damage, "push": a.push, "kind": "object" if a.is_object() else "tile",
					"target": order.target_character, "area": a.area,
					"min": a.min_range, "max": a.max_range }
			if order.actor is GiantPart and (order.actor as GiantPart).is_rigid():
				var g := order.actor as GiantPart
				entry["attacker_cells"] = g.action_cells(a)
				entry["exclude"] = g.cells()
			if order.target_character is GiantPart and (order.target_character as GiantPart).is_rigid():
				entry["target_cells"] = (order.target_character as GiantPart).part_cells()
			result.append(entry)
	return result


## 수리 명령 목록 (AttackTracker 입력 형식 겸 AttackResolver repairs 형식). 자기 수리는 최소 사거리 0.
static func repair_orders(orders: Array[Order]) -> Array:
	var result: Array = []
	for order in orders:
		if order.action is RepairAction:
			var a := order.action as RepairAction
			result.append({ "attacker": order.actor, "actor": order.actor, "kind": "object",
					"target": order.target_character, "tile": order.target, "slot": order.slot, "amount": a.amount,
					"min": 0 if order.target_character == order.actor else a.min_range, "max": a.max_range })
	return result


## 현재 맵(충돌 해소 후)에서 공격 판정 + 밀침 계산 (순수 계산, 화면 변화 없음).
## arrived: 충돌 결과의 '도착 칸에 남아 있는 캐릭터' (밀침 충돌에서 도착 보너스, 무력화되면 없음).
## damage_seed: 피해 분배 시드. 밀침 충돌력은 판정 후 장비 상태 기준 (파괴 즉시 반영).
static func compute_attacks(map: HexMap, attacks: Array, arrived: Dictionary = {}, damage_seed: int = 0,
		rng: RandomNumberGenerator = null, repairs: Array = []) -> Dictionary:
	var positions := {}
	var gear := {}
	var alias := {}  # 강체형 칸 → 부위 대표 칸 (I-017 2부, 같은 장비를 한 번만)
	for ch in map.get_characters():
		positions[ch] = ch.tile
		if ch is GiantPart and (ch as GiantPart).is_rigid() and (ch as GiantPart).part_owner != ch:
			alias[ch] = (ch as GiantPart).part_owner
			continue
		if ch.is_giant() and ch.giant_head() != ch and ch.is_incapacitated():
			continue  # 머리가 무력화된 거대 생명체의 몸통·꼬리는 맞지 않음 (I-017)
		gear[ch] = AttackResolver.gear_of(ch)
	var attack := AttackResolver.resolve(positions, attacks, gear, damage_seed, Character.MIN_DAMAGE, repairs, alias)
	var power := {}
	var still_arrived := {}
	var effects := object_effects(map)
	for ch: Character in attack.disabled:
		if ch.is_structure():  # 모든 부위가 손상된 구조물은 밀침 전에 제거됨 (I-013)
			positions.erase(ch)
			(effects.fixed as Dictionary).erase(ch)
			(effects.crash as Dictionary).erase(ch)
	for ch in map.get_characters():
		power[ch] = AttackResolver.power_after(ch, attack.gear[ch]) if attack.gear.has(ch) else ch.collision_power
		if ch is GiantPart and (ch as GiantPart).is_rigid():
			power[ch] = _rigid_power_after(ch as GiantPart, attack.gear)
		var incap: bool = ch in attack.disabled or (ch.is_incapacitated() and not ch in attack.revived)
		if arrived.has(ch) and not incap:
			still_arrived[ch] = arrived[ch]
	var push := CollisionResolver.resolve_pushes(positions, still_arrived, attack.pushes, power,
			map.get_tile_set(), rng, effects)
	return { "attack": attack, "push": push }


## 강체형 생명체의 판정 후 충돌력: 기본 + 판정 뒤 살아 있는 부위의 충돌력 보너스 (모든 칸 같은 값).
static func _rigid_power_after(g: GiantPart, gear: Dictionary) -> int:
	var p := g.core.base_collision_power
	for rep in g.core.parts():
		var dur: Array = gear.get(rep, [])
		for i in rep.equipment.size():
			var alive: bool = int(dur[i]) > 0 if i < dur.size() else not rep.equipment[i].is_broken()
			if alive:
				p += rep.equipment[i].collision_bonus
	return p


## 이동 명령의 대상 칸 (캐릭터 → 칸). 이번 페이즈에 효과가 나는 것만 (충전 중인 게걸음은 제자리).
## 게걸음 (I-017 2부): 모든 칸 노드의 목표 = 새 모양의 칸.
static func move_targets(orders: Array[Order]) -> Dictionary:
	var targets := {}
	for order in orders:
		if order.action is MoveAction and not order.fires_now():
			continue
		if order.action is RigidStepAction and order.actor is GiantPart:
			var goals := (order.actor as GiantPart).shape_cells(order.target, order.facing)
			for m in goals:
				targets[m] = goals[m]
		elif order.action is MoveAction:
			targets[order.actor] = order.target
			if order.action is SwimAction and order.actor is GiantPart:
				# 헤엄 (I-017): 뒤 부위는 앞 부위의 지금 칸으로 (명령 시점 칸, 모두 '도착')
				for part in (order.actor as GiantPart).parts():
					if part.front != null:
						targets[part] = part.front.tile
	return targets


## 명령 접수 상태의 충돌 예상 칸 (`!` 마커): 칸 → 예상 인원.
## 적 이동은 보안 0단계 적의 것만 (I-016 — 보이지 않는 정보로 계산하지 않음). 숨겨진 적은 제자리로 계산.
func predict_collisions(map: HexMap) -> Dictionary:
	var start := {}
	for ch in map.get_characters():
		start[ch] = ch.tile
	return CollisionResolver.predict_overlaps(start, move_targets(visible_orders()))


## 플레이어에게 보이는 명령: 아군 명령 + 보안 0단계 적의 계획 (I-016).
func visible_orders() -> Array[Order]:
	var result := get_orders()
	for o in get_enemy_orders():
		if security_level(o.actor) == 0:
			result.append(o)
	return result


func _on_character_removed(ch: Character) -> void:
	_marks.erase(ch)
	_orders.erase(ch)
	_enemy_plans.erase(ch)
	character_removed.emit(ch)


## 연출이 끝난 맵 상태가 계산 결과와 같은지 확인 (다르면 오류 출력).
func _check_result(map: HexMap, positions: Dictionary) -> void:
	for ch in map.get_characters():
		if not positions.has(ch) or positions[ch] != ch.tile:
			push_error("충돌 연출 결과가 계산과 다름: %s" % ch.display_name)
		if ch is GiantPart and (ch as GiantPart).is_head():
			(ch as GiantPart).update_facing()  # 밀림으로 바뀐 몸 방향 (I-017)


## 융기 연출: 아래에서 솟음 (크기 0 → 1, 끝에 살짝 흔들림).
func _rise(reef: Structure) -> void:
	var tw := reef.create_tween()
	tw.tween_property(reef, "scale", Vector2.ONE * 1.15, RISE_SEC * 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(reef, "scale", Vector2.ONE, RISE_SEC * 0.3)
	tw.parallel().tween_property(reef, "rotation", 0.0, RISE_SEC * 0.3).from(0.12)
	await tw.finished
	_running -= 1
