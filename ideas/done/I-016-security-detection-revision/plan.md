# I-016 구현 계획 — 보안 단계 · 탐지 보완 (정보 누출 수정, 시기 숨김, 지점 탐지)

> 구현 세션은 **이 문서만 보고** 구현한다. 기획 의도·결정 이유는 같은 폴더의 [idea.md](idea.md).
> 이 문서로 판단할 수 없는 것이 생길 때만 idea.md 나 기획서를 연다.

- 기준 커밋: `6e2f3be` (계획 작성 시점의 main)
- 선행 조건: 없음 (I-013 과 독립). 권장 순서는 I-013 → **I-016** → I-014 (I-014 가 이 문서의 스캔 결과를 씀)
- 예상 규모: 중 (코드 약 8파일, 기획서 3개)

## 시작 전 확인 (구현 세션이 맨 먼저)

```bash
git diff --stat 6e2f3be..HEAD -- game/scripts/actions/detect_action.gd game/scripts/turn/turn_manager.gd \
  game/scripts/turn/order.gd game/scripts/turn/detect_player.gd game/scripts/ui/order_view.gd \
  game/scripts/hex/hex_map.gd game/scripts/main.gd game/tests/test_security.gd \
  design/systems/security.md design/systems/collision.md design/systems/enemy_ai.md design/systems/combat.md
```

- 출력이 없으면 → 이 계획대로 진행.
- 바뀐 파일이 있으면 → 그 파일의 해당 부분만 다시 읽고, 계획과 어긋나는 곳을 고쳐서 진행.
  (I-013 이 먼저 구현되었다면 `turn_manager.gd`·`hex_map.gd`·`main.gd` 가 바뀌어 있는 것이 정상 — `get_characters()`/`get_objects()` 구분만 지키면 된다)
  게임 규칙이 달라지는 어긋남이면 사용자에게 질문.

## 완료 기준

- [x] 1단계 이상 적의 이동·도약이 아군 칸으로 향해도 `!` 마커·충돌 예상 호버가 나오지 않는다. 0단계면 나온다 (테스트)
- [x] 2단계 적은 머리 위 `?` 만, 호버 `· 예정: ? (시기 모름)` (테스트)
- [x] 광역 탐지: 사거리 0~2 칸 선택, 반경 3 안 적 −1 (테스트)
- [x] 정밀 탐지: 사거리 1~3 칸 선택, 반경 1 안 적 전부 0 (테스트)
- [x] 관측수가 밀려 중심 칸이 사거리 밖이 되면 탐지 취소 (테스트)
- [x] verify_web 시나리오로 스캔 미리보기·수행 확인, 콘솔 에러 없음

## 코드 변경

