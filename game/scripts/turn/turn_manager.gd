class_name TurnManager
extends Node
## 턴 진행과 명령 접수 관리.
## - 캐릭터마다 명령은 최대 1개. 새 명령을 접수하면 기존 명령은 교체된다.
## - execute_turn(): 접수된 명령을 '일제히' 실행하고, 모두 끝나면 턴을 1 올린다.
## 기획: design/systems/turn.md

signal orders_changed
signal turn_changed(turn: int)

var turn: int = 1
var is_executing := false

var _orders: Dictionary[Character, Order] = {}
var _running := 0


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


func order_count() -> int:
	return _orders.size()


## 접수된 모든 명령을 동시에 실행 → 전부 끝날 때까지 대기 → 턴 증가.
func execute_turn(map: HexMap) -> void:
	if is_executing:
		return
	is_executing = true
	var orders := get_orders()
	_orders.clear()
	orders_changed.emit()
	_running = orders.size()
	for order in orders:
		_run(order, map)  # await 하지 않음 → 동시에 시작
	while _running > 0:
		await get_tree().process_frame
	turn += 1
	is_executing = false
	turn_changed.emit(turn)


func _run(order: Order, map: HexMap) -> void:
	await order.action.execute(map, order.actor, order.target)
	_running -= 1
