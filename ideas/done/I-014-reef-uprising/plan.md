# I-014 구현 계획 — 환경 특성: 암초 융기

> 구현 세션은 **이 문서만 보고** 구현한다. 기획 의도·결정 이유는 같은 폴더의 [idea.md](idea.md).
> 이 문서로 판단할 수 없는 것이 생길 때만 idea.md 나 기획서를 연다.

- 기준 커밋: `6e2f3be` (계획 작성 시점의 main)
- 선행 조건: **I-013 구현 후** (암초 `Structure`, 고정·충돌 피해·풍화, `get_objects()`), **I-016 구현 후** (지점 스캔 — `apply_detects` 결과의 `tiles`)
- 예상 규모: 대 (코드 약 10파일, 기획서 4개)

## 시작 전 확인 (구현 세션이 맨 먼저)

```bash
git diff --stat 6e2f3be..HEAD -- game/scripts/turn/turn_manager.gd game/scripts/turn/collision_resolver.gd \
  game/scripts/units/structure.gd game/scripts/hex/hex_map.gd game/scripts/main.gd game/scripts/ui/turn_banner.gd \
  game/scripts/ui/order_view.gd game/tests/game_test.gd tools/perf_web.js \
  design/systems/turn.md design/systems/security.md design/systems/objects.md design/systems/debug_tools.md
```

- I-013·I-016 이 구현되었으므로 위 파일 대부분이 바뀌어 있는 것이 정상이다. 확인할 것:
  - `Structure.create_reef()`, `HexMap.get_objects()`, `CollisionResolver` 의 고정(`FIXED_POWER`)·`crash` 가 있는지.
  - `TurnManager.apply_detects()` 반환에 `tiles` (스캔 칸)가 있는지.
  - 이름이 다르면 이 계획의 이름을 실제 이름으로 바꿔 읽는다. 규칙이 다르면 사용자에게 질문.
- I-013·I-016 의 '계획 대비 변경'(ideas/done/…/plan.md 끝)을 읽고 이 계획과 어긋나는 곳을 고친다.

## 완료 기준

- [x] 매 턴 시작에 턴 배너 뒤 `N턴 - 암초 융기 발생 예정!` 배너, 위험 구역(반경 2) 표시 (테스트·화면)
- [x] 실제 칸은 위험 구역 안, 잠복 3~7, 페이즈 4~8 중 0 이 되는 페이즈 수행에 융기. `?seed` 가 같으면 같은 결과 (테스트)
- [x] 융기 칸의 캐릭터는 밀려나고 피해 2 (테스트)
- [x] 잠복 3 이하일 때 스캔 범위에 실제 칸이 있으면 다음 명령 단계부터 시기·칸 공개, 4 이상이면 감지 안 됨 (테스트)
- [x] 암초는 5페이즈 뒤 사라진다 (테스트)
- [x] verify_web 시나리오로 배너 → 구역 → 탐지 → 융기 → 소멸 확인, 콘솔 에러 없음

## 설계 결정 (구현 방식)

