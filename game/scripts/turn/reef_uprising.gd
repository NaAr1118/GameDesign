class_name ReefUprising
extends RefCounted
## 환경 특성 '암초 융기'의 한 턴 사건 (I-014). 턴 시작에 위험 구역(반경 2)과 숨겨진 실제 칸·잠복을 정한다.
## 잠복은 페이즈 종료마다 −1, 수행 단계 시작에 0 이면 그 페이즈에 실제 칸에서 암초가 솟는다 (페이즈 4~8).
## 탐지 스캔 범위에 실제 칸이 있고 그 순간 잠복 ≤ 3 이면 감지 → 다음 명령 단계부터 시기·칸 공개.
## 기획: design/systems/environment.md

const ZONE_RADIUS := 2
const LATENT_MIN := 3
const LATENT_MAX := 7
const DETECT_LATENT := 3
const BANNER_TEXT := "%d턴 - 암초 융기 발생 예정!"

var center: Vector2i
var zone: Array[Vector2i] = []  # 맵 안, (행, 열) 순
var tile: Vector2i
var latent: int = LATENT_MIN
var detected := false


## 무작위 사건: 중심(맵 칸 순서에서) → 실제 칸(구역 중 구조물 없는 칸, (행, 열) 순에서) → 잠복 순으로 뽑는다.
## 후보 칸이 없으면 null.
static func roll(map: HexMap, rng: RandomNumberGenerator) -> ReefUprising:
	var tiles := map.get_tiles()
	if tiles.is_empty():
		return null
	tiles.sort_custom(CollisionResolver._hex_before)  # 난수와 무관한 순서 → 시드 재현
	var c: Vector2i = tiles[rng.randi_range(0, tiles.size() - 1)]
	var ev := ReefUprising.new()
	ev.center = c
	ev.zone = zone_of(map, c)
	var blocked := {}
	for ch in map.get_characters():
		if ch.is_structure():
			blocked[ch.tile] = true
	var candidates: Array[Vector2i] = []
	for t in ev.zone:
		if not blocked.has(t):
			candidates.append(t)
	if candidates.is_empty():
		return null
	ev.tile = candidates[rng.randi_range(0, candidates.size() - 1)]
	ev.latent = rng.randi_range(LATENT_MIN, LATENT_MAX)
	return ev


## 고정 사건 (검증용 `?reefrise=열,행,잠복`, 테스트): 중심 = 실제 칸 = hex.
static func fixed(map: HexMap, hex: Vector2i, p_latent: int) -> ReefUprising:
	var ev := ReefUprising.new()
	ev.center = hex
	ev.zone = zone_of(map, hex)
	ev.tile = hex
	ev.latent = p_latent
	return ev


## 반경 ZONE_RADIUS 안의 맵 칸, (행, 열) 순.
static func zone_of(map: HexMap, c: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for t in HexGrid.range_tiles(c, ZONE_RADIUS):
		if map.has_tile(t):
			result.append(t)
	result.sort_custom(CollisionResolver._hex_before)
	return result


## 남은 페이즈 (이번 페이즈 포함 — 이번 페이즈에 솟으면 1).
func remaining() -> int:
	return latent + 1


## 탐지 스캔 결과로 감지 시도. 잠복 ≤ DETECT_LATENT 이고 스캔 칸에 실제 칸이 있으면 감지 (true).
func try_detect(scan_tiles: Array) -> bool:
	if latent <= DETECT_LATENT and tile in scan_tiles:
		detected = true
	return detected


## 이번 페이즈 수행 단계에 솟는지.
func due() -> bool:
	return latent <= 0
