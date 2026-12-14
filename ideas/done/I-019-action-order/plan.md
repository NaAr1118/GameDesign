# I-019 + I-018 구현 계획 — 처리 순서(토큰 순서표) + 이동 유형

> 구현 세션은 **이 문서만 보고** 구현한다. 기획 의도·결정 이유는 [I-019 idea.md](idea.md), [I-018 idea.md](../I-018-movement-types/idea.md).
> 이 문서로 판단할 수 없는 것이 생길 때만 idea.md 나 기획서를 연다.

- 기준 커밋: `97cc7c5` (main — I-017 1·2부 구현 완료, R-038 빌드 #115)
- 선행 조건: 없음
- 예상 규모: **대** (수행 단계 재작성. 코드 약 16파일, 기획서 11개, 기존 게임 테스트 다수 순서 고정)
- 범위: I-019 전부 + I-018 전부 (이동 유형 표기, 도약·게걸음 무작위 진입 방향, 여러 칸 일반 이동, 돌진, 시험용 장비·`?equip`). I-020 영웅의 기상은 제외

## 시작 전 확인 (구현 세션이 맨 먼저)

```bash
git diff --stat 97cc7c5..HEAD -- game/scripts game/tests tools/perf_web.js design/
```

- 출력이 없으면 → 이 계획대로 진행.
- 바뀐 파일이 있으면 → 그 파일의 해당 부분만 다시 읽고, 계획과 어긋나는 곳을 고쳐서 진행. 게임 규칙이 달라지는 어긋남이면 사용자에게 질문.

## 완료 기준

(I-019)
- [x] 수행 단계 시작에 순서표 생성: 토큰(기본 1, 이동 +1) 정렬 → 동점 무작위 → 재배치(토큰 뽑기), 시드 재현 (테스트) (`test_queue_sort_and_ties`, `test_queue_example_from_idea`, `test_queue_recorded_and_tokens`)
- [x] 토큰 뽑기 확률이 `1/(2+차이)` (많은 시행 통계 테스트) (`test_draw_probability`)
- [x] 행동이 순서대로 하나씩 효과 끝까지 처리 (공격이 이동보다 먼저면 원래 칸에서 맞음, 나중이면 이동 뒤) (테스트) (`test_attack_before_move_hits_old_tile`)
- [x] 자리 교환이 먼저 움직인 쪽 기준으로 충돌 (테스트) (`test_swap_collides_first_mover`)
- [x] 앞 행동으로 무력화된 행동자의 행동은 `취소` (테스트) (`test_incapacitated_actor_cancelled`)
- [x] 암초 융기가 순서표 맨 앞, 요격기 생성이 설치자 차례 (테스트) (`test_reef_rise_before_queue`, `test_install_on_installer_turn`)
- [x] `?order=` 로 순서 고정, 웹 디버그 상태 `order` (`test_equip_param`(파싱), 웹 검증 상태 `order: [사수, 돌격수, 척탄수#1, 척탄수#2, …]`)
- [x] 기존 테스트 전체 통과 (필요한 곳은 순서 고정·기대값 수정) (234 passed (순서 의존 시나리오는 `_force_order`, 동시성에 기댄 깔림 시나리오는 도약으로 고침))
(I-018)
- [x] 모든 이동 행동이 유형을 가지고 툴팁에 표시 (`test_move_type_tooltips`)
- [x] 도약(게걸음 포함)의 밀림 방향이 무작위 (시드 재현) (테스트) (`test_leap_random_direction`, `test_rigid_step_random_direction`)
- [x] 여러 칸 일반 이동: 칸마다 조각으로 순서표에, 도중에 밀려나면 중단 (테스트) (`test_path_move_pieces`, `test_path_interrupt_skips_rest`, `test_queue_pieces_keep_order`)
- [x] 돌진: 이김(통과 + 돌파 피해) / 도착 칸 이김(밀림) / 짐(종료 + 밀려남), 매 칸 +3, 맵 끝·고정 오브젝트 (테스트) (`test_dash_win_pass_through`, `test_dash_win_last_pushes`, `test_dash_lose_stops`, `test_dash_map_edge_and_reef`, `test_dash_in_game`)
- [x] `?equip=` 로 행군 장화·돌진 다리를 달아 웹에서 경로·방향 지정 후 실행 (웹 검증 — 돌진 방향 미리보기·행군 경로 화살표 후 실행, `expect` 돌격수 (4,3)·척탄수 (4,6))
(공통)
- [x] verify_web 시나리오 확인, 콘솔 에러 없음, perf 측정·기준값 갱신 (위 웹 검증, perf 측정·기준값 갱신)

## 설계 결정 (구현 방식)

| 항목 | 결정 |
|---|---|
| 순서표 계산 | 새 순수 클래스 `ActionQueue` (`turn/action_queue.gd`). 입력 = 항목 목록 `{ key: 항목 id, actor, tokens, group: 같은 행동 묶음 id, piece: 조각 번호 }`, 난수, 고정 순서(선택). 출력 `{ order: [항목], log: [{ challenger, defender, won }] }`. 화면·노드를 건드리지 않음 (테스트는 문자열 키) |
| 정렬 | ① 무작위 섞기(rng) → ② 토큰 내림차순 **안정 정렬** → ③ 같은 group 의 조각들을 그 group 이 차지한 자리들에 조각 번호 순으로 다시 배치 (조각 순서 유지) |
| 재배치 | i = 1 … n−1: `order[i]` 가 `order[i−1]` 에 도전. 같은 group 이면 건너뜀. `ActionQueue.draw(t_front, t_back, rng) -> bool` (뒤 승리 여부) 이 true 면 교환. 한 번 훑기 (교환된 행동이 다시 더 앞으로 가지는 않음: i 는 계속 증가). 도전 판정은 이 함수 하나 — I-020 이 나중에 여기에 '패배 → 승리' 확률을 끼운다 |
| 토큰 뽑기 | 앞 토큰 a, 뒤 토큰 b. 주머니 = 앞 `1 + max(0, a−b)` 개, 뒤 `1 + max(0, b−a)` 개 → `rng.randi_range(0, 합−1)` 이 뒤 몫이면 뒤 승 |
| 토큰 값 | `CharacterAction.order_tokens() -> int` = `ActionQueue.BASE_TOKEN (1)` + (`move_type != ""` 이면 `MOVE_TOKEN_BONUS (1)`) |
| 고정 순서 | `TurnManager.order_override: Array[String]` (행동자 `display_name` 목록, 거대 생명체는 생명체 이름). 목록에 있는 행동자의 항목을 그 순서로 맨 앞에(조각은 연속으로), 나머지는 기본 규칙. 웹 `?order=이름,이름` → main 이 설정. 테스트는 `GameTest._force_order(main, [이름…])` |
| 처리 루프 | `TurnManager.execute_phase` 를 **순서표를 차례로 처리**하는 구조로 재작성 (아래 '상태 흐름'). 계산은 지금의 순수 함수들(`CollisionResolver.resolve`, `compute_attacks`, `apply_detects`, `AttackTracker.track`)을 **행동 하나 단위로** 호출해 재사용 |
| 도착 보너스 유지 | `TurnManager._phase_arrived: Dictionary` (캐릭터 → 이번 페이즈 이동 도착 칸). `CollisionResolver.resolve` 의 effects 에 `"arrived"` 로 넘겨 시작 상태의 `_arrived` 에 미리 넣는다 (그 칸에 아직 있으면 +2). 결과의 `arrived` 로 갱신. `compute_attacks` 의 `arrived` 인자에도 그대로 |
| 사거리 재계산 | 아직 차례가 오지 않은 공격·수리·탐지·설치와 충전 준비 중인 행동을 `_pending` 목록으로 두고, **행동 하나의 충돌 이벤트마다** `AttackTracker.track(그 행동 전 위치, 그 행동의 이동 목표, 이벤트, _pending 입력)` → 취소된 것은 `_pending` 에서 영구 제거 (취소 이벤트는 연출 이벤트 사이에 끼워 재생 — 지금과 같음) |
| 차례 시작 검사 | 행동자가 맵에 없음 → 조용히 건너뜀. 무력화·장비 파괴(`can_use_action` false) → `취소` 글자. 오브젝트 대상 제거 → `취소`. 공격·수리·탐지·설치는 `_pending` 에서 이미 취소됐으면 건너뜀 |
| 즉시 판정 | 행동 하나가 끝날 때마다 `_remove_broken_structures`, `outcome = judge(...)`, 승부 나면 `_end_game()` 후 return |
| 이동 유형 | `CharacterAction.move_type: String` — `""`(이동 아님) / `"normal"` / `"leap"` / `"dash"`. MoveAction·SwimAction·PathMoveAction = normal, LeapAction·RigidStepAction = leap, DashAction = dash. 툴팁 첫 줄 끝 `· 일반 이동` / `· 도약` / `· 돌진` |
| 도약 진입 방향 | 도약(LeapAction)·게걸음 평행 이동의 착지 차례에 `rng.randi_range(0, 5)` 한 번 → effects `entry_dir` 에 그 행동의 모든 이동 키(게걸음은 모든 칸)로. 제자리 회전 게걸음은 지금처럼 칸마다 중심 → 칸. `CollisionResolver` 는 이미 `entry_dir` 를 주인 방향·진 쪽 반대 방향에 쓴다 (변경 없음). `approx_direction` 은 남겨 두되 도약에서는 쓰지 않음 |
| 여러 칸 일반 이동 | `PathMoveAction extends MoveAction` (`max_steps`). `Order.path: Array[Vector2i]` (출발 칸 제외, 1~max_steps 칸). 순서표 항목은 조각 k (0부터) 마다 하나, 목표 = `path[k]`. 조각 k ≥ 1 차례에 `actor.tile != path[k−1]` 이면 그 Order 의 남은 조각을 모두 건너뜀 (중단) |
| 돌진 | `DashAction extends MoveAction` (`distance`, `breach_damage`, `charge_bonus = 3`). `Order.path` = 명령 시점에 방향으로 맵 안인 칸들 (최대 distance, 맵 끝에서 잘림). 순서표 항목 하나. 계산은 새 순수 함수 `CollisionResolver.resolve_dash(...)` (아래) |
| 시험용 장비 | CATALOG `trek_boots`(행군 장화, 체력 3, `path_move` 2칸), `dash_legs`(돌진 다리, 체력 3, `dash` 2칸·돌파 2). 아무에게도 기본 지급하지 않음. `?equip=이름:장비id[;이름:장비id]` → 그 캐릭터의 **첫 MoveAction 장비 슬롯**을 교체 |
| 연출 | 행동마다 차례 재생. 이동 트윈은 지금 시간 그대로, 행동 사이 `TurnManager.ACTION_GAP = 0.08` 초. 순서 번호·도전 연출 없음 (결과만) |

## 코드 변경

| 파일 | 변경 | 내용 |
|---|---|---|
| `game/scripts/turn/action_queue.gd` | 신규 | `class_name ActionQueue extends RefCounted`. 상수 `BASE_TOKEN = 1`, `MOVE_TOKEN_BONUS = 1`. `static func build(entries: Array, rng: RandomNumberGenerator, forced: Array = []) -> Dictionary` (설계 표의 정렬·고정 순서·재배치), `static func draw(front_tokens: int, back_tokens: int, rng) -> bool`, `static func win_chance(front_tokens, back_tokens) -> float` (테스트·툴팁용 `(1+max(0,b−a)) / (2+|a−b|)`) |
| `game/scripts/actions/character_action.gd` | 수정 | `var move_type := ""`, `func order_tokens() -> int`, `func type_text() -> String` (`일반 이동`/`도약`/`돌진`/""). `description` 첫 줄에 붙이는 것은 각 행동 `_init` 에서 |
| `game/scripts/actions/move_action.gd` | 수정 | `move_type = "normal"`. 설명 첫 줄 끝 `· 일반 이동` |
| `game/scripts/actions/leap_action.gd` | 수정 | `move_type = "leap"`. 설명의 '충돌·도착 보너스' 뒤에 `밀림 방향 무작위` |
| `game/scripts/actions/swim_action.gd` · `rigid_step_action.gd` | 수정 | 헤엄 `normal`, 게걸음 `leap` |
| `game/scripts/actions/path_move_action.gd` | 신규 | `class_name PathMoveAction extends MoveAction`. id `path_move`, 이름 `행군`, `max_steps`. `get_target_tiles(map, actor)` = 인접 맵 안 칸 (첫 칸 고르기용). `next_tiles(map, actor, path) -> Array[Vector2i]` = `path` 마지막 칸(없으면 actor.tile)의 인접 맵 안 칸 중 출발 칸·path 에 없는 칸. `execute(map, actor, target)` = 1칸 이동 (부모와 같음 — TurnManager 가 조각 목표를 넘김) |
| `game/scripts/actions/dash_action.gd` | 신규 | `class_name DashAction extends MoveAction`. id `dash`, 이름 `돌진`, `distance`, `breach_damage`, `CHARGE_BONUS = 3`. `get_target_tiles` = 인접 맵 안 칸 (방향 고르기). `dash_path(map, from, dir) -> Array[Vector2i]` (맵 끝에서 잘림). `execute_dash(map, actor, steps: Array)` = `resolve_dash` 의 이동 기록대로 칸마다 트윈 (`DASH_STEP_SEC 0.12`) |
| `game/scripts/units/equipment.gd` | 수정 | CATALOG `"trek_boots": { "name": "행군 장화", "hp": 3, "action": "path_move", "role": "common" }`, `"dash_legs": { "name": "돌진 다리", "hp": 3, "action": "dash", "role": "common" }`. `make()` 에 `"path_move"` → `PathMoveAction.new(TREK_STEPS 2)`, `"dash"` → `DashAction.new(DASH_DISTANCE 2, DASH_BREACH 2)` |
| `game/scripts/units/character.gd` | 수정 | `func replace_move_gear(id: String) -> bool` — 첫 `action is MoveAction` 장비를 `Equipment.make(id)` 로 바꾸고 `actions` 다시 만듦·`refresh_state()` |
| `game/scripts/turn/order.gd` | 수정 | `var path: Array[Vector2i] = []` (여러 칸 이동·돌진). `describe()`: 행군 `행군 → (열, 행) (N칸)`, 돌진 `돌진 → 방향 (열, 행)` |
| `game/scripts/turn/collision_resolver.gd` | 수정 | ① effects `"arrived": {key: 칸}` → `_resolve` 시작에 `_arrived` 로 복사 (그 key 의 시작 칸과 같을 때만). ② `static func resolve_dash(start, mover, path: Array, dir: int, power, tiles, rng, effects, bonus := 3) -> Dictionary`: `_pos/_occ` 를 start 로 채우고 path 를 차례로 — 칸 c 가 비었으면 slide. 다른 키가 있으면 충돌 1회(`_hit`, 충돌 피해 기록): 돌진자 `_base[mover] + bonus` > 상대 `_power` (고정 포함, 동점은 상대 승) 이면 승 — c 가 **마지막 칸이 아니면** `clash` 이벤트 + `_crash_log` 에 `{ target: 상대, source: mover, amount: breach(effects.breach), breach: true }` 기록, 상대는 그대로, 돌진자는 c 로 slide 하고 계속 (그 칸 위를 지나감 — 다음 칸으로 넘어가면 겹침 없음). **마지막 칸이면** c 로 들어가고 상대를 `_push(상대, dir)` (고정이면 `_crumble`, 강체·사슬 분기 그대로) + 돌파 피해 기록. 패배 → `bump` 이벤트, 돌진자는 c 에 들어간 것으로 놓고(`_move`) `_push(mover, posmod(dir + 3, 6))` 후 종료. 결과 형식은 `resolve` 와 같음 (`positions`, `events`, `crash`, `arrived`: 돌진자 최종 칸이 마지막 칸이면 도착) |
| `game/scripts/turn/turn_manager.gd` | 수정 (대) | 아래 '상태 흐름' 대로 `execute_phase` 재작성. 새 필드 `order_override: Array[String]`, `last_queue: Array` (마지막 순서표 — 디버그), `_phase_arrived`, `_pending`. 새 함수: `build_queue(orders) -> Array` (항목 만들기: 행동마다 1개, PathMoveAction 은 조각 수만큼, 토큰 = `order.action.order_tokens()`, group = Order), `_run_move(entry, map)`, `_run_dash(order, map)`, `_run_attack(order, map)`, `_run_repair`, `_run_detect`, `_run_install`, `_apply_crash(map, crash: Array)` (crash_attacks → compute_attacks → AttackPlayer → 구조물 제거 → judge, 지금 '밀침 충돌 피해' 블록을 함수로), `_track(start, moves, events) -> Array` (_pending 갱신 + 취소 이벤트 끼운 이벤트 반환), `_turn_ok(entry) -> bool` (차례 시작 검사). `move_targets(orders)` 는 예측(`predict_collisions`)·테스트용으로 남기되, 실행에서는 `move_targets_for(order, piece)` (행동 하나의 목표: 1칸 이동·도약 = actor → target, 행군 = actor → path[piece], 헤엄 = 지금 규칙의 모든 부위, 게걸음 = 모든 칸) 를 쓴다. `rigid_entry_dirs` 는 평행 이동이면 `rng` 무작위 한 방향으로 (함수에 rng 인자 추가). `compute_collisions(map, orders, rng, spawns)` 는 행동 하나 단위 호출을 위해 `effects.arrived = _phase_arrived` 를 받도록 인자 추가 |
| `game/scripts/turn/attack_resolver.gd` | 수정 | 없음 (공격 하나씩 호출). 피해 적용 순서 '공격자 칸 (행, 열)' 정렬은 공격 하나면 의미 없음 — 그대로 둠 |
| `game/scripts/turn/attack_tracker.gd` | 수정 | 없음 (행동 하나 단위로 호출). 단, 첫 `_check(pos, …, null)` 이 행동마다 전원 검사하므로 비용이 작음을 확인 |
| `game/scripts/main.gd` | 수정 | ① `?order=` → `turns.order_override = parse_order(query)`, `?equip=` → `parse_equip(query)` 결과로 `replace_move_gear`. ② 행군 대상 지정: `State.TARGETING` 유지, `pending_path: Array[Vector2i]`. `choose_target(hex)`: pending_action 이 PathMoveAction 이면 hex 가 현재 하이라이트에 있으면 path 에 추가 → `path.size() == max_steps` 면 접수, 아니면 `next_tiles` 로 하이라이트 갱신·경로 미리보기. path 의 마지막 칸을 다시 클릭하면 그 길이로 접수. 우클릭/ESC 는 지금처럼 취소. ③ 돌진: hover 한 인접 칸 방향의 `dash_path` 를 미리보기, 클릭 시 `Order.new(...)` 에 `path = dash_path` 로 접수. 안내 문구 `행군: 경로를 한 칸씩 고르세요 (최대 2칸, 마지막 칸 다시 클릭 = 여기까지)`, `돌진: 방향을 고르세요` |
| `game/scripts/hex/hex_map.gd` | 수정 | `set_order_arrows` 의 이동 항목에 선택 원소 `path` (4번째) — 있으면 출발 → path 칸들을 잇는 꺾인 화살표(행군 노랑) / 직선 굵은 화살표(돌진, 폭 1.5배). `show_path_preview(cells: Array)` / `hide_path_preview()` — 대상 지정 중 경로·돌진 미리보기 (주황 반투명 채움, 메시 1개 위치·내용 교체, 매 프레임 갱신 없음) |
| `game/scripts/ui/order_view.gd` | 수정 | 명령 → 화살표 항목 만들 때 Order.path 전달. 툴팁의 유형 표기는 action.description 에 이미 포함 |
| `game/scripts/debug/web_debug.gd` | 수정 | 상태에 `"order": [행동자 이름(조각이면 "이름#k")…]` (= `turns.last_queue`) |
| `game/tests/game_test.gd` | 수정 | `_force_order(main, names: Array)` 도우미 (`turns.order_override`). 기존 `_execute` 는 그대로 |
| `tools/perf_web.js` | 수정 | 기존 구간은 `?order=` 로 순서를 고정해 측정 안정화. 구간 이름·수는 그대로 |

### 상태 흐름 (새 `execute_phase`)

```
0. 페이즈 사이 충전 취소 검사 (지금 그대로) → orders = get_all_orders()
1. carry(충전 준비 중) 와 firing(이번 페이즈 효과) 로 나눔
   _pending = firing 의 공격·수리·탐지·설치 + carry 의 공격·수리·탐지·설치·게걸음(목표 거리) 의 Tracker 입력
   _phase_arrived = {}
2. 암초 융기 (I-014): due 면 생성 → compute_collisions(이동 없음) → 솟는 연출 + 충돌 재생 → _apply_crash → 판정
3. queue = ActionQueue.build(build_queue(firing), rng, order_override) → last_queue
4. for entry in queue:
     if not _turn_ok(entry): continue        (제거·무력화·장비 파괴·대상 제거·_pending 취소 → 취소 글자/건너뜀)
     match 행동:
       이동(1칸·도약·헤엄·게걸음·행군 조각) → _run_move: 목표 = move_targets_for, effects.entry_dir(도약 무작위),
            resolve → 이동 트윈 + _track 으로 취소 끼운 충돌 재생 → _phase_arrived 갱신 → _apply_crash
       돌진 → _run_dash: resolve_dash → 칸마다 트윈 + 충돌 재생 → _apply_crash (돌파 피해 포함)
       공격 → _run_attack: _pending 에서 빼고 compute_attacks([그 공격], _phase_arrived) → AttackPlayer → 구조물 제거
            → 판정 → 밀침(밀치기) 충돌 재생 (_track) → bash_wins·밀침 충돌 피해 → _apply_crash
       수리 → compute_attacks([], …, [그 수리]) → AttackPlayer
       탐지 → apply_detects(map, [그 명령]) → DetectPlayer
       설치 → _install_turrets(map, [그 명령], {}) → compute_collisions(spawns) → 솟는 연출 + 충돌 재생 → _apply_crash
     판정 (승부 나면 _end_game, return) → ACTION_GAP 대기
5. 페이즈 종료 (지금 그대로: 풍화 → 구조물 제거 → 자동 요격 → 충전 취소 → 무력화 카운트 → carry 넘김 → 표식·환경 나이 → 페이즈 +1)
```

- 수리는 지금 '피해 뒤 동시'였지만 이제 차례대로. 같은 장비에 수리 둘이면 각각 적용 (최대까지) — 결과는 합산과 같다.
- `_check_result` 는 행동마다 (그 행동 결과 위치와 맵 비교).
- 게걸음 충전 중 목표 거리 재계산은 지금처럼 `_pending` 의 tile 항목 (min 0, max 3).

### 수치 (상수로 둘 것)

| 이름 | 값 | 위치 |
|---|---|---|
| 기본 토큰 · 이동 가산 | 1 · +1 | `ActionQueue.BASE_TOKEN / MOVE_TOKEN_BONUS` |
| 행동 사이 간격 | 0.08초 | `TurnManager.ACTION_GAP` |
| 돌진 도착 보너스 | +3 | `DashAction.CHARGE_BONUS` |
| 행군 장화 칸 수 | 2 | `Equipment.TREK_STEPS` |
| 돌진 다리 칸 수 · 돌파 피해 | 2 · 2 | `Equipment.DASH_DISTANCE / DASH_BREACH` |
| 돌진 한 칸 시간 | 0.12초 | `DashAction.DASH_STEP_SEC` |

## 기획서 변경

### 주 문서: `design/systems/turn.md`

- 머리 '관련 요청'에 `R-NNN (아이디어 [I-019](../../ideas/done/I-019-action-order/idea.md) 처리 순서, [I-018](../../ideas/done/I-018-movement-types/idea.md) 이동 유형)` 추가. 코드 줄에 `game/scripts/turn/action_queue.gd` 추가.
- 용어 표 '수행 단계', '처리 순서' 두 줄을 교체:
  ```
  | 수행 단계 | 명령이 수행되는 부분. 수행 단계 시작에 **처리 순서표**를 만들고 그 순서대로 행동을 하나씩 끝까지 처리 (아래 '처리 순서') |
  | 처리 순서 | 암초 융기 → 순서표의 행동을 차례로 (행동마다: 이동이면 이동 + 충돌 해소 + 충돌 피해, 공격이면 피해 + 무력화 + 밀침 + 밀침 충돌 피해, 수리·탐지·설치는 그 효과) → 페이즈 종료(구조물 풍화 → 자동 요격 → 무력화·승패 판정) |
  ```
- '턴 · 페이즈 흐름' 블록의 `'명령 실행' → 수행 단계: 이동 일제 실행 → 충돌 해소 → 공격 판정(효과 페이즈인 공격만)·수리·무력화·밀침` 줄을 `'명령 실행' → 수행 단계: 처리 순서표 결정 → 암초 융기 → 순서표대로 행동을 하나씩 끝까지 (효과 페이즈인 것만)` 로.
- 충전 행동 표 '효과 시점' 줄 `… 페이즈 s+N−1 수행 단계의 공격(수리) 처리에서 **효과** …` → `… 페이즈 s+N−1 수행 단계에서 **그 행동의 차례에 효과** (순서표에 들어감) …`.
- '턴 · 페이즈 흐름' 절 뒤에 새 절 **`## 처리 순서표 (I-019)`** — idea.md 의 `처리 순서 결정`, `토큰 뽑기` (확률표·예 포함), `순서대로 처리` 표를 그대로 옮기고, 끝에 한 줄:
  ```
  - 구현: `ActionQueue.build` (순수, 시드 재현). 테스트·검증용 `?order=이름,이름` (그 행동자들을 그 순서로 맨 앞에), 웹 디버그 상태 `order`.
  ```
- 조작 / UI 표에 `| 명령 실행 | 행동이 순서표대로 **하나씩** 재생 (순서 번호 표시 없음, 행동 사이 0.08초) |` 추가.
- 미결 사항에 idea.md 열린 질문 3줄.
- 변경 이력: `| 날짜 | R-NNN | 처리 순서표 (I-019): 토큰(기본 1·이동 +1) 정렬 → 동점 무작위 → 바로 앞 도전 재배치(토큰 뽑기), 행동을 차례로 효과 끝까지, 암초 융기 맨 앞·설치는 설치자 차례, 즉시 판정, ?order. 이동 유형 (I-018): 일반 이동·도약·돌진 표기, 도약 밀림 방향 무작위, 행군(여러 칸, 조각·중단)·돌진(+3, 통과·돌파 피해·패배 종료), 시험용 장비 ?equip |`

### 다른 문서 (틀리게 되는 줄만)

| 문서 | 바꿀 줄 (현재) | 바꿀 내용 |
|---|---|---|
| `design/systems/actions.md` 머리 '상태' | `✅ 구현 (이동 1종)` | `✅ 구현 (이동 유형: 일반 이동 · 도약 · 돌진 — I-018)` |
| `design/systems/actions.md` 목적 문단 | `… → \`명령 실행\` 시 일제 실행 순서로 진행된다` | `… → \`명령 실행\` 시 처리 순서표대로 하나씩 진행된다 ([턴](turn.md))` |
| `design/systems/actions.md` 행동 목록 '이동' 행 끝 칸 | `사거리 1칸 고정. 접수 시 화살표 표시` | `일반 이동. 접수 시 화살표 표시` |
| `design/systems/actions.md` 행동 목록 '도약' 행 | `… 도착은 이동과 같음 (충돌, 도착 보너스 +2)` | `… 도착은 이동과 같음 (충돌, 도착 보너스 +2). **밀림 방향 무작위** (도약 유형)` |
| `design/systems/actions.md` 행동 목록 | (없음) | 두 행 추가: `\| 행군 (행군 장화, 시험용) \| 경로 — 인접 칸을 차례로 최대 2칸 \| 1칸 이동을 칸마다 조각으로 순서표에. 도중에 밀려나면 중단 \| 일반 이동. \`?equip=이름:trek_boots\` \|`, `\| 돌진 (돌진 다리, 시험용) \| 인접 칸으로 방향 선택 → 그 방향 2칸 (맵 끝에서 잘림) \| 칸마다 충돌 (돌진자 +3): 이기면 상대 그 자리 + 돌파 피해 2 후 계속, 마지막 칸에서 이기면 상대 밀림, 지면 즉시 멈추고 그 칸에서 밀려남 \| 돌진. \`?equip=이름:dash_legs\` \|` |
| `design/systems/actions.md` 행동 목록 앞 | (없음) | `이동 유형` 표: idea I-018 의 `이동 유형` 표 + `기존 이동의 분류` 표를 그대로 |
| `design/systems/actions.md` 미결 사항 | `- 이동력(여러 칸 이동), 지형 이동 비용 미정.` | `- 행군·돌진의 실제 사용자와 수치 (지금은 시험용 장비). 지형 이동 비용 미정.` |
| `design/systems/collision.md` '1단계 — 이동' 절 본문 | `접수된 모든 이동이 **동시에 끝까지** 진행된다. 막히는 일이 없다. 자리 교환(…), 회전 이동(…), 떠나는 캐릭터의 칸으로 들어가는 이동은 겹침이 생기지 않는다.` | `이동은 [처리 순서표](turn.md)의 차례대로 **하나씩** 진행된다. 행동 하나의 이동(헤엄·게걸음은 모든 부위)이 끝까지 간 뒤 그 행동으로 생긴 겹침을 아래 2단계로 해소한다. 아직 차례가 오지 않은 캐릭터는 제자리에 있으므로, 자리 교환·떠나는 칸으로 들어가는 이동도 먼저 움직인 쪽이 충돌한다.` |
| `design/systems/collision.md` 용어 '도착 캐릭터' 줄 | `이번 턴 **이동 명령으로** 그 칸에 들어온 캐릭터. 진입 방향 = 출발 칸 → 그 칸` | `이번 페이즈 **이동 명령으로** 그 칸에 들어온 캐릭터 (먼저 차례가 온 이동도 그 칸에 있는 동안 계속 도착). 진입 방향 = 출발 칸 → 그 칸, **도약은 무작위 6방향 중 하나** (착지마다 한 번, 시드 재현)` |
| `design/systems/collision.md` ③ 밀림 방향 줄 끝 | `거리 2 도약의 진입 방향은 화면상 각도가 가장 가까운 방향 ([역할군](roles.md))` | `도약의 진입 방향은 무작위 ([행동](actions.md) 이동 유형)` |
| `design/systems/collision.md` 실행 연출 '실행 ① 이동' 줄 | `모든 캐릭터가 대상 칸 **중심까지** 동시에 이동(0.25초). 겹친 칸은 겹쳐 보임` | `차례가 온 행동의 캐릭터가 대상 칸 **중심까지** 이동(0.25초). 겹친 칸은 겹쳐 보인 뒤 해소` |
| `design/systems/collision.md` 밀림 절차 절 첫머리 | (없음) | `- 돌진([행동](actions.md))은 칸마다 충돌하며 진 상대를 밀지 않는 별도 규칙 — 마지막 칸 승리와 돌진자 패배의 밀림만 이 절차를 쓴다.` |
| `design/systems/combat.md` '처리 순서' 절 전체 (1~8 번 목록) | 1 이동 … 8 페이즈 증가 | `행동은 [처리 순서표](turn.md)의 차례대로 하나씩 효과 끝까지 처리된다. 공격 하나의 처리: 사거리 확인(벗어났으면 취소) → 피해(아래 '피해 분배') → 무력화·해제 판정 → 밀치기면 충돌·밀림 → 밀침 충돌 피해. 수리는 그 차례에 장비 체력 +2. 충전 중인 공격은 효과 페이즈에만 순서표에 들어간다.` + 상황 표는 유지하되 '같은 대상을 여러 명이 공격' 행을 `순서표 차례대로 하나씩. 앞 공격으로 무력화되면 뒤 공격은 맞지 않음` 으로 |
| `design/systems/objects.md` '적용 시점' 줄 | `이동 충돌의 피해는 **공격 판정과 함께** (처리 순서 3 …). 밀침 중 충돌의 피해는 **밀침이 끝난 뒤** 한 번 더 판정.` | `충돌 피해는 **그 충돌을 일으킨 행동의 처리 끝**에 판정 (이동·밀치기·돌진 모두, 공격과 같은 부위 피해 규칙 — 가죽 비행복 −1, 최소 1).` |
| `design/systems/environment.md` '융기' 줄 | `그 페이즈 수행 단계의 **이동과 동시**에 실제 칸에 암초 생성 (… 다른 이동과 함께 충돌 해소) …` | `그 페이즈 수행 단계의 **처리 순서표 맨 앞**(첫 행동 전)에 실제 칸에 암초 생성 (\`HexMap.add_stacked\` 로 겹쳐 놓고 충돌 해소) …` (나머지 문장 유지) |
| `design/systems/roles.md` 48~49 줄 | `- 도약은 처리 순서의 **이동**에서 다른 이동과 동시에 실행 …` / `- 거리 2 도약의 충돌 방향: … \`approx_direction\`).` | `- 도약은 순서표에서 자기 차례에 실행 (0.35초, 살짝 커졌다 작아지는 뜀).` / `- 도약의 충돌 방향: 진입 방향을 **무작위 6방향 중 하나**로 본다 (착지마다 한 번, 시드 재현 — [행동](actions.md) 이동 유형).` |
| `design/systems/roles.md` 요격기 '생성' 줄 | `마지막 페이즈 수행 단계의 **이동 처리와 동시에** 그 칸에 요격기 (암초 융기와 같은 시점). …` | `마지막 페이즈 수행 단계의 **설치자 차례**에 그 칸에 요격기. …` (나머지 유지) |
| `design/systems/giant.md` '게걸음 효과 시점' 줄 | `… 수행 단계의 **이동**에서, 다른 이동과 동시에. …` | `… 수행 단계의 **게 차례**에 (순서표, 도약 유형 — 토큰 2). …` |
| `design/systems/giant.md` '게걸음 충돌' 줄 | `진입 방향 = 지금 중심 → 새 중심의 근사 방향 (\`approx_direction\`).` | `진입 방향 = **무작위 6방향 중 하나** (도약 유형, 착지마다 한 번).` (제자리 회전 문장 유지) |
| `design/systems/security.md` 탐지 시점 줄 (`공격 처리와 같은 때`) | `… 공격 처리와 같은 때 …` | `… 탐지 행동의 차례에 (순서표) …` |
| `design/systems/debug_tools.md` (또는 GDD 조작표 — 지금 주소 파라미터가 있는 곳) | (없음) | `?order=이름,이름` (처리 순서 고정), `?equip=이름:장비id` (첫 이동 장비 교체, 시험용) 두 행. 웹 디버그 상태 `order` |
| `design/GDD.md` 1절 '구현됨' | `… 턴·페이즈 구조(턴 = 9페이즈, 페이즈마다 명령 접수 → 일제 수행, …)` | `… 턴·페이즈 구조(턴 = 9페이즈, 페이즈마다 명령 접수 → 토큰 순서표대로 하나씩 수행, …)` + 이동 유형 언급 `이동(일반 이동·도약·돌진 유형)` |
| `design/GDD.md` 조작표 '명령 실행' 줄 | `접수된 명령 일제 수행 → 겹친 칸 충돌 해소 → 다음 페이즈` | `처리 순서표대로 명령을 하나씩 수행 (행동마다 충돌 해소) → 다음 페이즈` |

## 테스트

`game/tests/test_action_queue.gd` (순수, `extends RefCounted` 형식의 기존 순수 테스트와 같게) + `game/tests/test_action_order.gd` (`extends GameTest`) + `game/tests/test_movement_types.gd` (`extends GameTest`)

| 테스트 이름 | 확인 내용 |
|---|---|
| `test_queue_sort_and_ties` | (순수) 토큰 2·1·2·1 → 2들이 앞, 시드 같으면 같은 순서, 시드 바꾸면 동점끼리 순서가 바뀌는 경우가 있음 |
| `test_queue_example_from_idea` | (순수) A2·B4·C7·D3 에서 draw 결과를 가짜 rng(정해진 수열)로 고정 → C-D-B-A |
| `test_draw_probability` | (순수) 차이 0/1/3 에서 1만 회 뒤 승률 ≈ 0.5/0.333/0.2 (±0.02) |
| `test_queue_pieces_keep_order` | (순수) 같은 group 조각 3개 + 다른 항목: 어떤 시드에서도 조각 순서 유지, 조각끼리 교환 없음 |
| `test_queue_forced_order` | (순수) forced 목록이 맨 앞에 그 순서로 |
| `test_attack_before_move_hits_old_tile` | 사수 사격(2~3) 대상 T 가 이동해 사거리 밖으로. 순서 [사수, T] → 맞음, [T, 사수] → 취소 |
| `test_swap_collides_first_mover` | A↔B 자리 교환 명령, 순서 [A, B] → A 가 B 칸으로 들어가 충돌 (충돌력에 따라 밀림), 그 뒤 B 차례 |
| `test_incapacitated_actor_cancelled` | 순서 [공격자 X, 무력화될 Y] — X 공격으로 Y 무력화 → Y 의 행동 `취소` |
| `test_reef_rise_before_queue` | `force_reef_event` 로 페이즈 융기 + 그 칸으로 들어가는 이동 → 융기가 먼저 (이동이 암초에 진다) |
| `test_install_on_installer_turn` | 요격기 설치 마지막 페이즈, 순서 [다른 캐릭터가 설치 칸으로 이동, 설치자] → 이동한 캐릭터와 요격기 충돌 (설치 칸 '도착' 3 vs 도착 캐릭터) |
| `test_arrival_bonus_persists` | 같은 칸으로 두 이동, 순서 [A, B] → 둘 다 +2 로 비교 (지금 결과와 같음) |
| `test_leap_random_direction` | 도약 착지 충돌에서 진 상대의 밀림 방향이 시드마다 6방향 중 하나로 바뀜, 같은 시드면 같음 |
| `test_rigid_step_random_direction` | 게걸음 평행 이동 착지에서 밀림 방향이 무작위 (시드 재현), 제자리 회전은 칸마다 중심 → 칸 |
| `test_path_move_pieces_and_interrupt` | 행군 2칸: 순서표에 조각 2개. 1번째 조각 뒤 다른 행동이 행군자를 밀어냄 → 2번째 조각 건너뜀 |
| `test_dash_win_pass_through` | 돌진 2칸, 1번째 칸 약한 상대 → 상대 그 자리 + 돌파 피해 2, 돌진자 2번째 칸 도착 |
| `test_dash_win_last_pushes` | 마지막 칸 상대에게 이김 → 상대 돌진 방향으로 밀림 + 돌파 피해 |
| `test_dash_lose_stops` | 1번째 칸 강한 상대(돌진자 +3 이하) → 돌진 종료, 돌진자가 그 칸에서 반대 방향으로 밀려남 |
| `test_dash_map_edge_and_reef` | 맵 끝 방향이면 경로가 잘림. 암초(9) 앞: 돌진자 충돌력 6 이하(+3 ≤ 9)면 패배 |
| `test_move_type_tooltips` | 이동·도약·헤엄·게걸음·행군·돌진의 `move_type` 과 설명 첫 줄 유형 글자 |
| `test_equip_param` | `Main.parse_equip("?equip=돌격수:dash_legs")` 파싱, `replace_move_gear` 후 돌격수 행동에 돌진 |

**깨질 것으로 예상되는 기존 테스트**: 여러 명령을 한 페이즈에 함께 실행하는 게임 테스트 대부분 (`test_combat`, `test_collision` 의 게임 시나리오, `test_objects`, `test_environment`, `test_roles`, `test_giant`, `test_giant_rigid`, `test_repair`, `test_durability`, `test_phases`, `test_security`).
- 순서와 무관하게 결과가 같은 테스트는 그대로 통과한다 (서로 대상·칸이 겹치지 않음).
- 결과가 순서에 따라 갈리는 테스트는 `_force_order` 로 **지금 기대값이 나오는 순서**(대개 이동 먼저, 공격 나중)를 지정한다. 그래도 기대값이 안 맞는 테스트(자리 교환·떠나는 칸으로 들어가기처럼 동시성에 기댄 것)는 새 규칙의 결과로 기대값을 고치고 이름·주석에 `I-019` 를 남긴다.
- 순수 계산 테스트(`CollisionResolver`, `AttackResolver`, `AttackTracker`, `EnemyAI`)는 영향 없음.

## 웹 검증 시나리오

`VERIFY_QUERY='?seed=1&env=off&eel=off&crab=off&order=사수,돌격수' node tools/verify_web.js <scratchpad>/shots steps.json`

```json
[
  {"waitIdle": true, "shot": "start"},
  {"click": {"unit": "돌격수"}},
  {"click": {"button": "도약"}},
  {"click": {"tile": [4, 3]}},
  {"click": {"unit": "사수"}},
  {"click": {"button": "사격"}},
  {"click": {"unit": "유적 파수기"}},
  {"click": {"button": "명령 실행"}, "clip": "sequential", "ms": 2500},
  {"waitIdle": true, "state": "after_seq"}
]
```

- 클립에서 사수 사격 → 돌격수 도약이 **차례대로** 재생되는지 (동시에 움직이지 않음). 상태 `order` 가 `["사수", "돌격수", …]` 로 시작.
- 두 번째 실행: `?equip=돌격수:dash_legs` 로 돌진 버튼 → 인접 칸 클릭(방향) → 미리보기·굵은 화살표 확인 → 실행해 통과·밀림 확인 (`expect` 로 위치).
- 세 번째: `?equip=사수:trek_boots` 로 행군 2칸 경로 클릭 → 꺾인 화살표 → 실행.
- 대상 칸 좌표는 실제 배치를 보고 맞춘다 (위 [4, 3] 은 예시). 콘솔 에러 없음.

성능: 연출 구조가 바뀜 → `node tools/perf_web.js` 1회 (기존 구간에 `order=` 고정 추가), 문제없으면 `--save`.

## 작업 순서

1. `ActionQueue` + 순수 테스트 (가장 독립적).
2. `CharacterAction.move_type`·`order_tokens`, 각 이동 행동 표기 → 툴팁 테스트.
3. `CollisionResolver` effects `arrived`, `resolve_dash` → 순수 테스트.
4. `TurnManager.execute_phase` 재작성 (상태 흐름) — **기존 테스트를 먼저 돌려 깨지는 목록을 확보**한 뒤, `_force_order` 로 고칠 것과 기대값을 바꿀 것을 나눈다.
5. 도약·게걸음 무작위 진입 방향.
6. `PathMoveAction`·`DashAction`·장비·`replace_move_gear`·`Order.path` → 실행 경로 연결 → 행군·돌진 테스트.
7. main 대상 지정 UI (행군 경로, 돌진 방향), hex_map 화살표·미리보기, `?order`·`?equip`, web_debug `order`.
8. 전체 `tools/run_tests.sh` → 기획서 → 빌드 → verify_web → perf_web.

## 위험 · 주의

- **회귀 범위가 넓다**: 수행 단계 전체가 바뀐다. 4단계 전에 브랜치에서 기존 테스트 목록·결과를 기록해 두고, 하나씩 원인(순서 의존 / 동시성 의존 / 버그)을 분류한다. 동시성에 기댄 기대값을 바꿀 때는 그 테스트가 원래 보려던 규칙(충돌력 비교 등)이 여전히 검사되게 한다.
- **도착 보너스**: `resolve` 를 행동마다 새로 부르므로, `_phase_arrived` 를 넘기지 않으면 먼저 도착한 캐릭터가 +2 를 잃는다 (같은 칸 이동 결과가 지금과 달라짐).
- **AttackTracker 인덱스**: `_pending` 은 차례가 지나며 줄어든다. 행동마다 Tracker 입력을 새로 만들고 반환된 취소 인덱스를 그 입력 목록 기준으로 되돌려 매핑할 것.
- **밀치기 공격자의 도착 보너스**: 지금 규칙(공격자 충돌력 + 2)은 그대로 — `_phase_arrived` 와 별개.
- **돌진 통과 중 겹침**: `resolve_dash` 에서 돌진자가 이긴 칸을 지나갈 때 같은 칸에 잠시 둘이 있다. 마지막 칸이 아니면 반드시 다음 칸으로 넘어가므로 최종 겹침은 없다. 돌진 경로 마지막 칸이 '이긴 상대가 남은 칸'이 되는 일은 없다 (마지막 칸 승리는 밀림).
- **연출 길이**: 행동 10개 안팎 × (이동 0.25 + 충돌) 로 수행 단계가 2~4초 늘 수 있다. `ACTION_GAP` 외에 대기 시간을 늘리지 말 것. 서로 영향 없는 연속 행동의 동시 재생은 이번 범위 밖 (idea 열린 질문).
- **적 AI**: 순서를 모르는 채 계획한다 (변경 없음). '다른 적이 고른 칸 제외'는 그대로라 적끼리 같은 칸 충돌은 여전히 드물다.
- `predict_collisions` 의 `!` 는 계산 그대로 — 의미만 '충돌 가능'.

## 열린 질문

- 없음 (토큰 가산 요소·연출 묶기·실제 행군/돌진 사용자는 idea 의 열린 질문 — 플레이 후)

## 계획 대비 변경 (구현 세션이 done 으로 옮길 때 채움)

- **즉시 판정**: 행동마다 무조건이 아니라 승패에 세는 캐릭터 수(맵에 있고 무력화되지 않은 비구조물)가 바뀌었을 때만 `judge` (적이 없는 시험 배치가 첫 행동 뒤 승리로 끝나던 문제). 공격·충돌 피해 판정 뒤에는 이전처럼 무력화·해제가 있을 때만.
- **도착 진입 방향 보존**: `_phase_arrived` 는 칸과 진입 방향을 함께 들고, 다음 `resolve` 에 effects `arrived` + `entry_dir` 로 넘김 (먼저 도착한 쪽의 밀림 방향 유지).
- **페이즈 시작 사거리 확인**: 첫 행동 전에 `_track(지금 위치, {}, [])` 한 번 (충전 중 페이즈 사이에 벗어난 것 취소).
- **돌진 칸**: 방향은 명령 때(`Order.facing`), 칸은 차례에 지금 칸에서 `dash_path` 로 다시. 연출은 `execute_dash` 대신 충돌 이벤트(slide·clash·bump) 재생으로.
- **테스트 시드**: `GameTest._make_main` 이 게임 난수 시드를 `TEST_SEED` 로 고정. 동시성에 기댄 깔림 시나리오(`test_game_end._pin_scenario`, `test_collision.test_removed_character_gone_everywhere`)는 두 칸 밖 도약으로, 도약 밀림 방향에 기댄 두 테스트는 일반 이동으로 바꿈.
- **web_debug**: 상태 `order` 추가. hex_map 행군·돌진 화살표는 이동 항목 4번째 원소(경로)로, 미리보기는 `show_path_preview`.
- **perf**: 기존 구간 로드에 `order=돌격수,사수,척탄수,관측수` 고정.