| 항목 | 결정 |
|---|---|
| 잠복 세기 | 턴 시작에 잠복 L (3~7). **페이즈 종료마다 −1**. 페이즈 수행 단계 시작 시 잠복이 0 이면 그 페이즈에 융기 → 페이즈 L+1 (4~8) |
| 남은 페이즈 표시 N | 잠복 + 1 (이번 페이즈 포함, 이번 페이즈에 솟으면 1 — 보안 단계의 예전 `? N` 과 같은 셈법) |
| 감지 판정 | 탐지 수행 순간(그 페이즈의 공격 처리 때)의 잠복 ≤ 3 이고, 스캔 칸(`apply_detects` 결과 `tiles`)에 실제 칸이 있으면 감지. 보이기는 다음 명령 단계부터 |
| 난수 | `TurnManager.env_rng` (별도 난수). `set_seed(N)` 이 `env_rng.seed = N + ENV_SEED_OFFSET` 로 함께 고정 → `?seed` 로 재현되고, 기존 충돌·피해 난수 순서는 바뀌지 않음 (기존 테스트 보호) |
| 뽑는 순서 | 중심 칸(`map.get_tiles()` 순서에서 무작위) → 실제 칸(구역 중 구조물 없는 칸, (행, 열) 순 목록에서 무작위) → 잠복 (3~7) |
| 융기 방식 | 그 페이즈 수행 단계에서 충돌 계산 **전에** 암초를 실제 칸에 생성(겹침 허용)해 '원래 있던 오브젝트'로 충돌 계산에 넣는다 → 겹친 오브젝트는 고정에 져서 밀리고 충돌 피해 2 (I-013 규칙) |
| 서 있던 캐릭터 위로 융기 | 진 쪽 밀림 방향이 정해지지 않는 유일한 경우 (출발 칸 = 그 칸) → `CollisionResolver` 의 난수로 6방향 중 하나 (지금은 안전장치 0) |
| 위험 구역 테두리 | 기존 범위 표시와 같은 **실선** 테두리 + 옅은 채움 (메시 하나). idea 의 '점선'은 그리기 호출이 늘어 실선으로 대체 |
| 끄기 | `TurnManager.environment_enabled` (기본 true). 테스트(`GameTest`)는 기본 false (무작위 암초가 기존 테스트를 흔들지 않게), 주소 `?env=off` 로 웹에서도 끔 |
| 고정 배치 (검증용) | 주소 `?reefrise=열,행,잠복` → 1턴 사건을 중심=실제 칸=그 칸, 잠복 고정. 테스트는 `turns.force_reef_event(map, hex, latent)` |
| 시작 배너 | Turn 1 은 `_ready` 뒤 환경 배너만. `Main.play_intro` (기본 true, `GameTest._make_main` 이 add_child 전에 false) |

## 코드 변경

