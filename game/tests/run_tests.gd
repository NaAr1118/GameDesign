extends SceneTree
## 헤드리스 테스트 러너.
## 실행: tools/run_tests.sh
## tests/ 폴더의 test_*.gd 파일을 찾아, test_ 로 시작하는 메서드를 모두 실행한다.
## 각 테스트 메서드는 실패 시 문자열(실패 사유)을, 성공 시 빈 문자열을 반환한다.
## 테스트 도중 SCRIPT ERROR 가 나면 (Godot 가 오류만 찍고 계속 진행해 "" 를 반환해도) 실패로 센다.
## 테스트 밖(테스트가 끝난 뒤 지연 호출 등)에서 난 SCRIPT ERROR 도 마지막에 실패로 센다.

const TIMEOUT_SEC := 300.0  # 전체 실행이 1분 남짓 (연출을 실제 시간으로 기다림) — 여유 있게
const MAX_ERRORS_SHOWN := 3


## 엔진 로그를 받아 스크립트 오류를 모은다 (OS.add_logger).
class ScriptErrorLog extends Logger:
	var errors: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			errors.append("%s (%s:%d %s)" % [rationale if rationale != "" else code, file.get_file(), line, function])

	func _log_message(_message: String, _error: bool) -> void:
		pass


var _log := ScriptErrorLog.new()


func _initialize() -> void:
	# 테스트가 멈춰도 CI/세션이 무한 대기하지 않도록 워치독
	create_timer(TIMEOUT_SEC).timeout.connect(func() -> void:
		print("\nTIMEOUT: %d초 안에 끝나지 않음" % TIMEOUT_SEC)
		quit(2))
	_run.call_deferred()


func _run() -> void:
	OS.add_logger(_log)
	await process_frame
	var failed := 0
	var passed := 0
	var outside: Array[String] = []  # 테스트 사이(지연 호출 등)에 난 오류
	var last_end := 0
	var only := OS.get_environment("TEST_ONLY")  # 개발 중 일부 파일만: TEST_ONLY=objects tools/run_tests.sh
	for file in DirAccess.get_files_at("res://tests"):
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		if only != "" and not file.contains(only):
			continue
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			failed += 1
			print("  FAIL %s — 스크립트 로드 실패 (파싱 오류)" % file)
			continue
		var suite = script.new()
		if suite is Node:
			root.add_child(suite)
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			var before := _log.errors.size()
			outside.append_array(_log.errors.slice(last_end, before))
			var result = await suite.call(name)
			var new_errors := _log.errors.slice(before)
			last_end = _log.errors.size()
			if not result is String:
				# 테스트는 항상 문자열을 반환한다. 아니면 도중에 스크립트 오류로 중단된 것
				failed += 1
				print("  FAIL %s::%s — 스크립트 오류로 중단됨 (위 SCRIPT ERROR 참고)" % [file, name])
			elif result != "":
				failed += 1
				print("  FAIL %s::%s — %s" % [file, name, result])
			elif not new_errors.is_empty():
				failed += 1
				print("  FAIL %s::%s — SCRIPT ERROR %d개: %s" % [file, name, new_errors.size(),
						"; ".join(new_errors.slice(0, MAX_ERRORS_SHOWN))])
			else:
				passed += 1
				print("  ok   %s::%s" % [file, name])
		if suite is Node:
			suite.queue_free()
	await process_frame  # queue_free 된 노드 정리
	outside.append_array(_log.errors.slice(last_end))
	if not outside.is_empty():
		failed += 1
		print("  FAIL 테스트 밖 SCRIPT ERROR %d개: %s" % [outside.size(),
				"; ".join(outside.slice(0, MAX_ERRORS_SHOWN))])
	OS.remove_logger(_log)
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
