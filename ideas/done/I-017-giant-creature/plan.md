# I-017 구현 계획 — 거대 생명체

- **1부**: 공통 규칙 + 사슬형 (심해 장어) — 바로 아래부터
- **2부**: 강체형 (거대 게) + 새 밀치기 — 문서 뒤쪽 `# 2부` (1부 구현·병합 뒤 별도 구현 세션)

> 구현 세션은 **이 문서만 보고** 구현한다. 기획 의도·결정 이유는 같은 폴더의 [idea.md](idea.md).
> 이 문서로 판단할 수 없는 것이 생길 때만 idea.md 나 기획서를 연다.

- 기준 커밋: `f59d0de` (main — I-013~I-016 구현 완료 상태. 코드 기준은 `edafdf0` 과 같음)
- 메모 (2026-12-13): 공통 규칙에 '한 공격은 한 부위에 최대 1회', '여러 칸 부위의 사거리 = 가장 가까운 칸' 추가. 사슬형은 부위 = 칸 하나라 **구현 변경 없음** (기획서 문안은 idea.md 공통 규칙 표를 그대로 옮기므로 자동 반영)
- 선행 조건: 없음 (I-013 오브젝트 틀은 이미 구현됨)
- 예상 규모: 대 (코드 약 14파일, 기획서 6개)
- 범위 (1부): idea.md 의 **공통 규칙 + 사슬형**만. 강체형은 2부 (같은 문서 뒤쪽). 2부에서 다시 쓸 수 있도록 공통 부분(핵심 부위 조회, 생명체 단위 승패·무력화·표식, 자기 몸끼리 충돌 없음)은 유형과 무관한 이름으로 만든다

## 시작 전 확인 (구현 세션이 맨 먼저)

```bash
git diff --stat edafdf0..HEAD -- game/scripts/units game/scripts/actions game/scripts/turn \
  game/scripts/hex/hex_map.gd game/scripts/main.gd game/scripts/ui game/scripts/debug/web_debug.gd \
  game/tests/game_test.gd game/tests/test_names.gd tools/perf_web.js \
  design/systems/collision.md design/systems/objects.md design/systems/enemy_ai.md design/systems/security.md \
  design/systems/character.md design/systems/roles.md design/GDD.md
```

- 출력이 없으면 → 이 계획대로 진행.
- 바뀐 파일이 있으면 → 그 파일의 해당 부분만 다시 읽고, 계획과 어긋나는 곳을 고쳐서 진행.
  게임 규칙이 달라지는 어긋남이면 사용자에게 질문.

## 완료 기준

- [x] 장어가 (9,7)·(10,7)·(11,7) 에 왼쪽을 보고 있다
- [x] 헤엄: 머리가 앞쪽 3방향으로만, 몸통·꼬리가 앞 부위가 떠난 칸으로 따라온다 (테스트)
- [x] 앞 3방향이 모두 맵 밖이면 뒤쪽 양옆으로도 갈 수 있다 (테스트)
- [x] 머리가 충돌에 져서 뒤로 밀리면 몸통이 충돌 연출 없이 비켜나고 꼬리가 따라온다 — 사슬이 이어진 채 (테스트)
- [x] 꼬리·몸통을 밀치면 앞 부위와 이웃을 유지하며 휜다 (테스트)
- [x] 공격은 맞은 칸의 부위에만 피해 (테스트)
- [x] 머리 파괴 → 생명체 전체 무력화, 승패에서 빠짐 (테스트)
- [x] 적 AI: 앞쪽 3칸에 아군이 있으면 물기, 없으면 아군 쪽으로 헤엄 (테스트)
- [x] verify_web 시나리오로 헤엄 연출·밀림·물기 확인, 콘솔 에러 없음

## 설계 결정 (구현 방식)

| 항목 | 결정 |
|---|---|
| 유형 확장 | `GiantPart.giant_kind` (`"chain"`). 생명체 단위의 일은 `core` (핵심 부위, 사슬형 = 머리)·`members` 로 다루고, 사슬 전용 연결(`front`/`rear`)·헤엄·사슬 밀림만 `chain` 에 묶는다 → 강체형은 같은 `GiantPart` 에 다른 kind 로 붙인다 |
| 부위 = 노드 | 부위마다 `GiantPart extends Character` 노드 하나 (장비 = 그 부위 1개). 칸 점유·충돌 키·피해 분배는 지금 코드 그대로 → '맞은 칸의 부위만 피해'가 자연히 됨 |
| 연결 | 각 부위에 `head`, `front`, `rear` 참조. 생명체 단위의 일(명령·계획·보안·표식·승패·무력화 카운트)은 **머리**가 맡는다 |
| 헤엄 | `SwimAction extends MoveAction` — 머리의 고유 행동(장비에 묶이지 않음, 무력화면 못 씀). `TurnManager.move_targets()` 가 머리 이동 명령에 뒤 부위의 따라오기 목표(앞 부위의 지금 칸)를 덧붙인다 → 충돌 계산에서 모두 '도착' |
| 사슬 규칙 | `CollisionResolver` 의 effects 에 `"chain": { 뒤 부위 키: 앞 부위 키 }` 를 넣고, 밀림·겹침·이동 뒤에 사슬 규칙(①휘어지는 밀림 ②따라오기 ③양보)을 적용. 같은 생명체 부위끼리는 충돌 이벤트·충돌 횟수·충돌 피해 없음 |
| 무력화 | 몸통·꼬리의 `is_incapacitated()` = 머리의 무력화. 남은 페이즈 카운트는 머리만, 0 이 되면 모든 부위를 함께 제거 |
| 물기 앞쪽 3칸 | 물기는 일반 `AttackAction` (오브젝트 1~1, 충전 2, 피해 5). '앞쪽 3칸'은 적 AI 의 대상 고르기와 1단계 위험 범위 표시에서만 적용, 충전 중 재계산은 거리 1 |
| 기본 맵 · 테스트 | 기본 맵(START_UNITS 뒤)에 장어 배치. `GameTest` 는 기본으로 장어를 빼고(`var giant := false`), 기존 테스트를 흔들지 않음. 주소 `?eel=off` 로 웹에서도 뺌, `?eel=열,행,방향` 으로 머리 위치·향한 방향 지정 (검증용) |

## 코드 변경