| 파일 | 변경 | 내용 |
|---|---|---|
| `game/scripts/turn/reef_uprising.gd` | 신규 | `class_name ReefUprising extends RefCounted`. 상수 `ZONE_RADIUS := 2`, `LATENT_MIN := 3`, `LATENT_MAX := 7`, `DETECT_LATENT := 3`, `BANNER_TEXT := "%d턴 - 암초 융기 발생 예정!"`. 필드 `center: Vector2i`, `zone: Array[Vector2i]` (맵 안, (행, 열) 순), `tile: Vector2i`, `latent: int`, `detected := false`. `static func roll(map, rng) -> ReefUprising` (후보 칸이 없으면 null), `static func fixed(map, hex, latent)`, `remaining() -> int` (latent + 1), `try_detect(scan_tiles: Array) -> bool` (latent ≤ DETECT_LATENT 이고 tile 포함이면 detected = true), `due() -> bool` (latent == 0) |
| `game/scripts/turn/turn_manager.gd` | 수정 | 필드 `env_rng`, `environment_enabled := true`, `reef_event: ReefUprising`, 신호 `environment_changed`. `set_seed` 에서 env_rng 도 고정. `start_turn_environment(map)` — 활성일 때 `reef_event = ReefUprising.roll(map, env_rng)`, 신호. `force_reef_event(map, hex, latent)`. **execute_phase**: ① 명령을 모은 직후·`compute_collisions` 전에 `reef_event` 가 `due()` 면 `_emerge_reef(map)`: `Structure.create_reef()` 를 `map.spawn_object(reef, tile)` 로 겹침 허용 배치, 크기 0 → 1 (0.3초) + 흔들림 트윈 시작(기다리지 않음, 이동과 동시), `reef_event = null`, 신호. ② `apply_detects` 뒤 `reef_event.try_detect(r.tiles)` (결과마다). ③ 페이즈 종료 처리 끝(`_age_marks` 옆)에서 `reef_event.latent -= 1`. ④ 새 턴이 되면(`phase = 1; turn += 1` 직후) `start_turn_environment(map)`. 게임이 끝나면 아무것도 하지 않음 |
| `game/scripts/turn/collision_resolver.gd` | 수정 | `_resolve_tile` 의 `if dir < 0: dir = 0` → `dir = _rng.randi_range(0, 5)` (융기·생성으로 원래 칸이 겹친 경우만 해당). 주석 갱신 |
| `game/scripts/hex/hex_map.gd` | 수정 | ① `spawn_object(obj, hex)` — 겹침 허용 배치 (`place_character` 와 같지만 빈 칸 검사 없음). ② **위험 구역 레이어** `_hazard_layer: Node2D` (`_enemy_fill_layer` 와 같은 높이, 캐릭터 뒤): `set_hazard(zone, center, detected_tile: Variant, remaining: int, fade := false)` — 구역 칸 옅은 청록 채움 + 실선 테두리(`_fill_tiles`, 한 번에), 중심에 `암초?` 라벨, 감지되면 실제 칸 진한 청록 테두리 + `암초 N` 라벨 + `EyeIcon` 1개. 같은 입력이면 다시 그리지 않음. `fade` 면 0.2초 투명도 페이드인. `clear_hazard()`, `get_hazard() -> Dictionary` (테스트용: zone, detected, remaining) |
| `game/scripts/units/structure.gd` | 수정 | `rise()` — 크기 0 → 1 (`RISE_SEC := 0.3`, TRANS_BACK) + 위치 흔들림. 연출용 함수 |
| `game/scripts/ui/turn_banner.gd` | 수정 | `play_environment(text: String)` — `play()` 와 같은 상자·움직임, 글자 크기 `ENV_FONT_SIZE := 30`. `prewarm()` 에 배너 글자 추가 |
| `game/scripts/ui/order_view.gd` | 수정 | `tile_info()` 끝에: 구역 칸이면 `· 암초 융기 위험 구역 (시기·위치 모름)` (감지 전) / 감지 후 실제 칸이면 `· 암초 융기 예정 (N페이즈 후)` (N=1 이면 `(이번 페이즈)`), 감지 후 다른 구역 칸은 `· 암초 융기 위험 구역 (위치 확인됨)` |
| `game/scripts/main.gd` | 수정 | ① `@export var play_intro := true`. `_ready()`: `?env=off` → `turns.environment_enabled = false`, `?reefrise=c,r,L` 파싱(`parse_reefrise`) → `force_reef_event`, 아니면 `start_turn_environment(map)`. `play_intro` 이면 `_play_intro()` (state BUSY → `turn_banner.play_environment(…)` → 구역 페이드인 → IDLE). ② `execute_orders()`: 턴이 바뀌면 `turn_banner.play(turn)` 뒤 사건이 있으면 `play_environment` → 구역 페이드인. ③ `_refresh_hazard(fade := false)` — `turns.reef_event` 로 `map.set_hazard` / `clear_hazard`. `_start_enemy_phase()` 에서 호출(감지·남은 페이즈 갱신은 명령 단계 시작에만 → '다음 명령 단계부터' 자동 충족). `turns.environment_changed` (융기) → `clear_hazard()` |
| `game/scripts/debug/web_debug.gd` | 수정 | `state` 에 `"hazard": { "zone": 칸 수, "detected": bool, "remaining": N }` (사건 없으면 null) |
| `game/tests/game_test.gd` | 수정 | `_make_main()`: add_child 전에 `main.play_intro = false`, 뒤에 `main.turns.environment_enabled = environment` (새 속성 `var environment := false`) 그리고 비활성이면 `reef_event = null` + `main._refresh_hazard()` |
| `tools/perf_web.js` | 수정 | 구간 `암초 융기` 추가: 주소에 `?reefrise=3,3,3` 를 붙인 별도 로드에서 명령 실행 4번째(융기 페이즈) 동안 측정. 기존 구간들은 `?env=off` 로 (기준값과 비교 가능하게) |

### 상태 흐름 / 데이터 변화