| 파일 | 변경 | 내용 |
|---|---|---|
| `game/scripts/turn/turn_manager.gd` | 수정 | ① `predict_collisions(map)`: 이동 대상 = 아군 명령 + **`security_level(o.actor) == 0` 인 적 명령만** (`visible_orders()` 새 함수로 묶음). 1단계 이상 적은 targets 에 넣지 않음 → 그 적은 '제자리에 있는 캐릭터'로 계산됨 (플레이어가 보는 그대로). ② `detect_orders()`: 두 모드 모두 `{ kind: "tile", tile: order.target, min, max }` (광역 0~2, 정밀 1~3). ③ `apply_detects()`: 중심 = `o.target`. 스캔 칸 = `action.area_tiles(center)` 중 맵 안. 그 칸에 있는 **적 캐릭터**(`get_characters()`, 팀이 다른) 전부 → 광역 `base − 1`, 정밀 `0` (`mark_detected` 는 지금 그대로 낮은 쪽). 반환 `{ actor, wide, center, tiles: [스캔 칸], hits: [적] }` (I-014 가 `tiles` 를 씀) |
| `game/scripts/actions/detect_action.gd` | 수정 | 상수 `WIDE_MIN := 0`, `WIDE_MAX := 2`, `WIDE_RADIUS := 3`, `FOCUS_MIN := 1`, `FOCUS_MAX := 3`, `FOCUS_RADIUS := 1`. `_init` 에서 모드별 `min_range`/`max_range`/`radius`. `get_target_tiles()`: 두 모드 모두 맵 안 칸 중 관측수로부터 거리 min~max (무엇이 있든 상관없음). `in_range(from, to)` 추가. `area_tiles(center)` 는 `radius` 사용 (지금 함수 그대로). 설명 문구 (아래 수치) |
| `game/scripts/turn/order.gd` | 수정 | `is_object()`: DetectAction 제거 (탐지는 이제 타일 지정형) |
| `game/scripts/turn/detect_player.gd` | 수정 | `play()`: 결과의 `tiles` 를 초록으로 번쩍 (`map.flash_tiles(r.tiles, repair_line_color)`) + 관측수 → 중심 칸 초록 선 번쩍 (`flash_line`). 걸린 적 `탐지` 글자 그대로. 광역/정밀 차이는 범위 크기뿐 |
| `game/scripts/ui/order_view.gd` | 수정 | `UNKNOWN_SIGN := "? (시기 모름)"`. `intent_text()` 2단계 → `"?"` (대기도 `?`). `visible_plan_text()` 2단계 → `UNKNOWN_SIGN` (숫자 없음). `player_lines()`: 탐지 명령 → `repairs` 에 `[관측수 칸, 중심 칸]` + 새 키 `scans` 에 `[중심 칸, 반경]` |
| `game/scripts/hex/hex_map.gd` | 수정 | ① **스캔 미리보기**: `_scan_layer: MeshInstance2D` (초록 옅은 채움 + 테두리, 반경별 메시를 `_scan_meshes: Dictionary[int, ArrayMesh]` 에 캐시 — 처음 쓸 때 한 번 만듦). `show_scan_preview(center, radius)` (위치·메시만 바꿈), `hide_scan_preview()`, `get_scan_preview() -> Variant` ([center, radius] 또는 null). 맵 밖 칸까지 그려지는 것은 허용 (미리보기는 중심 기준 모양). ② `set_order_arrows(moves, warnings, attacks, repairs, scans := [])`: 명령의 스캔 범위를 초록 테두리로 (`_arrow_fill_layer` 에 `_fill_tiles(맵 안 칸, 투명에 가까운 채움, 초록 테두리)`). `get_scan_lines()` 로 확인 가능 |
| `game/scripts/main.gd` | 수정 | ① `begin_action()`: 광역 '바로 접수' 분기 삭제 → 두 탐지 모두 대상 지정 상태로. 하이라이트 초록(지금 repair 색). 안내 `%s: 탐지할 중심 칸을 선택하세요   (범위 밖 클릭 / 우클릭 / ESC: 취소)`. ② `choose_target()`: DetectAction 은 `target_char = null`. ③ `_update_friendly_fire_hint()`: `pending_action is DetectAction` 이고 `hex in target_tiles` 면 `map.show_scan_preview(hex, action.radius)`, 아니면 `hide_scan_preview()` (TARGETING 이 끝나면 항상 숨김). ④ `_on_orders_changed()`: `lines.scans` 전달. ⑤ `_refresh_charges()` 2단계 숨김은 그대로 |
| `game/tests/test_security.gd` | 수정 | 아래 '깨질 테스트' 대로 고침 + 새 테스트 |

### 상태 흐름 / 데이터 변화

- 탐지 명령: `Order(actor, DetectAction, 중심 칸, null)`. `AttackTracker` 는 타일 지정형 규칙(관측수 현재 칸 ↔ 중심 칸 거리 min~max)으로 취소 — 기존 `"self"` 종류는 더 이상 쓰지 않음 (AttackTracker 의 `"self"` 분기는 지워도 됨).
- 탐지 결과 딕셔너리에 `center`, `tiles` 추가.
- 정보 공개 원칙: 화면의 표시는 **그 적의 보안 단계에서 보이는 정보로만** 계산. 점검 결과 지금 적 계획을 쓰는 곳은 `enemy_lines`(0단계만 선, 1단계 위험 범위), `tile_info` 의 적 공격 예정(0단계만)·위험(1단계), `_refresh_charges`(2단계 이상 숨김), `predict_collisions`(**누출 — 이번에 고침**) 이다.

