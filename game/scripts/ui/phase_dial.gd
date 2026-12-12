class_name PhaseDial
extends Control
## 태엽 다이얼 (I-010): 톱니 원판 + 눈금 PHASES 칸. 켜진 눈금 = 이번 턴에 남은 페이즈.
## 페이즈 수행이 끝날 때마다 한 칸 풀림(눈금 하나 어두워짐 + 원판이 한 칸 돌아감),
## 턴이 바뀌면 거꾸로 돌며 감김(눈금이 하나씩 다시 켜짐).
## 그리기: 눈금 수가 바뀔 때만 다시 그림 (매 프레임 그리지 않음). 회전은 노드 rotation 트윈.
## 기획: design/systems/turn.md

const PHASES := TurnManager.PHASES_PER_TURN
const RADIUS := 20.0
const TEETH := 12
const TOOTH_DEPTH := 4.0
const TICK_INNER := 9.0
const TICK_OUTER := 15.0
const TICK_WIDTH := 3.0
const BODY_COLOR := Color(0.72, 0.55, 0.25)
const BODY_EDGE := Color(0.35, 0.24, 0.1)
const HUB_COLOR := Color(0.25, 0.18, 0.08)
const LIT_COLOR := Color(1.0, 0.9, 0.55)
const DIM_COLOR := Color(0.3, 0.24, 0.15)
const UNWIND_SEC := 0.3
const WIND_SEC := 0.6
## 한 칸 풀릴 때 원판이 도는 각도
const STEP_ANGLE := TAU / PHASES

## 켜진 눈금 수 (남은 페이즈)
var lit := PHASES:
	set(value):
		value = clampi(value, 0, PHASES)
		if value != lit:
			lit = value
			queue_redraw()

var _tween: Tween


func _ready() -> void:
	custom_minimum_size = Vector2.ONE * (RADIUS + TOOTH_DEPTH) * 2.0
	size = custom_minimum_size
	pivot_offset = size / 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 즉시 표시 (연출 없음).
func show_remaining(n: int) -> void:
	if _tween:
		_tween.kill()
	lit = n


## 한 칸 풀림: 눈금 하나 어두워짐 + 원판이 한 칸 돌아감 (UNWIND_SEC). 끝날 때까지 await 가능.
func unwind_to(n: int) -> void:
	if _tween:
		_tween.kill()
	lit = n
	_tween = create_tween()
	_tween.tween_property(self, "rotation", rotation + STEP_ANGLE, UNWIND_SEC) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _tween.finished


## 태엽 감기: 거꾸로 돌며 눈금이 하나씩 다시 켜져 가득 참 (WIND_SEC). 끝날 때까지 await 가능.
func wind_up() -> void:
	if _tween:
		_tween.kill()
	var from := lit
	_tween = create_tween().set_parallel()
	_tween.tween_method(func(v: float) -> void: lit = roundi(v), float(from), float(PHASES), WIND_SEC)
	_tween.tween_property(self, "rotation", rotation - STEP_ANGLE * (PHASES - from), WIND_SEC) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await _tween.finished


func _draw() -> void:
	var c := size / 2.0
	# 톱니 원판: 다각형 1개
	var pts := PackedVector2Array()
	for i in TEETH * 4:
		var a := TAU * i / (TEETH * 4)
		var r := RADIUS + (TOOTH_DEPTH if (i % 4) in [1, 2] else 0.0)
		pts.append(c + Vector2.from_angle(a) * r)
	draw_colored_polygon(pts, BODY_COLOR)
	pts.append(pts[0])
	draw_polyline(pts, BODY_EDGE, 1.5, true)
	# 눈금: 선분 묶음 1개 (켜진 눈금은 밝게). 12시 방향부터 시계 방향으로, 남은 칸이 앞쪽
	var seg := PackedVector2Array()
	var colors := PackedColorArray()
	for i in PHASES:
		var a := -PI / 2.0 + STEP_ANGLE * i
		var d := Vector2.from_angle(a)
		seg.append(c + d * TICK_INNER)
		seg.append(c + d * TICK_OUTER)
		colors.append(LIT_COLOR if i < lit else DIM_COLOR)
	draw_multiline_colors(seg, colors, TICK_WIDTH)
	draw_circle(c, 4.0, HUB_COLOR)