| 파일 | 변경 | 내용 |
|---|---|---|
| `game/scripts/units/giant_part.gd` | 신규 | `class_name GiantPart extends Character`. 필드 `giant_kind := "chain"`, `core` (핵심 부위 = 머리, 코드 안에서 `head` 별칭), `members: Array[GiantPart]`, 사슬 전용 `front`, `rear: GiantPart`, `part_name: String`, `facing: int` (머리만 의미, `HexGrid.DIRECTIONS` 인덱스). `static func create_eel(team) -> GiantPart` — 머리·몸통·꼬리 3노드 생성·연결 (이름 `심해 장어(머리)` 등, 장비 `eel_head`/`eel_body`/`eel_tail`, 기본 충돌력 6, 보안 1, 역할 청소부), 머리 반환. `place_on(map, head_hex, facing)` — 머리 칸, 몸통 = 머리에서 facing 반대 방향 1칸, 꼬리 = 그 뒤 1칸에 배치 (맵 밖이면 false). `is_giant()` → true, `giant_head()` → head, `parts() -> Array[GiantPart]` (머리부터). `is_incapacitated()` 재정의 (머리가 아니면 `head.is_incapacitated()`). `refresh_state()` 재정의 — `incap_left` 는 머리만. `update_facing()` — 몸통이 이웃이면 `direction_index(몸통, 머리)`, 아니면 그대로. `swim_tiles(map) -> Array[Vector2i]` — facing, facing±1 의 맵 안 칸. 셋 다 맵 밖이면 facing±2 중 맵 안이고 몸통 칸이 아닌 칸. `_draw()` 재정의 — 앞 부위 쪽으로 굵은 띠(반 길이, 폭 `BAND_WIDTH`) → 원 → 머리는 facing 쪽 눈·턱 → 체력바. 역할 점·충전·의도 표지는 머리만 |
| `game/scripts/units/character.gd` | 수정 | `is_giant() -> bool` (false), `giant_head() -> Character` (self). `COLLISION_POWER["심해 장어"] = 6`, `SECURITY["심해 장어"] = 1` (GiantPart 가 쓰는 키) |
| `game/scripts/units/equipment.gd` | 수정 | CATALOG `"eel_head": { "name": "머리", "hp": 6, "action": ["bite", "물기", 1, 1, 5, false, "object", 0, 2], "role": "sweeper" }`, `"eel_body": { "name": "몸통", "hp": 5, "desc": "", "role": "common" }`, `"eel_tail": { "name": "꼬리", "hp": 4, "desc": "", "role": "common" }` |
| `game/scripts/actions/swim_action.gd` | 신규 | `class_name SwimAction extends MoveAction`. id `swim`, 이름 `헤엄`. `get_target_tiles()` → `actor.swim_tiles(map)`. `execute()` — 모든 부위를 동시에 새 칸으로 (`map.move_character(…, allow_stack=true)`, `SWIM_SEC`), 몸통·꼬리는 중간에 진행 방향 옆으로 `WIGGLE_PX` 흔들림 (위치 트윈 2단: 중간점+옆 → 목표). 끝나면 `update_facing()` |
| `game/scripts/turn/collision_resolver.gd` | 수정 | effects 에 `"chain"` (뒤 → 앞). 내부 `_front`, `_rear` (역방향), `_creature(key)` (머리 키). ① `_hit`: 사슬 키는 제거 판정 false. ② `_resolve_tile`: 그룹에서 **앞 부위가 같은 그룹에 있는 뒤 부위**를 빼고(겹침 이벤트·충돌 횟수·충돌 피해에서도 뺌) 나머지로 지금 해소 → 끝난 뒤 빠진 뒤 부위가 아직 그 칸이면 `_yield(rear)`. 남은 그룹이 1개면 해소 없음. ③ `_push(key, dir)`: 사슬 키면 `_chain_push(key, dir, must_leave)` — 후보 = `NEAR_GROUPS` 순(같은 거리 두 칸 무작위)의 인접 칸 중 맵 안, **앞 부위 칸의 이웃**, 앞 부위 칸이 아닌 칸. 순서대로: 빈 칸 → 이동, 같은 생명체 뒤 부위 칸 → 들어가고 그 부위 `_yield`, 다른 오브젝트 → `_collide` (이기면 들어감, 지면 다음 후보). 모두 실패: 그 칸을 비켜야 하면(겹침 중) 지금 `_push` 로 (사슬 끊김), 아니면 제자리 (밀치기 막힘). 머리(앞 부위 없음)는 지금 `_push`. ④ `_follow(key, from)`: `_step_into_empty` 와 `_collide` 승리 이동의 slide 기록 **뒤에** 호출. 뒤 부위 r 이 key 와 같은 칸이면 `_yield(r)` (방향 = from→to), 이웃이 아니면 `from` 으로: 비었으면 이동(slide) 후 `_follow(r, …)` 재귀, 다른 오브젝트면 `_collide` (지면 제자리). ⑤ `_yield(r)`: 방향 = 앞 부위가 들어온 방향으로 ③의 `_chain_push(r, dir, true)` — slide 이벤트만 (overlap·clash·bump 없음) |
| `game/scripts/turn/turn_manager.gd` | 수정 | ① `compute_collisions`·`resolve_pushes` 호출의 effects 에 chain (`object_effects()` 에서 `GiantPart.front` 로 만듦). ② `move_targets()`: 머리의 SwimAction 명령이면 뒤 부위마다 `targets[part] = part.front.tile` (명령 시점 칸). ③ `security_level`·`base_security`·`is_detected`·`mark_detected`·`get_enemy_plan`·`has_enemy_plan`·`is_charging`: 거대 부위면 `giant_head()` 로 바꿔 조회. `apply_detects`: 걸린 부위 → 머리로 모아 중복 제거. ④ `judge()`: 거대 생명체는 머리만 셈. ⑤ `_end_turn_incapacitated`: 머리만 카운트, 만료되면 `parts()` 전부 제거. ⑥ 실행 뒤 `update_facing()` (밀림으로 바뀐 방향 반영, `_check_result` 옆) |
| `game/scripts/turn/enemy_ai.gd` | 수정 | `decide()`: 거대 부위 중 머리만 결정 대상, `enemy_tiles` 에는 모든 부위 칸. 머리는 `_giant_order(map, head, players, enemy_tiles, blocked, taken, remaining)`: ① 물기 (충전이 남은 페이즈에 들어가고, `front_tiles(head)` 에 무력화되지 않은 아군 캐릭터 → HP 낮은 → (행, 열)), ② 헤엄: `swim_tiles` 중 enemy_tiles·구조물 칸·taken 제외, 가장 가까운 아군까지 거리 최소 → (행, 열) (현재보다 가까워지지 않아도 됨), ③ 없으면 대기. `front_tiles(head)` 공용 함수 = facing, facing±1 의 맵 안 칸 |
| `game/scripts/ui/order_view.gd` | 수정 | `danger_tiles()`: 행동자가 거대 머리면 물기 위험 범위 = `front_tiles`. `tile_info()`: 거대 부위면 `심해 장어 — 몸통 (적) · 몸통 5/5 · 충돌력 6`, 예정·명령 줄은 머리 칸에만. `intent_text`·`visible_plan_text` 는 머리에만 (몸통·꼬리는 `""`) |
| `game/scripts/ui/status_panel.gd` | 수정 | 거대 부위를 보이면 제목 `심해 장어 (적)`, 목록 머리말 `부위`, 줄 = `parts()` 마다 `머리 6/6` / `몸통 5/5` / `꼬리 4/4` (파괴면 주황 `파괴`), 보안 줄은 머리 기준 |
| `game/scripts/main.gd` | 수정 | ① `_ready()`: START_UNITS 배치 뒤 `?eel=off` 가 아니면 `GiantPart.create_eel(ENEMY).place_on(map, (9,7), 왼쪽 방향)` (`?eel=c,r,d` 면 그 값, `parse_eel()`). ② `select_character()`: 거대 부위를 클릭하면 머리를 선택한 것으로 (패널은 생명체). ③ `_refresh_charges`/`_show_enemy_plans`: 머리만 표지 |
| `game/scripts/debug/web_debug.gd` | 수정 | 부위 이름이 달라(`심해 장어(머리)`…) `units`/`hp` 에 그대로 들어감. `arrange` 에 `"심해 장어": [열, 행, 방향]` (머리 기준 전체 재배치) 또는 null (전체 제거) |
| `game/tests/game_test.gd` | 수정 | 속성 `var giant := false`. `_make_main()` 에서 false 면 거대 부위를 모두 제거. 도우미 `_eel(main, head_hex, facing) -> GiantPart` |
| `game/tests/test_names.gd` | 수정 | START_UNITS 는 그대로라 변화 없음 (장어는 START_UNITS 밖에서 배치). 장어 이름 검사를 새 테스트에 |
| `tools/perf_web.js` | 수정 | 구간 `장어 헤엄` — 기본 맵에서 명령 실행 1회(장어가 헤엄침) 동안 측정 |

### 상태 흐름 / 데이터 변화

```
명령 단계: 머리만 계획 (헤엄 → 머리 화살표 / 물기 → 머리 앞쪽 3칸 위험 범위)
수행 단계 1단계: 머리 → 목표, 몸통 → 머리의 이전 칸, 꼬리 → 몸통의 이전 칸 (모두 도착 +2)
2단계 겹침 해소: 같은 생명체끼리는 앞이 위 (뒤가 양보) · 다른 오브젝트와는 지금 규칙
  밀린 부위: 앞 부위 이웃 칸 중 방향에 가까운 칸 (①) → 뒤 부위가 떨어지면 따라오기 (②), 겹치면 양보 (③)
→ 공격·밀침도 같은 사슬 규칙 → 실행 끝에 머리 facing 갱신
```

- 충돌 이벤트: 같은 생명체 부위끼리는 slide 만 나온다 (번쩍임 없음). 다른 오브젝트와의 충돌은 지금 이벤트 그대로.

### 수치 (상수로 둘 것)

| 이름 | 값 | 위치 |
|---|---|---|
| 부위 체력 | 머리 6, 몸통 5, 꼬리 4 | `Equipment.CATALOG.eel_*` |
| 물기 | 거리 1, 피해 5, 충전 2, 오브젝트 지정 | `eel_head.action` |
| 충돌력 | 6 | `Character.COLLISION_POWER["심해 장어"]` |
| 보안 | 1 | `Character.SECURITY["심해 장어"]` |
| 시작 배치 | 머리 (9, 7), 왼쪽 | `Main.EEL_START` |
| 헤엄 시간 · 흔들림 | 0.3초 · 6px | `SwimAction.SWIM_SEC / WIGGLE_PX` |
| 띠 폭 | 반지름의 1.1배 | `GiantPart.BAND_WIDTH_RATIO` |

## 기획서 변경

### 주 문서: `design/systems/giant.md` (신규, `_TEMPLATE.md` 복사)

- 머리: 제목 `거대 생명체` (구현된 유형: 사슬형. 강체형은 아직 기획 중이라 기획서에 넣지 않는다), 관련 코드 `game/scripts/units/giant_part.gd`, `actions/swim_action.gd`, `turn/collision_resolver.gd` (사슬 규칙), `turn/enemy_ai.gd` (`_giant_order`)
- **목적**: idea.md '의도' 문단 그대로.
- **규칙**: idea.md 의 `공통 규칙 (모든 유형)` 표를 먼저, 이어서 `## 사슬형` 절에 `사슬형 구성`, `이동 — 헤엄`, `밀림 — 살아 있는 사슬` (예시 문단 포함), `피해 · 쓰러짐`, `첫 거대 생명체: 심해 장어` 표를 그대로 옮기고, 끝에 한 줄:
  ```
  - 구현: 부위마다 `GiantPart` 노드 (장비 = 그 부위). 사슬은 `CollisionResolver` effects 의 `chain` (뒤 → 앞). 테스트 배치 `?eel=열,행,방향`, 끄기 `?eel=off`.
  ```
- **조작 / UI**: idea.md 의 조작 / UI 표 그대로 (부위 클릭 = 생명체 선택).
- **미결 사항**: idea 의 열린 질문 3줄.
- **변경 이력**: `| 날짜 | R-NNN | 최초 구현 (I-017): 부위 사슬 거대 생명체, 헤엄(앞 3방향·맵 끝 예외), 사슬 밀림(휘어짐·따라오기·양보), 칸별 피해·머리 무력화, 심해 장어 |`

