# 기능 요청 이력

요청이 들어온 순서대로 기록합니다. 각 요청은 관련 시스템 문서와 연결됩니다.

상태: 📝 접수 · 🚧 진행 중 · ✅ 완료(웹 빌드 반영) · 🔁 테스트 피드백으로 수정 · ⏸️ 보류 · 🗑️ 취소

| ID | 날짜 | 요청 내용 | 상태 | 관련 문서 | 빌드 |
|---|---|---|---|---|---|
| R-001 | 2026-12-11 | 개발 파이프라인 구축: Godot 프로젝트, 웹 빌드 + GitHub Pages 테스트, 기획서 자동 기록 | ✅ | [prototype](systems/prototype.md) | #2 |
| R-002 | 2026-12-11 | 헥사 타일 턴제 게임 시작: 적당한 크기의 헥사 타일맵, 타일 위에 놓이는 캐릭터 오브젝트 | ✅ | [hex_map](systems/hex_map.md), [character](systems/character.md) | #3 |
| R-003 | 2026-12-11 | 캐릭터 선택(클릭 시 150% 확대 + 오른쪽에서 정보 패널 슬라이드 인), 패널 하단 행동 버튼(이동: 인접 1칸, 버튼 입력 시 확대 해제 + 대상 칸 하이라이트) | ✅ | [selection](systems/selection.md), [actions](systems/actions.md) | #4 |
| R-004 | 2026-12-11 | 웹 테스트 중 프레임 끊김 → 코드 최적화 점검 (불필요한 반복 작업 제거) | ✅ | [debug_tools](systems/debug_tools.md), [hex_map](systems/hex_map.md) | #6 |
