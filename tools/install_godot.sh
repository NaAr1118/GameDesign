#!/usr/bin/env bash
# Godot 엔진(헤드리스 사용) + Web 익스포트 템플릿 설치. 이미 설치돼 있으면 건너뜀.
set -euo pipefail
V="${GODOT_VERSION:-4.8}"
BIN=/opt/godot/Godot_v${V}-stable_linux.x86_64
TPL="$HOME/.local/share/godot/export_templates/${V}.stable"
URL="https://github.com/godotengine/godot/releases/download/${V}-stable"

if [ ! -x "$BIN" ]; then
  mkdir -p /opt/godot && cd /opt/godot
  curl -sfL -o godot.zip "$URL/Godot_v${V}-stable_linux.x86_64.zip"
  unzip -oq godot.zip && rm godot.zip
fi
ln -sf "$BIN" /usr/local/bin/godot

if [ ! -f "$TPL/web_nothreads_release.zip" ]; then
  tmp=$(mktemp -d) && cd "$tmp"
  curl -sfL -o t.tpz "$URL/Godot_v${V}-stable_export_templates.tpz"
  unzip -oq t.tpz 'templates/web*'
  mkdir -p "$TPL" && mv templates/* "$TPL/" && echo "${V}.stable" > "$TPL/version.txt"
  cd / && rm -rf "$tmp"
fi
godot --headless --version
