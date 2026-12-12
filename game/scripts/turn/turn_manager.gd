class_name TurnManager
extends Node
## 턴 진행과 명령 접수 관리.
## - 캐릭터마다 명령은 최대 1개. 새 명령을 접수하면 기존 명령은 교체된다.
## - execute_turn(): 접수된 이동을 '일제히' 실행 → 겹친 칸을 충돌로 해소 → 공격 판정(피해·제거·밀침) → 턴을 1 올린다.
##   충돌 결과는 실행 전에 CollisionResolver 로 미리 계산하고, 연출은 CollisionPlayer 가 재생한다.
## 기획: design/systems/turn.md

signal orders_changed
signal turn_changed(turn: int)
## 충돌로 필드에서 제거됨 (노드는 곧 해제됨)
signal character_removed(ch: Character)
## 승부가 남 (한쪽 또는 양쪽 전멸). 이후 실행·턴 증가 없음
signal game_over(outcome: Outcome)

## 승부 결과. NONE = 진행 중
enum Outcome { NONE, VICTORY, DEFEAT, DRAW }

var turn: int = 1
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


func set_order(order: Order) -> void:
	_orders[order.actor] = order
	orders_changed.emit()


func cancel_order(ch: Character) -> void:
	if _orders.erase(ch):
		orders_changed.emit()


func get_order(ch: Character) -> Order:
	return _orders.get(ch)


func get_orders() -> Array[Order]:
	var result: Array[Order] = []
	result.assign(_orders.values())
	return result


## 아군 명령 수 (`명령 실행 (N)` 표시용 — 적 명령은 세지 않음).
func order_count() -> int:
	return _orders.size()


## 턴 시작: 적 명령을 정해 공개한다 (승부가 났으면 하지 않음).
func plan_enemy_turn(map: HexMap) -> void:
	_enemy_plans = {} if is_game_over() else EnemyAI.decide(map)
	orders_changed.emit()


func clear_enemy_plans() -> void:
	_enemy_plans.clear()
	orders_changed.emit()


## 적의 예정 행동. 계획이 있으면 has_enemy_plan(ch) == true 이고 대기면 null.
func get_enemy_plan(ch: Character) -> Order:
	return _enemy_plans.get(ch) if has_enemy_plan(ch) else null


## 유효한 계획이 있는지. 계획 뒤 위치가 바뀐 적(테스트·디버그 배치 변경)의 낡은 계획은 없는 것으로 본다.
func has_enemy_plan(ch: Character) -> bool:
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


## 접수된 모든 명령을 동시에 실행 → 전부 끝날 때까지 대기 → 턴 증가.
func execute_turn(map: HexMap) -> void:
	if is_executing or is_game_over():
		return
	is_executing = true
	var orders := get_all_orders()
	_orders.clear()
	_enemy_plans.clear()
	orders_changed.emit()
	last_result = compute_collisions(map, orders)
	# 실행 중 사거리 재계산 (I-006): 이동 도착·밀림 한 걸음마다 → 취소 이벤트를 연출 이벤트 사이에 끼움
	var attacks := attack_orders(orders)
	var start := {}
	for ch in map.get_characters():
		start[ch] = ch.tile
	var tracked := AttackTracker.track(start, move_targets(orders), last_result.events, attacks)
	last_result.events = tracked.events
	last_result["cancelled"] = tracked.cancelled
	last_attack = {}
	# 1단계: 모든 이동을 동시에 끝까지
	_running = 0
	for order in orders:
		if order.action is MoveAction:
			_running += 1
			_run(order, map)  # await 하지 않음 → 동시에 시작
	while _running > 0:
		await get_tree().process_frame
	# 2단계: 겹침 해소 연출 (점유 정보도 함께 갱신)
	await _play_collisions(map, last_result.events)
	if is_game_over():
		_end_game()
		return
	var final_positions: Dictionary = last_result.positions
	# 3~5단계: 공격 판정 → HP 0 동시 제거 → 밀침 (취소되지 않은 공격만)
	var live: Array = []
	for i in attacks.size():
		if not tracked.cancelled.has(i):
			live.append(attacks[i])
	if not live.is_empty():
		last_attack = compute_attacks(map, live, last_result.arrived)
		var ap := AttackPlayer.new(map)
		ap.character_removed.connect(_on_character_removed)
		await ap.play(last_attack.attack)
		if not (last_attack.attack.killed as Array).is_empty():
			outcome = judge(map.get_characters())
		if is_game_over():
			_end_game()
			return
		await _play_collisions(map, last_attack.push.events)
		if is_game_over():
			_end_game()
			return
		final_positions = last_attack.push.positions
	_check_result(map, final_positions)
	turn += 1
	is_executing = false
	turn_changed.emit(turn)