### 다른 문서 (틀리게 되는 줄만)

| 문서 | 바꿀 줄 (현재) | 바꿀 내용 |
|---|---|---|
| `design/systems/collision.md` 밀림 절차 절 첫머리 | (없음) | `- 거대 생명체 부위는 사슬 규칙(휘어지는 밀림·따라오기·양보)을 따르고 충돌 5회로 제거되지 않는다 ([거대 생명체](giant.md)).` 한 줄 |
| `design/systems/objects.md` 오브젝트 표 '칸 점유' 줄 | `칸 하나 …` | `칸 하나 (여러 칸 생명체는 부위마다 오브젝트 하나 — [거대 생명체](giant.md)) …` |
| `design/systems/enemy_ai.md` 역할별 규칙 표 | (없음) | `\| 심해 장어 (거대) \| ① 머리 앞쪽 3칸 아군 → 물기 ② 아군 쪽으로 헤엄 (가까워지지 않아도) ③ 대기 ([거대 생명체](giant.md)) \|` |
| `design/systems/security.md` 보안 단계 '기본값' 줄 | `파수기 2, 갑각수 1, 수복기 2` 류 | 끝에 `, 심해 장어 1 (거대 생명체는 머리 기준)` |
| `design/systems/character.md` 캐릭터 목록 | (없음) | `\| 심해 장어 \| 적 \| 머리 (9, 7)·몸통 (10, 7)·꼬리 (11, 7) — [거대 생명체](giant.md) \|` |
| `design/systems/roles.md` 캐릭터 표 | (없음) | `\| 심해 장어 \| 적 \| 청소부 \| 머리(물기), 몸통, 꼬리 \| 15 \| 6 \|` |
| `design/systems/debug_tools.md` 주소 파라미터 표 | (없음) | `?eel=열,행,방향`, `?eel=off` 두 행 |
| `design/GDD.md` 시스템 목록 | (없음) | `\| 거대 생명체 \| [systems/giant.md](systems/giant.md) \| ✅ 구현 \| R-NNN \|` |

## 테스트

`game/tests/test_giant.gd` (`extends GameTest`, `giant = true` 인 테스트만 기본 장어를 씀. 대부분 `_setup` 후 `_eel()` 로 배치)

| 테스트 이름 | 확인 내용 |
|---|---|
| `test_eel_start_layout` | `giant = true` 기본 맵: 부위 3개 칸 (9,7)/(10,7)/(11,7), 머리 facing = 왼쪽, 체력 6/5/4, 충돌력 6 |
| `test_swim_targets_front_three` | 넓은 곳: `swim_tiles` = 앞 3칸. 앞 3칸이 모두 맵 밖인 모서리 배치: 뒤쪽 양옆 중 몸통 칸이 아닌 맵 안 칸만 |
| `test_swim_follow` | 헤엄 1회 → 머리 목표, 몸통 = 머리 이전 칸, 꼬리 = 몸통 이전 칸, facing 갱신 |
| `test_head_pushed_back_chain_yields` | 머리 도착 칸에 충돌력이 더 센 원래 오브젝트(예: 고정 암초) → 머리가 뒤로 → 몸통 양보·꼬리 따라옴. 세 부위가 사슬로 이웃, 같은 생명체끼리 clash/bump/overlap 이벤트 없음 |
| `test_bash_tail_bends` | 꼬리를 방패 밀치기 → 꼬리가 몸통 이웃 칸 중 밀림 방향에 가장 가까운 칸 |
| `test_bash_body_tail_follows` | 몸통을 밀치기 → 몸통은 머리 이웃, 꼬리가 몸통의 이전 칸으로 |
| `test_damage_hits_tile_part_only` | 몸통 칸 공격 → 몸통 체력만 감소. 소이탄 범위에 머리·몸통 → 둘 다 감소 |
| `test_head_destroyed_incapacitates_all` | 머리 0 → 세 부위 `is_incapacitated()`, `judge` 에서 빠짐, 9페이즈 뒤 세 부위 모두 제거 |
| `test_ai_bite_front_only` | 아군이 머리 앞 칸 → 물기 계획. 머리 뒤쪽 옆 칸 → 물기 안 하고 헤엄 |
| `test_ai_swims_toward` | 아군 쪽으로 가까워지는 앞 칸 선택, 가까워지는 칸이 없어도 헤엄 |
| `test_security_on_head` | 장어 1단계: 머리 위 표지·위험 범위(앞 3칸). 광역 스캔에 꼬리만 걸려도 생명체 탐지 표식 |
| `test_resolver_chain_pure` (test_collision.gd) | 순수 계산: 문자열 키 사슬로 ①②③ 결과 위치·이벤트 |

깨질 것으로 예상되는 기존 테스트: 없음 — `GameTest` 가 장어를 기본으로 빼고, 사슬 입력이 없으면 `CollisionResolver` 동작이 그대로다. `test_web_debug` 가 기본 맵 `units` 키 개수를 정확히 비교하면 `giant` 값에 맞게 고친다.

## 웹 검증 시나리오

`VERIFY_QUERY='?seed=1&env=off&eel=6,4,3' node tools/verify_web.js <scratchpad>/shots steps.json`
(머리 (6,4), 방향 3 = 왼쪽 가정 — `HexGrid.DIRECTIONS` 의 실제 인덱스로 맞춘다. 몸통 (7,4)·꼬리 (8,4))

```json
[
  {"waitIdle": true, "shot": "eel_start"},
  {"move": {"unit": "심해 장어(몸통)"}, "shot": "eel_hover"},
  {"click": {"button": "명령 실행"}, "clip": "eel_swim", "ms": 1500},
  {"waitIdle": true, "state": "after_swim"},
  {"click": {"unit": "돌격수"}},
  {"click": {"button": "방패 밀치기"}},
  {"click": {"unit": "심해 장어(머리)"}},
  {"click": {"button": "명령 실행"}, "clip": "eel_pushed", "ms": 2000},
  {"waitIdle": true, "state": "after_push", "shot": "eel_after_push"}
]
```

- `after_swim`: 세 부위가 이웃한 사슬인지, 머리가 아군 쪽으로 한 칸 왔는지. 클립에서 동시에 미끄러지고 몸이 흔들리는지.
- 방패 밀치기 단계는 돌격수가 머리와 이웃이 아니면 버튼이 비활성일 수 있다 → `after_swim` 상태를 보고 `arrange` 로 돌격수를 머리 옆에 두고 진행.
- `after_push`: 머리가 밀리고 몸통·꼬리가 사슬을 유지한 채 휘었는지, 충돌 번쩍임이 부위 사이에 없는지.
- 콘솔 에러 없음.

성능: 새 도형·연출 → `perf_web.js` 1회 (새 구간 `장어 헤엄`), 문제없으면 `--save`.

## 작업 순서

1. `CollisionResolver` 사슬 규칙 (chain effects, `_chain_push`, `_follow`, `_yield`, 그룹 제외) → `test_resolver_chain_pure` 로 먼저 굳힌다 (가장 위험한 부분).
2. `equipment.gd`·`character.gd`, `giant_part.gd` (생성·배치·facing·swim_tiles·무력화), `swim_action.gd`.
3. `turn_manager.gd` (move_targets, effects, 머리 기준 조회, judge, 무력화 카운트, facing 갱신) → 헤엄·밀림·피해·무력화 테스트.
4. `enemy_ai.gd` → AI 테스트.
5. `giant_part._draw`, `order_view`·`status_panel`·`main`·`web_debug` → 표시·보안 테스트.
6. `game_test.gd` 기본 제외 → 전체 `tools/run_tests.sh`.
7. 기획서 → 빌드 → verify_web → perf_web.

## 위험 · 주의

- **사슬 규칙 재귀**: `_follow` → `_collide` → 상대의 `_push` → 다른 생명체 사슬 … 로 깊어질 수 있다. 연쇄마다 이미 처리 중인 키를 표시해 같은 키의 재진입을 막는다 (무한 반복 방지).
- **이벤트 순서**: 앞 부위의 slide 다음에 뒤 부위 slide 가 오도록 `_follow` 는 slide 기록 뒤에 부른다. `AttackTracker` 는 slide 마다 사거리를 재므로 순서가 맞아야 물기 취소가 정확하다.
- 같은 생명체 부위끼리의 겹침을 `overlap` 그룹에서 빼지 않으면 부위끼리 충돌 번쩍임·충돌 횟수·암초 같은 충돌 피해(부위에는 없음)가 생긴다.
- `is_incapacitated()` 재정의로 몸통·꼬리가 파괴(장비 0)되어도 머리가 살아 있으면 무력화가 아니다. 하지만 `AttackResolver` 는 '살아 있는 장비가 없는 대상'을 맞지 않는 것으로 보므로 파괴된 몸통 칸은 빗나간다 — idea 의 규칙과 같다.
- 무력화된 장어의 충돌: 지금 규칙(기본 충돌력, 도착 보너스 없음)을 부위마다 그대로. 사슬 규칙은 무력화 상태에서도 유지.
- 기본 맵에 적이 하나 늘어 웹에서의 난이도가 바뀐다 — 테스트는 `GameTest` 에서 빼므로 영향 없음.

## 열린 질문

