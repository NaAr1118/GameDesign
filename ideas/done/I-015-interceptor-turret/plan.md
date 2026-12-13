# I-015 구현 계획 — 주시자 설치물: 요격기

> 구현 세션은 **이 문서만 보고** 구현한다. 기획 의도·결정 이유는 같은 폴더의 [idea.md](idea.md).
> 이 문서로 판단할 수 없는 것이 생길 때만 idea.md 나 기획서를 연다.

- 기준 커밋: `6e2f3be` (계획 작성 시점의 main)
- 선행 조건: **I-013 구현 후** (`Structure`, 부위, `get_objects()`/`get_structures()`, 구조물 제거·풍화 순서). I-016 의 `show_scan_preview` 와 명령 표시 `scans` 를 쓴다 (**I-016 구현 후**). I-014 는 없어도 되지만 있으면 '융기 + 설치 같은 칸' 예외를 함께 확인
- 예상 규모: 대 (코드 약 12파일, 기획서 6개)

## 시작 전 확인 (구현 세션이 맨 먼저)

```bash
git diff --stat 6e2f3be..HEAD -- game/scripts/units game/scripts/actions game/scripts/turn \
  game/scripts/hex/hex_map.gd game/scripts/main.gd game/scripts/ui \
  design/systems/objects.md design/systems/roles.md design/systems/combat.md design/systems/enemy_ai.md \
  design/systems/turn.md design/systems/security.md
```

- 선행 아이디어 때문에 위 파일 대부분이 바뀌어 있는 것이 정상이다. 확인할 것:
  - `Structure` 와 그 생성 함수 모양, `HexMap.spawn_object()` (I-014 가 만듦 — 없으면 이 계획에서 만든다: 겹침 허용 배치).
  - `TurnManager.execute_phase` 의 페이즈 종료 순서 (풍화 → 구조물 제거 → …) 와 `compute_collisions` 인자.
  - `HexMap.show_scan_preview(center, radius)`, `OrderView.player_lines` 의 `scans`.
- 선행 아이디어의 '계획 대비 변경'(ideas/done/…/plan.md 끝)을 읽고 어긋나는 곳을 고친다. 규칙이 다르면 사용자에게 질문.

## 완료 기준

- [x] 관측수의 장비가 증기 부츠·증기 레이더·망원 조준경·요격기 키트 (HP 8)
- [x] 요격기 설치(2페이즈): 인접 빈 칸에만 접수, 두 번째 페이즈 수행에 요격기 생성 (테스트)
- [x] 관측수가 밀려 설치 칸과 거리 1 이 아니게 되면 취소 (테스트)
- [x] 페이즈 종료에 거리 2 안 가장 가까운 적에게 피해 2, 생성 페이즈부터 (테스트)
- [x] 두 번째 설치 시 예전 요격기가 사라진다 (테스트)
- [x] 적이 사거리 안에 아군 캐릭터가 없고 요격기만 있으면 요격기를 공격 (테스트)
- [x] 정비공이 요격기를 수리할 수 있다 (테스트)
- [x] 요격기 충돌력 1: 캐릭터와 겹치면 요격기가 밀린다 (테스트)
- [x] verify_web 시나리오로 설치 → 요격 → 파괴 확인, 콘솔 에러 없음

## 설계 결정 (구현 방식)

