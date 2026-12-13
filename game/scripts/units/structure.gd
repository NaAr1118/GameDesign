class_name Structure
extends Character
## 구조물 (I-013): 캐릭터가 아닌 오브젝트. 명령을 받지 않고, 승패에 세지 않으며, 모든 부위가 손상되면 즉시 제거된다.
## 칸 점유·충돌·부위 피해는 Character(오브젝트 공통)를 그대로 쓴다. 부위 = equipment (화면 글자는 `부위`).
## 종류(kind)별 정의는 KINDS. 기획: design/systems/objects.md

## kind → { name, parts: [부위 장비 id], power: 기본 충돌력 }
const KINDS := {
	"reef": { "name": "암초", "parts": ["reef_body"], "power": 0 },
	"turret": { "name": "요격기", "parts": ["intercept_system"], "power": 1, "role": "watcher" },
}
## 요격기 그림 (I-015): 청동 받침 원 + 포신 + 가운데 리벳
const TURRET_BASE := Color(0.62, 0.45, 0.22)
const TURRET_DARK := Color(0.3, 0.2, 0.08)
const TURRET_BARREL := Color(0.45, 0.32, 0.14)
const TURRET_RADIUS_RATIO := 0.62
## 암초 그림: 육각 안 각진 바위 (밝은 면 + 어두운 면 + 윤곽), 한 번만 그림
const REEF_COLOR := Color(0.38, 0.35, 0.32)
const REEF_LIGHT := Color(0.52, 0.48, 0.43)
const REEF_EDGE := Color(0.18, 0.16, 0.15)
## 바위 윤곽 꼭짓점 (반지름 비율, 각도 도) — 불규칙한 칠각형
const REEF_SHAPE := [[0.95, -100.0], [0.78, -40.0], [1.0, 5.0], [0.85, 60.0], [0.95, 115.0], [0.8, 165.0], [1.0, 215.0]]

var kind := ""
## 설치한 캐릭터 (요격기, I-015). 설치자가 사라져도 요격기는 남음
var installer: Character


static func make(p_kind: String, p_team: Character.Team = Character.Team.NEUTRAL) -> Structure:
	var def: Dictionary = KINDS[p_kind]
	var s := Structure.new()
	s.kind = p_kind
	s.display_name = def.name
	s.team = p_team
	s.role = def.get("role", "")
	s.base_collision_power = def.power
	s.set_equipment(def.parts)
	s.name = def.name
	return s


func is_structure() -> bool:
	return true


## 자동 요격 거리·피해 (I-015, 살아 있는 부위). 거리 0 이면 요격 없음.
func intercept_range() -> int:
	var r := 0
	for e in equipment:
		if not e.is_broken():
			r = maxi(r, e.intercept_range)
	return r


func intercept_damage() -> int:
	var d := 0
	for e in equipment:
		if not e.is_broken():
			d = maxi(d, e.intercept_damage)
	return d


## 요격 범위 칸 (거리 1~intercept_range, 맵 밖 포함 — 쓰는 쪽에서 거름).
func intercept_tiles() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var r := intercept_range()
	for dq in range(-r, r + 1):
		for dr in range(maxi(-r, -dq - r), mini(r, -dq + r) + 1):
			if dq != 0 or dr != 0:
				result.append(tile + Vector2i(dq, dr))
	return result


## 호버·패널의 이름 뒤 괄호: `구조물` / `구조물, 관측수` (설치자).
func kind_text() -> String:
	if is_instance_valid(installer):
		return "구조물, %s" % installer.display_name
	return "구조물"


## 화면 글자: `몸체 4/6` (부위별 체력, 캐릭터의 `HP N/M` 자리).
func hp_text() -> String:
	var parts: Array[String] = []
	for e in equipment:
		parts.append("%s %d/%d" % [e.display_name, maxi(0, e.durability), e.max_durability])
	return ", ".join(parts)


## 지속 효과 글자: `고정 · 충돌 피해 2 · 풍화` (없으면 "").
func effects_text() -> String:
	var list: Array[String] = []
	if is_fixed():
		list.append("고정")
	if crash_damage() > 0:
		list.append("충돌 피해 %d" % crash_damage())
	for e in equipment:
		if e.weathering > 0 and not e.is_broken():
			list.append("풍화")
			break
	if intercept_range() > 0:
		list.append("충돌력 %d · 요격 거리 %d · 피해 %d" % [collision_power, intercept_range(), intercept_damage()])
	return " · ".join(list)


func _ready() -> void:
	super()
	_label.visible = false  # 구조물은 이름표 없음 (호버·패널에서 확인)


func _draw() -> void:
	match kind:
		"reef":
			_draw_reef()
		"turret":
			_draw_turret()
	_draw_hp_bar()
	if role != "":  # 역할 색 점 (설치자 역할, 캐릭터와 같은 자리)
		var r := ROLE_DOT_RADIUS
		draw_rect(Rect2(ROLE_DOT_OFFSET - Vector2.ONE * (r + 1.5), Vector2.ONE * (r + 1.5) * 2.0), Color(0.08, 0.08, 0.08, 0.9))
		draw_rect(Rect2(ROLE_DOT_OFFSET - Vector2.ONE * r, Vector2.ONE * r * 2.0), ROLE_COLORS.get(role, Color.WHITE))


func _draw_turret() -> void:
	var r := radius * TURRET_RADIUS_RATIO
	draw_circle(Vector2(0, 4), r + 2.0, Color(0, 0, 0, 0.3))
	draw_line(Vector2.ZERO, Vector2(r * 1.6, -r * 0.9), TURRET_DARK, 7.0)  # 포신 (윤곽)
	draw_line(Vector2.ZERO, Vector2(r * 1.55, -r * 0.87), TURRET_BARREL, 4.0)
	draw_circle(Vector2.ZERO, r, TURRET_BASE)
	draw_arc(Vector2.ZERO, r, 0, TAU, 24, TURRET_DARK, 2.0, true)
	draw_circle(Vector2.ZERO, r * 0.35, TURRET_DARK)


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