- 없음 (수치·파괴된 부위 칸의 넘친 피해는 idea.md 의 열린 질문 — 플레이 후)

## 계획 대비 변경 (1부, R-036 빌드 #104)

- **생성 함수**: `GiantPart.create_eel()` 은 일반화한 `create_chain(kind, team)` (종류 표 `GiantPart.KINDS`) 를 부른다. 시작 배치 상수 `EEL_START`·`EEL_FACING` 은 `Main` 대신 `GiantPart` 에 (Main 에 class_name 이 없어 테스트·main 이 함께 쓰기 쉬움). 기본 배치 켜기/끄기는 `GiantPart.spawn_default` (GameTest 의 `giant` 가 설정).
- **사슬 규칙 구현**: `_chain_push` 의 후보 칸 시도는 기존 `_try_step` 을 그대로 써서 (같은 생명체 부위는 `_others_at` 에서 빠짐) 빈 칸·충돌·충돌로 빈 칸을 한 함수로 처리. '그 칸을 비켜야 하는지'는 칸에 다른 키가 남아 있는지로 판단. 양보 방향은 앞 부위가 들어온 방향 (`_after_move` 가 slide 기록 뒤 호출). 재귀 한도 `CHAIN_DEPTH_LIMIT` 40.
- **무력화된 생명체의 몸통·꼬리**: 계획에는 없던 처리 — 머리가 무력화되면 `compute_attacks` 가 몸통·꼬리를 피해 대상에서 뺀다 (idea 의 '무력화 = 맞지 않음' 과 맞춤).
- **정보 패널 부위 줄**: `머리 — 물기 6/6`, `몸통 (지속) 5/5` 처럼 기존 장비 줄 형식을 재사용 (계획의 `머리 6/6` 보다 길다).
- **perf**: 기존 구간은 `?env=off&eel=off` 로 비교 유지, 새 구간 `장어 헤엄` 은 `?seed=1&env=off`. 장어가 있는 화면은 그리기 호출 +33 정도 (부위 3노드 + 이름표·예고 표지).
- **디버그**: 주소 파라미터 표는 debug_tools.md 대신 기존 위치인 GDD.md 조작표에 (`arrange` 의 생명체 이름 지원은 debug_tools.md).
- **폴더**: 2부가 남아 아이디어 폴더는 todo 에 둔다 (2부 구현 뒤 done 으로).

---

# 2부 — 강체형 (거대 게) + 새 고정 규칙 + 새 밀치기

> 1부(공통 규칙 + 사슬형)가 구현·병합된 뒤 진행한다. 1부의 `GiantPart`·`core`·`members`·`giant_kind`·생명체 단위 조회(보안·표식·계획·승패·무력화 카운트)·`GameTest.giant` 를 그대로 쓴다.
> 규칙 원문은 idea.md 의 `## 강체형 (상세)` 절.

- 기준 커밋: `498c086` (main — 1부 R-036 구현 포함). 2부 코드 지점은 1부 계획 기준으로 썼으므로 위 '계획 대비 변경 (1부)' 의 이름 차이(`create_chain`/`KINDS`, `GiantPart.spawn_default`, `_try_step` 재사용, `CHAIN_DEPTH_LIMIT`)에 맞춰 읽는다
- 선행 조건: **I-017 1부 구현 완료** (이 2부의 코드 지점은 1부 구현 뒤 바뀌었을 수 있다 → 시작 전 확인 필수)
- 예상 규모: 대 (코드 약 15파일, 기획서 11개)
- 범위: idea.md 의 `강체형 공통 규칙`, `새 고정 규칙`, `새 밀치기`, `첫 강체형: 거대 게`, `강체형 조작 / UI`, `강체형 예외 상황`. **아군 강체형 없음** → 플레이어용 게걸음 대상 지정 UI(방향 고르기)는 만들지 않는다 (적 AI 만 명령)

## 2부 시작 전 확인

```bash
git diff --stat 498c086..HEAD -- game/scripts game/tests tools/perf_web.js design/
```

- 출력이 없으면 → 이 계획대로 진행 (1부 이름 차이만 맞춤). 바뀐 파일이 있으면 그 부분만 다시 읽고 맞춘다.
- 그 밖에 게임 규칙이 달라지는 변경이 있으면 사용자에게 질문.

## 2부 완료 기준

- [x] 거대 게가 중심 (10, 1) 에 왼쪽을 보고 6칸 모양으로 있다 (`test_crab_start_layout`)
- [x] 게걸음: 충전 3, 3번째 페이즈에 목표 중심·방향으로 모양 그대로 착지, 맵 밖 목표 불가 (`test_rigid_step_charge_and_land`, `test_rigid_step_targets`)
- [x] 제자리 회전: 거리 0 + 다른 방향 (`test_rigid_rotate_in_place`)
- [x] 도착 칸 상대가 약하면 밀려나고, 게가 지면 모양 전체가 1칸 뒤로 (`test_rigid_wins_arrival`, `test_rigid_loses_whole_body_pushed`, `test_rigid_brace_second_push`)
- [x] 새 고정 규칙: 암초 충돌력 9 비교, 지면 제거 + 승자가 남은 체력만큼 피해. 기존 캐릭터 결과 그대로 (`test_fixed_rule_unchanged_for_units`, 기존 암초·융기 테스트 통과)
- [x] 게가 암초에 착지·밀림·몸 아래 융기 → 암초 제거, 그 칸 부위 피해 (`test_rigid_crumbles_reef`)
- [x] 집게 내려찍기: 범위 7칸, 같은 부위 2칸 걸려도 1회, 자기 몸 제외 (`test_claw_slam_once_per_part`)
- [x] 갑피: 충돌력 +3, 갑피 피해 −2 (최소 1), 갑피 파괴 → 무력화 (`test_shell_reduction_and_core`)
- [x] 새 밀치기: 이기면 밀고 피해 2, 지면 피해 1 + 그 자리, 공격자는 원래 칸 (`test_bash_win_and_lose`, `test_bash_reef_pure`, `test_bash_pushes_rigid_when_stronger`)
- [x] 적 AI: 범위에 아군이 들면 내려찍기, 아니면 게걸음 (`test_crab_ai_slam_then_step`)
- [x] verify_web 로 게걸음 예고·착지·밀치기 연출 확인, 콘솔 에러 없음 (`?crab=6,4,3` 내려찍기, `arrange` 로 게걸음 착지 클립, 돌격수→바위 갑각수 밀치기 클립)

## 2부 설계 결정 (구현 방식)

