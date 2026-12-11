# GameDesign

Godot 4.8 로 만드는 웹 게임. Claude 가 기능을 구현하고, 사람이 웹에서 테스트한다.

- **플레이(테스트)**: GitHub Pages — `https://naar1118.github.io/GameDesign/`
- **기획서**: [design/GDD.md](design/GDD.md) · 요청 이력: [design/REQUESTS.md](design/REQUESTS.md)

## 흐름

1. 기능 요청 → Claude 가 `design/` 에 요청·기획 기록
2. `game/` 에 구현 + 헤드리스 테스트
3. `tools/build_web.sh` 로 `build/web/` 에 웹 빌드 → 커밋/푸시
4. GitHub Actions 가 `build/web/` 을 `gh-pages` 브랜치로 배포 → Pages 에서 테스트
5. 화면 좌하단 `build #N` 으로 어떤 빌드인지 확인 후 피드백

## 최초 1회 설정 (저장소 관리자)

Settings → Pages → Build and deployment → Source: **Deploy from a branch**, Branch: **gh-pages** / **(root)**

## 로컬에서 직접 실행

Godot 4.8 에디터로 `game/project.godot` 을 열면 된다.
