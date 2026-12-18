#!/usr/bin/env bash
# 用真 renderer（GL Compatibility）行主場景流程，截圖寫入 screenshots/。
# 需要顯示器；冇顯示器就用 xvfb-run（要安裝 xvfb + Mesa）：
#   xvfb-run -s "-screen 0 1600x900x24" tools/capture_screenshots.sh
# 可用 GODOT 環境變數指定 Godot binary：
#   GODOT=/path/to/godot tools/capture_screenshots.sh
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT:-godot}"
exec "$GODOT_BIN" --path "$ROOT" --rendering-driver opengl3 --audio-driver Dummy \
	--resolution 1600x900 --script res://tools/capture_screenshots.gd
