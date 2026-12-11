#!/usr/bin/env bash
# 웹 빌드: game/ 를 build/web/ 으로 익스포트한다.
# 결과물은 저장소에 커밋되고, GitHub Actions 가 gh-pages 브랜치로 배포한다.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-godot}"
cd "$ROOT"

BUILD_NO=$(( $(git rev-list --count HEAD) + 1 ))
STAMP=$(TZ=Asia/Seoul date '+%Y-%m-%d %H:%M KST')
BRANCH=$(git rev-parse --abbrev-ref HEAD)
echo "build #${BUILD_NO} · ${STAMP} · ${BRANCH}" > game/build_info.txt

rm -rf build/web && mkdir -p build/web
cd game
"$GODOT" --headless --import >/dev/null 2>&1 || true
"$GODOT" --headless --export-release "Web" ../build/web/index.html
cd "$ROOT"
cp game/build_info.txt build/web/build_info.txt
touch build/web/.nojekyll
echo "Built: $(cat build/web/build_info.txt)"
ls -la build/web