| 항목 | 결정 |
|---|---|
| 설치 행동 | 새 `InstallAction` (타일 지정형, 사거리 1~1, 충전 2). 취소 추적은 공격·수리와 같은 `AttackTracker` (종류 `"tile"`) |
| 생성 시점 판정 | 마지막 페이즈에서는 생성이 이동과 **동시**이므로, 생성 직전에 '설치자의 이번 이동 도착 칸(이동하지 않으면 지금 칸)'과 설치 칸 거리가 1 인지만 본다. 1 이 아니면 `취소`. 생성 뒤의 충돌·밀림은 취소 사유가 아님 (이미 설치됨) |
| 생성 = 도착 | 요격기를 설치 칸에 겹침 허용으로 놓고, 충돌 계산에서 **설치자 칸 → 설치 칸으로 이동해 도착한 오브젝트**로 넣는다 (도착 보너스 +2, 진 쪽 밀림 방향 = 설치자 → 설치 칸 방향). 그 칸에 누가 서 있으면 충돌력 1+2=3 과 비교 |
| 예전 요격기 | 새 요격기 생성 순간 맵 점유에서 즉시 빼고(충돌 계산에 안 들어감), 노드는 0.3초 흐려진 뒤 해제 + `character_removed` |
| 자동 요격 | 페이즈 종료에서 풍화·구조물 제거 **다음**, 요격기마다 (행, 열) 순으로 **하나씩** 대상 선택 → 피해 적용 → 연출 (앞 요격으로 무력화된 적은 다음 요격기의 후보에서 빠짐) |
| 요격 피해 | `AttackResolver.resolve` 에 공격 1개(오브젝트 지정, 공격자 = 요격기)로 넣어 같은 피해 규칙(무작위 부위·넘침·가죽 −1)을 쓴다 |
| 명령 표시 | 관측수 → 설치 칸 초록 선 + 설치 칸 초록 테두리 (I-016 의 `scans` 에 반경 0). 진행은 관측수 머리 위 `충전 1/2` (기존 충전 표지). idea 의 '설치 칸 점선 육각 + `설치 1/2`'는 기존 표지 재사용으로 대체 |
| 요격 범위 표시 | 요격기 칸 호버·선택 시 `show_scan_preview(칸, 2)` (I-016 의 초록 미리보기 재사용) |

## 코드 변경

