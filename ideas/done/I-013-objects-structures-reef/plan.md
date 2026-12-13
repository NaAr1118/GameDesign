# I-013 구현 계획 — 오브젝트 · 구조물 · 암초

> 구현 세션은 **이 문서만 보고** 구현한다. 기획 의도·결정 이유는 같은 폴더의 [idea.md](idea.md).
> 이 문서로 판단할 수 없는 것이 생길 때만 idea.md 나 기획서를 연다.

- 기준 커밋: `6e2f3be` (계획 작성 시점의 main)
- 선행 조건: 없음. **I-016 → I-014 → I-015 가 이 계획 위에 올라간다** (권장 구현 순서 I-013 → I-016 → I-014 → I-015)
- 예상 규모: 대 (코드 약 14파일, 기획서 6개)

## 시작 전 확인 (구현 세션이 맨 먼저)

```bash
git diff --stat 6e2f3be..HEAD -- game/scripts/units game/scripts/turn game/scripts/hex/hex_map.gd \
  game/scripts/actions/attack_action.gd game/scripts/main.gd game/scripts/ui game/scripts/debug/web_debug.gd \
  design/systems/collision.md design/systems/combat.md design/systems/character.md design/systems/enemy_ai.md \
  design/systems/selection.md design/GDD.md
```

- 출력이 없으면 → 이 계획대로 진행.
- 바뀐 파일이 있으면 → 그 파일의 해당 부분만 다시 읽고, 계획과 어긋나는 곳을 고쳐서 진행.
  게임 규칙이 달라지는 어긋남이면 사용자에게 질문.

## 완료 기준

- [x] `?reef=5,4` 로 시작하면 (5, 4) 에 암초가 있고, 호버·패널에 몸체 5/5, 고정, 충돌 피해 2 가 나온다
- [x] 캐릭터가 암초 칸으로 이동하면 밀려나고 피해 2 를 받는다. 암초는 움직이지 않는다 (테스트)
- [x] 밀림 연쇄 중 암초와 두 번 부딪히면 피해 2 를 두 번 받는다 (테스트)
- [x] 방패 밀치기로 캐릭터를 암초 쪽으로 밀면 그 캐릭터가 피해 2 를 받는다 (테스트)
- [x] 공격으로 암초 몸체가 0 이 되면 암초가 제거된다 (테스트)
- [x] 공격하지 않으면 페이즈 종료마다 몸체 −1, 5페이즈 뒤 사라진다 (테스트)
- [x] 무력화된 캐릭터는 암초 충돌 피해를 받지 않는다 (테스트)
- [x] 적 AI 는 암초를 공격하거나 목적지로 고르지 않는다 (테스트)
- [x] verify_web 시나리오로 암초 배치·충돌·파괴 확인, 콘솔 에러 없음

## 설계 결정 (구현 방식)

idea.md 는 '공통 바탕' 방식을 구현 세션에 맡겼다. 이 계획은 **변경이 가장 적은 방식**으로 정한다.

| 항목 | 결정 |
|---|---|
| 클래스 | `class_name Structure extends Character` (새 파일). 칸 점유·충돌력·장비(=부위)·피해·체력바를 그대로 물려받는다. 오브젝트 = `Character` 노드 전체, 캐릭터 = `not is_structure()` |
| 부위 | `Equipment` 를 그대로 부위로 쓴다. 지속 효과 필드 `fixed`, `crash_damage`, `weathering` 추가 |
| 소속 | `Character.Team` 에 `NEUTRAL` 추가 (암초) |
| 맵 목록 | `HexMap.get_characters()` 는 **캐릭터만** (구조물 제외) — 승패·적 AI·탐지·수리·무력화 카운트가 자동으로 구조물을 무시. 새 `get_objects()` (전부), `get_structures()` |
| 칸 조회 | `get_character_at(hex)` 는 지금처럼 그 칸의 오브젝트(구조물 포함)를 돌려준다 (클릭·호버·오브젝트 지정 공격 대상에 구조물이 들어가야 함) |
| 고정 | 충돌 계산에서 충돌력 `CollisionResolver.FIXED_POWER` (1000) 로 넣고, 고정 키는 충돌 횟수로 제거되지 않음 |
| 충돌 피해 | `CollisionResolver` 가 충돌 1회마다 `crash` 목록에 `{ target, source, tile, amount }` 를 쌓는다. 피해는 공격 피해와 **같은 판정**(`AttackResolver.resolve` 의 새 인자 `crashes`)에서 공격보다 먼저 적용 |
| 구조물 제거 | 모든 부위 파괴 → 무력화 대신 즉시 제거 (`TurnManager._remove_broken_structures`) |