```
게임 시작 ─ start_turn_environment → (환경 배너) → 구역 페이드인 → 페이즈 1 명령 단계
페이즈 p 수행: [잠복 0 이면 암초 생성(겹침 허용) → 구역 지움] → 이동 → 충돌(암초 고정, crash) → 탐지(try_detect)
              → 공격 … → 페이즈 종료(풍화 … ) → 잠복 −1
페이즈 9 다음: 턴 +1 → start_turn_environment → 턴 배너 → 환경 배너 → 구역 페이드인
```

- 잠복은 턴 시작 3~7, 융기 페이즈는 4~8 이라 사건은 항상 그 턴 안에서 끝난다 → 동시에 사건은 최대 1개 (`reef_event` 하나).
- 융기한 암초는 I-013 의 풍화로 5페이즈 뒤 사라진다 (다음 턴까지 남을 수 있음 → 다음 턴 실제 칸 후보에서 빠짐).

### 수치 (상수로 둘 것)

| 이름 | 값 | 위치 |
|---|---|---|
| 위험 구역 반경 | 2 | `ReefUprising.ZONE_RADIUS` |
| 잠복 | 3~7 | `ReefUprising.LATENT_MIN / LATENT_MAX` |
| 감지 가능 잠복 | ≤ 3 | `ReefUprising.DETECT_LATENT` |
| 환경 난수 시드 차이 | 7919 | `TurnManager.ENV_SEED_OFFSET` |
| 구역 색 | 채움 `Color(0.3, 0.85, 0.85, 0.16)`, 테두리 `Color(0.3, 0.85, 0.85, 0.55)` | `HexMap.HAZARD_FILL / HAZARD_EDGE` |
| 감지 칸 테두리 | `Color(0.1, 0.7, 0.7, 0.95)` | `HexMap.HAZARD_FOUND` |
| 융기 연출 | 0.3초 | `Structure.RISE_SEC` |
| 환경 배너 글자 | 30 | `TurnBanner.ENV_FONT_SIZE` |
| 구역 페이드인 | 0.2초 | `HexMap.HAZARD_FADE_SEC` |

## 기획서 변경

### 주 문서: `design/systems/environment.md` (신규, `_TEMPLATE.md` 복사)

- 머리: 제목 `환경 특성 · 암초 융기`, 관련 코드 `game/scripts/turn/reef_uprising.gd`, `turn/turn_manager.gd` (`start_turn_environment`, `_emerge_reef`), `hex/hex_map.gd` (`set_hazard`), `ui/turn_banner.gd` (`play_environment`)
- **목적**: idea.md '의도' 첫 문단(인용문 포함)을 그대로.
- **규칙**:
  ```
  ### 환경 특성
  | 항목 | 내용 |
  |---|---|
  | 환경 특성 | 전투마다 붙는 특성. 지금 맵은 암초 융기 하나 |
  | 환경 배너 | 턴 배너 뒤 같은 상자로 `N턴 - 암초 융기 발생 예정!` (Turn 1 은 게임 시작 직후 이 배너만). 배너 중 입력 막힘 |

  ### 암초 융기
  | 항목 | 내용 |
  |---|---|
  | 시기 | 매 턴 시작에 사건 1개 |
  | 위험 구역 | 맵 안 무작위 칸 중심 반경 2 (`ReefUprising.ZONE_RADIUS`, 맵 밖 제외). 항상 보임 |
  | 실제 칸 | 구역 안 무작위 1칸 (구조물이 있는 칸 제외). 숨김 |
  | 잠복 | 3~7 무작위. 페이즈 종료마다 −1. 수행 단계 시작에 0 이면 그 페이즈에 융기 → 페이즈 4~8 |
  | 융기 | 그 페이즈 수행 단계의 이동과 동시에 실제 칸에 암초([오브젝트](objects.md)) 생성. 그 칸의 오브젝트(서 있던 캐릭터·도착한 캐릭터)는 고정에 져서 밀리고 충돌 피해 2. 서 있던 캐릭터의 밀림 방향은 무작위 |
  | 감지 | 광역·정밀 탐지([보안 · 탐지](security.md))의 스캔 범위에 실제 칸이 있고 그 순간 잠복 ≤ 3 이면 감지 → 다음 명령 단계부터 시기·정확한 칸 공개, 융기까지 유지. 잠복 4 이상이면 감지 안 됨, 표시도 없음 |
  | 보안 보정 · 적 AI | 쓰지 않음 / 위험 구역 무시 |
  | 난수 | 별도 환경 난수 (`?seed=N` 으로 함께 고정). 중심 → 실제 칸 → 잠복 순 |
  | 테스트 | `?reefrise=열,행,잠복` 1턴 사건 고정, `?env=off` 환경 끔 |
  ```