| 파일 | 변경 | 내용 |
|---|---|---|
| `game/scripts/actions/install_action.gd` | 신규 | `class_name InstallAction extends CharacterAction`. id `install_interceptor`, 이름 `요격기 설치`, `charge_steps = 2`, `min_range = 1`, `max_range = 1`, `preview = "install"`. `get_target_tiles()`: 인접 맵 칸 중 오브젝트(구조물 포함)가 없는 칸. 설명 `인접한 빈 칸에 요격기 설치 (2페이즈). 요격기: 페이즈 종료마다 거리 1~2 의 적 1명에게 피해 2\n대상: 칸 지정` |
| `game/scripts/units/equipment.gd` | 수정 | CATALOG `"interceptor_kit": { "name": "요격기 키트", "hp": 2, "action": "install_interceptor", "role": "watcher" }`, `"auto_intercept": { "name": "자동 요격 시스템", "hp": 2, "intercept": [1, 2, 2], "desc": "페이즈 종료 시 거리 1~2 적 1명에게 피해 2", "role": "common" }`. 필드 `intercept_min/max/damage` (PASSIVE 분기에서 읽음). `make()` 에 `install_interceptor` → `InstallAction.new()` |
| `game/scripts/units/character.gd` | 수정 | `START_EQUIPMENT["관측수"] = ["boots", "radar", "scope", "interceptor_kit"]`. `COLLISION_POWER["요격기"] = 1`. `intercept_part() -> Equipment` (살아 있는 intercept 부위, 없으면 null) |
| `game/scripts/units/structure.gd` | 수정 | `var installer: Character`. `static func create_interceptor(owner: Character) -> Structure` (이름 `요격기`, 팀 = owner.team, 부위 `["auto_intercept"]`, 기본 충돌력 1, 역할 `watcher` — 역할 색 점 그림, installer = owner). `_draw`: 종류별 — 요격기는 청동색 원(반지름 14) + 짧은 포신(오른쪽 위 방향 사각) + 체력바 + 역할 점. 호버 글자용 `effects_text()` → `충돌력 1 · 요격 거리 2 · 피해 2` |
| `game/scripts/hex/hex_map.gd` | 수정 | `detach_object(obj)` — 점유에서만 뺌 (노드 유지, 흐려짐 연출용). `flash_line(from, to, color, sec := -1.0)` 에 시간 인자 (요격 0.15초). `spawn_object` 가 없으면 추가 (겹침 허용 배치) |
| `game/scripts/turn/turn_manager.gd` | 수정 | ① `install_orders(orders)` — AttackTracker 입력 `{ attacker, kind: "tile", tile, min: 1, max: 1 }`. `execute_phase` 의 tracked 목록 끝에 붙이고(번호 = attacks + repairs + detects 뒤), 효과 페이즈가 아닌 것은 carry 로. ② **생성**(`_spawn_interceptors(map, orders)`, `compute_collisions` 전 — I-014 의 융기와 같은 자리): 이번에 효과가 나는 설치 명령마다 설치자 도착 칸(이동 명령 대상 또는 지금 칸)과 설치 칸 거리 = 1 이고 설치자가 무력화되지 않았으면 → 그 설치자의 예전 요격기 `detach_object` + 흐려짐, 새 요격기 `spawn_object(tile)` + `spawns[turret] = [설치자 칸, tile]`; 아니면 `CollisionPlayer.cancel_text`. ③ `compute_collisions(map, orders, rng, spawns := {})`: spawns 의 키는 start = 설치자 칸, target = 설치 칸으로 넣음 (도착). ④ **페이즈 종료** `_auto_intercept(map)`: 풍화(`_weather`)·`_remove_broken_structures` 다음. 요격 부위가 살아 있는 구조물을 (행, 열) 순으로, 각자 대상 = 팀이 다른 무력화되지 않은 캐릭터 중 거리 1~2, 정렬 가까운 → HP 낮은 → (행, 열). 대상이 있으면 `map.flash_line(요격기, 대상, INTERCEPT_COLOR, 0.15)` → `AttackResolver.resolve(positions, [공격 1개], gear, rng.randi())` → `AttackPlayer.play` → 무력화가 생기면 `judge` → 게임 끝이면 `_end_game`. ⑤ 요격 뒤 `_remove_broken_structures` 는 필요 없음 (요격은 적 캐릭터만 맞힘) |
| `game/scripts/turn/enemy_ai.gd` | 수정 | `decide()`: `ally_structures` = 팀이 PLAYER 인 구조물 (무력화 개념 없음). `_attack_order(e, players, …, ally_structures)`: 아군 캐릭터 루프에서 못 찾으면 같은 정렬로 ally_structures 를 한 번 더 (오브젝트 지정형은 그 구조물, 타일 지정형은 그 칸). `_leap_order`: victims(아군 캐릭터 칸)가 없으면 사거리 안 ally_structures 칸을 같은 정렬(충돌력 낮은 → 가까운 → (행, 열))로 → 그 칸. 이동(`_move_order`)·'가장 가까운 아군' 계산은 캐릭터만 그대로. 중립 구조물(암초)은 계속 무시 |
| `game/scripts/actions/repair_action.gd` | 수정 | `get_target_tiles()`: `map.get_objects()` 중 같은 팀 (아군 구조물 포함). 적 수복(`mend`)도 같은 규칙이지만 적 구조물이 없어 변화 없음 |
| `game/scripts/main.gd` | 수정 | ① `begin_action()`: InstallAction → 초록 하이라이트, 안내 `요격기 설치: 설치할 칸을 선택하세요   (범위 밖 클릭 / 우클릭 / ESC: 취소)`. ② `choose_target()`: InstallAction 은 `target_char = null`. ③ `_on_hovered_tile_changed()`: TARGETING 이 아닐 때 마우스 아래가 요격 부위가 있는 구조물이면 `map.show_scan_preview(칸, max)`, 아니면 숨김. 요격기를 선택(SELECTED)한 동안에도 표시 |
| `game/scripts/ui/order_view.gd` | 수정 | `player_lines()`: `preview == "install"` → repairs 에 `[관측수 칸, 설치 칸]`, scans 에 `[설치 칸, 0]`. `tile_info()`: 아군 구조물은 `요격기 (구조물, 관측수) · 자동 요격 시스템 2/2 · 충돌력 1 · 요격 거리 2 · 피해 2` (괄호 안 = 설치자 이름), 아군 구조물에 대한 수리 예정 줄은 캐릭터와 같이 |
| `game/scripts/ui/gear_picker.gd` | 확인 | 구조물의 부위 목록이 그대로 나오는지 (Character 와 같은 `equipment`). 바꿀 것 없을 것으로 예상 |

### 상태 흐름 / 데이터 변화

```
페이즈 p (설치 1/2): 명령 접수 → 수행: 사거리 추적(타일 1~1) → 살아남으면 carry → 페이즈 p+1 에 잠긴 명령
페이즈 p+1 수행: [융기(I-014)] + [요격기 생성: 거리 검사 → 예전 것 즉시 빠짐 → 새 것 도착] → 이동 → 충돌
              → 탐지 → 공격 → 수리 → 무력화 → 밀침
페이즈 종료: 풍화 → 구조물 제거 → 자동 요격 (요격기 (행, 열) 순, 하나씩) → 승부 판정
           → 충전 취소 검사 → 무력화 카운트·제거 → (암초 잠복 −1) → 페이즈 +1
```

