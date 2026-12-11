extends Node
## 프로토타입 메인 씬 테스트.

func test_main_scene_loads() -> String:
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		return "main.tscn 로드 실패"
	var main := scene.instantiate()
	add_child(main)
	var ok := main.has_node("Player") and main.has_node("UI/BuildLabel")
	main.queue_free()
	return "" if ok else "필수 노드(Player, UI/BuildLabel) 없음"


func test_player_clamped_to_view() -> String:
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var view: Vector2 = main.get_viewport_rect().size
	var p: Vector2 = main.clamp_to_view(Vector2(-100, view.y + 100), Vector2(48, 48))
	main.queue_free()
	if p != Vector2(0, view.y - 48):
		return "화면 밖 좌표가 잘리지 않음: %s" % p
	return ""