### 수치 (상수로 둘 것)

| 이름 | 값 | 위치 |
|---|---|---|
| 광역 중심 사거리 | 0~2 | `DetectAction.WIDE_MIN / WIDE_MAX` |
| 광역 스캔 반경 | 3 | `DetectAction.WIDE_RADIUS` |
| 정밀 중심 사거리 | 1~3 | `DetectAction.FOCUS_MIN / FOCUS_MAX` |
| 정밀 스캔 반경 | 1 | `DetectAction.FOCUS_RADIUS` |
| 광역 설명 | `거리 0~2칸의 중심 칸을 골라 반경 3칸 안의 적 전부 보안 단계 −1 (다음 페이즈부터, 그 적의 행동이 끝날 때까지)\n대상: 칸 지정` | `DetectAction._init` |
| 정밀 설명 | `거리 1~3칸의 중심 칸을 골라 반경 1칸 안의 적 전부 보안 단계 0 (다음 페이즈부터, 그 적의 행동이 끝날 때까지)\n대상: 칸 지정` | 같음 |
| 스캔 미리보기 색 | 채움 `Color(0.45, 1.0, 0.6, 0.18)`, 테두리 `repair_line_color` | `HexMap.SCAN_FILL` |

## 기획서 변경

### 주 문서: `design/systems/security.md`

- **보안 단계 표** 2단계 줄:
  ```
  | 2 | 징후만 | 머리 위 `?` 만 (시기 숨김 — 남은 페이즈 숫자 없음). **대기도 `?`**. 선·범위·충전 표지 없음 |
  ```
- **보안 단계 아래에 원칙 한 줄** 추가:
  ```
  - 원칙: 화면의 어떤 표시도 그 적의 보안 단계에서 보이지 않을 정보로 계산하지 않는다. 충돌 예상 `!` 는 0단계 적의 이동만 계산에 넣는다 ([충돌](collision.md)).
  ```
- **탐지 (관측수) 첫 표** 를 교체:
  ```
  | 항목 | 증기 레이더 → 광역 탐지 | 망원 조준경 → 정밀 탐지 |
  |---|---|---|
  | 충전 | 1페이즈 | 1페이즈 |
  | 대상 유형 | 타일 지정형 — 중심 칸 | 타일 지정형 — 중심 칸 |
  | 중심 칸 사거리 | 관측수로부터 **0~2** (`DetectAction.WIDE_MIN/MAX`) | **1~3** (`FOCUS_MIN/MAX`) |
  | 스캔 범위 | 중심에서 **반경 3** (`WIDE_RADIUS`, 맵 밖 제외) | 중심에서 **반경 1** (`FOCUS_RADIUS`) |
  | 효과 | 범위 안 적 전부 (표식 없는) 단계 **−1** | 범위 안 적 전부 단계 **0** |
  | 장비 체력 | 2 | 2 |
  ```
- **두 번째 표 '취소' 줄**:
  ```
  | 취소 | 타일 지정형 규칙 — 관측수가 새 칸에 도착할 때마다 중심 칸과의 거리를 다시 재고, 사거리 밖이면 취소. 판정 순간 관측수가 무력화되어 있으면 무효 |
  ```
- 두 번째 표에 줄 추가: `| 범위 판정 | 수행 순간 적의 현재 칸이 스캔 범위 안인지. 중심 칸은 고정 (그 칸에 무엇이 있든 상관없음). 적이 없으면 헛스캔 |`
- **조작 / UI** 줄 교체:
  ```
  | 2단계 적 | 머리 위 보라 상자 `?` |
  | 적 호버 | … / `· 예정: ? (시기 모름)` / `· 예정: 알 수 없음` |
  | 광역 · 정밀 탐지 버튼 | 사거리 안 칸 초록 하이라이트 → 칸에 마우스를 올리면 그 칸 중심 스캔 범위(광역 반경 3, 정밀 반경 1)를 옅은 초록으로 미리보기 → 클릭 접수 |
  | 명령 표시 | 관측수 → 중심 칸 초록 선 + 스캔 범위 초록 테두리 |
  | 탐지 수행 | 스캔 범위 초록 번쩍임 + 관측수 → 중심 칸 초록 선 번쩍임 (0.6초). 걸린 적 머리 위 초록 `탐지` 글자 |
  ```
