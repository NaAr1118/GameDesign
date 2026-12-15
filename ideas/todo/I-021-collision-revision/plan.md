# I-021 구현 계획 — 충돌 규칙 개정 (회차별 밀림 방향 · 충돌 위력)

> 구현 세션은 **이 문서만 보고** 구현한다. 기획 의도·결정 이유는 같은 폴더의 [idea.md](idea.md).
> 이 문서로 판단할 수 없는 것이 생길 때만 idea.md 나 기획서를 연다.

- 기준 커밋: `89ab0f7` (main — I-019·I-018 구현 R-040 빌드 #121)
- 선행 조건: 없음
- 예상 규모: 중~대 (`CollisionResolver` 밀림 절차 재작성, 코드 약 6파일, 기획서 7개, 충돌 관련 기존 테스트 다수 기대값 수정)
- 범위: idea.md 전부 + **기획서의 낡은 문구 정리** (I-019 이후 collision.md·actions.md 에 남은 동시 이동 전제 문구)

## 시작 전 확인 (구현 세션이 맨 먼저)

```bash
git diff --stat 89ab0f7..HEAD -- game/scripts/turn game/scripts/actions game/tests design/systems/collision.md \
  design/systems/combat.md design/systems/actions.md design/systems/environment.md design/systems/roles.md design/systems/giant.md
```

- 출력이 없으면 → 이 계획대로 진행. 바뀐 파일이 있으면 그 부분만 다시 읽고 맞춘다. 게임 규칙이 달라지는 어긋남이면 사용자에게 질문.

## 완료 기준

- [ ] 위력 = ⌈차이/2⌉, 최소 1, 패자 충돌력 이하 (테스트)
- [ ] 패자가 위력만큼 칸을 이동, 부딪히면 남은 위력으로 판정, 이기면 그 칸에 들어가 멈추고 상대가 새 위력으로 (테스트)
- [ ] 회차 규칙: 1회차 진입자 반대 / 피진입자 승자 진입 방향, 2회차 ±60° 무작위, 3·4회차 빈 칸 (없으면 옆), 5회차 제거 (테스트)
- [ ] 맵 끝에서 멈춤, 첫 걸음 맵 밖은 다음 회차 방향 (테스트)
- [ ] 밀치기·돌진·암초 융기·요격기 생성에 위력 적용, 생성은 무작위 방향 (테스트)
- [ ] 거대 생명체는 질 때 1칸 (기존 테스트 유지)
- [ ] 기존 테스트 전체 통과 (기대값 수정 포함)
- [ ] 웹 검증: 여러 칸 밀림 연출, 콘솔 에러 없음
- [ ] collision.md 등 기획서의 낡은 문구 수정

## 설계 결정 (구현 방식)

| 항목 | 결정 |
|---|---|
| 위력 함수 | `static func impact(win_power: int, lose_power: int) -> int` = `clampi(ceili((win_power - lose_power) / 2.0), 1, maxi(1, lose_power))` (`CollisionResolver`). 상수 `IMPACT_DIVISOR = 2` |
| 오브젝트별 상태 (연쇄마다 초기화) | `_force: Dictionary` (밀려가는 key → 남은 위력), `_base_dir: Dictionary` (key → 이 연쇄의 기준 방향). `_hits` 는 그대로 '회차' |
| 밀림 진입점 | `_push(key, dir, force := 1)` — 고정 → `_crumble`, 강체 → `_rigid_push` (위력 무시, 지금 그대로), 사슬 → `_chain_push` (위력 무시), 그 밖 → 새 `_free_push(key, dir, force)` |
| 새 `_free_push` | `_base_dir` 가 없으면 `dir` 를 기준 방향으로 기억. `moved := 0`. 반복: ① 다음 칸 `to = pos + DIRS[dir]`. ② 맵 밖 → `moved > 0` 이면 끝 / 아니면 `dir = _next_dir(key)` (회차 증가 없이 다음 회차 방향 규칙: 2회차 규칙 → 그래도 맵 밖이면 3회차 규칙), 계속. ③ 빈 칸 → slide, `force -= 1`, `moved += 1`, `force == 0` 이면 끝. ④ 오브젝트 y → `_collide_moving(key, y, dir, force)` (아래) 결과대로 끝 또는 새 `dir`·`force` 로 계속. `_hits[key] >= REMOVE_HITS` 면 제거 후 끝 (거대·고정 제외 — 지금 `_hit` 규칙) |
| `_collide_moving(key, y, dir, force)` | 충돌 1회 (`_hit` 양쪽, 충돌 피해 기록 — 고정을 부수는 경우 제외: 지금 규칙). 비교 `force > _power(y)` (밀려가는 쪽은 남은 위력, 상대는 지금 충돌력·도착 보너스). **이김**: `clash` 이벤트, key 를 `to` 로 이동(slide)하고 **멈춤**. y 는 피진입자 패배 → 고정이면 `_crumble(y, key)`, 아니면 `_push(y, _loss_dir(y, dir), impact(force, _power(y)))`. **짐**: `bump` 이벤트, key 는 제자리. 새 방향 = `_loss_dir_mover(key)` (회차 규칙 — 아래), 새 위력 = `impact(_power(y), force)` (패자 상한 = 그 판정에서 쓴 force) → 계속 |
| 회차 규칙 함수 | `_rule_dir(key, first_dir: int) -> int`: 회차 n = `_hits[key]`. n ≤ 1 → `first_dir` (그리고 `_base_dir` 에 기억). n == 2 → 기준 방향 ±1 중 맵 안인 쪽 무작위 (둘 다 맵 밖이면 3회차 규칙). n == 3·4 → `_nearest_empty(key, pos, 기준)` (지금 함수 그대로 — 기준 방향에 가까운 빈 칸, 같은 거리 무작위), 없으면 2회차 규칙. n ≥ 5 → 제거 (호출 쪽). `first_dir` = 1회차 규칙의 방향: 진입자는 `posmod(진입 방향 + 3, 6)`, 피진입자는 승자의 진입 방향 (없으면 `_rng.randi_range(0, 5)`) |
| 겹친 칸 해소 `_resolve_group` | 주인 결정은 지금 그대로. 진 쪽 각각: 고정이면 `_crumble(key, owner)`. 진입자(도착 key)면 `first = posmod(_entry_dir(key, tile) + 3, 6)` — **주인이 도착자여도 자기 진입 반대** (지금은 주인 진입 방향 → 변경). 피진입자(도착 아님)면 주인이 도착자일 때 `_entry_dir(owner, tile)`, 아니면 무작위. 강체의 제자리 겹침 처리(몸 중심 쪽)는 지금 그대로. 위력 = 주인이 있으면 `impact(_power(owner), _power(key))`, 주인 없음(도착끼리 동점)이면 1. `_push(key, _rule_dir(key, first), force)` |
| 진입 방향 무작위 (생성) | 요격기 생성: `TurnManager._run_spawn` 이 요격기의 `start = 설치자 칸` 대신 **설치 칸 그대로** 두고 effects `entry_dir[turret] = rng.randi_range(0, 5)` 와 `arrived` 로 '도착'(+2)만 유지. 암초 융기: 지금처럼 제자리 겹침 → 피진입자 승자 방향 없음 → 무작위 (지금과 같음) |
| 밀치기 `_bash` | 이기면 `_push(target, dir, impact(_base[attacker] + ARRIVAL_BONUS, _power(target)))` (고정이면 지금처럼 `_crumble`) |
| 돌진 `resolve_dash` | 마지막 칸 승리: `r._push(o, dir, r.impact(power[mover] + bonus, r._power(o)))`. 패배: `r._push(mover, posmod(dir + 3, 6), r.impact(r._power(o), power[mover] + bonus))` |
| 강체 `_rigid_push` 의 새 칸 상대 | 지금처럼 상대가 밀림 → `_push(o, pick, impact(강체 충돌력, _power(o)))` (강체 충돌력 = `_base[k]`, 밀리는 중이라 보너스 없음) |
| 버팀 `_brace` | 상대가 대신 밀림 → `_push(o, dir, 1)` (지금과 같은 1칸 — 버팀은 승부가 아니라 위력 없음) |
| 사슬 따라오기·양보 | 지금 그대로 (1칸, 위력 무관) |
| 연쇄 정의 | 지금 그대로 (겹친 칸 하나 / 밀치기 하나 / 돌진 하나). 연쇄 시작에 `_force`·`_base_dir` 도 비움 |
| 연출 | `CollisionPlayer._slide`: 같은 캐릭터의 slide 가 같은 chain 안에서 **연달아** 오면 두 번째부터 `SLIDE_CHAIN_SEC = 0.12` + `TRANS_LINEAR` (마지막 걸음만 감속 — 다음 이벤트가 같은 캐릭터 slide 가 아니면 EASE_OUT). 새 노드 없음 |

## 코드 변경

| 파일 | 변경 | 내용 |
|---|---|---|
| `game/scripts/turn/collision_resolver.gd` | 수정 (대) | 상수 `IMPACT_DIVISOR := 2`, `static func impact(...)`. 필드 `_force`, `_base_dir`. `_resolve_tile`·`resolve_pushes`(밀치기 항목마다)·`resolve_dash` 시작에서 `_force`/`_base_dir` 비움. `_push(key, dir, force := 1)`. `_free_push(key, dir, force)` 재작성 (설계 표). 새 `_collide_moving`, `_rule_dir`, `_side_dir(key)` (2회차: 기준 ±1 맵 안 무작위, 없으면 -1). 기존 `_try_step`·`_collide` 는 `_free_push` 에서 더 쓰지 않는다 — 사슬 `_chain_push` 가 `_try_step` 을 쓰므로 **남겨 둔다** (사슬은 1칸 규칙). `_resolve_group` 의 진 쪽 방향·위력 (설계 표). `_bash`, `resolve_dash`, `_rigid_push`, `_brace` 의 `_push` 호출에 위력 인자. 파일 머리 주석의 밀림 절차 설명 갱신 |
| `game/scripts/turn/collision_player.gd` | 수정 | 상수 `SLIDE_CHAIN_SEC := 0.12`. `play()` 에서 slide 이벤트를 재생할 때 다음 이벤트가 같은 캐릭터·같은 chain 의 slide 인지 보고 `_slide(ch, to, chained: bool, last: bool)` 로 시간·감속 선택 |
| `game/scripts/turn/turn_manager.gd` | 수정 | `_run_spawn`: 요격기(`spawns` 에 있는 것)는 `start[ch] = ch.tile`, `targets` 에 넣지 않고, effects `entry_dir[ch] = rng.randi_range(0, 5)` + `arrived[ch] = ch.tile` (도착 보너스 유지 — `_arrived_effects` 가 받는 형식에 맞춤). 요격기 패배 시 진입자 규칙 = 무작위 방향의 반대 (무작위와 같음). 그 밖은 변경 없음 |
| `game/scripts/actions/dash_action.gd` | 수정 | 설명 문구 `… 마지막 칸에서 이기면 상대 밀림` → `… 마지막 칸에서 이기면 상대가 충돌 위력만큼 밀림` |
| `game/scripts/units/equipment.gd` | 수정 | `shield` 의 설명(`desc` 또는 AttackAction 설명 생성부)이 '1칸 밀침'이면 `대상을 충돌 위력만큼 밀침 (이길 때)` 로. `AttackAction._init` 의 `", 대상을 1칸 밀침"` → `", 이기면 대상을 밀침"` |
| `game/tests/test_collision.gd` 외 | 수정 | 아래 '테스트' |

## 기획서 변경

### 주 문서: `design/systems/collision.md` (대부분 교체 — 아래 순서대로)

- 머리 '관련 요청'에 `R-NNN (아이디어 [I-021](../../ideas/done/I-021-collision-revision/idea.md) — 회차 규칙·충돌 위력)` 추가.
- **목적** 문단 첫 문장 교체 (낡은 문구 정리):
  ```
  충돌은 "이동하려다 막히는 것"이 아니라, **행동 하나가 끝난 뒤 같은 칸에 겹친 오브젝트들을 떼어 놓는 규칙**이다 ([처리 순서표](turn.md)로 행동마다).
  충돌력이 센 쪽이 칸에 남고 약한 쪽이 밀려나며, **충돌력 차이가 클수록 멀리**(충돌 위력) 밀려난다. 밀려가다 부딪히면 연쇄로 충돌한다.
  ```
  이어지는 문장 '앞이 막히면 … 깔려서 제거된다', '플레이어는 …', '충돌력은 화면에서 …'는 유지하되 `(R-013)` 문장 끝에 `밀려나는 방향은 몇 번째 충돌이냐(회차)에 따라 정해진다 (I-021).` 추가.
- **수치 (상수)** 표에 행 추가: `| 충돌 위력 | ⌈(승자 − 패자) / 2⌉, 최소 1, 패자 충돌력 이하 | \`CollisionResolver.impact\`, \`IMPACT_DIVISOR\` |`
- **용어** 표:
  - `출발 칸` → `| 출발 칸 | 그 행동이 시작되기 직전에 서 있던 칸 |`
  - `원래 캐릭터` → `| 원래 캐릭터 (피진입자) | 이번 페이즈 이동 명령 없이(또는 아직 차례가 오지 않아) 그 칸에 있던 오브젝트 |`
  - `도착 캐릭터` 줄 끝에 `· 생성 오브젝트(암초 융기·요격기)도 진입 방향 무작위` 추가, 줄 머리에 `(진입자)` 표기
  - `연쇄` 줄: `겹친 칸 **하나**(또는 밀치기 하나·돌진 하나)를 해소하면서 일어나는 모든 밀림·충돌의 묶음. 회차·기준 방향·위력은 연쇄마다 새로`
  - 새 행: idea.md 용어 표의 `회차`, `기준 방향`, `충돌 위력` 세 줄
- **충돌력 적용** 표에 행 추가: `| 밀려가며 부딪히는 오브젝트 | **남은 충돌 위력** |`
- **1단계 — 이동**: 지금 문단 유지 (I-019 반영됨).
- **2단계 — 겹침 해소** 표 ③ 줄 교체:
  ```
  | ③ 진 쪽의 밀림 | 방향은 아래 '회차 규칙' 1회차 — **진입자는 자기 진입 방향의 반대**, **피진입자는 이긴 진입자의 진입 방향**(승자가 진입자가 아니거나 방향이 없으면 무작위). 거리는 **충돌 위력** (주인이 없으면 1) |
  ```
- **밀림 절차** 절 전체(표 `회차 | 고르는 방식 | …` 와 그 아래 글머리 목록)를 다음으로 교체:
  - 제목 `### 밀림 절차 — 오브젝트 X 가 방향 d · 위력 p 로 밀려날 때 (I-021)`
  - idea.md 의 `밀려날 오브젝트와 방향 (회차 규칙)` 표 + 그 아래 글머리 1줄, `충돌 위력 — 밀려나는 거리` 표를 그대로.
  - 이어서 글머리 (지금 절에서 유지할 내용 — 흩어져 있던 특수 규칙을 여기 모음):
    ```
    - 맵 밖 칸은 후보에서 제외 (벽 충돌 없음, 회차도 안 셈).
    - 거대 생명체: 사슬형은 휘어지는 밀림·따라오기·양보, 강체형은 모양 전체 1칸(한 연쇄 1회, 이후 버팀 — 상대가 대신 1칸) — 질 때는 위력과 무관하게 1칸, 5회차 제거 없음 ([거대 생명체](giant.md)).
    - 돌진은 지나가는 칸에서 이기면 상대를 밀지 않는 별도 규칙 — 마지막 칸 승리·돌진자 패배의 밀림만 이 절차 ([행동](actions.md)).
    - 고정 오브젝트는 져서 밀려나야 하면 제거되고 이긴 쪽이 남은 체력만큼 피해 ([오브젝트](objects.md)).
    - 아직 해소되지 않은 겹친 칸으로 밀려 들어가면 그 칸의 대표(충돌력 높은 순 → 원래 오브젝트 → 출발 칸 순)와 비교. 이기면 그 칸의 전원이 피진입자로 밀림, 지면 회차 규칙. 빈 칸 탐색에서 그 칸은 빈 칸이 아님.
    - 랜덤(2회차 옆·3회차 같은 거리 빈 칸·무작위 진입 방향)은 실행할 때마다 새 난수, 결과는 실행 전에 한 번 계산 → 연출과 결과가 일치. 테스트는 시드 고정.
    - 실행이 끝나면 모든 칸에 오브젝트는 최대 1개. 결과는 순수 함수(`CollisionResolver.resolve`)로 계산하고 연출은 이벤트 목록을 재생. 공격 취소(`cancel`)는 `AttackTracker` 가 밀림 한 걸음 직후에 끼워 넣음. 재생 후 맵이 계산과 다르면 오류 출력(`TurnManager._check_result`).
    ```
- **예시** 표 전체를 idea.md 의 `예시` 표로 교체 (낡은 '돌격수(7)', '자리 교환 충돌 없음' 행이 사라짐).
- **조작 / UI** 표:
  - `충돌 예상 \`!\` 마커` 줄의 `자리 교환·떠날 예정인 캐릭터의 칸은 표시 안 함.` → `떠날 예정인 캐릭터의 칸은 세지 않음(순서표에 따라 충돌할 수도 있음 — 표시는 '충돌 가능' 뜻).`
  - `실행 ③ 밀림` 줄 → `| 실행 ③ 밀림 | 다음 칸으로 미끄러짐 — 첫 칸 0.2초, 여러 칸이면 이어지는 칸마다 0.12초 (마지막 칸만 감속). 밀리는 오브젝트는 맨 위에 그려짐 |`
  - `실행 종료` 줄 `모든 연출이 끝난 뒤 턴 증가 → 배너` → `행동 하나의 연출이 끝나면 다음 행동 (순서표). 모든 행동·페이즈 종료 처리 뒤 페이즈 증가 → 턴이 바뀌면 배너`
- **미결 사항**: 마지막 줄 '비켜나는 방향 우선순위 …' 아래에 idea.md 열린 질문 2줄 추가. `랜덤 때문에 …(R-013)` 줄은 유지.
- **변경 이력**: `| 날짜 | R-NNN | 충돌 규칙 개정 (I-021): 회차 규칙(1 진입자 반대·피진입자 승자 방향 / 2 ±60° 무작위 / 3·4 빈 칸 / 5 제거), 충돌 위력 ⌈차이/2⌉(최소 1, 패자 충돌력 이하) — 위력만큼 밀려남, 밀려가며 부딪히면 남은 위력으로 판정, 맵 끝 멈춤, 생성 오브젝트 진입 방향 무작위. I-019 이후 낡은 문구 정리 |`

### 다른 문서 (틀리게 되는 줄만)

| 문서 | 바꿀 줄 (현재) | 바꿀 내용 |
|---|---|---|
| `design/systems/combat.md` 장비 목록 `shield` 행 | `… 이기면 대상 1칸 밀림(고정이면 제거) + 피해 +1 …` | `… 이기면 대상이 **충돌 위력만큼** 밀림(고정이면 제거) + 피해 +1 …` |
| `design/systems/combat.md` '처리 순서' 문단 | `… 밀치기면 새 밀치기 충돌(공격자 충돌력 +2 vs 대상, 이긴 것만 밀림 절차) …` | `… 밀치기면 새 밀치기 충돌(공격자 충돌력 +2 vs 대상, 이긴 것만 위력만큼 밀림 절차) …` |
| `design/systems/actions.md` 행동 목록 '베기 / 방패 밀치기 / 사격' 행 (낡은 문구) | `… (사거리 밖이 되면 취소, 황동 방패는 1칸 밀침)` | `… (사거리 밖이 되면 취소, 황동 방패는 충돌해 이기면 충돌 위력만큼 밀침 — [장비 / 공격](combat.md))` |
| `design/systems/actions.md` 돌진 표 '도착 칸에서 이김'·'짐' 행 | `(방향 = 돌진 방향, 지금 밀림 절차)` / `(방향 = 돌진 반대, 지금 밀림 절차)` | `(방향 = 돌진 방향, 돌진자 충돌력 +3 기준 충돌 위력만큼)` / `(방향 = 돌진 반대, 충돌 위력만큼)` |
| `design/systems/actions.md` 기존 이동 분류 표 '게걸음' 행 (낡은 문구) | `I-017 2부의 진입 방향(옛 중심 → 새 중심 근사)을 **무작위**로 (이 아이디어 구현 때)` | `진입 방향 **무작위** (I-018 에서 적용)` |
| `design/systems/actions.md` 기존 이동 분류 표 '도약' 행 (낡은 문구) | `거리 2 도약의 밀림 방향: 화면상 가장 가까운 방향 → **무작위**. 거리 1 도 무작위` | `밀림 방향 **무작위** (거리 무관, I-018 에서 적용)` |
| `design/systems/environment.md` '융기' 줄 | `… 그 칸의 오브젝트(서 있던 캐릭터·도착한 캐릭터)는 고정에 져서 밀리고 충돌 피해 2. 서 있던 캐릭터의 밀림 방향은 무작위` | `… 그 칸의 오브젝트는 암초(충돌력 9)와 충돌 — 지면 **무작위 방향**으로 **충돌 위력만큼** 밀리고 충돌 피해 2 (거대 게처럼 이기면 암초가 부서짐 — [오브젝트](objects.md))` |
| `design/systems/roles.md` 요격기 '생성' 줄 | `… 요격기는 **설치자 칸 → 설치 칸으로 '도착'한 오브젝트**로 충돌 해소 (충돌력 1 + 도착 2 = 3 — … 설치자 쪽 반대 방향으로 밀림)` | `… 요격기는 설치 칸에 **생성된 오브젝트**(도착 +2, 진입 방향 **무작위**)로 충돌 해소 (충돌력 1 + 도착 2 = 3 — 서 있던 충돌력 2 캐릭터는 무작위 방향으로 위력 1 만큼 밀어내고, 도착한 캐릭터(2+2)·암초(9)에는 져서 무작위 방향으로 밀림)` |
| `design/systems/giant.md` 강체형 공통 규칙 '밀림 (충돌에 짐)' 행 끝 | (없음) | ` 질 때는 충돌 위력과 무관하게 1칸 ([충돌](collision.md) I-021). 이길 때는 상대에게 충돌 위력을 준다` |
| `design/systems/giant.md` 사슬형 '밀림 — 살아 있는 사슬' 표 ① 행 끝 | (없음) | ` (부위는 충돌 위력과 무관하게 1칸 — I-021)` |
| `design/systems/giant.md` 새 밀치기 '이기면' 행 | `대상이 밀린다 (방향 = 공격자 칸 → 대상 칸, 지금 밀림 절차 / 강체면 모양 전체). …` | `대상이 밀린다 (방향 = 공격자 칸 → 대상 칸, 충돌 위력만큼 / 강체면 모양 전체 1칸). …` |

## 테스트

`game/tests/test_collision.gd` 에 새 순수 테스트 추가 + 기존 테스트 기대값 수정.

| 테스트 이름 | 확인 내용 |
|---|---|
| `test_impact_formula` | `impact(8, 2)` = 2 (⌈6/2⌉=3 → 상한 2), `impact(9, 6)` = 2, `impact(7, 4)` = 2, `impact(5, 5)` = 1 (최소 1), `impact(3, 0)` = 1 |
| `test_push_distance_by_impact` | 도착 8 vs 서 있는 2 → 피진입자가 승자 진입 방향으로 2칸 (넓은 곳) |
| `test_entrant_loses_bounces_back_by_impact` | 도착 4 vs 서 있는 7 → 진입자가 진입 반대로 2칸 (출발 칸 너머 1칸) |
| `test_arrivals_owner_loser_goes_own_back` | 도착끼리 6 vs 4 (같은 칸) → 진 쪽이 **자기 진입 반대**로 (지금 규칙과 다름) |
| `test_moving_wins_enters_and_stops` | 위력 2 로 밀려가다 충돌력 1 오브젝트와 부딪힘 → 그 칸에 들어가 멈춤, 상대가 같은 방향으로 위력 1 |
| `test_moving_loses_second_round_side` | 위력 1 로 밀려가다 충돌력 2 와 부딪힘 → 제자리, 기준 방향 ±60° 중 하나로 위력 1 (시드 두 개로 양쪽 확인) |
| `test_third_round_empty_then_side` | 3회차: 빈 칸이 있으면 기준 방향에 가까운 빈 칸, 없으면 옆 (충돌) |
| `test_fifth_round_removed` | 갇힘 → 5회차에 제거 (지금 `test_pinned_character_removed_on_fifth_hit` 를 새 규칙 기준으로 고쳐도 됨) |
| `test_map_edge_stops_push` | 위력 2, 1칸 뒤가 맵 끝 → 1칸 가서 멈춤. 첫 걸음이 맵 밖 → 충돌 없이 옆으로 |
| `test_bash_pushes_by_impact` | 밀치기(돌격수 6+2) vs 사수 2 → 사수 2칸 |
| `test_dash_last_and_lose_impact` | 돌진 마지막 칸 승리 → 상대 위력만큼, 패배 → 돌진자 위력만큼 반대로 |
| `test_spawn_random_direction_impact` | 요격기 생성(1+2) vs 서 있는 2 → 무작위 방향(시드 재현) 1칸. 암초 융기 vs 사수 → 무작위 방향 2칸 |
| `test_giant_loser_one_tile` | 거대 생명체 부위가 지면 위력과 무관하게 1칸 (사슬·강체 각각) |

**깨질 것으로 예상되는 기존 테스트** — 새 규칙의 기대값으로 고치고, 원래 보려던 규칙(주인 결정·연쇄·5회 제거 등)이 계속 검사되게 한다:
- `test_collision.gd`: `test_arrival_stronger_pushes_original_forward`(거리), `test_arrival_weaker_goes_back_to_start`(거리 — 차이 작으면 1 유지), `test_arrivals_stronger_owner_pushes_other_in_owner_direction`(방향 → 자기 진입 반대로, 이름도 바꿈), `test_second_try_*`·`test_third_try_*`(회차 규칙 — 3회차 빈 칸이 없을 때 '인접 무작위 충돌' 대신 '옆'), `test_front_weaker_pushed_in_chain`(밀려가던 쪽이 들어가 멈춤 + 상대 위력), `test_pinned_character_removed_on_fifth_hit`, `test_random_always_terminates_one_per_tile`(그대로 통과해야 함 — 반드시 확인), `test_execute_pushes_and_turn_advances_after_effects`(거리).
- `test_combat.gd`·`test_giant_rigid.gd`(새 밀치기 거리), `test_movement_types.gd`(돌진 마지막 칸·패배 거리), `test_environment.gd`·`test_objects.gd`(융기 밀림 거리), `test_turret.gd`(생성 방향 무작위), `test_action_order.gd`(자리 교환·같은 칸 이동 결과).
- 순수 계산 결과에 의존하는 `test_giant.gd`(사슬)는 부위 1칸이라 그대로일 것 — 실패하면 상대 위력(부위가 이길 때) 때문인지 확인.

## 웹 검증 시나리오

`VERIFY_QUERY='?seed=1&env=off&eel=off&crab=off&order=돌격수' node tools/verify_web.js <scratchpad>/shots steps.json`

```json
[
  {"waitIdle": true},
  {"arrange": {"돌격수": [4, 4], "유적 파수기": [5, 4]}},
  {"click": {"unit": "돌격수"}},
  {"click": {"button": "도약"}},
  {"click": {"tile": [5, 4]}},
  {"click": {"button": "명령 실행"}, "clip": "multi_push", "ms": 2500},
  {"waitIdle": true, "state": "after_push", "shot": "after_push"}
]
```

- 돌격수 도착 8 vs 파수기 3 → 위력 ⌈5/2⌉ = 3 → 상한 3 → 파수기가 무작위 방향(도약)으로 최대 3칸. `after_push` 상태에서 파수기와 (5,4) 의 거리가 1~3 인지, 클립에서 첫 칸 감속 없이 이어 미끄러지는지 확인.
- `arrange` 는 web_debug 의 기존 단계 (대기 상태에서 배치 변경). 콘솔 에러 없음.

성능: 밀림 연출 변경 → `node tools/perf_web.js` 1회, 문제없으면 `--save`.

## 작업 순서

1. `impact` + 순수 테스트.
2. `_free_push` 재작성 (`_collide_moving`, `_rule_dir`, `_side_dir`, 맵 끝) → 새 순수 테스트로 굳힌다 (가장 위험).
3. `_resolve_group` 진 쪽 방향·위력, `_bash`·`resolve_dash`·`_rigid_push` 위력 인자.
4. `TurnManager._run_spawn` 요격기 무작위 진입.
5. 전체 테스트 → 깨진 테스트 분류·기대값 수정.
6. `CollisionPlayer` 연속 slide 연출, 행동 설명 문구.
7. 기획서 → 빌드 → verify_web → perf_web.

## 위험 · 주의

- **무한 반복**: 밀려가다 진 쪽이 계속 새 위력(최소 1)으로 움직이므로, 회차(`_hits`)가 매 충돌마다 늘어 5회차에서 반드시 끝나야 한다 — 거대 생명체·고정은 `_hit` 제거 대상이 아니므로, 이들과의 반복 충돌은 상대(일반 오브젝트) 쪽 회차가 늘어 끝난다. `test_random_always_terminates_one_per_tile` 를 여러 시드로 돌려 확인. 사슬 깊이 한도 `CHAIN_DEPTH_LIMIT` 은 그대로.
- **위력 상한의 기준**: '패자가 그 판정에서 쓴 충돌력' — 밀려가던 쪽이 졌을 때는 남은 위력이 상한이다 (원래 충돌력이 아님).
- **겹친 채 끝나지 않게**: 밀려가던 쪽이 이기면 그 칸에 들어가고 상대는 반드시 비킨다(위력 최소 1). 상대가 갈 곳이 없어 5회차 제거되면 칸이 빈다. 마지막에 `_occ` 한 칸 한 명 검사를 순수 테스트로.
- 사슬형 `_chain_push` 는 `_try_step`(지금 1칸 규칙)을 쓴다 — 바꾸지 말 것 (거대는 1칸).
- 2회차 '옆' 칸에 오브젝트가 있으면 그쪽으로 밀려가며 충돌 (`_collide_moving` — 3회차가 됨). 지금 2차 시도와 같은 흐름.

## 열린 질문

- 없음 (수치·진입자 튕김 거리는 idea 의 열린 질문 — 플레이 후)

## 계획 대비 변경 (구현 세션이 done 으로 옮길 때 채움)

- 없음
