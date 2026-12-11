extends SceneTree
## 헤드리스 테스트 러너.
## 실행: tools/run_tests.sh
## tests/ 폴더의 test_*.gd 파일을 찾아, test_ 로 시작하는 메서드를 모두 실행한다.
## 각 테스트 메서드는 실패 시 문자열(실패 사유)을, 성공 시 빈 문자열을 반환한다.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var failed := 0
	var passed := 0
	for file in DirAccess.get_files_at("res://tests"):
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var script: GDScript = load("res://tests/" + file)
		var suite = script.new()
		if suite is Node:
			root.add_child(suite)
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			var result = await suite.call(name)
			if result is String and result != "":
				failed += 1
				print("  FAIL %s::%s — %s" % [file, name, result])
			else:
				passed += 1
				print("  ok   %s::%s" % [file, name])
		if suite is Node:
			suite.queue_free()
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
