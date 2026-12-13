class_name TurnBanner
extends PanelContainer
## 턴 변경 배너: 화면 왼쪽 밖 → 중앙(0.3초 정지) → 오른쪽 밖. 세로는 항상 화면 중앙.
## 승부 결과 배너(show_result)도 같은 상자: 왼쪽 밖 → 중앙에서 멈춘 채 남음.
## 기획: design/systems/turn.md, design/systems/game_end.md

const BANNER_SIZE := Vector2(460, 120)
const MOVE_IN_SEC := 0.45
const HOLD_SEC := 0.3
const MOVE_OUT_SEC := 0.45
const TITLE_FONT_SIZE := 64
const RESULT_TITLE_FONT_SIZE := 56
const SUB_FONT_SIZE := 20
## 환경 배너 글자 크기 (I-014)
const ENV_FONT_SIZE := 30

var is_playing := false

var _label: Label
var _sub: Label
var _tween: Tween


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
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_label = _make_label(TITLE_FONT_SIZE, Color(1.0, 0.92, 0.7))
	box.add_child(_label)
	_sub = _make_label(SUB_FONT_SIZE, Color(0.85, 0.85, 0.9))
	_sub.visible = false
	box.add_child(_sub)
	custom_minimum_size = BANNER_SIZE
	size = BANNER_SIZE
	visible = false


## 배너 연출. 끝날 때까지 await 가능.
func play(turn: int) -> void:
	is_playing = true
	_set_text("턴 %d" % turn, "", TITLE_FONT_SIZE)
	var tween := _enter()
	tween.tween_interval(HOLD_SEC)
	tween.tween_property(self, "position:x", end_x(get_viewport_rect().size), MOVE_OUT_SEC) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tween.finished
	visible = false
	is_playing = false


## 환경 배너 (I-014): 턴 배너와 같은 상자·움직임, 글자만 작게 (`N턴 - 암초 융기 발생 예정!`). 끝날 때까지 await 가능.
func play_environment(text: String) -> void:
	is_playing = true
	_set_text(text, "", ENV_FONT_SIZE)
	var tween := _enter()
	tween.tween_interval(HOLD_SEC)
	tween.tween_property(self, "position:x", end_x(get_viewport_rect().size), MOVE_OUT_SEC) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tween.finished
	visible = false
	is_playing = false


## 승부 결과: 큰 글씨 title + 작은 글씨 sub. 중앙까지 들어와 멈춘 채 남는다 (끝날 때까지 await 가능).
func show_result(title: String, sub: String) -> void:
	is_playing = true
	_set_text(title, sub, RESULT_TITLE_FONT_SIZE)
	await _enter().finished


## 창 크기가 바뀌었을 때 남아 있는 결과 배너를 다시 중앙으로.
func recenter() -> void:
	if not visible:
		return
	if _tween:
		_tween.kill()
	var view := get_viewport_rect().size
	position = Vector2(center_x(view), center_y(view))


func get_title() -> String:
	return _label.text


func get_subtitle() -> String:
	return _sub.text if _sub.visible else ""


## 왼쪽 밖 → 중앙 (감속). 이어서 붙일 수 있게 트윈을 돌려준다.
func _enter() -> Tween:
	if _tween:
		_tween.kill()
	var view := get_viewport_rect().size
	size = BANNER_SIZE
	position = Vector2(start_x(), center_y(view))
	modulate.a = 1.0
	visible = true
	_tween = create_tween()
	_tween.tween_property(self, "position:x", center_x(view), MOVE_IN_SEC) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return _tween


func _set_text(title: String, sub: String, title_size: int) -> void:
	_label.text = title
	_label.add_theme_font_size_override("font_size", title_size)
	_sub.text = sub
	_sub.visible = sub != ""


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true  # 미리 그리기용 긴 글자에 상자가 늘어나지 않게
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


## 첫 배너 끊김 방지: 턴·결과 글자(크기별)를 시작 시 거의 투명하게 한 번씩 그려 둔다.
func prewarm() -> void:
	var view := get_viewport_rect().size
	position = Vector2(center_x(view), center_y(view))
	modulate.a = 0.01
	visible = true
	for item: Array in [["Turn 0123456789", "", TITLE_FONT_SIZE], ["0123456789턴 - 암초 융기 발생 예정!", "", ENV_FONT_SIZE],
			["승리!패배무승부", "0123456789턴 · 새로고침하면 다시 시작", RESULT_TITLE_FONT_SIZE]]:
		if is_playing:
			return
		_set_text(item[0], item[1], item[2])
		await get_tree().process_frame
		await get_tree().process_frame
	if not is_playing:
		_set_text("", "", TITLE_FONT_SIZE)
		size = BANNER_SIZE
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
