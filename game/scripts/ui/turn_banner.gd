class_name TurnBanner
extends PanelContainer
## 턴 변경 배너: 화면 왼쪽 밖 → 중앙(0.3초 정지) → 오른쪽 밖. 세로는 항상 화면 중앙.
## 기획: design/systems/turn.md

const BANNER_SIZE := Vector2(460, 120)
const MOVE_IN_SEC := 0.45
const HOLD_SEC := 0.3
const MOVE_OUT_SEC := 0.45

var is_playing := false

var _label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.12, 0.17, 0.95)
	style.border_color = Color(1.0, 0.85, 0.3)
	style.set_border_width_all(3)
	style.set_corner_radius_all(14)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 16
	add_theme_stylebox_override("panel", style)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 64)
	_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.7))
	add_child(_label)
	custom_minimum_size = BANNER_SIZE
	size = BANNER_SIZE
	visible = false


## 배너 연출. 끝날 때까지 await 가능.
func play(turn: int) -> void:
	is_playing = true
	_label.text = "Turn %d" % turn
	var view := get_viewport_rect().size
	position = Vector2(start_x(), center_y(view))
	modulate.a = 1.0
	visible = true
	var tween := create_tween()
	tween.tween_property(self, "position:x", center_x(view), MOVE_IN_SEC) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_interval(HOLD_SEC)
	tween.tween_property(self, "position:x", end_x(view), MOVE_OUT_SEC) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tween.finished
	visible = false
	is_playing = false


## 첫 배너 끊김 방지: 큰 글자를 시작 시 거의 투명하게 한 번 그려 둔다.
func prewarm() -> void:
	_label.text = "Turn 0123456789"
	var view := get_viewport_rect().size
	position = Vector2(center_x(view), center_y(view))
	modulate.a = 0.01
	visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_playing:
		visible = false
		modulate.a = 1.0


func start_x() -> float:
	return -BANNER_SIZE.x


func center_x(view: Vector2) -> float:
	return (view.x - BANNER_SIZE.x) / 2.0


func end_x(view: Vector2) -> float:
	return view.x


func center_y(view: Vector2) -> float:
	return (view.y - BANNER_SIZE.y) / 2.0