### 수치 (상수로 둘 것)

| 이름 | 값 | 위치 |
|---|---|---|
| 요격기 키트 체력 | 2 | `CATALOG.interceptor_kit.hp` |
| 설치 충전 | 2페이즈 | `InstallAction.charge_steps` |
| 설치 사거리 | 1 | `InstallAction.min_range / max_range` |
| 자동 요격 시스템 체력 | 2 | `CATALOG.auto_intercept.hp` |
| 요격 거리 · 피해 | 1~2 · 2 | `CATALOG.auto_intercept.intercept` |
| 요격기 충돌력 | 1 | `Character.COLLISION_POWER["요격기"]` |
| 요격 선 | 노랑 `Color(1.0, 0.9, 0.3)`, 0.15초 | `TurnManager.INTERCEPT_COLOR / INTERCEPT_FLASH_SEC` |
| 요격기 색 | 청동 `Color(0.72, 0.52, 0.25)` | `Structure.TURRET_COLOR` |

## 기획서 변경

### 주 문서: `design/systems/objects.md` (I-013 이 만든 문서)

- **규칙**에 절 추가:
  ```
  ### 요격기 (주시자 설치물, I-015)
  | 항목 | 값 |
  |---|---|
  | 생성 | 관측수의 `요격기 설치` (요격기 키트) — 아래 '설치' |
  | 소속 | 설치한 쪽 (아군). 설치자가 무력화·제거되어도 남음 |
  | 부위 | 자동 요격 시스템 1개 — 체력 2 |
  | 충돌력 | 1 (고정 아님 → 밀림) |
  | 자동 요격 | 페이즈 종료 시 (풍화·구조물 제거 다음) 요격기 칸에서 거리 1~2 의 무력화되지 않은 적 캐릭터 1명에게 피해 2 (부위 피해 규칙, 가죽 −1). 대상: 가까운 → HP 낮은 → (행, 열). 요격기가 여럿이면 (행, 열) 순으로 하나씩. 생성된 페이즈부터 |
  | 수리 | 아군 수리 대상 (부위가 하나라 파괴되면 바로 제거 → 되살릴 수는 없음) |
  | 적 AI | 공격 대상 — 아군 캐릭터가 사거리 안에 없을 때만. 적 와해꾼은 아군 캐릭터 칸이 없으면 요격기 칸에 도약 |

  ### 설치 (요격기 설치)
  | 항목 | 값 |
  |---|---|
  | 충전 · 대상 | 2페이즈, 타일 지정형 — 인접 1칸, 명령할 때 오브젝트가 없는 칸만 |
  | 생성 | 마지막 페이즈 수행 단계의 이동과 동시. 직전에 설치자의 이번 도착 칸과 설치 칸 거리가 1 이 아니면 취소 |
  | 겹침 | 요격기는 설치자 칸에서 설치 칸으로 '도착'한 오브젝트로 충돌 해소 (도착 +2). 융기 암초와 겹치면 고정에 져서 밀리고 충돌 피해 2 |
  | 취소 | 충전 중 관측수가 밀려 설치 칸과 거리 1 이 아니게 되면 취소 (타일 지정형 규칙) |
  | 개수 | 설치자마다 1대 — 새 요격기가 생기는 순간 예전 것은 사라짐 |
  ```
- 구조물 표의 `수리 · 탐지 · 보안` 줄 → `| 수리 | 아군 구조물만 (요격기). 중립 구조물은 아님 |` / `| 탐지 · 보안 | 대상 아님 |`. `적 AI` 줄 → `| 적 AI | 중립 구조물은 무시. 아군 구조물은 캐릭터 다음 순위로 공격·도약 대상 (요격기 절) |`
- **조작 / UI** 줄 추가:
  ```
  | 요격기 설치 버튼 | `요격기 설치 (2페이즈)`. 인접 빈 칸 초록 하이라이트 → 클릭 접수. 명령 표시: 초록 선 + 설치 칸 초록 테두리, 관측수 머리 위 `충전 1/2` |
  | 요격기 | 청동 원 + 짧은 포신, 체력바, 역할 점(주시자 파랑) |
  | 요격기 호버 | `요격기 (구조물, 관측수) · 자동 요격 시스템 2/2 · 충돌력 1 · 요격 거리 2 · 피해 2`, 거리 2 범위 옅은 초록 미리보기 (선택 중에도) |
  | 자동 요격 | 요격기 → 대상 노란 선 0.15초 + 피해 글자 |
  | 예전 요격기 교체 | 새 요격기 생성과 동시에 0.3초 흐려지며 사라짐 |
  ```