- **미결 사항**: `수치: … 탐지 범위(반경 4, 사거리 6)` → `탐지 수치(광역 사거리 2·반경 3, 정밀 사거리 3·반경 1)` 로 고침
- **변경 이력**: `| 날짜 | R-NNN | I-016: `!` 누출 수정(0단계 적 이동만), 2단계 시기 숨김(`?`), 탐지를 지점 스캔으로(광역 0~2/반경 3/−1, 정밀 1~3/반경 1/0) |`

### 다른 문서 (틀리게 되는 줄만)

| 문서 | 바꿀 줄 (현재) | 바꿀 내용 |
|---|---|---|
| `design/systems/collision.md` 126행 | `\| 충돌 예상 \`!\` 마커 \| (적 예정 이동 포함) ① …` | `(보안 0단계 적의 예정 이동만 포함 — [보안 단계](security.md)) ① …` |
| `design/systems/enemy_ai.md` 61행 | `\| \`!\` 충돌 예상 마커 \| 적 이동 명령도 포함해 계산 \|` | `\| \`!\` 충돌 예상 마커 \| 보안 0단계 적의 이동 명령만 포함해 계산 ([보안 단계](security.md)) \|` |
| `design/systems/combat.md` 42행 (radar) | `… \| 광역 탐지 \| 자기 중심 \| 반경 4 \| — \| 1 \| …` | `… \| 광역 탐지 \| 타일 (중심 칸) \| 0~2 · 반경 3 \| — \| 1 \| 범위 안 적 보안 −1 …` |
| `design/systems/combat.md` 43행 (scope) | `… \| 정밀 탐지 \| 오브젝트 (적) \| 1~6 \| — \| 1 \| 대상 보안 0 …` | `… \| 정밀 탐지 \| 타일 (중심 칸) \| 1~3 · 반경 1 \| — \| 1 \| 범위 안 적 보안 0 …` |

## 테스트

`game/tests/test_security.gd`

| 테스트 이름 | 확인 내용 |
|---|---|
| `test_hidden_enemy_move_no_warning` | 파수기(2단계)가 아군 칸으로 도약 계획 → `map.get_collision_warnings()` 가 그 칸을 포함하지 않음. `?security=-2`(0단계)로 같은 배치 → 포함. 1단계 적 이동도 미포함 |
| `test_level2_hides_timing` | 2단계 적(충전 3 / 대기 모두) 머리 위 `?`, 호버 `예정: ? (시기 모름)` |
| `test_wide_scan_targets_and_effect` | 광역 대상 칸 = 관측수 거리 0~2 맵 안 칸 전부. 중심 (관측수+2칸) 선택 → 그 중심 반경 3 안 적만 −1, 범위 밖 적 그대로 |
| `test_focus_scan_targets_and_effect` | 정밀 대상 칸 = 거리 1~3. 반경 1 안 적 2명 → 둘 다 0 |
| `test_scan_cancel_when_pushed_out` | 관측수가 밀려 중심 칸과 거리가 사거리 밖 → `cancelled`, 효과 없음 |
| `test_scan_preview` | 대상 지정 중 사거리 안 칸 호버 → `get_scan_preview() == [hex, 3]`, 사거리 밖 → null, 접수 후 null |

깨질 것으로 예상되는 기존 테스트 (같은 파일, 새 규칙에 맞게 고침):
- `test_display_per_level` — `? 3` / `? 1` / `예정: ? (3페이즈 후)` → `?` / `?` / `예정: ? (시기 모름)`.
- `test_wide_and_focus_detection_and_mark_lifetime` — 광역이 바로 접수되지 않음 → `begin_action` 뒤 `choose_target(중심 칸)`. 정밀은 적 대신 중심 칸. `? 1` 기대값 → `?`.
- `test_mark_lasts_through_enemy_charge` — `? 3` → `?`, 정밀 대상 지정을 칸으로.
- `test_overlap_rules_and_hidden_enemy` — `Order.new(obs, focus, ga.tile, ga)` → `Order.new(obs, focus, ga.tile)` 그리고 광역 `Order.new(obs, wide, O)` 의 O 가 중심 칸이 되므로 반경 3 기준으로 기대값 재계산.
- `test_observer_start_and_detect_buttons` — 그대로 통과 예상.

