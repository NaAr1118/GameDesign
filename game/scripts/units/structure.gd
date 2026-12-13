class_name Structure
extends Character
## 구조물 (I-013): 캐릭터가 아닌 오브젝트. 명령을 받지 않고, 승패에 세지 않으며, 모든 부위가 손상되면 즉시 제거된다.
## 칸 점유·충돌·부위 피해는 Character(오브젝트 공통)를 그대로 쓴다. 부위 = equipment (화면 글자는 `부위`).
## 종류(kind)별 정의는 KINDS. 기획: design/systems/objects.md

## kind → { name, parts: [부위 장비 id], power: 기본 충돌력 }
const KINDS := {
	"reef": { "name": "암초", "parts": ["reef_body"], "power": 0 },
}
## 암초 그림: 육각 안 각진 바위 (밝은 면 + 어두운 면 + 윤곽), 한 번만 그림
const REEF_COLOR := Color(0.38, 0.35, 0.32)
const REEF_LIGHT := Color(0.52, 0.48, 0.43)
const REEF_EDGE := Color(0.18, 0.16, 0.15)
## 바위 윤곽 꼭짓점 (반지름 비율, 각도 도) — 불규칙한 칠각형
const REEF_SHAPE := [[0.95, -100.0], [0.78, -40.0], [1.0, 5.0], [0.85, 60.0], [0.95, 115.0], [0.8, 165.0], [1.0, 215.0]]

var kind := ""


static func make(p_kind: String, p_team: Character.Team = Character.Team.NEUTRAL) -> Structure:
	var def: Dictionary = KINDS[p_kind]
	var s := Structure.new()
	s.kind = p_kind
	s.display_name = def.name
	s.team = p_team
	s.role = ""
	s.base_collision_power = def.power
	s.set_equipment(def.parts)
	s.name = def.name
	return s


func is_structure() -> bool:
	return true


## 화면 글자: `몸체 4/6` (부위별 체력, 캐릭터의 `HP N/M` 자리).
func hp_text() -> String:
	var parts: Array[String] = []
	for e in equipment:
		parts.append("%s %d/%d" % [e.display_name, maxi(0, e.durability), e.max_durability])
	return ", ".join(parts)


## 지속 효과 글자: `고정 · 충돌 피해 2` (없으면 "").
func effects_text() -> String:
	var list: Array[String] = []
	if is_fixed():
		list.append("고정")
	if crash_damage() > 0:
		list.append("충돌 피해 %d" % crash_damage())
	return " · ".join(list)


func _ready() -> void:
	super()
	_label.visible = false  # 구조물은 이름표 없음 (호버·패널에서 확인)


func _draw() -> void:
	match kind:
		"reef":
			_draw_reef()
	_draw_hp_bar()


func _draw_reef() -> void:
	var r := radius * 1.05
	var pts := PackedVector2Array()
	for v: Array in REEF_SHAPE:
		pts.append(Vector2.from_angle(deg_to_rad(v[1])) * r * float(v[0]))
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(p + Vector2(0, 4))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.3))
	draw_colored_polygon(pts, REEF_COLOR)
	# 밝은 윗면 (꼭짓점 0~3 과 가운데) — 같은 다각형 호출로 묶이지 않으므로 하나만
	draw_colored_polygon(PackedVector2Array([pts[6], pts[0], pts[1], Vector2(r * 0.15, -r * 0.05), Vector2(-r * 0.3, r * 0.1)]), REEF_LIGHT)
	pts.append(pts[0])
	draw_polyline(pts, REEF_EDGE, 2.0, true)
