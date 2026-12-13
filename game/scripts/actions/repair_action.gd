class_name RepairAction
extends CharacterAction
## 수리 (I-008, 수리 도구). 오브젝트 지정형: 사거리 안의 **아군** 캐릭터(자신·무력화 포함) + 그 캐릭터의 장비 1개.
## 공격 피해 뒤 고른 장비 체력 +amount (최대까지). 파괴된 장비도 체력이 생기면 복구.
## 실행 중 사거리 재계산·취소는 공격과 같은 규칙 (AttackTracker). execute 는 아무것도 움직이지 않는다.
## 기획: design/systems/combat.md

var min_range: int = 1
var max_range: int = 2
var amount: int = 2


## p_id / p_name: 적 수선인의 수복 (I-012) 은 "mend" / "수복" — 규칙은 같음 (같은 편끼리)
func _init(p_min := 1, p_max := 2, p_amount := 2, p_id := "repair", p_name := "수리") -> void:
	id = p_id
	display_name = p_name
	min_range = p_min
	max_range = p_max
	amount = p_amount
	preview = "repair"
	description = "자신 또는 거리 %d~%d칸 %s의 장비 1개 %s (+%d, 최대까지) — 공격 피해 뒤 적용\n대상: 캐릭터 지정 · 장비 선택" % [
			p_min, p_max, "아군" if p_id == "repair" else "동료", p_name, p_amount]


## 자기 자신이거나 최소~최대 사거리 안.
func in_range(actor: Character, from: Vector2i, target: Character, to: Vector2i) -> bool:
	if target == actor:
		return true
	var d := HexGrid.distance(from, to)
	return d >= min_range and d <= max_range


## 사거리 안 아군 오브젝트가 있는 칸 (자신·무력화·아군 구조물 포함, 적·중립 제외).
func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for ch in map.get_characters():
		if ch.team == actor.team and in_range(actor, actor.tile, ch, ch.tile):  # 같은 편 구조물(요격기, I-015)도
			result.append(ch.tile)
	return result