- **조작 / UI**:
  ```
  | 입력·상황 | 결과 |
  |---|---|
  | 턴 시작 | 턴 배너 → 환경 배너 → 위험 구역 옅은 청록 0.2초 페이드인 |
  | 위험 구역 | 옅은 청록 채움 + 실선 테두리 (메시 하나), 중심에 `암초?` |
  | 구역 칸 호버 | `· 암초 융기 위험 구역 (시기·위치 모름)` (감지 후 다른 칸은 `(위치 확인됨)`) |
  | 감지됨 | 실제 칸 진한 청록 테두리 + `암초 N` (N = 남은 페이즈, 이번 페이즈 포함) + 눈 아이콘. 호버 `· 암초 융기 예정 (N페이즈 후)` / `(이번 페이즈)` |
  | 융기 | 바위가 커지며 솟는 연출 0.3초 + 흔들림, 구역 표시 사라짐. 겹친 칸이면 충돌 번쩍임·`-2` |
  ```
- **미결 사항**: idea 의 열린 질문 3줄 (수치, 적 AI 회피, 환경 특성 추가)
- **변경 이력**: `| 날짜 | R-NNN | 최초 구현 (I-014): 환경 배너, 위험 구역·숨겨진 칸·잠복 3~7, 탐지로 감지, 융기 충돌 |`

### 다른 문서 (틀리게 되는 줄만)

| 문서 | 바꿀 줄 (현재) | 바꿀 내용 |
|---|---|---|
| `design/systems/turn.md` 33~34행 그림 | `→ 페이즈 종료(구조물 풍화, 충전 취소 검사, …)` / `페이즈 9 다음: 턴 N+1 · 페이즈 1 → '턴 N+1' 배너 + 태엽 감기` | 페이즈 종료 끝에 `, 암초 잠복 −1` 추가 / `… → '턴 N+1' 배너 + 태엽 감기 → 환경 배너 ([환경 특성](environment.md))` |
| `design/systems/turn.md` 처리 순서 줄 (22행) | `이동 → 충돌 → …` | `(암초 융기) 이동 → 충돌 → …` |
| `design/systems/turn.md` 미결 '턴 시작 시 배너 표시 여부 (턴 1 시작 배너)' | 그 줄 | 삭제 (Turn 1 은 환경 배너) |
| `design/systems/turn.md` 조작 표 '턴 변경 (페이즈 9 → 1)' | `… → \`턴 N\` 배너 + 태엽 감기 …` | 끝에 `→ 환경 배너` |
| `design/systems/security.md` 탐지 두 번째 표 | (없음) | `\| 환경 위협 \| 스캔 범위로 암초 융기도 감지 ([환경 특성](environment.md)) \|` 한 줄 |
| `design/systems/debug_tools.md` 주소 파라미터 표 | (없음) | `?reefrise=열,행,잠복`, `?env=off` 두 행 |
| `design/GDD.md` 시스템 목록 | (없음) | `\| 환경 특성 · 암초 융기 \| [systems/environment.md](systems/environment.md) \| ✅ 구현 \| R-NNN \|` |

## 테스트

`game/tests/test_environment.gd` (`extends GameTest`, `environment = true` 인 테스트만 켬)