## 코드 변경

| 파일 | 변경 | 내용 |
|---|---|---|
| `game/scripts/units/character.gd` | 수정 | `Team.NEUTRAL` + `TEAM_COLORS` 에 중립 색. `is_structure() -> bool` (false). `is_fixed()` (살아 있는 부위 중 `fixed`), `crash_damage()` (살아 있는 부위의 `crash_damage` 합). `team_name()` 에 중립 `중립` |
| `game/scripts/units/structure.gd` | 신규 | `class_name Structure extends Character`. `is_structure()` → true. `static func create_reef() -> Structure` (이름 `암초`, 팀 NEUTRAL, 부위 `["reef_body"]`, 보안 0, 역할 없음 — 역할 점 그리지 않음). `refresh_state()` 재정의: 무력화 카운트(`incap_left`) 쓰지 않음. `_draw()` 재정의: 어두운 회갈색 각진 다각형(육각 안, 반지름 ≈ 20) + 체력바(캐릭터와 같은 함수). 링·의도·충전 표지 없음. `parts_text()` → `몸체 4/5` (부위 목록), `effects_text()` → `고정 · 충돌 피해 2 · 풍화` |
| `game/scripts/units/equipment.gd` | 수정 | 필드 `fixed: bool`, `crash_damage: int`, `weathering: int` (지속 부위). CATALOG `"reef_body": { "name": "몸체", "hp": 5, "fixed": true, "crash_damage": 2, "weathering": 1, "desc": "고정 · 충돌 피해 2 · 풍화", "role": "common" }`. `make()` 의 PASSIVE 분기에서 세 필드를 읽음 |
| `game/scripts/hex/hex_map.gd` | 수정 | `get_characters()` 에서 `is_structure()` 제외. `get_objects()`, `get_structures()` 추가 |
| `game/scripts/turn/collision_resolver.gd` | 수정 | 상수 `FIXED_POWER := 1000`. `resolve()` / `resolve_pushes()` 에 선택 인자 `crash: Dictionary = {}` (고정 키 → 충돌 피해량, 고정 오브젝트만 들어감). `_hit(key)`: 고정 키는 횟수만 세고 제거 판정 false. **충돌 피해 기록**: ① `_resolve_tile` 의 overlap 그룹에 고정 키가 있으면 그룹의 다른 키마다 1회, ② `_collide(key, y, …)` 에서 y 가 고정이면 key 에 1회 (bump). 기록 = `_crashes.append({ "target": key, "source": fixed, "tile": 충돌 칸, "amount": n })`, overlap/bump 이벤트에도 `"crash": n` 표시. `_result()` 에 `"crash": _crashes` |
| `game/scripts/turn/attack_resolver.gd` | 수정 | `resolve(..., repairs := [], crashes := [])`: 공격 적용 **전에** crashes 를 순서대로 적용 — 대상이 positions 에 없거나 무력화(살아 있는 부위 없음)면 건너뜀, 피해 = max(최소, amount − 감소) (가죽 −1), `_distribute`. hits 에 `{ attacker: source, tile: 대상 칸, target, amount, broken }` 로 넣음 (AttackPlayer 가 그대로 `-2` 를 띄움). touched·disabled 판정 공통 |
| `game/scripts/turn/turn_manager.gd` | 수정 | ① `compute_collisions`, `predict_collisions`, `execute_phase` 의 `start`, `compute_attacks`, `_check_result`, `_cancel_broken_charges`/`_carry_over` 의 오브젝트 대상 존재 검사 → `map.get_objects()`. power 는 고정이면 `FIXED_POWER`, crash 딕셔너리는 `ch.crash_damage() > 0 and ch.is_fixed()` 인 오브젝트. ② 공격 판정 조건을 `live`/`live_repairs`/**충돌 crash** 중 하나라도 있으면으로 넓히고 `compute_attacks(…, crashes)` 로 전달. ③ 밀침 연출 뒤 `push.crash` 가 있으면 `AttackResolver.resolve(positions, [], gear, rng.randi(), MIN, [], push.crash)` → `AttackPlayer.play` → 승부 판정. ④ 피해 적용 직후마다 `_remove_broken_structures(map)`. ⑤ **페이즈 종료 맨 앞** `_weather(map)` (아래 상태 흐름). ⑥ 승부 판정 `judge(map.get_characters())` 는 그대로 (구조물 제외됨) |
| `game/scripts/turn/attack_player.gd` | 수정 | `play()` 에서 `result.gear` 적용 대상이 구조물이어도 그대로 (`set_durability`). 변경 거의 없음 — 회색 무력화 표시는 Structure.refresh_state 가 하지 않음 |
| `game/scripts/actions/attack_action.gd` | 수정 | `get_target_tiles()` 오브젝트 지정형: 구조물도 포함 (`ch.is_incapacitated()` 검사는 캐릭터에만). 구조물은 모든 부위가 파괴되면 이미 제거되어 있음 |
| `game/scripts/turn/enemy_ai.gd` | 수정 | `decide()`: `blocked` = `map.get_structures()` 의 칸. `_move_order`·`_step_toward`·`_leap_order` 후보에서 blocked 칸 제외 (enemy_tiles 처럼). 공격 대상은 `players` 그대로 (구조물 없음). 범위 공격의 '자신·다른 적' 회피는 그대로 |
| `game/scripts/ui/order_view.gd` | 수정 | `tile_info()`: 오브젝트가 구조물이면 `타일 (5, 4) · 암초 (구조물) · 몸체 4/5 · 고정 · 충돌 피해 2 · 풍화` (명령·예정·수리 줄 없음). 그 뒤 충돌 예상·적 공격 예정 줄은 그대로 |
| `game/scripts/ui/status_panel.gd` | 수정 | `show_character()`: 구조물이면 제목 `암초 (구조물)`, 목록 머리말 `부위`, 지속 효과 줄 `고정 · 충돌 피해 2 · 풍화`. 보안·역할 줄 없음 |
| `game/scripts/main.gd` | 수정 | ① `parse_reefs(search) -> Array[Vector2i]` (`[?&]reef=([\d,;]+)` → offset (열,행) 목록, 형식 오류 항목은 무시). `_ready()` 에서 START_UNITS 배치 뒤 `Structure.create_reef()` 를 그 칸에 `place_character` (캐릭터가 있는 칸·맵 밖은 무시). ② `select_character()`: 구조물이면 정보 패널(status_panel)만 열고 행동 패널·확대 없음 (`_set_side_panels` 는 왼쪽만, `_move_camera` 생략). `_can_command` 는 PLAYER 팀만이라 자동으로 거부. ③ `_refresh_panel` 의 `selected.team != PLAYER` 안내 `구조물에는 명령할 수 없습니다.` (구조물이면) |
| `game/scripts/debug/web_debug.gd` | 수정 | `state` 에 `"structures": [[열, 행, 체력], …]` ((행, 열) 순) 추가 → verify 의 `expect` 로 확인. `arrange` 는 캐릭터만 그대로 |
| `game/tests/game_test.gd` | 수정 | 도우미 `_reef(main, col, row) -> Structure` (그 칸에 암초 배치) |

### 상태 흐름 / 데이터 변화

```
수행 단계: 이동 → 충돌 해소(crash 기록) → [탐지] → 공격 판정: crash 피해 먼저 → 공격 피해 → 수리
          → 무력화 판정(캐릭터) + 구조물 제거 → 밀침(crash 기록) → 밀침 crash 피해 → 판정 + 구조물 제거
페이즈 종료: 풍화(_weather) → 구조물 제거 → 충전 취소 검사 → 무력화 카운트·제거 → 승부 판정 → 페이즈 +1
```

- `_weather(map)`: 각 구조물의 살아 있는 부위 중 `weathering > 0` 인 부위의 체력을 그 값만큼 직접 깎는다 (무작위·감소 없음, 글자 없음 — 체력바만 줄어듦). 그 뒤 `_remove_broken_structures`.
- `_remove_broken_structures(map)`: `is_incapacitated()` 인 구조물을 `AttackPlayer.remove_all()` (0.3초 흐려짐, `character_removed` 신호 → 그 구조물을 노린 오브젝트 지정 충전은 기존 `_cancel_broken_charges` 가 `취소`).
- 승부: 구조물은 `get_characters()` 에 없으므로 판정·`_end_turn_incapacitated` 에 들어가지 않는다.
- 겹침에서 고정 오브젝트는 언제나 칸 주인 (충돌력 1000, 원래 오브젝트). 진 쪽 방향은 지금 규칙 (도착한 쪽 → 출발 칸 쪽).

### 수치 (상수로 둘 것)

| 이름 | 값 | 위치 |
|---|---|---|
| 암초 몸체 체력 | 5 | `Equipment.CATALOG.reef_body.hp` |
| 충돌 피해 | 2 | `reef_body.crash_damage` |
| 풍화 | 1 / 페이즈 | `reef_body.weathering` |
| 고정 충돌력 | 1000 | `CollisionResolver.FIXED_POWER` |
| 암초 색 | `Color(0.36, 0.32, 0.28)` 채움, `Color(0.22, 0.19, 0.16)` 윤곽 | `Structure.REEF_FILL / REEF_EDGE` |
| 중립 팀 색 | `Color(0.55, 0.5, 0.45)` | `Character.TEAM_COLORS` |

## 기획서 변경

### 주 문서: `design/systems/objects.md` (신규, `_TEMPLATE.md` 복사)

- 머리: 제목 `오브젝트 · 구조물`, 관련 코드 `game/scripts/units/structure.gd`, `character.gd`, `equipment.gd`, `turn/collision_resolver.gd`, `turn/turn_manager.gd` (`_weather`, `_remove_broken_structures`)
- **목적**: 필드 위의 모든 것을 오브젝트 하나의 틀(칸 점유·충돌·부위)로 묶고, 캐릭터가 아닌 오브젝트(구조물)를 추가한다. 첫 구조물은 암초.
- **규칙** — 아래 표를 그대로:
  ```
  ### 오브젝트 (공통)
  | 항목 | 내용 |
  |---|---|
  | 정의 | 필드 위에 존재하고 생성·제거될 수 있는 객체. 캐릭터와 구조물 |
  | 칸 점유 · 충돌 | 칸 하나. 충돌 해소 후 칸마다 최대 1개. 충돌 규칙은 [충돌](collision.md) (아래 '고정' 예외) |
  | 부위 | 체력(내구력) + 행동 또는 지속 효과. 캐릭터의 부위 = 장비 (화면 글자: 캐릭터 `장비`, 구조물 `부위`) |
  | 부위 파괴 | 체력 0 → 행동·지속 효과 꺼짐 |
  | 모든 부위 파괴 | 구조물: 즉시 제거 (0.3초 흐려짐). 캐릭터: 무력화 ([장비 / 공격](combat.md)) |
  | 피해 | 공격·충돌 피해는 살아 있는 부위 중 무작위 1개, 넘치면 다른 부위로 ([장비 / 공격](combat.md) 피해 분배) |
  | 소속 | 아군 / 적 / 중립. 환경 구조물은 중립 |
  | 승패 | 캐릭터만 센다 |

  ### 구조물
  | 항목 | 내용 |
  |---|---|
  | 정의 | 캐릭터가 아닌 오브젝트 (`Structure`). 명령을 받지 않음 |
  | 생성 | 외부 요인 — 테스트 배치 `?reef=열,행;…` (캐릭터가 있는 칸·맵 밖은 무시) |
  | 공격 대상 | 됨 — 오브젝트 지정형 대상(아군·적 모두), 타일·범위 공격에도 맞음 |
  | 수리 · 탐지 · 보안 | 대상 아님 |
  | 적 AI | 공격 대상·이동/도약 목적지로 고르지 않음 |

  ### 지속 효과: 고정 · 충돌 피해 · 풍화
  | 효과 | 내용 |
  |---|---|
  | 고정 | 밀리지 않는다. 충돌하면 상대가 충돌력과 무관하게 진다 (충돌력 1000 으로 계산). 충돌 횟수로 제거되지 않음 (상대는 셈) |
  | 충돌 피해 N | 이 오브젝트와 **충돌 1회마다** 상대에게 피해 N (부위 피해 규칙, 가죽 비행복 −1, 무력화 캐릭터는 안 받음). 겹침 1회·막힘 1회 모두 1회 |
  | 풍화 N | 페이즈 종료 처리의 맨 앞에 부위 체력 −N (무작위·감소 없음) |
  | 피해 시점 | 이동 충돌의 피해는 공격 피해와 같은 판정에서 **공격보다 먼저**. 밀침 충돌의 피해는 밀침이 끝난 뒤 한 번 더 판정 |

  ### 암초
  | 항목 | 값 |
  |---|---|
  | 소속 | 중립 |
  | 부위 | 몸체 1개 — 체력 5, 고정 + 충돌 피해 2 + 풍화 1 |
  | 수명 | 공격받지 않으면 5페이즈 뒤 사라짐 |
  | 생김새 | 어두운 회갈색 각진 바위 + 체력바 |
  ```
- **조작 / UI**:
  ```
  | 입력·상황 | 결과 |
  |---|---|
  | 암초 호버 | `타일 (5, 4) · 암초 (구조물) · 몸체 4/5 · 고정 · 충돌 피해 2 · 풍화` |
  | 암초 클릭 | 왼쪽 정보 패널만 (부위 목록, 지속 효과). 행동 패널·확대 없음 |
  | 공격 대상 지정 | 오브젝트 지정형 하이라이트에 사거리 안 암초 포함 |
  | 이동·도약으로 암초 칸 지정 | 가능. `!` 표시 → 도착하면 밀려나고 피해 2 |
  | 충돌 | 충돌 번쩍임 + 상대 머리 위 `-2` (공격 피해 글자와 같이) |
  | 파괴 · 풍화 소멸 | 0.3초 흐려지며 사라짐 |
  ```
- **미결 사항**: `암초 수명 5페이즈`, `적 AI 의 구조물 회피·이용`, `충돌 피해 연쇄 누적의 세기` (idea 의 열린 질문 3줄)
- **변경 이력**: `| 날짜 | R-NNN | 최초 구현 (I-013): 오브젝트·구조물, 고정·충돌 피해·풍화, 암초, ?reef= |`

### 다른 문서 (틀리게 되는 줄만)

| 문서 | 바꿀 줄 (현재) | 바꿀 내용 |
|---|---|---|
| `design/systems/collision.md` 용어 표 '충돌' 줄 | 두 캐릭터가 맞붙음 | 두 오브젝트(캐릭터·구조물)가 맞붙음. 고정 오브젝트 예외는 [오브젝트](objects.md) |
| `design/systems/combat.md` 미결 사항 (205행) | `… 범위 2 이상, 충돌 피해는 범위 밖.` | `… 범위 2 이상은 범위 밖.` (충돌 피해는 [오브젝트](objects.md)) |
| `design/systems/combat.md` 처리 순서 3번 | `3. **공격** — …` | 맨 앞에 `충돌 피해(고정 오브젝트, [오브젝트](objects.md))를 먼저 적용한 뒤` 덧붙임 |
| `design/systems/combat.md` 처리 순서 7번 | `7. **페이즈 종료** — 충전 취소 검사…` | `7. **페이즈 종료** — 구조물 풍화·제거, 충전 취소 검사…` |
| `design/systems/enemy_ai.md` ② 이동 제외 줄 | `제외: 맵 밖, 적이 서 있는 칸, 다른 적이 이미 고른 칸` | `제외: 맵 밖, 적이 서 있는 칸, 구조물 칸, 다른 적이 이미 고른 칸` (도약 후보도 구조물 칸 제외) |
| `design/systems/turn.md` 처리 순서 그림 (33행) | `→ 페이즈 종료(충전 취소 검사, …` | `→ 페이즈 종료(구조물 풍화, 충전 취소 검사, …` |
| `design/systems/debug_tools.md` 주소 파라미터 표 | (없음) | `?reef=5,4;6,2` 행 추가 — 그 칸들에 암초 |
| `design/GDD.md` 시스템 목록 | (없음) | `| 오브젝트 · 구조물 | [systems/objects.md](systems/objects.md) | ✅ 구현 | R-NNN |` |

## 테스트

`game/tests/test_objects.gd` (`extends GameTest`)

| 테스트 이름 | 확인 내용 |
|---|---|
| `test_reef_parse_and_place` | `parse_reefs("?reef=5,4;6,2")` → 두 칸, `?reef=x` → 빈 목록. 배치된 암초: 몸체 5/5, `is_fixed()`, `crash_damage()==2`, `get_characters()` 에 없음, `get_objects()` 에 있음 |
| `test_move_into_reef_pushed_and_damaged` | 사수가 암초 칸으로 이동 → 사수는 인접 칸, 암초 제자리, 사수 HP −1 (가죽 비행복 −1 → 2−1) / 가죽 없는 캐릭터는 −2 |
| `test_chain_hits_reef_twice` | 밀림 연쇄 중 암초와 두 번 충돌하는 배치(양옆이 암초·적으로 막힌 칸) → crash 2개, 피해 2회 |
| `test_shield_bash_into_reef` | 돌격수 방패 밀치기로 대상이 암초 쪽으로 밀림 → 대상 밀침 피해 1 + 충돌 피해 2 (가죽 감소 반영) |
| `test_bash_reef_not_moved` | 암초를 방패 밀치기 → 암초 제자리, 몸체 −1 |
| `test_attack_destroys_reef` | 사격 3 두 번(또는 체력 3 으로 맞춘 뒤 1번) → 몸체 0 → `get_objects()` 에서 사라짐 |
| `test_reef_weathers_away` | 아무 명령 없이 5페이즈 실행 → 몸체 4,3,2,1 뒤 5번째 페이즈 종료에 제거 |
| `test_incapacitated_immune_to_crash` | 무력화 캐릭터가 밀려 암초와 충돌 → 체력 변화 없음 (밀림은 일어남) |
| `test_enemy_ai_ignores_reef` | 적 바로 앞(가장 가까워지는 칸)에 암초 → 다른 칸으로 이동하거나 대기, 사거리 안 암초만 있으면 공격 안 함 |
| `test_reef_hover_and_panel` | 암초 칸 `tile_info` 문구, 클릭 시 상태 SELECTED·행동 패널 닫힘·확대 없음 |
| `test_collision_resolver_fixed` (test_collision.gd 에 추가) | 순수 계산: 고정 키는 위치 불변·제거 안 됨, `crash` 목록 순서·개수 |

깨질 것으로 예상되는 기존 테스트: `test_hex_map` 중 `get_characters()` 개수 검사는 구조물이 없으므로 그대로. `test_combat` 의 `AttackResolver.resolve` 호출은 새 인자가 기본값이라 그대로. 없음으로 예상.

## 웹 검증 시나리오

`VERIFY_QUERY='?seed=1&reef=3,3' node tools/verify_web.js <scratchpad>/shots steps.json`
(돌격수 (2,3) 의 오른쪽 이웃 (3,3) 에 암초. 좌표가 다르면 `{"state":"s0"}` 출력을 보고 고친다)

```json
[
  {"shot": "reef_start", "expect": {"structures": [[3, 3, 5]]}},
  {"move": {"tile": [3, 3]}, "shot": "reef_hover"},
  {"click": {"unit": "돌격수"}},
  {"click": {"button": "도약"}},
  {"click": {"tile": [3, 3]}},
  {"click": {"button": "명령 실행"}, "clip": "reef_crash", "ms": 2500},
  {"waitIdle": true, "state": "after_crash"},
  {"expect": {"structures": [[3, 3, 4]]}},
  {"click": {"button": "명령 실행"}}, {"waitIdle": true},
  {"click": {"button": "명령 실행"}}, {"waitIdle": true},
  {"click": {"button": "명령 실행"}}, {"waitIdle": true},
  {"click": {"button": "명령 실행"}, "clip": "reef_fade", "ms": 1500},
  {"waitIdle": true, "expect": {"structures": []}, "shot": "reef_gone"}
]
```

- `after_crash` 상태에서 돌격수 HP 가 시작보다 2 줄었는지(돌격수는 가죽 없음), 칸이 (3,3) 이 아닌지 확인.
- 콘솔 에러 없음, 스크린샷에서 바위 모양·체력바 확인.

성능: 렌더링을 건드림(새 도형) → `perf_web.js` 1회. 새 구간 없음 (암초는 동시에 1~2개, `_draw` 는 생성·체력 변화 때만).

## 작업 순서

1. `equipment.gd` 부위 필드 + `reef_body`, `character.gd` NEUTRAL·`is_structure`·`is_fixed`·`crash_damage`, `structure.gd`.
2. `hex_map.gd` `get_objects`/`get_structures`, `get_characters` 필터.
3. `collision_resolver.gd` 고정·crash → `test_collision_resolver_fixed`.
4. `attack_resolver.gd` crashes 인자 → `turn_manager.gd` (get_objects 전환, crash 적용, 밀침 crash, 풍화, 구조물 제거).
5. `attack_action.gd` 대상, `enemy_ai.gd` blocked.
6. `main.gd` `?reef=`·선택, `order_view.gd`·`status_panel.gd` 글자, `web_debug.gd` structures.
7. `test_objects.gd` → `tools/run_tests.sh`.
8. 기획서 (objects.md 신규 + 위 표) → 빌드 → verify_web → perf_web.

## 위험 · 주의

- `get_characters()` 를 쓰는 곳 중 **구조물도 봐야 하는 곳**을 빠뜨리기 쉽다: 충돌 계산(start/power), AttackTracker 의 start, 공격 판정 positions/gear, `_check_result`, 오브젝트 대상 존재 검사. `grep -n "get_characters()" game/scripts -r` 로 전부 확인하고 위 표대로 나눈다.
- `predict_collisions` 의 start 도 `get_objects()` — 암초 칸으로 이동 명령을 내리면 `!` 가 떠야 한다.
- 고정 오브젝트가 overlap 그룹에서 '도착'일 일은 I-013 범위에서는 없다 (암초는 움직이지 않음). I-014 의 융기·I-015 의 생성에서 다룬다.
- `Character._draw` 가 역할 점·링 등을 그리므로 `Structure._draw` 는 부모를 부르지 말고 필요한 것(바위 + 체력바)만 그린다. `_ready` 의 라벨 노드(의도·충전·눈)는 만들어져도 숨김 상태로 둔다.
- 충돌 피해 글자 `-2` 는 공격 피해 글자와 함께 뜨므로, 충돌 연출이 끝난 뒤 피해 숫자가 늦게 뜨는 느낌이 들 수 있다 — 연출 순서는 계획대로 두고 verify 클립으로 확인만.
- `AttackResolver` 의 피해 적용 순서가 바뀌면(crash 먼저) 같은 시드에서 기존 공격의 무작위 부위가 달라질 수 있다 → crash 가 없을 때는 rng 호출 순서가 그대로인지 확인 (기존 테스트로 검증됨).

## 열린 질문

- 없음 (수치 조정은 idea.md 의 열린 질문 — 플레이 후)

## 계획 대비 변경 (구현 세션이 done 으로 옮길 때 채움)

- `HexMap.get_characters()` 를 캐릭터만으로 거르지 않고 **구조물 포함 그대로** 두었다. 대신 승패(`judge`)·적 AI·탐지·수리·무력화 카운트 쪽에서 `is_structure()` 로 뺀다 (`get_objects()`/`get_structures()` 없음).
- 충돌 피해는 `AttackResolver.resolve` 의 새 인자 대신 `TurnManager.crash_attacks()` 가 충돌 기록을 오브젝트 지정 공격(`"crash": true`) 목록으로 바꿔 공격 목록 앞에 붙인다 (같은 판정, 공격보다 먼저).
- 암초 생성은 `Structure.create_reef()` 대신 `Structure.make("reef", team)` / `Main.place_structure(kind, hex)`. 패널 문구는 `parts_text()` 대신 `hp_text()`.
- 디버그 상태: `structures` 외에 `units`/`hp` 에도 `암초(열,행)` 키로 들어감. 테스트 도우미는 `test_objects.gd` 안의 `_reef()`.
- 순수 계산 테스트(`test_collision_resolver_fixed`)는 따로 두지 않고 게임 씬 테스트로 확인.
