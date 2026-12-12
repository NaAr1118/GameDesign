# 기능 요청 이력

요청이 들어온 순서대로 기록합니다. 각 요청은 관련 시스템 문서와 연결됩니다.

상태: 📝 접수 · 🚧 진행 중 · ✅ 완료(웹 빌드 반영) · 🔁 테스트 피드백으로 수정 · ⏸️ 보류 · 🗑️ 취소

| ID | 날짜 | 요청 내용 | 상태 | 관련 문서 | 빌드 |
|---|---|---|---|---|---|
| R-001 | 2026-12-11 | 개발 파이프라인 구축: Godot 프로젝트, 웹 빌드 + GitHub Pages 테스트, 기획서 자동 기록 | ✅ | [prototype](systems/prototype.md) | #2 |
| R-002 | 2026-12-11 | 헥사 타일 턴제 게임 시작: 적당한 크기의 헥사 타일맵, 타일 위에 놓이는 캐릭터 오브젝트 | ✅ | [hex_map](systems/hex_map.md), [character](systems/character.md) | #3 |
| R-003 | 2026-12-11 | 캐릭터 선택(클릭 시 150% 확대 + 오른쪽에서 정보 패널 슬라이드 인), 패널 하단 행동 버튼(이동: 인접 1칸, 버튼 입력 시 확대 해제 + 대상 칸 하이라이트) | ✅ | [selection](systems/selection.md), [actions](systems/actions.md) | #4 |
| R-004 | 2026-12-11 | 웹 테스트 중 프레임 끊김 → 코드 최적화 점검 (불필요한 반복 작업 제거) | ✅ | [debug_tools](systems/debug_tools.md), [hex_map](systems/hex_map.md) | #6 |
| R-005 | 2026-12-11 | 턴 구조: 명령 즉시 실행 대신 '명령 접수'(이동은 화살표 표시), 재명령 시 기존 명령 교체, '명령 실행' 버튼으로 일제 실행(겹침 무시), 실행 후 턴 변경 + 'Turn N' 배너(좌→중앙 0.3초 정지→우) | ✅ | [turn](systems/turn.md) | #7 |
| R-006 | 2026-12-11 | 작업 구조 변경: 스킬 기반 세션(/brainstorm 아이디어 세션, /programming 구현 세션), ideas/todo·done 폴더, 지침을 .claude/ 로 분리 | ✅ | [.claude/CLAUDE.md](../.claude/CLAUDE.md), [ideas](../ideas/README.md) | — |
| R-007 | 2026-12-11 | 명령 취소 수정: 기존 명령은 행동 버튼 클릭 시 취소, 대상 지정 취소를 '범위 밖 좌클릭 / 우클릭'(+ESC 유지)으로, 패널의 '명령 취소' 버튼 제거. 결정: 취소 후 선택 완전 해제, 범위 밖 캐릭터 좌클릭은 그 캐릭터 선택 | ✅ | [turn](systems/turn.md), [selection](systems/selection.md) | #10 |
| R-008 | 2026-12-11 | 캐릭터 선택(확대) 상태에서 좌클릭 드래그로 화면 이동, 확대는 풀리지 않음 | ✅ | [selection](systems/selection.md), [hex_map](systems/hex_map.md) | #12 |
| R-009 | 2026-12-11 | 캐릭터 선택 시 왼쪽에서도 오른쪽 패널과 같은 크기의 새 패널 등장(내용 없음), 캐릭터를 화면 중앙으로 확대. 결정: 선택 중 왼쪽 글자(제목·타일 정보·빌드 번호) 숨김 | ✅ | [selection](systems/selection.md) | #14 |
| R-010 | 2026-12-12 | 아이디어 I-001 캐릭터 충돌(충돌력) 구현: 캐릭터별 충돌력, 캐릭터가 있는 칸으로 이동, 실행 후 겹침 해소(밀림·비켜남·연쇄·5회 제거), `!` 마커, 충돌 연출 | ✅ | [collision](systems/collision.md), [turn](systems/turn.md), [actions](systems/actions.md), [character](systems/character.md), [hex_map](systems/hex_map.md), [selection](systems/selection.md) | #23 |
| R-011 | 2026-12-12 | 구현 작업 시간 단축: 웹 검증 도구 개선(이름·타일 좌표 지정, 준비 감지, 실행 종료 대기, 상태 검사, 연출 프레임 자동 추출), perf 기준값 저장·자동 비교, 기획서 갱신 규칙 간소화(변경 이력은 주 문서 + REQUESTS) | ✅ | [debug_tools](systems/debug_tools.md), [.claude/CLAUDE.md](../.claude/CLAUDE.md) | #24 |
| R-012 | 2026-12-12 | 아이디어 I-002 충돌 밀림 규칙 개선 구현 (R-010 수정): 맵 밖 후보 제외(벽 충돌 없음), 앞 먼저 → 막히면 이동 가능한 칸(빈 칸 → 약한 캐릭터) 우선 탐색(옆 뒤·뒤 포함), 갇힘일 때만 5회 제거 | ✅ | [collision](systems/collision.md) | #31 |
| R-013 | 2026-12-12 | 충돌 비켜나기 규칙 수정 (R-012 수정, 채팅 요청): 2회차 = 양옆 중 랜덤(맵 밖 제외), 3회차 이상 = 인접 6칸 중 원래 방향에 가까운 빈 칸 우선(같은 거리는 랜덤), 빈 칸 없으면 인접 캐릭터 중 랜덤 충돌(이기면 연쇄, 지면 다시 고름). '오른쪽 우선' 고정 순서 폐지 | ✅ | [collision](systems/collision.md) | #32 |
| R-014 | 2026-12-12 | 아이디어 I-003 승리 / 패배 조건 구현: 한쪽 전멸 시 승리/패배, 동시 전멸 무승부, 제거 즉시 판정(남은 연출 중단), 결과 배너(중앙 정지, `N턴 · 새로고침하면 다시 시작`), 종료 후 모든 입력 차단 | ✅ | [game_end](systems/game_end.md) | #39 |
| R-015 | 2026-12-12 | 아이디어 I-004 장비와 공격·피격 구현: 장비 슬롯 4칸(장비 7종, 이동도 장화), HP·HP 바, 공격 기술 4종(칸 지정, 이동·충돌 후 동시 판정), HP 0 동시 제거, 방패 밀치기(충돌 밀림 절차), 패널 HP·슬롯, 빨간 하이라이트·공격 선 | ✅ | [combat](systems/combat.md) | #40 |