## 웹 검증 시나리오

`VERIFY_QUERY='?seed=1' node tools/verify_web.js <scratchpad>/shots steps.json`
(관측수 (1,3). 거리 2 안 칸 (3,3) 을 중심으로 고름)

```json
[
  {"click": {"unit": "관측수"}},
  {"click": {"button": "광역 탐지"}},
  {"move": {"tile": [3, 3]}, "shot": "wide_preview"},
  {"click": {"tile": [3, 3]}, "shot": "wide_order", "expect": {"orders": 1}},
  {"click": {"unit": "관측수"}},
  {"click": {"button": "정밀 탐지"}},
  {"move": {"tile": [4, 3]}, "shot": "focus_preview"},
  {"click": {"tile": [4, 3]}},
  {"click": {"button": "명령 실행"}, "clip": "scan", "ms": 1500},
  {"waitIdle": true, "shot": "after_scan"}
]
```

- 미리보기 모양(광역 37칸, 정밀 7칸), 명령 표시(선 + 테두리), 2단계 적 머리 위 `?`(숫자 없음) 확인. 콘솔 에러 없음.
- `!` 누출: 파수기를 아군 옆으로 `arrange` 해 도약 계획이 아군 칸을 향하게 한 뒤 `!` 가 안 보이는지 스크린샷 한 장 (`{"arrange":{"유적 파수기":[3,2]}}` → shot).

성능: 렌더링을 건드림(스캔 미리보기 레이어) → `perf_web.js` 1회. 구간 추가 없음 (미리보기는 위치·메시 교체만).

## 작업 순서

1. `order_view.gd` 시기 숨김 + `turn_manager.predict_collisions` 누출 수정 → 해당 테스트 고침/추가.
2. `detect_action.gd` 수치·대상, `order.gd` is_object, `turn_manager` detect_orders/apply_detects, `detect_player.gd`.
3. `hex_map.gd` 스캔 미리보기·명령 테두리, `main.gd` 대상 지정 흐름.
4. `test_security.gd` 갱신 → `tools/run_tests.sh`.
5. 기획서 → 빌드 → verify_web → perf_web.

## 위험 · 주의

- `predict_collisions` 에서 숨겨진 적을 targets 에서 빼면 그 적은 출발 칸에 '머무는' 것으로 계산된다. 아군이 그 적의 출발 칸으로 가면 `!` 가 뜬다 — 플레이어가 보는 정보 그대로이므로 의도된 동작이다.
- 정밀 탐지 사거리가 1~3 이라 관측수 자기 칸은 고를 수 없다. 광역은 0 포함.
- 광역의 '바로 접수'를 없애므로 관측수 버튼을 누른 뒤 반드시 칸을 고르게 된다 — `begin_action` 의 `had_order` 취소 규칙(버튼을 누르면 기존 명령 취소)은 그대로.
- 탐지 결과의 `tiles` 는 I-014 가 암초 감지에 쓴다. 이름을 바꾸지 말 것.

## 열린 질문

- 없음 (수치 조정은 idea.md 의 열린 질문 — 플레이 후)

## 계획 대비 변경 (구현 세션이 done 으로 옮길 때 채움)

- 테스트용 `TurnManager.set_enemy_plan(ch, order)` 추가 (`test_hidden_enemy_move_no_warning`).
- `HexGrid.range_tiles(center, radius)` 공용 함수 추가 (탐지 대상 칸·스캔 범위·명령 테두리에서 같이 씀).
- `test_scan_cancel_when_pushed_out` 은 방패 밀치기 대신 **이동 충돌**로 관측수를 밀어냄 (밀치기는 탐지 판정 뒤라 그 페이즈를 취소하지 않음).
- 웹 검증은 정밀 미리보기 대신 광역 미리보기·명령·수행·`!` 누출 화면으로 확인. 성능 측정은 같은 브랜치의 I-014·I-015 작업 뒤 한 번에 (perf_web).
