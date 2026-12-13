# 아이디어 목록

앞으로 구현할 아이디어. 흐름은 **기획 → 구현 계획 → 구현**.
`/brainstorm`(아이디어 세션)이 기획과 구현 계획을 쓰고, `/programming`(구현 세션)이 구현 계획만 보고 구현한다.

아이디어 하나 = 폴더 하나:

| 파일 | 내용 | 누가 읽나 |
|---|---|---|
| `I-NNN-이름/idea.md` | 기획 — 의도, 규칙, 결정 사항, 충돌 검증, 완료 기준 | 사람 |
| `I-NNN-이름/plan.md` | 구현 계획 — 바꿀 코드, 기획서에 반영할 문안, 테스트, 웹 검증 시나리오 | 구현 세션 |

- `todo/` — 구현 대기. 아이디어 세션에서 확정된 것.
- `done/` — 구현 완료. 구현 중 결정·변경된 내용을 반영한 최종본.
- I-012 까지의 done 은 예전 형식(단일 파일, 계획서 없음). I-013~I-016 은 계획서가 있다. 권장 구현 순서: I-013 → I-016 → I-014 → I-015.
- 현재 게임의 실제 동작은 [`design/`](../design/GDD.md) 기획서를 본다. (아이디어 = 계획, 기획서 = 구현 결과)

## 구현 대기 (todo)

| ID | 제목 | 관련 시스템 | 작성일 | 계획서 |
|---|---|---|---|---|
| [I-013](todo/I-013-objects-structures-reef/idea.md) | 오브젝트 · 구조물 · 암초 | 캐릭터, 공격, 충돌, 선택 | 2026-12-13 | [plan](todo/I-013-objects-structures-reef/plan.md) |
| [I-014](todo/I-014-reef-uprising/idea.md) | 환경 특성: 암초 융기 — I-013·I-016 선행 | 보안·탐지, 턴, 충돌 | 2026-12-13 | [plan](todo/I-014-reef-uprising/plan.md) |
| [I-015](todo/I-015-interceptor-turret/idea.md) | 주시자 설치물: 요격기 — I-013·I-016 선행 | 역할군, 공격, 적 행동, 충돌 | 2026-12-13 | [plan](todo/I-015-interceptor-turret/plan.md) |
| [I-016](todo/I-016-security-detection-revision/idea.md) | 보안 단계 · 탐지 보완 (`!` 누출 수정, 2단계 시기 숨김, 지점 스캔 탐지) | 보안·탐지, 충돌 | 2026-12-13 | [plan](todo/I-016-security-detection-revision/plan.md) |

## 구현 완료 (done)

| ID | 제목 | 요청 ID | 빌드 | 완료일 |
|---|---|---|---|---|
| [I-001](done/I-001-character-collision.md) | 캐릭터 충돌 (충돌력) | R-010 | #23 | 2026-12-12 |
| [I-002](done/I-002-collision-sidestep-rules.md) | 충돌 밀림 규칙 개선 (벽 제외 · 이동 가능 칸 우선) | R-012 | #31 | 2026-12-12 |
| [I-003](done/I-003-victory-defeat.md) | 승리 / 패배 조건 | R-014 | #39 | 2026-12-12 |
| [I-004](done/I-004-equipment-combat.md) | 장비와 공격·피격 | R-015 | #40 | 2026-12-12 |
| [I-005](done/I-005-enemy-actions.md) | 적 행동 (예고형) | R-016 | #41 | 2026-12-12 |
| [I-006](done/I-006-targeting-types.md) | 행동 대상 지정 유형 (오브젝트 · 타일 · 범위) | R-017 | #45 | 2026-12-12 |
| [I-007](done/I-007-equipment-durability.md) | 장비 체력 · 무력화 | R-018 | #51 | 2026-12-12 |
| [I-008](done/I-008-mechanic-repair.md) | 정비공 · 장비 수리 | R-019 | #55 | 2026-12-12 |
| [I-009](done/I-009-steampunk-concept.md) | 게임 컨셉 · 세계관(알바트로스) 반영과 명칭 교체 | R-020 | #56 | 2026-12-12 |
| [I-010](done/I-010-steps-and-charge-actions.md) | 턴 · 페이즈 구조 (한 턴 9페이즈) · 충전 행동 | R-023 | #72 | 2026-12-12 |
| [I-011](done/I-011-enemy-info-security-detection.md) | 적 정보 보안 단계 · 탐지 (관측수) | R-024 | #77 | 2026-12-12 |
| [I-012](done/I-012-character-roles.md) | 캐릭터 역할군 (청소부 · 와해꾼 · 수선인 · 주시자) | R-025 | #78 | 2026-12-12 |