## 충돌 이벤트 재생. 제거될 때마다 승부 판정 → 승부가 나면 남은 이벤트는 재생하지 않음.
func _play_collisions(map: HexMap, events: Array) -> void:
	var player := CollisionPlayer.new(map)
	player.character_removed.connect(_on_character_removed)
	player.stop_check = func() -> bool:
		outcome = judge(map.get_characters())
		return is_game_over()
	await player.play(events)


## 승부가 남: 남은 연출·계산 결과는 적용하지 않음 (_check_result 생략), 턴도 그대로.
func _end_game() -> void:
	is_executing = false
	game_over.emit(outcome)


func is_game_over() -> bool:
	return outcome != Outcome.NONE


## 남은 캐릭터로 승부 판정: 적 0명 → 승리, 아군 0명 → 패배, 둘 다 0명 → 무승부.
static func judge(characters: Array[Character]) -> Outcome:
	var players := 0
	var enemies := 0
	for ch in characters:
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
static func compute_collisions(map: HexMap, orders: Array[Order]) -> Dictionary:
	var start := {}
	var power := {}
	for ch in map.get_characters():
		start[ch] = ch.tile
		power[ch] = ch.collision_power
	return CollisionResolver.resolve(start, move_targets(orders), power, map.get_tile_set())


## 공격 명령 목록 (AttackTracker / AttackResolver 입력 형식).
static func attack_orders(orders: Array[Order]) -> Array:
	var result: Array = []
	for order in orders:
		if order.action is AttackAction:
			var a := order.action as AttackAction
			result.append({ "attacker": order.actor, "origin": order.origin, "tile": order.target,
					"damage": a.damage, "push": a.push, "kind": "object" if a.is_object() else "tile",
					"target": order.target_character, "area": a.area,
					"min": a.min_range, "max": a.max_range })
	return result


## 현재 맵(충돌 해소 후)에서 공격 판정 + 밀침 계산 (순수 계산, 화면 변화 없음).
## arrived: 충돌 결과의 '도착 칸에 남아 있는 캐릭터' (밀침 충돌에서 도착 보너스).
static func compute_attacks(map: HexMap, attacks: Array, arrived: Dictionary = {}) -> Dictionary:
	var positions := {}
	var hp := {}
	var reduction := {}
	var power := {}
	for ch in map.get_characters():
		positions[ch] = ch.tile
		hp[ch] = ch.hp
		reduction[ch] = ch.damage_reduction()
		power[ch] = ch.collision_power
	var attack := AttackResolver.resolve(positions, attacks, hp, reduction)
	for ch in attack.killed:
		positions.erase(ch)
	var push := CollisionResolver.resolve_pushes(positions, arrived, attack.pushes, power, map.get_tile_set())
	return { "attack": attack, "push": push }


## 이동 명령의 대상 칸 (캐릭터 → 칸).
static func move_targets(orders: Array[Order]) -> Dictionary:
	var targets := {}
	for order in orders:
		if order.action is MoveAction:
			targets[order.actor] = order.target
	return targets


## 명령 접수 상태의 충돌 예상 칸 (`!` 마커): 칸 → 예상 인원.
func predict_collisions(map: HexMap) -> Dictionary:
	var start := {}
	for ch in map.get_characters():
		start[ch] = ch.tile
	return CollisionResolver.predict_overlaps(start, move_targets(get_all_orders()))


func _on_character_removed(ch: Character) -> void:
	_orders.erase(ch)
	_enemy_plans.erase(ch)
	character_removed.emit(ch)


## 연출이 끝난 맵 상태가 계산 결과와 같은지 확인 (다르면 오류 출력).
func _check_result(map: HexMap, positions: Dictionary) -> void:
	for ch in map.get_characters():
		if not positions.has(ch) or positions[ch] != ch.tile:
			push_error("충돌 연출 결과가 계산과 다름: %s" % ch.display_name)


func _run(order: Order, map: HexMap) -> void:
	await order.action.execute(map, order.actor, order.target)
	_running -= 1
