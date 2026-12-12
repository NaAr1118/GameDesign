class_name AttackAction
extends CharacterAction
## 공격 기술. 대상 지정 유형 (I-006):
##   OBJECT — 사거리 안의 캐릭터(자신 제외)를 지정. 대상이 움직여도 사거리 안이면 따라가서 명중
##   TILE   — 사거리 안의 칸을 지정. 그 칸(범위형이면 중심+인접)에 수행
## 실행 중 공격자·대상이 새 칸에 도착할 때마다 사거리를 다시 재고, 벗어나면 취소 (AttackTracker).
## 판정은 이동·충돌 해소 뒤 TurnManager 가 한꺼번에 (AttackResolver). execute 는 아무것도 움직이지 않는다.
## 기획: design/systems/combat.md

enum TargetKind { OBJECT, TILE }

var min_range: int = 1
var max_range: int = 1
var damage: int = 1
## 살아남은 대상을 공격 방향으로 1칸 밀침
var push := false
var target_kind: TargetKind = TargetKind.TILE
## 범위 (타일 지정형만): 0 = 지정 칸만, 1 = 지정 칸 + 인접 6칸
var area: int = 0


func _init(p_id: String, p_name: String, p_min: int, p_max: int, p_damage: int, p_push := false,
		p_kind: TargetKind = TargetKind.TILE, p_area := 0, p_charge := 1) -> void:
	id = p_id
	display_name = p_name
	min_range = p_min
	max_range = p_max
	damage = p_damage
	push = p_push
	target_kind = p_kind
	area = p_area
	charge_steps = p_charge
	preview = "attack"
	var dist := "인접 1칸" if p_max == 1 else "거리 %d~%d칸" % [p_min, p_max]
	var what := "캐릭터" if p_kind == TargetKind.OBJECT else "칸"
	var charge := "충전 %d페이즈 — 마지막 페이즈에 판정" % p_charge if p_charge > 1 else "이동·충돌 후 판정"
	description = "%s의 %s 공격 (피해 %d)%s — %s\n%s" % [dist, what, p_damage,
			", 대상을 1칸 밀침" if p_push else "", charge, target_text()]


func is_object() -> bool:
	return target_kind == TargetKind.OBJECT


## 툴팁의 유형 표시: `대상: 캐릭터 지정` / `대상: 칸 지정` / `대상: 칸 지정 · 범위 1`
func target_text() -> String:
	if is_object():
		return "대상: 캐릭터 지정"
	return "대상: 칸 지정" + (" · 범위 %d" % area if area > 0 else "")


## 사거리 안인지 (최소~최대).
func in_range(from: Vector2i, to: Vector2i) -> bool:
	var d := HexGrid.distance(from, to)
	return d >= min_range and d <= max_range


## 범위 칸: 중심 (+ area 1 이면 인접 6칸). 맵 밖 칸도 포함 (맵 밖에는 캐릭터가 없음).
func area_tiles(center: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = [center]
	if area >= 1:
		result.append_array(HexGrid.neighbors(center))
	return result


## 오브젝트 지정형: 사거리 안 캐릭터가 있는 칸만 (자기 칸 제외). 타일 지정형: 사거리 안 모든 칸.
func get_target_tiles(map: HexMap, actor: Character) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for hex in map.get_tiles():
		if not in_range(actor.tile, hex):
			continue
		if is_object():
			var ch := map.get_character_at(hex)
			if ch == null or ch == actor or ch.is_incapacitated():
				continue  # 무력화된 캐릭터는 대상이 아님 (I-007)
		result.append(hex)
	return result
