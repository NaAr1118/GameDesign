# 작업 규칙 (Claude 용)

Godot 4.8 헥사 타일 턴제 웹 게임. 사용자가 아이디어를 내고 Claude 가 구체화·구현하며,
웹 빌드를 저장소에 커밋 → GitHub Actions 가 gh-pages 로 배포 → 사용자가 브라우저에서 테스트한다.

## 세션 종류 (스킬)

세션 첫머리에 사용자가 세션의 성격을 정한다. 한 세션은 한 가지 역할만 한다.

| 명령 | 세션 | 하는 일 | 지침 |
|---|---|---|---|
| `/brainstorm` | 아이디어 세션 | 아이디어를 구체화하고 기존 시스템과의 충돌을 검증해 `ideas/todo/` 에 저장. **게임 코드는 건드리지 않음** | `.claude/skills/brainstorm/SKILL.md` |
| `/programming` | 구현 세션 | 채팅 요청 또는 `ideas/todo/` 의 아이디어를 구현 → 검수 → 아이디어 문서를 `ideas/done/` 으로 이동 | `.claude/skills/programming/SKILL.md` |

- 스킬 없이 기능 구현 요청이 오면 `/programming` 규칙을 따른다.
- 스킬 없이 "이런 거 어때?" 같은 아이디어 논의가 오면 `/brainstorm` 을 쓸지 사용자에게 제안한다.
- 결정이 필요한 질문은 **AskUserQuestion** 도구로, 추천안을 첫 선택지에 `(추천)` 을 붙여 제시한다.

## 폴더 구조

**작업 방식 파일** (게임과 무관, 이 폴더에만 둔다)
- `.claude/CLAUDE.md` — 이 문서 (모든 세션이 자동으로 읽음)
- `.claude/skills/brainstorm/` — 아이디어 세션 지침 + 아이디어 문서 양식(`idea_template.md`)
- `.claude/skills/programming/` — 구현 세션 지침

**프로젝트 파일**
- `game/` — Godot 프로젝트 (project.godot, scenes/, scripts/, assets/, tests/)
- `build/web/` — 커밋되는 웹 빌드 결과물 (직접 수정 금지, `tools/build_web.sh` 로만 생성)
- `design/` — 기획서 = **현재 구현된 상태**. `GDD.md`(개요·시스템 목록), `REQUESTS.md`(요청 이력), `systems/*.md`(시스템별 상세)
- `ideas/` — 아이디어 = **앞으로 구현할 것**. `todo/`(구현 대기), `done/`(구현 완료, 결정 사항 반영본), `README.md`(목록)
- `tools/` — install_godot.sh, run_tests.sh, build_web.sh, verify_web.js, perf_web.js(구간별 프레임 측정)
- `.github/workflows/deploy-pages.yml` — build/web 변경 시 gh-pages 브랜치로 배포

`design/` 과 `ideas/` 의 차이: 아이디어 문서는 '계획', 기획서는 '실제 구현 결과'. 구현이 끝나면 기획서가 정답이다.

## 세션 시작 시 (공통)

1. 최신 작업 받기: `git fetch origin main` 후 현재 브랜치에 `main` 을 병합(`git merge --no-edit origin/main`).
   다른 세션이 main 에 올린 아이디어·구현을 보기 위함. 충돌 시 사용자에게 알린다.
2. 구현 세션이면 `godot` 명령이 없을 때 `tools/install_godot.sh` 실행.

## 세션 종료 시 (공통)

- 작업 브랜치에 커밋 → push.
- 다른 세션이 결과를 보려면 `main` 에 들어가야 한다. 작업이 끝나면 사용자에게 **main 으로 PR 을 만들지** 물어본다(추천).

## 기능 구현 절차 (구현 세션에서 매번)

1. **요청 기록**: `design/REQUESTS.md` 에 새 ID(R-NNN)로 행 추가(상태 🚧). 아이디어 문서 기반이면 내용에 아이디어 ID(I-NNN)를 적는다.
   테스트 피드백으로 인한 수정도 새 ID 로 기록하고 원 요청 ID 를 내용에 적는다.
2. **기획 반영**: 해당 시스템 문서(`design/systems/<name>.md`, 새 시스템이면 `_TEMPLATE.md` 복사)를
   *구현될 실제 동작·수치* 기준으로 작성/갱신하고, 변경 이력에 행 추가. `GDD.md` 시스템 목록·조작표도 갱신.
3. **구현**: `game/` 아래. GDScript 는 정적 타입 사용. 수치는 상수/export 로 빼서 조정하기 쉽게.
4. **테스트**: `game/tests/test_*.gd` 에 테스트 추가 (메서드명 `test_*`, 실패 시 사유 문자열 반환, 성공 시 "").
   `tools/run_tests.sh` 통과 필수.
5. **웹 빌드 + 검증**: `tools/build_web.sh` → `node tools/verify_web.js <scratchpad>/shots [steps.json]`
   (steps.json 으로 클릭/키 입력 시나리오를 재생하며 단계별 스크린샷. 콘솔 에러 없음 확인, 스크린샷 직접 확인).
6. **마무리**: REQUESTS.md 상태 ✅ 및 빌드 번호 기입 → 커밋 → push.
   사용자에게 변경 요약, 테스트 방법, Pages 주소, 미결 사항을 알린다.

## 성능 원칙 (design/systems/debug_tools.md)

- 많은 도형은 메시 하나로 (`HexMesh`). 웹 렌더러는 draw_polygon/polyline 마다 그리기 호출이 따로 생김.
- 매 프레임 queue_redraw 금지. 깜빡임은 modulate 트윈, 강조는 노드 이동.
- `_process` 는 필요한 노드만, 변화 없으면 즉시 return.
- 처음 보이는 UI·글자 크기는 시작 시 prewarm (첫 사용 끊김 방지).
- 렌더링/애니메이션을 건드렸으면 `node tools/perf_web.js` 로 전후 비교 (그리기 호출 수, 최대 프레임).

## 주의

- 렌더러는 GL Compatibility 유지 (웹 호환). 웹 익스포트는 thread_support=false 유지 (Pages 는 COOP/COEP 헤더 불가).
- UI 텍스트는 한글 — 기본 폰트(나눔고딕)가 project.godot 의 gui/theme/custom_font 로 지정되어 있음.
- 외부 에셋을 추가하면 출처/라이선스를 `design/GDD.md` 4절에 기록.
- 테스트 링크: https://naar1118.github.io/GameDesign/ (성능 표시: 뒤에 `?perf`)