| 항목 | 결정 |
|---|---|
| 칸 = 노드 | 1부와 같이 **칸마다 `GiantPart` 노드 하나** (`giant_kind = "rigid"`). 여러 칸 부위는 노드 2개가 **같은 `Equipment` 인스턴스**를 공유한다. 부위의 대표 노드 = `part_owner` (부위의 첫 칸), 나머지 칸은 `part_owner` 를 가리킴 |
| 모양 | 각 노드에 `shape_rel: int` — 중심이면 −1, 아니면 향한 방향 기준 상대 방향 (0 앞, +1 반시계 60°, −1 시계 60°, ±2, 3 뒤). 칸 = `center + DIRECTIONS[posmod(facing + rel, 6)]`. 거대 게: 중심(−1) 갑피, 3 갑피, ±1 집게, ±2 다리. `GiantPart.shape_cells(center, facing) -> Dictionary` (노드 → 칸) |
| 명령 주체 | 생명체의 명령·계획은 **core(가운데 갑피 노드)** 가 받는다. 행동은 집게·다리 장비에 있으므로 core 의 `actions`/`can_use_action`/`usable_actions` 를 **생명체 전체 부위 장비** 기준으로 재정의 (부위 파괴 → 그 행동 불가 → 충전 취소는 지금 규칙 그대로) |
| 충돌력 | 생명체 단위: 모든 칸 노드의 `collision_power` = 기본 8 + (갑피 살아 있으면 3). `GiantPart.refresh_state()` 에서 생명체 부위의 `collision_bonus` 합으로 계산해 모든 칸에 같은 값. `AttackResolver.power_after` 대신 TurnManager 가 강체 칸은 판정 후 부위 체력으로 같은 계산 |
| 피해 감소 | 갑피 장비 `damage_reduction = 2` → `AttackResolver._reduction` 이 대상(= 부위 대표 키)의 장비만 보므로 **갑피 칸에만** 자연히 적용 (최소 1 은 지금 규칙) |
| 공격 판정 별칭 | `AttackResolver.resolve` 에 선택 인자 `alias: {칸 노드: 부위 대표 노드}` 와 공격별 `exclude: [노드]`. 맞은 칸의 노드 → 대표로 바꿔 피해, **한 공격 안에서 같은 대표는 1회만** (공통 규칙 '부위당 1회'). `gear` 는 대표 노드만 넣는다. `exclude` 는 내려찍기의 자기 몸 |
| 사거리 (여러 칸) | `AttackTracker` 공격 입력에 선택 필드 `attacker_cells: [노드]` (거리 = 그 노드들 중 가장 가까운 칸, 집게 내려찍기), `target_cells: [노드]` (오브젝트 대상이 여러 칸 부위면 그 부위의 칸들). 없으면 지금처럼 |
| 게걸음 | `RigidStepAction extends MoveAction` (`charge_steps = 3`). 명령의 목표 = 새 중심 칸, 방향은 `Order.facing` (새 필드, 기본 −1). `move_targets()` 가 **`fires_now()` 인 것만** 이동 목표로 넣고, 강체면 모든 칸 노드의 목표 = `shape_cells(target, facing)`. 충전 중(준비)인 이동 명령은 실행하지 않고 carry (요격기 설치와 같은 방식) |
| 진입 방향 | `CollisionResolver` effects 에 `"entry_dir": {노드: 방향}` — 강체 칸은 `approx_direction(옛 중심, 새 중심)`, 제자리 회전이면 `direction_index(중심, 그 칸)` (중심 칸 자신은 이동 없음). 주인·밀림 방향 계산에서 `approx_direction(_start[key], tile)` 대신 이 값을 쓴다 |
| 강체 밀림 | effects 에 `"rigid": {노드: 생명체 id}`. `_push(key, dir)` 가 강체 키면 `_rigid_push(group, dir, vacate_tile)` (아래 코드 변경). 한 연쇄에 한 번만 (`_rigid_pushed[group]`) |
| 새 고정 규칙 | `FIXED_POWER`(무한) 폐지 — 고정 오브젝트도 `_base`(+도착) 로 비교. 암초 기본 충돌력 `Structure.STRUCTURES.reef.power = 9`. 고정 키가 **밀려나야 하는 모든 지점**(`_resolve_tile` 의 진 쪽, `_collide` 승리 후 `rest` 밀림, `_rigid_push` 새 칸, 새 밀치기 승리)에서 `_push` 대신 `_crumble(고정, 승자)`: 제거 이벤트 `crumble {char: 고정, by: 승자}` + `_crash_log` 에 `{target: 승자, source: 고정, amount: 남은 체력, chain, crumble: true}`. 남은 체력은 effects `"fixed_hp": {고정: 체력}`. 그 충돌의 보통 충돌 피해(고정 → 승자 2)는 기록하지 않는다 (충돌 피해 기록을 승패가 정해진 뒤로 옮김). 승자가 없으면(도착끼리 동점 등) 피해 없이 제거. 충돌 횟수로 제거되지 않는 것은 그대로. 피해 적용은 지금 `crash_attacks` 경로 (대상 → 부위 대표 별칭) |
| 새 밀치기 | `resolve_pushes` 의 입력을 `[대상, 방향, 공격자]` 로 바꾸고 각 항목을 **충돌 1회**로 처리: 공격자 충돌력 + `ARRIVAL_BONUS` vs 대상 `_power` (고정도 보통 비교, 동점이면 대상 승). 이기면 대상 `_push(대상, 방향)` (사슬·강체 분기, 고정이면 `_crumble`), 결과 `bash_wins: [[공격자, 대상]]`. 이벤트 `bash {char: 공격자, other: 대상, from, to, win}`. 양쪽 충돌 횟수 1, 충돌 피해(암초 → 공격자 2) 기록. 공격자는 움직이지 않는다 (연출만 반쯤 들어갔다 돌아옴) |
| 밀치기 추가 피해 | `bash_wins` 마다 대상에게 피해 `BASH_WIN_BONUS = 1` — 지금 `push_crash` 2차 판정에 함께 넣어 적용 (`{attacker, target, damage: 1, kind: "object", push: false}`) |
| 기본 맵 · 테스트 | 기본 맵에 거대 게 배치 (`?crab=off` 로 뺌, `?crab=열,행,방향` 으로 위치·방향). 1부의 `GameTest.giant = false` 가 모든 `GiantPart` 를 빼므로 기존 테스트에 영향 없음. 게 테스트는 `_crab(main, center, facing)` 도우미 |

## 2부 코드 변경

