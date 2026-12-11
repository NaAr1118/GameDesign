# 게임 기획서 (GDD)

> 이 문서는 **현재 구현된 상태**를 기준으로 유지되는 살아있는 기획서입니다.
> 기능이 요청·구현될 때마다 갱신되며, 요청 이력은 [`REQUESTS.md`](REQUESTS.md)에 기록됩니다.

| 항목 | 내용 |
|---|---|
| 가제 | 미정 |
| 장르 | 헥사 타일 턴제 (전략/전술) |
| 플랫폼 | Web (GitHub Pages), 엔진: Godot 4.8 (GL Compatibility) |
| 해상도 | 1280×720 기준, 창 크기에 맞춰 확장 |
| 현재 단계 | 프로토타입 — 맵과 캐릭터 배치 |

## 1. 게임 개요

육각형 타일로 이루어진 맵 위에서 아군과 적 캐릭터가 턴을 주고받으며 진행하는 턴제 게임.

- 구현됨: 헥사 타일맵, 타일 위 캐릭터 배치
- 미정: 승리 조건, 턴 구조, 이동/전투 규칙, 세계관

## 2. 시스템 목록

각 시스템의 상세 기획은 `systems/` 폴더의 개별 문서에 있습니다.

| 시스템 | 문서 | 상태 | 관련 요청 |
|---|---|---|---|
| 헥사 타일맵 | [systems/hex_map.md](systems/hex_map.md) | ✅ 구현 | R-002 |
| 캐릭터 | [systems/character.md](systems/character.md) | ✅ 구현 | R-002 |
| 빌드 정보 표시 (좌하단) | [systems/prototype.md](systems/prototype.md) | ✅ 구현 | R-001 |
| ~~프로토타입 씬~~ | [systems/prototype.md](systems/prototype.md) | 🗑️ 폐기 | R-001, R-002 |

상태 표기: 📝 기획 · 🚧 구현 중 · ✅ 구현 · 🔁 수정 요청 · 🗑️ 폐기

## 3. 조작

| 입력 | 동작 |
|---|---|
| 마우스 이동 | 타일 강조 + 타일 좌표/캐릭터 정보 표시 (오른쪽 위) |

## 4. 아트 / 사운드

| 리소스 | 출처 / 라이선스 |
|---|---|
| 나눔고딕 (기본 UI 폰트) | Google Fonts, SIL OFL 1.1 — `game/assets/fonts/OFL.txt` |

## 5. 개발 / 테스트 환경

- 엔진: Godot 4.8 stable, 렌더러 GL Compatibility (웹 호환)
- 웹 빌드: 스레드 미사용(nothreads) 익스포트 → GitHub Pages 에서 별도 헤더 없이 실행
- 화면 좌하단의 `build #N · 날짜 · 브랜치` 표기로 테스트 중인 빌드를 식별
- 자세한 작업 흐름은 저장소 루트의 [`README.md`](../README.md) 참고
