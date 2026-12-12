extends Node
## 테스트 실행기 자체 (R-022): 스크립트 오류만 모으는지. (실제 실패 처리는 run_tests.gd 의 테스트 구간 비교)

const Runner := preload("res://tests/run_tests.gd")


func test_script_error_log_collects_only_script_errors() -> String:
	var log := Runner.ScriptErrorLog.new()
	var bt: Array[ScriptBacktrace] = []
	log._log_error("f", "res://tests/x.gd", 3, "code", "Invalid access", false, Logger.ERROR_TYPE_SCRIPT, bt)
	log._log_error("g", "res://y.gd", 1, "code", "엔진 경고", false, Logger.ERROR_TYPE_WARNING, bt)
	log._log_error("h", "res://z.gd", 2, "code", "push_error", false, Logger.ERROR_TYPE_ERROR, bt)
	if log.errors.size() != 1:
		return "모은 오류 %d개 %s" % [log.errors.size(), log.errors]
	if log.errors[0] != "Invalid access (x.gd:3 f)":
		return "오류 문구 %s" % log.errors[0]
	return ""