- **미결 사항**: `요격 수치(피해 2·거리 2·체력 2 — 한 턴 최대 18 피해)`, `요격 대상 예고`
- **변경 이력**: `| 날짜 | R-NNN | 요격기 (I-015): 요격기 설치(2페이즈·인접 1칸·설치자마다 1대), 자동 요격(페이즈 종료, 거리 2, 피해 2), 아군 구조물 수리·적 AI 공격 대상 |`

### 다른 문서 (틀리게 되는 줄만)

| 문서 | 바꿀 줄 (현재) | 바꿀 내용 |
|---|---|---|
| `design/systems/roles.md` 37행 | `\| 주시자 \| 증기 레이더, 망원 조준경 \| — \|` | `\| 주시자 \| 증기 레이더, 망원 조준경, 요격기 키트 \| — \|` |
| `design/systems/roles.md` 59행 | `… 증기 부츠, 증기 레이더, 망원 조준경, 가죽 비행복 \| 9 \| 2 \|` | `… 증기 부츠, 증기 레이더, 망원 조준경, 요격기 키트 \| 8 \| 2 \|` |
| `design/systems/roles.md` 미결 '공격 수단 없는 캐릭터만 남을 때' | `정비공·관측수·수복기만 남으면 승부가 나지 않음` | `정비공·수복기만 남으면 승부가 나지 않음 (관측수는 요격기로 피해를 줄 수 있음)` |
| `design/systems/combat.md` 장비 목록 표 | (없음) | `interceptor_kit` 행: `\| interceptor_kit \| 요격기 키트 \| 2 \| 행동 \| 요격기 설치 \| 타일 \| 1 \| — \| 2 \| 인접 빈 칸에 요격기 ([오브젝트](objects.md)) \|` |
| `design/systems/combat.md` 74행 (관측수 HP) | `\| 관측수 \| 9 \| 증기 부츠, 증기 레이더, 망원 조준경, 가죽 비행복 \| 2 \|` | `\| 관측수 \| 8 \| 증기 부츠, 증기 레이더, 망원 조준경, 요격기 키트 \| 2 \|` |
| `design/systems/combat.md` 수리 절 '대상' 줄 | 아군 캐릭터 | 아군 오브젝트 (캐릭터 + 아군 구조물) |
| `design/systems/combat.md` 처리 순서 7번 | `7. **페이즈 종료** — 구조물 풍화·제거, 충전 취소 검사…` | `7. **페이즈 종료** — 구조물 풍화·제거, 자동 요격([오브젝트](objects.md)), 충전 취소 검사…` |
| `design/systems/security.md` 관측수 표 장비 줄 | `증기 부츠(2), 증기 레이더(2), 망원 조준경(2), 가죽 비행복(3) → HP 9` | `증기 부츠(2), 증기 레이더(2), 망원 조준경(2), 요격기 키트(2) → HP 8` |
| `design/systems/security.md` 관측수 표 '공격' 줄 | `없음` | `없음 (요격기가 자동 요격)` |
| `design/systems/enemy_ai.md` ① 공격 줄 | `… 대상 아군: 가까운 → HP 낮은 → (행, 열). …` | 문장 끝에 `사거리 안에 아군 캐릭터가 없으면 아군 구조물(요격기)을 같은 순서로 대상으로.` |
| `design/systems/roles.md` 73행 와해꾼 ② | `② 도약(1~2)으로 **아군이 있는 칸**에 착지 가능 → …` | 끝에 `아군 캐릭터 칸이 없으면 아군 구조물 칸도 후보.` |
| `design/systems/turn.md` 33행 그림 | `→ 페이즈 종료(구조물 풍화, 충전 취소 검사, …` | `→ 페이즈 종료(구조물 풍화, 자동 요격, 충전 취소 검사, …` |

## 테스트