| 파일 | 변경 | 내용 |
|---|---|---|
| `game/scripts/units/giant_part.gd` | 수정 | `giant_kind == "rigid"` 지원. 필드 `shape_rel`, `part_owner: GiantPart`, `facing` (core 만 의미). `static func create_crab(team) -> GiantPart` — 6노드 생성 (이름 `거대 게(갑피)`·`거대 게(갑피 뒤)`·`거대 게(왼 집게)`·`거대 게(오른 집게)`·`거대 게(왼 다리)`·`거대 게(오른 다리)`), 같은 부위 두 노드는 같은 `Equipment` 인스턴스 (`crab_shell`/`crab_claw`/`crab_legs`), core = 중심 갑피 노드, 역할 청소부, 기본 충돌력 8, 보안 0. `place_rigid(map, center, facing) -> bool` (모든 칸 맵 안·비었을 때만). `shape_cells(center, facing) -> Dictionary`, `fits(map, center, facing) -> bool` (모든 칸 맵 안). `parts()` 는 대표 노드만 (패널 목록용), `cells()` 는 모든 칸 노드. `refresh_state()` 재정의 — 생명체 충돌력 (위 설계), 같은 부위 다른 칸 노드도 `queue_redraw`. `is_incapacitated()` = core 의 갑피 장비 파괴 여부. core 의 `actions`/`can_use_action`/`usable_actions` = 모든 대표 노드 장비. `claw_cells()` (살아 있든 아니든 집게 칸 노드). `_draw()` 강체 분기 — 부위별 그림(갑피 = 두꺼운 등딱지 원, 집게 = 앞쪽 집게 모양, 다리 = 가는 다리 선 2~3개), 이웃 칸 노드 쪽으로 띠(1부 띠 재사용), 체력바는 부위 대표 노드 위에만 |
| `game/scripts/units/equipment.gd` | 수정 | CATALOG `"crab_shell": { "name": "갑피", "hp": 10, "damage_reduction": 2, "collision_bonus": 3, "desc": "충돌력 +3 · 갑피 피해 −2", "role": "common" }`, `"crab_claw": { "name": "집게", "hp": 6, "action": ["claw_slam", "집게 내려찍기", 1, 2, 4, false, "tile", 1, 2], "role": "sweeper" }`, `"crab_legs": { "name": "다리", "hp": 6, "action": "rigid_step", "role": "common" }`. `make()` 에 `"rigid_step"` → `RigidStepAction.new()` |
| `game/scripts/units/character.gd` | 수정 | `COLLISION_POWER["거대 게"] = 8`, `SECURITY["거대 게"] = 0` |
| `game/scripts/units/structure.gd` | 수정 | `STRUCTURES.reef.power` 0 → **9** (새 고정 규칙에서 실제로 비교됨). 호버·패널의 구조물 충돌력 표시가 있으면 9 로 보임 |
| `game/scripts/actions/rigid_step_action.gd` | 신규 | `class_name RigidStepAction extends MoveAction`. id `rigid_step`, 이름 `게걸음`, `charge_steps = STEP_CHARGE (3)`, `max_range = STEP_RANGE (3)`, `preview = "rigid"`. `targets(map, core) -> Array` = 거리 0~3 중심 × 방향 6 중 `fits` 이고 (지금 중심, 지금 방향) 아닌 `[중심, 방향]`. `get_target_tiles()` = 그 중심들(중복 제거, AI·테스트용). `execute(map, core, target)` — `Order.facing` 은 TurnManager 가 넘김: `execute_rigid(map, core, center, facing)` 이 모든 칸 노드를 `shape_cells` 목표로 동시에 트윈 (`STEP_SEC 0.5`, `allow_stack = true`), 끝나면 core.facing 갱신 |
| `game/scripts/turn/order.gd` | 수정 | `var facing := -1` (게걸음 도착 방향). `describe()` 게걸음이면 `게걸음 → (열, 행) · 방향` |
| `game/scripts/turn/collision_resolver.gd` | 수정 | ① effects `rigid`/`entry_dir`/`fixed_hp` 읽기, `FIXED_POWER` 폐지 (새 고정 규칙), `_rigid_pushed: Dictionary` (연쇄마다 비움 — `_resolve_tile` 시작과 `resolve_pushes` 각 항목 시작에서). ② `_hit`: 강체 키는 제거 판정 false (1부 사슬과 같은 줄). ③ `_resolve_tile`: 같은 생명체 칸끼리는 겹치지 않으므로 그대로. 진 쪽이 고정이면 `_push` 대신 `_crumble(고정, 주인)`. 주인 방향·진 쪽 방향 계산에 `entry_dir` 우선. ④ `_push(key, dir)`: 강체 키면 `_rigid_push(group, dir, _pos[key])`. ⑤ `_rigid_push(group, dir, vacate)`: 이미 이 연쇄에서 밀렸으면 → **버팀**: `vacate` 칸의 다른 오브젝트들을 `posmod(dir + 3, 6)` 방향으로 `_push` 하고 끝. 아니면 시도 방향 `[dir, 양옆 무작위 순]` 중 모든 칸이 맵 안인 첫 방향으로 모든 칸 노드를 동시에 이동 (`slide` 이벤트를 칸 노드마다, 같은 chain — 연출은 동시 재생), `_rigid_pushed[group] = true`, 도착 보너스 해제. 새 칸마다 다른 오브젝트가 있으면: 고정이면 충돌 1회 후 `_crumble(고정, 그 칸 강체 노드)`, 아니면 충돌 1회(`clash` 이벤트, 횟수·충돌 피해 기록) 후 그 오브젝트를 같은 방향으로 `_push` (강체는 두 번 밀리지 않으므로 언제나 상대가 밀림). 세 방향 모두 맵 밖 → 버팀 (위와 같음). ⑥ `_collide(key, y, …)`: 승패 조건을 `_base[key] > _power(y)` 하나로 (고정 특례 삭제). 이기면 들어가고 `rest` 밀림 → 강체면 ④, 고정이면 `_crumble(r, key)`. ⑦ `_crumble(fixed, winner)`: 고정 오브젝트 제거(`_remove` 와 같은 처리, 이벤트 `crumble`), `_crash_log` 에 남은 체력 피해 (winner 가 null 이면 기록 없음). `resolve_pushes` 의 '고정은 건너뜀' 삭제. ⑧ `resolve_pushes`: 항목 `[대상, 방향, 공격자]` 의 새 밀치기 (설계 표). 공격자가 없거나 제거됐으면 건너뜀. 반환에 `bash_wins` 추가 |
| `game/scripts/turn/collision_player.gd` | 수정 | `bash` 이벤트: 공격자를 대상 쪽으로 `BASH_LUNGE (0.45 칸)` 트윈 → 충돌 번쩍임 (지금 clash/bump 번쩍임 재사용, 지면 bump 색) → 원래 칸으로 복귀 (`BASH_SEC 0.3` 합). `crumble` 이벤트: 고정 오브젝트 제거 연출 (지금 구조물 제거 흐려짐 재사용) + `충돌!` 글자. 같은 chain 의 강체 칸 slide 는 동시에 재생 (한 생명체의 slide 묶음을 모아 한 번에 트윈) |
| `game/scripts/turn/attack_resolver.gd` | 수정 | `resolve(..., alias := {})`: 칸 노드 → 대표 키로 바꿔 판정, 공격마다 `hit_owners` 로 같은 대표 1회, `a.exclude` 의 노드(또는 그 대표)는 맞지 않음. `hits[].tile` 은 실제 맞은 칸 (피해 숫자 위치). 밀침 목록은 `[대상, 방향, 공격자]` (방향 = 공격자 칸 → 대상 칸, 대상이 여러 칸 부위면 공격자와 가장 가까운 그 부위 칸 기준) |
| `game/scripts/turn/attack_tracker.gd` | 수정 | `_in_range`: `attacker_cells`/`target_cells` 가 있으면 최소 거리. `_check` 의 '움직인 키' 판정에 칸 노드들 포함 |
| `game/scripts/turn/turn_manager.gd` | 수정 | ① `move_targets(orders)`: `fires_now()` 인 이동만, `RigidStepAction` 이면 `shape_cells(order.target, order.facing)` 의 모든 칸 노드를 목표로. ② `execute_phase`: 이동 실행 루프도 `fires_now()` 만 (`_run` 에서 RigidStep 이면 `execute_rigid(map, actor, target, facing)`), 충전 중인 게걸음은 install_carry 와 같은 방식으로 `AttackTracker` 에 `{attacker: core, kind: "tile", tile: 목표 중심, min: 0, max: 3}` 로 넣어 취소 검사 후 carry. ③ `object_effects(map)`: `rigid` (칸 노드 → core), `fixed_hp` (고정 → 남은 체력), `entry_dir` 는 `compute_collisions` 에서 이번 게걸음으로 만듦. ④ `compute_attacks`: gear 는 대표 노드만, `alias` 넘김, 강체 칸 충돌력은 대표 노드 판정 후 체력으로 생명체 단위 재계산. `crash_attacks` 대상도 별칭. ⑤ 밀치기 승리 추가 피해: `last_attack.push.bash_wins` → `push_crash` 2차 판정 입력에 합침. ⑥ `attack_orders`: 공격자가 강체 core 이고 집게 내려찍기면 `attacker_cells = core.claw_cells()`, `exclude = core.cells()`. 오브젝트 대상이 여러 칸 부위면 `target_cells`. ⑦ `predict_collisions`: 보안 0 강체의 게걸음(마지막 페이즈 것만) 모든 칸 포함 |
| `game/scripts/turn/enemy_ai.gd` | 수정 | `decide()`: 강체 core 만 결정 대상, `enemy_tiles` 에 모든 칸. `_rigid_order(map, core, players, enemy_tiles, blocked, taken, remaining)`: ① 내려찍기 (충전 2 가 남은 페이즈에 들어가고 집게가 살아 있음): 가장 가까운 집게 칸에서 거리 1~2 인 맵 안 칸 중, 범위 7칸에 아군 캐릭터(무력화·구조물 제외) 수 최대, 범위에 다른 적(자기 몸 제외)이 있으면 제외, 동률 → 범위 안 아군 HP 최소 → (행, 열). ② 게걸음 (충전 3 이 남은 페이즈에 들어가고 다리가 살아 있음): `targets()` 중 모양 칸이 enemy_tiles(자기 몸 제외)·구조물 칸·taken 과 겹치지 않는 것, 가장 가까운 아군 = 지금 core 칸에서 가장 가까운 아군, 점수 = 그 아군과 가장 가까운 집게 칸의 거리 최소 → 집게 사이 앞 칸(rel 0)과 그 아군의 거리 최소 → 중심 (행, 열) → 방향 인덱스. Order 에 `facing` 설정, taken 에 모양 칸 전부. ③ 대기 |
| `game/scripts/hex/hex_map.gd` | 수정 | `set_enemy_orders` 의 이동 항목이 `[from, to, cells]` (cells = 목표 모양 칸 목록) 이면 목표 칸들을 보라 점선 육각으로 (`_dashed_hexes` 재사용, `HexMesh`/멀티라인 하나) + 중심 화살표, 목표 앞 칸(rel 0) 방향으로 짧은 눈금 |
| `game/scripts/ui/order_view.gd` | 수정 | 게걸음 계획 → 위 cells 형식. 내려찍기 계획 → 범위 7칸 (소이탄 표시와 같은 경로). `tile_info()` 강체 칸: `타일 (열, 행) · 거대 게 — 집게 (적) · 집게 6/6 · 충돌력 11`, 갑피 칸이면 끝에 `· 피해 −2`, 예정 줄은 core 칸에만 |
| `game/scripts/ui/status_panel.gd` | 수정 | 강체면 `parts()` (대표 노드) 순으로 `갑피 10/10`, `집게 6/6`, `다리 6/6` (1부 부위 목록 재사용) |
| `game/scripts/main.gd` | 수정 | ① `_ready()`: 장어 배치 옆에 `?crab=off` 가 아니면 `GiantPart.create_crab(ENEMY).place_rigid(map, CRAB_START (10,1 offset→axial), 왼쪽 방향)` (`?crab=c,r,d` → `parse_crab()`). ② 강체 칸 클릭 → core 선택 (1부 `giant_head()` 경로 그대로). ③ 충전 표지 `충전 k/3` 은 core 칸 |
| `game/scripts/debug/web_debug.gd` | 수정 | `arrange` 에 `"거대 게": [열, 행, 방향]` (core 기준 전체 재배치) 또는 null |
| `game/tests/game_test.gd` | 수정 | 도우미 `_crab(main, center: Vector2i, facing: int) -> GiantPart` |
| `tools/perf_web.js` | 수정 | 구간 `게걸음` — `?crab=6,4,3` 배치에서 3페이즈 넘겨 착지하는 명령 실행 1회 측정 |

### 2부 상태 흐름

```
페이즈 s 명령 단계: 게 core 가 게걸음 계획 (목표 중심·방향, 충전 1/3) → 보라 점선 모양 + 화살표
페이즈 s, s+1 수행: 게는 움직이지 않음. 밀리면 목표 중심 거리 재계산 (>3 이면 취소)
페이즈 s+2 수행 1단계: 6칸 모두 목표로 '도착' (+2, 진입 방향 = 옛 중심 → 새 중심)
  2단계 겹침 해소: 게가 이기면 상대 밀림 / 지면 모양 전체 1칸 (한 연쇄 1회, 이후 버팀) / 암초(9)와는 보통 비교 → 게가 이기면 암초 제거 + 그 칸 부위가 남은 체력 피해
공격 단계: 내려찍기 7칸 → 부위당 1회, 자기 몸 제외
밀침 단계 (새 밀치기): 공격자 충돌력+2 vs 대상 → 이기면 밀고 bash_wins → 2차 판정에서 +1 피해
```

### 2부 수치 (상수로 둘 것)

| 이름 | 값 | 위치 |
|---|---|---|
| 부위 체력 | 갑피 10, 집게 6, 다리 6 | `Equipment.CATALOG.crab_*` |
| 갑피 효과 | 충돌력 +3, 피해 −2 | `crab_shell` |
| 기본 충돌력 · 보안 | 8 · 0 (갑피 +3 → 11) | `Character.COLLISION_POWER/SECURITY["거대 게"]` |
| 암초 충돌력 | 9 | `Structure.STRUCTURES.reef.power` |
| 게걸음 | 충전 3, 거리 0~3 | `RigidStepAction.STEP_CHARGE / STEP_RANGE` |
| 집게 내려찍기 | 거리 1~2 (가장 가까운 집게 칸), 범위 1, 충전 2, 피해 4 | `crab_claw.action` |
| 밀치기 승리 추가 피해 | 1 | `TurnManager.BASH_WIN_BONUS` |
| 시작 배치 | 중심 (10, 1), 왼쪽 | `Main.CRAB_START` |
| 연출 | 게걸음 0.5초, 밀치기 들어감 0.45칸 · 0.3초 | `RigidStepAction.STEP_SEC`, `CollisionPlayer.BASH_LUNGE / BASH_SEC` |

