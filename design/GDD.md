# 게임 기획서 (GDD)

> 이 문서는 **현재 구현된 상태**를 기준으로 유지되는 살아있는 기획서입니다.
> 기능이 요청·구현될 때마다 갱신되며, 요청 이력은 [`REQUESTS.md`](REQUESTS.md)에 기록됩니다.

| 항목 | 내용 |
|---|---|
| 가제 | 미정 |
| 장르 | 헥사 타일 턴제 (전략/전술) |
| 플랫폼 | Web (GitHub Pages), 엔진: Godot 4.8 (GL Compatibility) |
| 해상도 | 1280×720 기준, 창 크기에 맞춰 확장 |
| 현재 단계 | 프로토타입 — 턴 구조 + 충돌 + 승패 |

## 1. 게임 개요

육각형 타일로 이루어진 맵 위에서 아군과 적 캐릭터가 턴을 주고받으며 진행하는 턴제 게임.

- 구현됨: 헥사 타일맵, 타일 위 캐릭터 배치, 캐릭터 선택·정보 패널, 이동 명령(인접 1칸, 캐릭터가 있는 칸 포함), 턴 구조(명령 접수 → 일제 실행 → 턴 변경), 캐릭터 충돌(충돌력으로 겹침 해소, 밀림·연쇄·깔려서 제거), 승리/패배(한쪽 전멸 시 종료, 동시 전멸은 무승부)
- 미정: 다른 승리 조건(턴 제한·점령 등), 적 턴, 전투(HP) 규칙, 세계관

## 2. 시스템 목록

각 시스템의 상세 기획은 `systems/` 폴더의 개별 문서에 있습니다.

| 시스템 | 문서 | 상태 | 관련 요청 |
|---|---|---|---|
| 헥사 타일맵 | [systems/hex_map.md](systems/hex_map.md) | ✅ 구현 | R-002, R-003 |
| 캐릭터 | [systems/character.md](systems/character.md) | ✅ 구현 | R-002, R-003, R-010 |
| 캐릭터 선택 / 정보 패널 | [systems/selection.md](systems/selection.md) | ✅ 구현 | R-003, R-008, R-009 |
| 행동 (이동) | [systems/actions.md](systems/actions.md) | ✅ 구현 | R-003, R-005, R-010 |
| 턴 / 명령 접수 | [systems/turn.md](systems/turn.md) | ✅ 구현 | R-005, R-007, R-010 |
| 캐릭터 충돌 (충돌력) | [systems/collision.md](systems/collision.md) | ✅ 구현 | R-010 |
| 승리 / 패배 | [systems/game_end.md](systems/game_end.md) | ✅ 구현 | R-014 |
| 디버그 / 성능 도구 | [systems/debug_tools.md](systems/debug_tools.md) | ✅ 구현 | R-004 |
| 빌드 정보 표시 (좌하단) | [systems/prototype.md](systems/prototype.md) | ✅ 구현 | R-001 |
| ~~프로토타입 씬~~ | [systems/prototype.md](systems/prototype.md) | 🗑️ 폐기 | R-001, R-002 |

상태 표기: 📝 기획 · 🚧 구현 중 · ✅ 구현 · 🔁 수정 요청 · 🗑️ 폐기

## 3. 조작

| 입력 | 동작 |
|---|---|
| 마우스 이동 | 타일 강조 + 타일 좌표/캐릭터 정보(충돌력, 명령, 충돌 예상) 표시 (왼쪽 위) |
| 캐릭터 좌클릭 | 선택: 150% 확대(캐릭터를 화면 중앙에) + 오른쪽 정보 패널 + 왼쪽 빈 패널 |
| 선택 중 좌클릭 드래그 | 확대 유지한 채 화면 이동 (드래그는 클릭으로 처리하지 않음) |
| 빈 칸 좌클릭 / 우클릭 / ESC | 선택 해제 |
| 패널의 행동 버튼 | 기존 명령 취소 + 대상 지정 시작 (확대 해제 + 대상 칸 하이라이트) |
| 대상 지정 중 범위 밖 좌클릭 / 우클릭 / ESC | 대상 지정 취소, 선택 해제 (범위 밖 캐릭터 좌클릭이면 그 캐릭터 선택) |
| 하이라이트 칸 좌클릭 | 명령 접수 (화살표 표시). 칸에 캐릭터가 있어도 명령 접수. 충돌이 예상되면 주황 `!` 마커 |
| `명령 실행` 버튼 (화면 아래 가운데) | 접수된 명령 일제 실행 → 겹친 칸 충돌 해소 → 다음 턴 |
| 승부가 난 뒤 | 결과 배너(`승리!`/`패배`/`무승부`)만 남고 모든 입력 막힘. 새로고침으로 다시 시작 |
| F3 (또는 주소 뒤 `?perf`) | 성능 표시 켜기/끄기 (테스트용) |

## 4. 아트 / 사운드

| 리소스 | 출처 / 라이선스 |
|---|---|
| 나눔고딕 (기본 UI 폰트) | Google Fonts, SIL OFL 1.1 — `game/assets/fonts/OFL.txt` |

## 5. 개발 / 테스트 환경

- 엔진: Godot 4.8 stable, 렌더러 GL Compatibility (웹 호환)
- 테스트 링크: [https://naar1118.github.io/GameDesign/](https://naar1118.github.io/GameDesign/)
- 웹 빌드: 스레드 미사용(nothreads) 익스포트 → GitHub Pages 에서 별도 헤더 없이 실행
- 화면 좌하단의 `build #N · 날짜 · 브랜치` 표기로 테스트 중인 빌드를 식별
- 자세한 작업 흐름은 저장소 루트의 [`README.md`](../README.md), Claude 작업 지침은 [`.claude/CLAUDE.md`](../.claude/CLAUDE.md) 참고
