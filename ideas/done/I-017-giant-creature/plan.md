# I-017 구현 계획 — 거대 생명체: 공통 규칙 + 사슬형

> 구현 세션은 **이 문서만 보고** 구현한다. 기획 의도·결정 이유는 같은 폴더의 [idea.md](idea.md).
> 이 문서로 판단할 수 없는 것이 생길 때만 idea.md 나 기획서를 연다.

- 기준 커밋: `edafdf0` (계획 작성 시점의 main — I-013~I-016 구현 완료 상태)
- 선행 조건: 없음 (I-013 오브젝트 틀은 이미 구현됨)
- 예상 규모: 대 (코드 약 14파일, 기획서 6개)
- 범위: idea.md 의 **공통 규칙 + 사슬형**만. 강체형은 idea.md 에 개요만 있다 — 상세 기획이 끝나면 이 문서에 절을 추가하거나 새 계획으로 구현한다. 그때 다시 쓸 수 있도록 공통 부분(핵심 부위 조회, 생명체 단위 승패·무력화·표식, 자기 몸끼리 충돌 없음)은 유형과 무관한 이름으로 만든다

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

## 계획 대비 변경 (구현 세션이 done 으로 옮길 때 채움)

- **생성 함수**: `GiantPart.create_eel()` 은 일반화한 `create_chain(kind, team)` (종류 표 `GiantPart.KINDS`) 를 부른다. 시작 배치 상수 `EEL_START`·`EEL_FACING` 은 `Main` 대신 `GiantPart` 에 (Main 에 class_name 이 없어 테스트·main 이 함께 쓰기 쉬움). 기본 배치 켜기/끄기는 `GiantPart.spawn_default` (GameTest 의 `giant` 가 설정).
- **사슬 규칙 구현**: `_chain_push` 의 후보 칸 시도는 기존 `_try_step` 을 그대로 써서 (같은 생명체 부위는 `_others_at` 에서 빠짐) 빈 칸·충돌·충돌로 빈 칸을 한 함수로 처리. '그 칸을 비켜야 하는지'는 칸에 다른 키가 남아 있는지로 판단. 양보 방향은 앞 부위가 들어온 방향 (`_after_move` 가 slide 기록 뒤 호출). 재귀 한도 `CHAIN_DEPTH_LIMIT` 40.
- **무력화된 생명체의 몸통·꼬리**: 계획에는 없던 처리 — 머리가 무력화되면 `compute_attacks` 가 몸통·꼬리를 피해 대상에서 뺀다 (idea 의 '무력화 = 맞지 않음' 과 맞춤).
- **정보 패널 부위 줄**: `머리 — 물기 6/6`, `몸통 (지속) 5/5` 처럼 기존 장비 줄 형식을 재사용 (계획의 `머리 6/6` 보다 길다).
- **perf**: 기존 구간은 `?env=off&eel=off` 로 비교 유지, 새 구간 `장어 헤엄` 은 `?seed=1&env=off`. 장어가 있는 화면은 그리기 호출 +33 정도 (부위 3노드 + 이름표·예고 표지).
- **디버그**: 주소 파라미터 표는 debug_tools.md 대신 기존 위치인 GDD.md 조작표에 (`arrange` 의 생명체 이름 지원은 debug_tools.md).