## 2부 기획서 변경

### 주 문서: `design/systems/giant.md` (1부에서 만든 문서에 추가)

- 머리 관련 코드 줄에 `actions/rigid_step_action.gd` 추가. 머리말 '구현된 유형'을 `사슬형, 강체형` 으로.
- **규칙**: `## 사슬형` 절 뒤에 `## 강체형` 절 — idea.md 의 `강체형 공통 규칙` 표, `첫 강체형: 거대 게` (그림 블록·수치 표·행동 표·적 AI 표) 를 그대로 옮기고, 끝에 한 줄:
  ```
  - 구현: 칸마다 `GiantPart` 노드(`giant_kind = "rigid"`), 여러 칸 부위는 같은 장비 인스턴스 공유. 충돌은 `CollisionResolver` effects 의 `rigid`·`entry_dir`. 테스트 배치 `?crab=열,행,방향`, 끄기 `?crab=off`.
  ```
- **조작 / UI**: idea.md `강체형 조작 / UI` 표 (새 밀치기 연출 줄 제외 — combat.md 로).
- **미결 사항**: idea 열린 질문의 `거대 게 수치`, `다른 강체형` 두 줄.
- **변경 이력**: `| 날짜 | R-NNN | 강체형 (I-017 2부): 모양 불변 6칸 거대 게, 게걸음(충전 3·거리 0~3·도착 방향), 모양 전체 밀림·버팀, 새 고정 규칙(암초 9, 지면 제거·승자 피해), 새 밀치기, 갑피(충돌력 +3·피해 −2·핵심), 집게 내려찍기, 게 AI |`

### 다른 문서 (틀리게 되는 줄만)

| 문서 | 바꿀 줄 (현재) | 바꿀 내용 |
|---|---|---|
| `design/systems/combat.md` 장비 목록 `shield` 행 | `\| 1 \| 1 \| 대상을 1칸 밀침 (방향 = 공격 단계의 공격자 현재 칸 → 대상 현재 칸) \|` | 추가 칸을 `대상 칸에 들어가 충돌 1회 → 원래 칸으로 복귀. 공격자 충돌력 +2 vs 대상 (동점 대상 승). 이기면 대상 1칸 밀림(고정이면 제거) + 피해 +1 (합 2), 지면 피해 1 만 (방향 = 공격자 현재 칸 → 대상 현재 칸)` |
| `design/systems/combat.md` 처리 순서 '밀침' 설명 줄 | 밀침 = 대상을 밀림 절차로 1칸 | `밀침 = 새 밀치기 충돌 (이긴 것만 밀림 절차, 이긴 밀치기의 추가 피해는 밀침 뒤 충돌 피해와 함께 판정)` |
| `design/systems/combat.md` 장비 목록 (적 전용 표) | (없음) | `crab_shell` 갑피 10 · 지속 충돌력 +3·갑피 피해 −2, `crab_claw` 집게 6 · 집게 내려찍기 (타일·범위 1, 가장 가까운 집게 칸에서 1~2, 피해 4, 충전 2), `crab_legs` 다리 6 · 게걸음 — [거대 생명체](giant.md) 세 행 |
| `design/systems/collision.md` 밀림 절차 절 첫머리 (1부에서 넣은 거대 생명체 줄) | `- 거대 생명체 부위는 사슬 규칙 …` | 뒤에 이어서 `강체형은 모양 전체가 같은 방향으로 1칸 밀린다(한 연쇄 1회, 이후 버팀 — 상대가 대신 밀림) ([거대 생명체](giant.md)).` |
| `design/systems/collision.md` 용어 '충돌 1회' 줄 | `… **고정** 오브젝트(암초)는 언제나 이기고 밀리지 않으며 …` | `… **고정** 오브젝트(암초)는 충돌력을 보통처럼 비교하고(암초 9), 이기면 그 자리, **져서 밀려나야 하면 밀리지 않고 제거**되며 이긴 쪽이 그 남은 체력만큼 피해(이 충돌의 보통 충돌 피해 없음) …` |
| `design/systems/collision.md` 기본 충돌력 표 | (없음) | `\| 암초 (고정) \| 9 \|` 한 행 |
| `design/systems/objects.md` 지속 효과 '고정' 설명 | `밀리지 않음` / `누구와 부딪혀도 이김` 류 | `충돌력은 보통 비교. 이기면 그 자리, 져서 밀려나야 하면 밀리지 않고 **제거** — 이긴 쪽이 남은 체력만큼 피해 (그 충돌의 보통 충돌 피해 없음). 충돌 횟수로 제거되지 않음` |
| `design/systems/objects.md` 암초 행 | `고정 + 충돌 피해 2` | `충돌력 9 · 고정 + 충돌 피해 2 · 풍화` (지금 캐릭터는 못 부숨, 거대 게만 부숨) |
| `design/systems/turn.md` 충전 행동 표 '효과 시점' 줄 | `… 페이즈 s+N−1 수행 단계의 공격(수리) 처리에서 **효과** …` | `… 공격(수리) 처리에서 **효과** (충전 이동 — 게걸음·요격기 설치 — 은 그 페이즈의 이동 처리에서) …` |
| `design/systems/enemy_ai.md` 역할별 규칙 표 | (없음) | `\| 거대 게 (강체) \| ① 범위에 아군이 가장 많이 드는 칸에 집게 내려찍기 ② 집게가 가장 가까운 아군에 다가가는 게걸음 (중심·방향) ③ 대기 ([거대 생명체](giant.md)) \|` |
| `design/systems/security.md` 보안 기본값 줄 | (1부에서 장어까지 추가된 줄) | 끝에 `, 거대 게 0` |
| `design/systems/character.md` 캐릭터 목록 | (없음) | `\| 거대 게 \| 적 \| 중심 (10, 1), 왼쪽을 봄 (6칸) — [거대 생명체](giant.md) \|` |
| `design/systems/roles.md` 캐릭터 표 | (없음) | `\| 거대 게 \| 적 \| 청소부 \| 갑피, 집게(내려찍기), 다리(게걸음) \| 22 \| 8 → 11 \|` |
| `design/systems/debug_tools.md` 주소 파라미터 표 | (없음) | `?crab=열,행,방향`, `?crab=off` 두 행 |
| `design/GDD.md` 조작표 | (없음) | `?crab=…` 한 행 (테스트용). 시스템 목록 '거대 생명체' 행의 관련 요청에 R-NNN 추가 |

## 2부 테스트

`game/tests/test_giant_rigid.gd` (`extends GameTest`, 기본 `giant = false` 후 `_crab()` 로 배치) + `test_collision.gd` 순수 계산 + 기존 밀치기 테스트 수정

| 테스트 이름 | 확인 내용 |
|---|---|
| `test_crab_start_layout` | `giant = true` 기본 맵: 6칸이 (10,1)/(11,1)/(10,0)/(10,2)/(11,0)/(11,2) (offset), 앞 칸 (9,1) 빔, 충돌력 11, 부위 체력 10/6/6, 보안 0 |
| `test_rigid_step_targets` | `targets()` 가 거리 0~3 × 6방향 중 모양 전체가 맵 안인 것만, 지금 (중심, 방향) 제외 |
| `test_rigid_step_charge_and_land` | 게걸음 명령 → 페이즈 1·2 제자리, 페이즈 3 에 6칸이 `shape_cells(목표, 방향)` |
| `test_rigid_rotate_in_place` | 거리 0 + 방향 +1 → 중심 그대로, 다른 칸이 돌아감 |
| `test_rigid_wins_arrival` | 착지 칸에 사수 → 사수가 진입 방향으로 밀림, 게 모양 그대로 |
| `test_rigid_loses_whole_body_pushed` | (순수, test_collision) 강체 키 6개 + 착지 칸에 더 센 키 → 6칸 모두 진입 반대 방향 1칸, 한 연쇄 1회 (두 번째 막힘은 상대가 밀림) |
| `test_rigid_crumbles_reef` | 착지 칸에 암초(몸체 3 으로 깎아 둠) → 암초 제거, 그 칸 부위가 3 피해 (갑피 칸이면 −2 → 1), 보통 충돌 피해 2 없음, 게 안 밀림. 몸 아래 암초 융기(`force_reef_event`)도 같음. 갑피 파괴된 게(8) 몸 아래 융기 → 게가 모양 전체로 밀림 |
| `test_fixed_rule_unchanged_for_units` | (순수) 고정 키 충돌력 9: 도착 9 인 키와 겹침 → 고정 승(동점 원래 쪽), 도착 8 → 고정 승. 충돌력 10 인 도착 키 → 고정 제거 + crash 로그에 남은 체력, 보통 충돌 피해 기록 없음 |
| `test_claw_slam_once_per_part` | (게임) 내려찍기 범위에 아군 2명 + 게 자기 몸 칸 → 아군 각 4, 게는 무피해. (순수 `AttackResolver`) 범위 공격이 별칭이 같은 두 칸에 걸림 → 대표 키 1회만 피해 |
| `test_shell_reduction_and_core` | 갑피 칸 사격(3) → 1, 다리 칸 사격 → 3. 갑피 0 → 6칸 모두 무력화, 승패에서 빠짐, 충돌력 8 |
| `test_crab_range_nearest_cell` | 사수 사격(2~3) 이 게의 어느 칸이든 2~3 이면 사거리 안 (대상 부위의 가장 가까운 칸) |
| `test_bash_win_and_lose` | 돌격수(6+2) 가 갑각수(7) 밀치기 → 밀림 + 피해 2. 돌격수가 게 칸 밀치기 → 게 안 밀림, 피해 1 (다리 칸이면 1, 갑피 칸이면 최소 1). 공격자 칸 그대로 |
| `test_bash_reef` | 암초 밀치기 (돌격수 8 < 9) → 암초 그대로, 암초 피해 1, 공격자 충돌 피해 2. (순수) 공격자 충돌력 8 이상(+2 → 10) 이면 암초 제거 + 공격자가 남은 체력 피해 |
| `test_bash_pushes_rigid_when_stronger` | (순수) 공격자 충돌력이 강체보다 크면 강체 모양 전체 1칸 |
| `test_crab_ai_slam_then_step` | 아군이 집게 2칸 안 → 내려찍기 계획(범위 아군 최다). 아무도 없으면 게걸음 계획(`facing` 설정, 모양이 다른 적과 안 겹침) |

