# 작업 규칙 (Claude 용)

Godot 4.8 웹 게임 프로젝트. 사용자가 기능을 요청하면 Claude 가 구현하고,
웹 빌드를 저장소에 커밋 → GitHub Actions 가 gh-pages 로 배포 → 사용자가 브라우저에서 테스트한다.

## 폴더 구조

- `game/` — Godot 프로젝트 (project.godot, scenes/, scripts/, assets/, tests/)
- `build/web/` — 커밋되는 웹 빌드 결과물 (직접 수정 금지, `tools/build_web.sh` 로만 생성)
- `design/` — 기획서. `GDD.md`(개요·시스템 목록), `REQUESTS.md`(요청 이력), `systems/*.md`(시스템별 상세)
- `tools/` — install_godot.sh, run_tests.sh, build_web.sh, verify_web.js, perf_web.js(구간별 프레임 측정)
- `.github/workflows/deploy-pages.yml` — build/web 변경 시 gh-pages 브랜치로 배포

## 세션 시작 시

`godot` 명령이 없으면 `tools/install_godot.sh` 를 먼저 실행한다.

## 기능 요청 처리 순서 (매번 지킬 것)

1. **요청 기록**: `design/REQUESTS.md` 에 새 ID(R-NNN)로 행 추가(상태 🚧).
   테스트 피드백으로 인한 수정도 새 ID 로 기록하고 원 요청 ID 를 내용에 적는다.
2. **기획 반영**: 해당 시스템 문서(`design/systems/<name>.md`, 새 시스템이면 `_TEMPLATE.md` 복사)를
   *구현될 실제 동작·수치* 기준으로 작성/갱신하고, 변경 이력에 행 추가. `GDD.md` 시스템 목록·조작표도 갱신.
   모호한 부분은 합리적 기본값으로 구현하고 문서의 "미결 사항"에 적어 사용자에게 알린다.
3. **구현**: `game/` 아래. GDScript 는 정적 타입 사용. 수치는 상수/export 로 빼서 조정하기 쉽게.
4. **테스트**: `game/tests/test_*.gd` 에 테스트 추가 (메서드명 `test_*`, 실패 시 사유 문자열 반환, 성공 시 "").
   `tools/run_tests.sh` 통과 필수.
5. **웹 빌드 + 검증**: `tools/build_web.sh` → `node tools/verify_web.js <scratchpad>/shots [steps.json]`
   (steps.json 으로 클릭/키 입력 시나리오를 재생하며 단계별 스크린샷)
   (콘솔 에러 없음 확인, 스크린샷 직접 확인).
6. **마무리**: REQUESTS.md 상태 ✅ 및 빌드 번호 기입 → 커밋 → push.
   사용자에게 변경 요약, 테스트 방법, Pages 주소, 미결 사항을 알린다.

## 성능 원칙 (design/systems/debug_tools.md)

- 많은 도형은 메시 하나로 (`HexMesh`). 웹 렌더러는 draw_polygon/polyline 마다 그리기 호출이 따로 생김.
- 매 프레임 queue_redraw 금지. 깜빡임은 modulate 트윈, 강조는 노드 이동.
- `_process` 는 필요한 노드만, 변화 없으면 즉시 return.
- 렌더링/애니메이션을 건드렸으면 `node tools/perf_web.js` 로 전후 비교 (그리기 호출 수, 최대 프레임).

## 주의

- 렌더러는 GL Compatibility 유지 (웹 호환). 웹 익스포트는 thread_support=false 유지 (Pages 는 COOP/COEP 헤더 불가).
- UI 텍스트는 한글 — 기본 폰트(나눔고딕)가 project.godot 의 gui/theme/custom_font 로 지정되어 있음.
- 외부 에셋을 추가하면 출처/라이선스를 `design/GDD.md` 4절에 기록.
