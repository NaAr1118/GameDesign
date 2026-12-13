# GameDesign

Godot 4.8 로 만드는 헥사 타일 턴제 웹 게임. Claude 가 기능을 구현하고, 사람이 웹에서 테스트한다.

## ▶ [웹에서 플레이 (테스트 빌드)](https://naar1118.github.io/GameDesign/)

> 화면 왼쪽 아래 `build #N` 으로 현재 빌드를 확인할 수 있습니다. 갱신이 안 보이면 새로고침(Ctrl+F5).

- **기획서**: [design/GDD.md](design/GDD.md) · 요청 이력: [design/REQUESTS.md](design/REQUESTS.md)

## 작업 방식

Claude Code 세션을 시작할 때 세션의 역할을 정한다.

| 명령 | 세션 | 하는 일 |
|---|---|---|
| `/brainstorm` | 아이디어 세션 (기획 + 구현 계획) | 하고 싶은 것을 설명하면 Claude 가 질문·제안으로 구체화하고, 기존 시스템과 충돌하는지 검증한 뒤 구현 계획서까지 써서 [`ideas/todo/`](ideas/README.md) 에 저장 |
| `/programming` | 구현 세션 | 채팅 요청이나 todo 아이디어의 구현 계획서를 보고 구현. 결정이 필요하면 추천안과 함께 질문. 끝나면 검수하고 아이디어 폴더를 `ideas/done/` 으로 이동 |

흐름: **기획 → 구현 계획 → 구현**. 아이디어마다 `idea.md`(기획)와 `plan.md`(구현 계획)가 한 폴더에 있다.

구현 세션의 흐름:

1. 구현할 내용 결정 → 요청 기록(`design/REQUESTS.md`) → 기획서 반영(`design/`)
2. `game/` 에 구현 + 헤드리스 테스트
3. `tools/build_web.sh` 로 `build/web/` 에 웹 빌드 → 커밋/푸시
4. GitHub Actions 가 `build/web/` 을 `gh-pages` 브랜치로 배포 → 위 링크에서 테스트
5. 화면 좌하단 `build #N` 으로 어떤 빌드인지 확인 후 피드백

작업 방식 파일(Claude 지침, 스킬)은 모두 [`.claude/`](.claude/CLAUDE.md) 폴더에 있다.

## 폴더

| 폴더 | 내용 |
|---|---|
| `game/` | Godot 프로젝트 |
| `build/web/` | 웹 빌드 결과물 (자동 생성) |
| `design/` | 기획서 — 현재 구현된 상태 |
| `ideas/` | 아이디어 — 앞으로 구현할 것 (`todo/`, `done/`) |
| `tools/` | 빌드·테스트·검증 스크립트 |
| `.claude/` | Claude 작업 지침과 스킬 (`/brainstorm`, `/programming`) |

## 최초 1회 설정 (저장소 관리자)

- Settings → Pages → Build and deployment → Source: **Deploy from a branch**, Branch: **gh-pages** / **(root)**
- Settings → General → Default branch: **main** (새 Claude 세션은 기본 브랜치에서 시작하므로, 작업은 PR 로 main 에 모은다)

## 로컬에서 직접 실행

Godot 4.8 에디터로 `game/project.godot` 을 열면 된다.