| 테스트 이름 | 확인 내용 |
|---|---|
| `test_roll_zone_tile_latent` | `ReefUprising.roll` 100번(시드 고정): zone ⊆ 맵, 중심 반경 2, tile ∈ zone, 구조물 칸 아님, latent ∈ 3~7. 같은 시드 → 같은 결과 |
| `test_rises_on_phase_latent_plus_one` | `force_reef_event(hex, 3)` → 페이즈 1~3 실행 뒤 암초 없음, 페이즈 4 실행 뒤 그 칸에 암초 (`get_structures()`), `reef_event == null` |
| `test_rise_pushes_and_damages` | 실제 칸에 서 있는 사수 → 융기 뒤 인접 칸, 피해 1 (가죽) / 그 칸으로 이동해 온 캐릭터도 밀림 |
| `test_detect_only_when_latent_le_3` | 잠복 5 에서 광역 스캔(범위에 칸 포함) → 감지 안 됨. 잠복 3 에서 스캔 → `detected`, 다음 명령 단계에 `map.get_hazard().detected == true`, 같은 수행 중에는 아직 false |
| `test_scan_miss_no_detect` | 잠복 2, 스캔 범위 밖 → 감지 안 됨 |
| `test_reef_lasts_five_phases` | 융기 페이즈 포함 5번째 페이즈 종료에 제거 |
| `test_banner_and_hazard_on_new_turn` | 9페이즈 실행 → 턴 2 배너 뒤 `turn_banner.get_title()` 가 환경 문구로 바뀌었다가 끝남, `get_hazard().zone` 비어 있지 않음 |
| `test_env_off` | `environment_enabled = false` → 9페이즈 동안 사건 없음 |
| `test_hover_texts` | 구역 칸 / 감지 후 실제 칸 호버 문구 |

깨질 것으로 예상되는 기존 테스트: 없음 — GameTest 가 환경을 끄고 시작 배너를 건너뛰며, 환경 난수가 따로라 기존 시드 결과가 그대로다. `test_web_debug` 의 state 키 검사가 '정확히 같은 키'면 `hazard` 추가로 고친다.

## 웹 검증 시나리오

`VERIFY_QUERY='?seed=1&reefrise=3,3,3' node tools/verify_web.js <scratchpad>/shots steps.json`
(사건: 중심·실제 칸 (3,3), 잠복 3 → 페이즈 4 에 융기. 돌격수를 그 칸에 세워 두고, 2칸씩 도약해 와 결과를 흔드는 유적 파수기는 뺀다)

```json
[
  {"clip": "intro_banner", "ms": 1600},
  {"waitIdle": true, "shot": "zone"},
  {"arrange": {"돌격수": [3, 3], "유적 파수기": null}, "move": {"tile": [4, 4]}, "shot": "zone_hover"},
  {"click": {"unit": "관측수"}},
  {"click": {"button": "광역 탐지"}},
  {"click": {"tile": [2, 3]}},
  {"click": {"button": "명령 실행"}}, {"waitIdle": true},
  {"shot": "detected", "expect": {"phase": 2}},
  {"state": "p2"},
  {"click": {"button": "명령 실행"}}, {"waitIdle": true},
  {"click": {"button": "명령 실행"}}, {"waitIdle": true},
  {"click": {"button": "명령 실행"}, "clip": "rise", "ms": 2500},
  {"waitIdle": true, "shot": "risen", "expect": {"structures": [[3, 3, 4]]}},
  {"state": "after_rise"},
  {"click": {"button": "명령 실행"}}, {"waitIdle": true},
  {"click": {"button": "명령 실행"}}, {"waitIdle": true},
  {"click": {"button": "명령 실행"}}, {"waitIdle": true},
  {"click": {"button": "명령 실행"}}, {"waitIdle": true},
  {"expect": {"structures": []}, "shot": "gone"}
]
```

- `p2` 상태: `hazard.detected == true`, `remaining == 3`. 스크린샷에 `암초 3`·눈 아이콘.
- `after_rise`: 돌격수 칸이 (3,3) 이 아니고 HP 가 2 줄었는지 (돌격수는 가죽 없음).
- `intro_banner` 클립에 `1턴 - 암초 융기 발생 예정!` 배너, 턴 배너 없음.
- 턴 경계 배너(턴 2)는 9페이즈를 더 돌려야 하므로 테스트(`test_banner_and_hazard_on_new_turn`)로 확인.
- 콘솔 에러 없음.