깨질 것으로 예상되는 기존 테스트 (새 밀치기 때문):
- `test_combat.gd` 의 `resolve_pushes` 순수 호출 2곳 (220~229 줄 근처) — 항목에 공격자를 넣는 형식으로 고치고, 기대 결과는 공격자 충돌력 비교에 맞춘다.
- `test_objects.gd` `test_shield_bash_into_reef_and_on_reef` 류 — 암초 밀치기는 이제 충돌 1회(공격자에게 충돌 피해 2)라 기대값 갱신.
- `test_combat.gd test_shield_bash_pushes_one_tile`, `test_durability.gd`·`test_repair.gd` 의 밀치기 사례는 돌격수(8)가 이기는 경우라 그대로일 것 — 실패하면 이 규칙 기준으로 기대값만 고친다.

## 2부 웹 검증 시나리오

`VERIFY_QUERY='?seed=1&env=off&eel=off&crab=6,4,3' node tools/verify_web.js <scratchpad>/shots steps.json`
(중심 (6,4), 방향 3 = 왼쪽 가정 — 1부처럼 `HexGrid.DIRECTIONS` 실제 인덱스로 맞춘다)

```json
[
  {"waitIdle": true, "shot": "crab_start"},
  {"move": {"unit": "거대 게(왼 집게)"}, "shot": "crab_hover"},
  {"click": {"button": "명령 실행"}},
  {"waitIdle": true, "shot": "crab_step_plan"},
  {"click": {"button": "명령 실행"}},
  {"waitIdle": true},
  {"click": {"button": "명령 실행"}, "clip": "crab_land", "ms": 2000},
  {"waitIdle": true, "state": "after_land", "shot": "crab_after_land"},
  {"click": {"unit": "돌격수"}},
  {"click": {"button": "방패 밀치기"}},
  {"click": {"unit": "바위 갑각수"}},
  {"click": {"button": "명령 실행"}, "clip": "bash_win", "ms": 1500},
  {"waitIdle": true, "state": "after_bash"}
]
```

- `crab_step_plan`: 보라 점선 6칸 모양 + 화살표 + 앞 방향 눈금, core 위 `충전 1/3`.
- `crab_land` 클립: 6칸이 함께 미끄러지며 돌아가는지, 착지 칸 상대가 밀리는지.
- 밀치기 단계는 돌격수가 갑각수와 이웃이 아니면 `arrange` 로 이웃하게 둔다. `bash_win` 클립: 들어갔다 돌아오는 연출, 갑각수 1칸 밀림, 피해 숫자 1 + 1.
- 콘솔 에러 없음.

성능: 새 연출 → `perf_web.js` 1회 (새 구간 `게걸음`), 문제없으면 `--save`.

## 2부 작업 순서

1. 새 밀치기: `CollisionResolver.resolve_pushes` (bash), `AttackResolver` 밀침 항목에 공격자, `TurnManager` 추가 피해, `CollisionPlayer` bash 연출 → 기존 밀치기 테스트 고치고 새 테스트 (강체 없이 먼저 완성).
2. `CollisionResolver` 새 고정 규칙 (`FIXED_POWER` 폐지, `_crumble`, 암초 9) → 기존 테스트 전체가 그대로 통과하는지 먼저 확인. 이어서 강체 (`rigid`·`entry_dir`, `_rigid_push`, 버팀) → 순수 테스트로 굳힌다 (가장 위험).
3. `AttackResolver` 별칭·exclude, `AttackTracker` 여러 칸 거리 → 순수 테스트.
4. `equipment.gd`·`character.gd`, `giant_part.gd` 강체 (생성·배치·모양·생명체 충돌력·무력화·행동 모음), `rigid_step_action.gd`, `order.gd`.
5. `turn_manager.gd` (fires_now 이동, carry, effects, 별칭, 강체 충돌력) → 착지·회전·밀림·암초·갑피 테스트.
6. `enemy_ai.gd` → AI 테스트.
7. 그리기·`hex_map`·`order_view`·`status_panel`·`main`·`web_debug` → 전체 `tools/run_tests.sh`.
8. 기획서 → 빌드 → verify_web → perf_web.

## 2부 위험 · 주의

- **이동 명령의 충전**: 지금 `move_targets()`·이동 실행 루프는 모든 MoveAction 을 바로 실행한다. `fires_now()` 필터를 빠뜨리면 게걸음이 페이즈 1 에 바로 움직인다. 도약·이동(충전 1)은 언제나 fires_now 라 영향 없음.
- **강체 slide 순서**: `AttackTracker` 는 slide 마다 사거리를 잰다. 모양 전체 이동의 slide 는 같은 순간이므로, 모든 칸 이동을 기록한 **뒤에** 검사가 한 번 돌도록 (이벤트를 묶음 `rigid_slide {chars, from, to}` 하나로 내고 tracker·player 가 함께 처리하는 방식도 가능 — 구현 세션이 택일, 계획 대비 변경에 기록).
- **버팀 재귀**: 버팀으로 상대를 밀 때 그 상대가 다시 게 칸으로 밀려 들어오는 경우 → 게는 이미 밀렸으므로 또 버팀 → 상대가 다시 밀림. 상대 쪽 `_push` 는 지금처럼 충돌 5회 제거로 끝나므로 무한 반복은 없지만, 테스트에서 연쇄 길이를 확인한다.
- **같은 장비 인스턴스 공유**: `AttackResolver.gear_of`·`compute_attacks` 가 칸 노드마다 장비를 넣으면 같은 부위가 두 번 깎인다 → 대표 노드만 넣는다. `AttackPlayer` 가 판정 결과를 노드에 쓸 때도 대표 노드만.
- **충돌력 갱신 시점**: 밀침 단계 충돌력은 판정 후 체력 기준 (지금 규칙). 갑피가 공격 단계에 부서지면 같은 페이즈 밀침에서 게 충돌력 8.
- 무력화된 게의 칸은 기본 충돌력 8 로 장애물 (1부 무력화 규칙). 무력화 상태에서도 강체 밀림 규칙은 유지.
- **새 고정 규칙의 회귀**: `FIXED_POWER` 를 쓰던 모든 곳(`_power`, `_collide`, `resolve_pushes` 건너뛰기, `_hit`)을 바꾼다. 지금 캐릭터 최대(갑각수 도착 9)는 암초와 동점이라 결과가 같아야 한다 — 기존 암초 테스트(`test_objects.gd`, `test_environment.gd`)가 그대로 통과해야 정상. 충돌 피해 기록을 승패 뒤로 옮길 때 기존 '충돌 1회마다 2' 결과가 바뀌지 않게.

## 2부 열린 질문

- 없음 (수치·난이도는 idea.md 의 열린 질문 — 플레이 후)

## 2부 계획 대비 변경 (구현 세션이 채움)

- **강체 slide 묶음**: 모양 전체 이동의 slide 이벤트에 `batch` (생명체 id) 를 붙여, `AttackTracker` 는 묶음 마지막 칸까지 옮긴 뒤 한 번 검사하고 `CollisionPlayer` 는 한 번에 트윈 (위험·주의의 택일).
- **중심 표시**: `shape_rel` 의 중심 값은 −1 대신 `GiantPart.CENTER (99)` — −1 이 '시계 60°' 칸과 겹치기 때문.
- **새 칸의 고정 오브젝트**: 강체가 밀려 들어간 칸의 고정은 비교 없이 제거 (버팀 = 상대가 진 것). 버팀 칸의 고정도 제거.
- **제자리 겹침에서 진 강체**: 밀림 방향 = 그 칸 → 몸 중심 쪽 (그 칸이 비도록).
- **crumble 피해**: 원인(고정)이 이미 사라졌으므로 `crash_attacks` 가 피해자 자신을 공격자 자리에 둠.
- **게 AI**: 게걸음 대상 아군은 '지금 중심에서 가장 가까운 아군 → (행, 열)'.
- **perf**: 기존 구간 로드에 `crab=off` 추가 (기준값 비교 유지), 새 구간 `게걸음` 은 `?seed=1&env=off&eel=off&crab=8,6,3` 에서 충전 2페이즈를 넘긴 뒤 착지 페이즈 측정.
