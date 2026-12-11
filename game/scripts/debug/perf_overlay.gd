extends CanvasLayer
## 성능 표시 오버레이 (autoload: PerfOverlay).
## F3 으로 켜고 끔. 웹에서는 주소 뒤에 ?perf 를 붙이면 처음부터 켜짐.
## 웹 빌드에서는 window.godotPerf 에 최근 통계를 기록 (tools/perf_web.js 가 읽음).
## 기획: design/systems/debug_tools.md

const SAMPLE_SEC := 0.5

var _label: Label
var _acc := 0.0
var _frames := 0
var _worst := 0.0
var _proc_acc := 0.0
var _on_web := OS.has_feature("web")


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Label.new()
	_label.position = Vector2(12, 96)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)
	visible = false
	if _on_web:
		var search = JavaScriptBridge.eval("window.location.search", true)
		visible = search is String and search.contains("perf")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		visible = not visible


func _process(delta: float) -> void:
	_acc += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	_proc_acc += Performance.get_monitor(Performance.TIME_PROCESS)
	if _acc < SAMPLE_SEC:
		return
	var fps := _frames / _acc
	var avg_ms := _acc / _frames * 1000.0
	var worst_ms := _worst * 1000.0
	var proc_ms := _proc_acc / _frames * 1000.0
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	if visible:
		_label.text = "FPS %.0f | 평균 %.1fms | 최악 %.1fms\n스크립트 %.2fms | 그리기 호출 %d | 도형 %d" % [
			fps, avg_ms, worst_ms, proc_ms, draws, prims]
	if _on_web:
		JavaScriptBridge.eval("window.godotPerf={fps:%f,avg:%f,worst:%f,proc:%f,draws:%d,prims:%d}" % [
			fps, avg_ms, worst_ms, proc_ms, draws, prims])
	_acc = 0.0
	_frames = 0
	_worst = 0.0
	_proc_acc = 0.0
