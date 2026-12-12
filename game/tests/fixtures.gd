class_name TestFixtures
extends RefCounted
## 테스트 공용 배치 도우미 (test_*.gd 가 아니라 실행기가 테스트로 돌리지 않음).
## classic(): I-012 역할군 이전 배치 — 돌격수 = 증기 부츠·톱날검·황동 방패·황동 흉갑, 유적 파수기 = 보행 다리·톱날검(청소부 AI),
## 유적 수복기 없음. 이동·베기·충돌을 다루던 기존 테스트가 시나리오를 그대로 쓰도록 한다 (역할군 자체는 test_roles.gd).


static func classic(main: Node) -> void:
	var map: HexMap = main.map
	for ch: Character in map.get_characters():
		if ch.display_name == "유적 수복기":
			map.remove_character(ch)
			ch.free()
		else:
			classic_unit(ch)
	main.turns.clear_enemy_plans()
	main._start_enemy_phase()


## 한 캐릭터를 예전 장비로 (돌격수·유적 파수기만). _setup 에서 장비를 따로 주지 않은 캐릭터에 쓴다.
static func classic_unit(ch: Character) -> void:
	match ch.display_name:
		"돌격수":
			ch.set_equipment(["boots", "sword", "shield", "iron"])
		"유적 파수기":
			ch.set_equipment(["walker_legs", "sword"])
			ch.role = "sweeper"
