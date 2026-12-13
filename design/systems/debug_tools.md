# 디버그 / 성능 도구

- 상태: ✅ 구현
- 관련 요청: R-004, R-011, R-022 (테스트 실행기 스크립트 오류 감지), R-026 (테스트 공용 바탕·코드 정리)
- 코드: `game/scripts/debug/perf_overlay.gd` (autoload `PerfOverlay`), `game/scripts/debug/web_debug.gd` (autoload `WebDebug`), `tools/perf_web.js`, `tools/verify_web.js`, `game/tests/run_tests.gd` + `tools/run_tests.sh` (헤드리스 테스트 실행기), `game/tests/game_test.gd` (테스트 공용 바탕 `GameTest`)
- 테스트: `game/tests/test_performance.gd` (성능 구조 회귀 테스트), `game/tests/test_web_debug.gd`, `game/tests/test_runner.gd`

## 목적

웹 테스트 중 프레임 끊김을 수치로 확인하고, 수정 전후를 비교하기 위한 도구. 플레이어용 기능이 아님.

## 성능 표시 오버레이

| 항목 | 내용 |
|---|---|
| 켜기/끄기 | **F3**, 또는 테스트 주소 뒤에 `?perf` 를 붙여 접속 (예: `https://naar1118.github.io/GameDesign/?perf`) |
| 위치 | 화면 왼쪽 위 (제목 아래), 초록 글씨 |
| 갱신 | 0.5초마다 |
| FPS / 평균 | 초당 프레임, 평균 프레임 시간 |
| 최악 | 최근 0.5초 중 가장 길었던 프레임 (끊김 확인용) |
| 스크립트 | 게임 로직 처리 시간 |
| 그리기 호출 / 도형 | 한 프레임에 GPU 에 보낸 그리기 명령 수, 도형 수 |

끊김을 제보할 때 이 수치를 함께 알려 주면 원인 파악이 빠름.

## 성능 측정 (tools/perf_web.js)

웹 빌드를 헤드리스 브라우저에서 띄워 구간별(대기, 호버, 선택, 대상 지정, 이동…) 프레임 시간과 위 수치를 표로 출력한다.
소프트웨어 렌더링이라 절대값은 실제 PC 보다 느림 — **수정 전후 비교**용.
R-010 에서 `충돌 명령(! 마커)`, `충돌 실행(연출+배너)` 구간 추가.

| 항목 | 내용 |
|---|---|
| 기준값 | `tools/perf_baseline.json`. 있으면 구간별로 `이번 (기준)` 형태로 평균·최대·50ms 초과·그리기 호출을 비교해 보여 줌 |
| 기준값 저장 | `node tools/perf_web.js --save` — 성능에 영향 있는 작업을 커밋할 때 함께 저장. 다음 작업은 변경 전 측정 없이 1회만 측정 |
| 시작 대기 | 게임 준비 신호(`window.godotReady`) 후 1.5초 |

## 웹 검증 (tools/verify_web.js)

웹 빌드를 헤드리스 브라우저에서 띄워 steps.json 입력 시나리오를 재생한다. 사용법 전체는 스크립트 머리말.

| 기능 | 내용 |
|---|---|
| 시작 대기 | 고정 6초 대신 `window.godotReady` (보통 2초 안팎) |
| 위치 지정 | `[x, y]` 픽셀 또는 `{"unit": 이름}`, `{"tile": [열, 행]}`, `{"button": 글자}` — 게임에 물어봐서 카메라 확대 중에도 정확 |
| 대기 | `{"wait": ms}`, `{"waitIdle": true}` (명령 실행·배너가 끝나 입력 가능하거나 게임 종료될 때까지) |
| 준비 | `{"arrange": {이름: [열, 행] 또는 null}}` 캐릭터 배치 변경(null = 맵에서 뺌, 대기 상태에서만, 적 명령도 다시 결정. `"심해 장어": [열, 행, 방향]` 은 머리 기준 생명체 전체, `"거대 게": [열, 행, 방향]` 은 중심 기준, I-017) — 승패 등 긴 진행이 필요한 장면을 바로 만들 때 |
| 상태 | `{"state": 이름}` 게임 상태 JSON 출력, `{"expect": {이름: [열, 행] 또는 null, "turn": N, "state"/"orders"/"outcome"/"hp"/"structures": 값}}` 다르면 실패 (`structures` = 구조물 `[[열, 행, 체력]]`) |
| 연출 프레임 | `{"clip": 이름, "ms", "fps", "crop": [x, y, w, h]}` — 녹화에서 그 구간을 프레임 격자 한 장(시간 표시)으로 저장. 스크린샷 한 장이 수백 ms 걸려 짧은 연출을 놓치기 때문 (ffmpeg 사용) |
| 녹화만 | `VERIFY_VIDEO=1` 이면 clip 없이도 `<out>/video/` 에 전체 녹화(webm) |

### 질의 창구 (autoload `WebDebug`, 웹 빌드에서만)

| 항목 | 내용 |
|---|---|
| `window.godotReady` | 메인 씬 준비 + 시작 prewarm 끝(10프레임 후) 에 true |
| `window.godotQuery(kind, argJson)` | 결과 JSON 을 `window.godotResult` 에 동기 기록. kind: `tile`, `unit`, `button`(화면 안에 보이는 버튼만), `state`(`outcome` 포함, 구조물은 `암초(5,4)` 처럼 이름(열,행), `structures` 구조물 `[[열, 행, 체력]]`, `hazard` 암초 융기 사건 `{zone, detected, remaining}` 또는 null), `arrange`(배치 변경, 검증용) |
| 성능 | 매 프레임 하는 일 없음, 질의가 올 때만 계산. 플레이어 화면에 영향 없음 |

