class_name SlidePanel
extends PanelContainer
## 화면 옆 바깥에서 슬라이드해 들어오는 세로 패널 (너비 = 화면의 1/3, 높이 = 화면 전체 - 여백).
## from_left 가 true 면 왼쪽, 아니면 오른쪽에서 들어온다.
## 기획: design/systems/selection.md

## 화면 너비 대비 패널 너비
const WIDTH_RATIO := 1.0 / 3.0
const MARGIN := 16.0
const SLIDE_DURATION := 0.3

@export var from_left := false

var is_open := false

var _tween: Tween


func _ready() -> void:
	get_viewport().size_changed.connect(_layout)
	_layout()
	position.x = _closed_x()
	visible = false


func slide_in() -> void:
	size = Vector2(get_viewport_rect().size.x * WIDTH_RATIO, get_viewport_rect().size.y - MARGIN * 2.0)  # 내용이 줄었으면 다시 맞춤
	modulate.a = 1.0
	visible = true
	is_open = true
	_slide_to(_open_x())


func slide_out() -> void:
	is_open = false
	_slide_to(_closed_x())
	_tween.tween_callback(func() -> void:
		if not is_open:
			visible = false)


## 첫 등장 끊김 방지: 거의 투명하게 화면 안에 두 프레임 그려 둔다. 이미 열렸으면 건드리지 않는다.
func prewarm_draw() -> void:
	visible = true
	modulate.a = 0.01
	position.x = _open_x()
	await get_tree().process_frame
	await get_tree().process_frame
	modulate.a = 1.0
	if not is_open:
		visible = false
		position.x = _closed_x()


func _slide_to(x: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "position:x", x, SLIDE_DURATION) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _layout() -> void:
	var view := get_viewport_rect().size
	size = Vector2(view.x * WIDTH_RATIO, view.y - MARGIN * 2.0)
	position = Vector2(_open_x() if is_open else _closed_x(), MARGIN)


func _open_x() -> float:
	var w := get_viewport_rect().size.x
	return 0.0 if from_left else w * (1.0 - WIDTH_RATIO)


func _closed_x() -> float:
	var w := get_viewport_rect().size.x
	return -w * WIDTH_RATIO - 8.0 if from_left else w + 8.0