`game/tests/test_interceptor.gd` (`extends GameTest`)

| 테스트 이름 | 확인 내용 |
|---|---|
| `test_observer_kit_and_hp` | 관측수 장비 4개 순서, HP 8, `install_interceptor` 행동 충전 2 |
| `test_install_targets_adjacent_empty` | 대상 칸 = 인접 맵 칸 중 빈 칸 (캐릭터·암초 칸 제외) |
| `test_install_creates_on_second_phase` | 1페이즈 실행 뒤 요격기 없음, 2페이즈 실행 뒤 설치 칸에 요격기 (팀 PLAYER, 충돌력 1, 체력 2) |
| `test_install_cancel_when_pushed` | 충전 중 관측수가 밀려 거리 2 → 취소, 요격기 없음. 마지막 페이즈에 관측수 이동 도착 칸이 설치 칸과 거리 2 → 취소 |
| `test_intercept_nearest_enemy` | 거리 1 적과 거리 2 적 → 거리 1 적이 피해 2 (가죽 있으면 1). 거리 3 적만 → 쏘지 않음. 생성 페이즈 끝에 바로 쏨 |
| `test_two_turrets_sequential` | 요격기 2대(테스트 배치)가 HP 2 적 하나를 노림 → 첫 요격으로 무력화, 두 번째는 다른 적 또는 쏘지 않음 |
| `test_second_install_replaces_old` | 두 번째 설치 완료 순간 예전 요격기가 `get_objects()` 에서 빠짐 |
| `test_enemy_attacks_turret_when_no_character` | 적 사거리 안에 요격기만 → 공격 대상 = 요격기. 아군 캐릭터도 있으면 캐릭터 |
| `test_disruptor_leaps_onto_turret` | 파수기 도약 사거리 안에 아군 캐릭터 칸 없고 요격기 칸 있음 → 그 칸으로 도약 |
| `test_repair_turret` | 체력 1 요격기를 정비공이 수리 → 2 |
| `test_turret_pushed_on_overlap` | 생성 페이즈에 캐릭터(충돌력 2)가 설치 칸으로 도착 → 요격기(1+2) 와 캐릭터(2+2) → 요격기가 밀림 |

깨질 것으로 예상되는 기존 테스트:
- 관측수 장비·HP 9 를 검사하는 곳 (`test_security.test_observer_start_and_detect_buttons`, `test_durability`/`test_roles` 의 장비 표 검사) → 새 장비·HP 8 로.
- 가죽 비행복이 있어 피해가 1 줄던 관측수 관련 기대값이 있으면 고친다 (`grep -n "관측수" game/tests/*.gd`).

## 웹 검증 시나리오

`VERIFY_QUERY='?seed=1&env=off' node tools/verify_web.js <scratchpad>/shots steps.json`
(관측수 (1,3). 적을 요격 거리 안으로 끌어오기 위해 바위 갑각수를 (3,2) 근처로 배치. I-014 가 없으면 `env=off` 는 무시됨)

```json
[
  {"arrange": {"바위 갑각수": [4, 2], "유적 파수기": null}},
  {"click": {"unit": "관측수"}},
  {"click": {"button": "요격기 설치"}, "shot": "install_targets"},
  {"click": {"tile": [2, 2]}, "shot": "install_order"},
  {"click": {"button": "명령 실행"}}, {"waitIdle": true},
  {"click": {"button": "명령 실행"}, "clip": "install_and_intercept", "ms": 3000},
  {"waitIdle": true, "state": "after_install", "shot": "turret"},
  {"move": {"tile": [2, 2]}, "shot": "turret_hover"}
]
```

- `install_targets`: 관측수 인접 빈 칸 초록. `after_install`: `structures` 에 `[2, 2, 2]` (요격기), 바위 갑각수 HP 가 2 줄었는지 (거리 2 안이면).
- `install_and_intercept` 클립: 요격기 등장 → 페이즈 끝 노란 선 → `-2`.
- `(2,2)` 가 관측수 인접 칸이 아니거나 갑각수가 거리 2 밖이면, `{"state":"s0"}` 로 좌표를 보고 배치를 고친다.
- 콘솔 에러 없음.

성능: 새 도형·연출 → `perf_web.js` 1회. 새 구간 없음 (요격 선은 노드 1개 트윈, 요격기는 몇 개뿐).