성능: 렌더링·연출을 건드림 → `perf_web.js` 1회 (새 구간 `암초 융기`), 문제없으면 `--save`.

## 작업 순서

1. `reef_uprising.gd` + `turn_manager` 상태(roll, force, 잠복 감소, env_rng) → `test_roll_zone_tile_latent`.
2. `hex_map.spawn_object`, `_emerge_reef`, `collision_resolver` 무작위 방향 → 융기·충돌 테스트.
3. 탐지 연결(`try_detect`) → 감지 테스트.
4. `hex_map` 위험 구역 레이어, `order_view` 호버, `turn_banner.play_environment`, `main` (intro, 턴 경계, `_refresh_hazard`, 주소 파라미터), `web_debug`.
5. `game_test.gd` 기본 끔 → 전체 `tools/run_tests.sh`.
6. 기획서 → 빌드 → verify_web → perf_web (구간 추가, `--save`).

## 위험 · 주의

- **기존 테스트 흔들림**: 환경을 기본으로 켜 두면 4페이즈 이상 도는 테스트에 무작위 암초가 생긴다. GameTest 에서 반드시 끄고, 환경 난수를 `rng` 와 분리한다.
- `_ready()` 의 시작 배너는 테스트에서 상태를 BUSY 로 만든다 → `play_intro` 를 add_child **전에** false 로 둬야 한다 (`instantiate()` 뒤, `add_child()` 앞).
- 융기 암초는 이동 연출 **전에** 맵에 있어야 충돌 연출(`CollisionPlayer`)이 그 노드를 찾는다. `spawn_object` 는 점유 정보만 겹치게 두고, 충돌 이벤트 재생이 끝나면 칸마다 1개가 된다 (`_check_result` 로 확인).
- 융기 칸에 무력화 캐릭터가 있으면 밀리지만 피해는 없다 (I-013 규칙 — `AttackResolver` 가 무력화 대상을 건너뜀).
- 감지 표시를 수행 단계 중에 갱신하지 않도록 `_refresh_hazard` 는 명령 단계 시작(`_start_enemy_phase`)과 융기 순간(지우기)에만 부른다.
- 게임이 끝난 뒤에는 사건을 굴리지 않는다 (`execute_phase` 가 `_end_game` 으로 빠지므로 자연히 지켜짐).

## 열린 질문

- 없음 (수치·적 AI 회피는 idea.md 의 열린 질문 — 플레이 후)

## 계획 대비 변경 (구현 세션이 done 으로 옮길 때 채움)

- 위험 구역 레이어는 새 `_hazard_layer` 대신 R-030 때 만든 UprisingFills(채움, 캐릭터 뒤)·Uprisings(테두리·글자·눈, 캐릭터 앞) 레이어와 `HexMap.set_uprisings(items, fade)` 를 그대로 씀. 항목은 `OrderView.hazard_items()` 가 만듦. `get_hazard()` 대신 `get_uprisings()` / 디버그 상태 `hazard`.
- `HexMap.spawn_object` 대신 R-030 의 `add_stacked` (겹침 허용 배치), `_emerge_reef` 대신 `_raise_reefs`, 연출은 `TurnManager._rise` (크기 0 → 1.15 → 1 + 기울기).
- 끄기: 테스트는 `TurnManager.environment_default` (static) 를 GameTest 가 add_child 전에 정함 → `_ready` 의 사건 뽑기부터 꺼짐. `?uprising=0` 도 `?env=off` 와 같이 받음.
- `Main.play_intro` 는 export 가 아닌 일반 변수. 환경 배너 글자 미리 그리기는 `TurnBanner.prewarm` 에 추가.
- perf_web: 고정 사건 로드에서 '위험 구역 대기'·'암초 융기' 두 구간.
