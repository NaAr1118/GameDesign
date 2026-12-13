#!/usr/bin/env bash
# 헤드리스로 Godot 테스트를 실행한다. 실패 시 0이 아닌 코드로 종료.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-godot}"
cd "$ROOT/game"
# 클래스 캐시/임포트 갱신 (TEST_ONLY=이름 이면 파일 이름에 그 글자가 든 테스트만)
"$GODOT" --headless --import >/dev/null 2>&1 || true
"$GODOT" --headless -s res://tests/run_tests.gd
