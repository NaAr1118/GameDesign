class_name HexGrid
## 헥사 좌표계 유틸리티 (pointy-top, axial 좌표 q/r).
## 기획: design/systems/hex_map.md
## 참고: https://www.redblobgames.com/grids/hexagons/

const SQRT3 := 1.7320508075688772

## 6방향 이웃 (axial). 동쪽부터 반시계 방향.
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]


## axial → 로컬 픽셀 좌표 (타일 중심). size = 중심에서 꼭짓점까지 거리.
static func axial_to_pixel(hex: Vector2i, size: float) -> Vector2:
	return Vector2(
		size * (SQRT3 * hex.x + SQRT3 / 2.0 * hex.y),
		size * (1.5 * hex.y))


## 로컬 픽셀 좌표 → 그 점을 포함하는 타일의 axial 좌표.
static func pixel_to_axial(p: Vector2, size: float) -> Vector2i:
	var q := (SQRT3 / 3.0 * p.x - 1.0 / 3.0 * p.y) / size
	var r := (2.0 / 3.0 * p.y) / size
	return axial_round(q, r)


static func axial_round(fq: float, fr: float) -> Vector2i:
	var fs := -fq - fr
	var q := roundf(fq)
	var r := roundf(fr)
	var s := roundf(fs)
	var dq := absf(q - fq)
	var dr := absf(r - fr)
	var ds := absf(s - fs)
	if dq > dr and dq > ds:
		q = -r - s
	elif dr > ds:
		r = -q - s
	return Vector2i(int(q), int(r))


## 두 타일 사이 거리 (이동 칸 수).
static func distance(a: Vector2i, b: Vector2i) -> int:
	var d := a - b
	return (absi(d.x) + absi(d.y) + absi(d.x + d.y)) / 2


## center 에서 거리 radius 이하인 칸 전부 (맵 밖 포함 — 쓰는 쪽에서 거름).
static func range_tiles(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dq in range(-radius, radius + 1):
		for dr in range(maxi(-radius, -dq - radius), mini(radius, -dq + radius) + 1):
			result.append(center + Vector2i(dq, dr))
	return result


static func neighbors(hex: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for d in DIRECTIONS:
		result.append(hex + d)
	return result


## 직사각형 맵용 offset(odd-r: 홀수 행이 오른쪽으로 반 칸) ↔ axial 변환.
static func offset_to_axial(col: int, row: int) -> Vector2i:
	return Vector2i(col - (row - (row & 1)) / 2, row)


static func axial_to_offset(hex: Vector2i) -> Vector2i:
	return Vector2i(hex.x + (hex.y - (hex.y & 1)) / 2, hex.y)


## 타일 하나의 꼭짓점 6개 (중심 기준 로컬 좌표).
static func corners(size: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 6:
		var angle := deg_to_rad(60.0 * i - 30.0)
		pts.append(Vector2(cos(angle), sin(angle)) * size)
	return pts