## 테스트 실행기 (tools/run_tests.sh → game/tests/run_tests.gd)

| 항목 | 내용 |
|---|---|
| 대상 | `game/tests/test_*.gd` 의 `test_*` 메서드. 실패 시 사유 문자열, 성공 시 `""` 반환 |
| 실패로 세는 것 | ① 사유 문자열 반환 ② 문자열이 아닌 값(오류로 중단) ③ 스크립트 파싱 실패 ④ **테스트 도중 SCRIPT ERROR** — Godot 는 없는 키 읽기 같은 오류를 찍고 계속 진행해 `""` 를 반환할 수 있으므로, 엔진 로그(`OS.add_logger`)로 받아 그 테스트를 실패 처리. 출력: `FAIL 파일::테스트 — SCRIPT ERROR N개: 문구 (파일:줄 함수)` (최대 3개) ⑤ **테스트 밖 SCRIPT ERROR** (테스트가 끝난 뒤 지연 호출 등) — 마지막에 `FAIL 테스트 밖 SCRIPT ERROR N개` 한 줄 |
| 세지 않는 것 | 엔진 경고·`push_error` 등 스크립트 오류가 아닌 로그 |
| 일부만 실행 | `TEST_ONLY=objects tools/run_tests.sh` — 파일 이름에 그 글자가 든 테스트 파일만 (개발 중 빠른 확인용, 마무리 전에는 전체 실행) |
| 제한 시간 | 300초 (넘으면 `TIMEOUT`, 종료 코드 2). 실패가 있으면 종료 코드 1. 전체 실행은 1분 남짓 — 연출을 실제 시간으로 기다리기 때문 |

### 테스트 공용 바탕 (game/tests/game_test.gd, R-026)

게임 씬을 쓰는 테스트 파일은 `extends GameTest` 로 같은 도우미를 쓴다 (파일마다 복사하지 않음). 파일 이름이 `test_` 로 시작하지 않아 실행기가 테스트로 돌리지 않는다.

| 항목 | 내용 |
|---|---|
| 상수 | 헥스 6방향 `E NE NW W SW SE`, 기준 칸 `O` = axial (5, 4), 팀 `P`(아군) / `X`(적) |
| 도우미 | `_make_main()` 메인 씬 생성, `_setup(main, [[이름, 팀, 칸, (장비|null), (보안)], …])` 맵을 비우고 그 캐릭터만 배치 → 이름 → 캐릭터, `_unit`, `_execute`(한 페이즈), `_execute_phases(n)`(적 대기), `_wait`, `_far(열, 행)`, `_g`/`_sum`(AttackResolver 입력) |
| 파일별 설정 | `_init()` 에서: `classic = true` — I-012 역할군 이전 배치(돌격수 톱날검, 유적 파수기 청소부, 유적 수복기 없음, `classic_units`), `reveal_all = true` — 모든 적 보안 0단계(예고 표시 규칙 테스트), `setup_plans` — `_setup` 뒤 적 계획 `CLEAR`(기본, 적 대기) / `REPLAN`(새로 세움) / `KEEP` |
| 새 테스트 파일 | 게임 씬이 필요하면 `extends GameTest`, 순수 계산만이면 `extends Node` 도 됨 |

## 성능 원칙 (R-004 에서 정함)

- 많은 도형(타일)은 **메시 하나로 묶어** 그린다. 웹 렌더러는 `draw_polygon`/`draw_polyline` 마다 그리기 호출이 따로 생김.
- **매 프레임 다시 그리지 않는다.** 깜빡임·맥동은 투명도(modulate) 트윈으로, 위치 강조는 도형을 옮기기만.
- `_process` 는 꼭 필요한 노드만. 변화가 없으면 바로 빠져나온다.
- 처음 보이는 UI(글꼴 크기·패널·배너·화살표·버튼 숫자)는 시작 시 미리 그려 둔다(prewarm) — 첫 사용 때 끊김 방지.

## 변경 이력

| 날짜 | 요청 | 내용 |
|---|---|---|
| 2026-12-11 | R-004 | 성능 오버레이, 측정 스크립트, 렌더링 최적화 |
| 2026-12-11 | R-005 | perf_web.js 구간을 명령 접수/명령 실행+턴 배너로 갱신. 첫 명령·첫 배너 prewarm 추가 |
| 2026-12-12 | R-010 | perf_web.js 충돌 구간 추가, verify_web.js 영상 녹화 옵션(`VERIFY_VIDEO`), `충돌!` 글자·`!` 마커 prewarm |
| 2026-12-12 | R-011 | 작업 시간 단축: WebDebug 질의 창구, verify_web.js 이름·타일 지정/준비 감지/waitIdle/expect/clip, perf_web.js 기준값 저장·비교 |
| 2026-12-12 | R-022 | 테스트 실행기: 테스트 도중·테스트 밖 SCRIPT ERROR 를 실패로 셈 (`OS.add_logger`), 실행기 절 추가 |
| 2026-12-12 | R-026 | 코드·파일 구조 정리 (게임 동작 변경 없음): 테스트 공용 바탕 `GameTest`(`fixtures.gd` 대체, 14개 파일의 반복 도우미 제거), 실행기 제한 시간 300초, `main.gd` 의 예고·호버 글자 계산을 `ui/order_view.gd`(`OrderView`)로 분리, `TurnManager.orders_of` 로 행동 종류별 목록 함수 통합, 기획서의 없는 파일·옛 함수명 참조 수정 |