## 작업 순서

1. `equipment.gd`·`character.gd` (키트·부위·관측수 장비), `install_action.gd` → 장비·대상 테스트.
2. `structure.gd` 요격기 생성·그리기, `hex_map.gd` `detach_object`·`flash_line` 시간 인자.
3. `turn_manager.gd` 설치 추적·생성·`compute_collisions` spawns → 생성·취소·밀림 테스트.
4. `_auto_intercept` → 요격 테스트.
5. `enemy_ai.gd`, `repair_action.gd` → 적 AI·수리 테스트.
6. `main.gd`·`order_view.gd` UI → 기존 테스트 고침 → `tools/run_tests.sh`.
7. 기획서 → 빌드 → verify_web → perf_web.

## 위험 · 주의

- **생성과 추적 번호**: AttackTracker 의 취소 번호는 목록을 이어 붙인 순서(공격 → 수리 → 탐지 → 설치)다. 설치 목록을 끝에 붙이고 번호 계산을 맞춘다.
- 마지막 페이즈의 설치 명령은 AttackTracker 에 넣지 않는다 (생성 직전 거리 검사로 대신 — 생성된 뒤 관측수가 밀려도 취소하면 안 됨).
- 요격기는 '도착'으로 계산하지만 실제로 이동 애니메이션은 없다 (그 칸에 나타남). `CollisionPlayer` 는 이벤트의 `from` 위치를 쓰는 slide/bump 만 움직이므로 문제없음. `_check_result` 로 최종 위치 확인.
- 예전 요격기를 점유에서 뺀 뒤 흐려지는 동안 그 노드를 노린 오브젝트 지정 공격(적이 요격기를 노림)은 `_cancel_broken_charges`/AttackResolver 의 `positions` 에 없음 → 취소. 의도대로.
- 요격으로 마지막 적이 무력화되면 그 자리에서 승리 판정 → 이후 페이즈 종료 처리(충전 취소·무력화 카운트)는 하지 않는다 (지금 `_end_game` 흐름과 같게).
- 적 AI 의 이동 목적지에서 구조물 칸을 빼는 I-013 규칙은 그대로 둔다 (도약만 요격기 칸 허용).

## 열린 질문

- 없음 (요격 수치·예고는 idea.md 의 열린 질문 — 플레이 후)

## 계획 대비 변경 (구현 세션이 done 으로 옮길 때 채움)

- **주 문서**: objects.md 대신 [roles.md](../../../design/systems/roles.md) 의 '주시자 설치물: 요격기' 절 (R-031 에서 계획서 이전에 구현하며 이미 그곳에 씀). objects.md 에는 구조물 표의 요격기 행·수리·적 AI 줄만.
- **이름**: `interceptor_kit` / `install_interceptor` / `auto_intercept` 대신 `turret_kit` / `install_turret` / `intercept_system`, 구조물 종류 `Structure.KINDS["turret"]`. 생성은 `HexMap.add_stacked` + `TurnManager._install_turrets`, 예전 요격기 제거는 `_retire` (`spawn_object`·`detach_object` 없음). 요격 수치는 `intercept: [거리, 피해]` (최소 거리 1 고정).
- **도착 처리**: `compute_collisions(map, orders, rng, spawns)` — 요격기 → 설치자 칸. 설치자 칸은 페이즈 시작 칸 (충전 중이라 설치자는 이동하지 않음 → 도착 칸 검사도 사실상 지금 칸).
- **자동 요격**: 요격기마다 resolve → play 를 반복하지 않고, `compute_intercepts` 가 (행, 열) 순으로 앞 피해를 반영해 모두 고른 뒤 노란 선을 함께 번쩍이고 피해를 한 번에 연출. 무력화되면 판정·승부 처리는 같음.
- **명령 표시**: 초록 선 + 설치 칸 테두리·`충전 1/2` 대신 R-031 의 설치 칸 초록 점선 육각 + 관측수 머리 위 `설치 1/2` (idea 원안) 유지.
- **테스트**: `test_interceptor.gd` 대신 `test_turret.gd` — 계획의 항목을 9개 테스트로 묶음 (도착 판정 `test_turret_spawn_counts_as_arrival` 추가). 요격기 두 대가 순서대로 쏘는 경우는 `compute_intercepts` 에 들어 있고 별도 테스트는 없음.
