#!/usr/bin/env bash
# 一鍵本地打包：測試 → 截圖（可 skip）→ 匯出 Linux/Windows/Dedicated Server → zip → SHA-256 校驗檔。
# 只會寫 build/ 同 screenshots/；唔會 commit、push、tag、改版本號或者發佈。
# 要發佈請自己檢查結果後再決定（見 README「版本習慣」）。
#
# 用法：
#   GODOT=/path/to/godot tools/release.sh
#   tools/release.sh --skip-screenshots --skip-tests
# 選項：
#   --version=X.Y.Z     版本標籤（預設由 README 嘅「版本：`vX.Y.Z`」讀取）
#   --output-dir=DIR    輸出目錄（預設 build/release）
#   --skip-tests        跳過九個 headless 測試
#   --skip-screenshots  跳過重新截圖（冇 DISPLAY / xvfb-run 時用）
#   --skip-export       重用 build/linux、build/windows 現有 binary
#   --help              顯示用法
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT:-godot}"

SKIP_TESTS=0
SKIP_SCREENSHOTS=0
SKIP_EXPORT=0
VERSION=""
OUT_DIR=""

usage() {
	cat <<'EOF'
用法：GODOT=/path/to/godot tools/release.sh [options]

一鍵本地打包：測試 → 截圖 → 匯出 Linux/Windows/Dedicated Server → zip → SHA-256。
只會寫 build/ 同 screenshots/；唔會 commit / push / tag / 改版本 / 發佈。

選項：
  --version=X.Y.Z     版本標籤（預設由 README「版本：`vX.Y.Z`」讀取）
  --output-dir=DIR    輸出目錄（預設 build/release）
  --skip-tests        跳過九個 headless 測試
  --skip-screenshots  跳過重新截圖（冇 DISPLAY / xvfb-run 時用）
  --skip-export       重用 build/linux、build/windows 現有 binary
  --help              顯示用法

環境變數：
  GODOT               Godot binary（預設 godot）
EOF
}

while [ $# -gt 0 ]; do
	case "$1" in
		--help|-h)
			usage
			exit 0
			;;
		--skip-tests)
			SKIP_TESTS=1
			;;
		--skip-screenshots)
			SKIP_SCREENSHOTS=1
			;;
		--skip-export)
			SKIP_EXPORT=1
			;;
		--version=*)
			VERSION="${1#*=}"
			;;
		--output-dir=*)
			OUT_DIR="${1#*=}"
			;;
		*)
			echo "release.sh: 未知選項：$1" >&2
			usage >&2
			exit 2
			;;
	esac
	shift
done

if ! command -v "$GODOT_BIN" >/dev/null 2>&1 && [ ! -x "$GODOT_BIN" ]; then
	echo "release.sh: 搵唔到 Godot binary：$GODOT_BIN（可用 GODOT=/path/to/godot）" >&2
	exit 1
fi

if [ -z "$VERSION" ]; then
	VERSION="$(grep -oE '版本：`v[0-9]+\.[0-9]+\.[0-9]+`' "$ROOT/README.md" 2>/dev/null \
		| head -1 | sed -E 's/.*`v([^`]+)`/\1/' || true)"
fi
if [ -z "$VERSION" ]; then
	VERSION="dev"
fi

if [ -z "$OUT_DIR" ]; then
	OUT_DIR="$ROOT/build/release"
fi
case "$OUT_DIR" in
	/*) ;;
	*) OUT_DIR="$ROOT/$OUT_DIR" ;;
esac

LINUX_BIN="$ROOT/build/linux/LaneTowerWars.x86_64"
WIN_BIN="$ROOT/build/windows/LaneTowerWars.exe"
SERVER_BIN="$ROOT/build/server/LaneTowerWarsServer.x86_64"
LINUX_ZIP="$OUT_DIR/LaneTowerWars-v${VERSION}-linux.zip"
WIN_ZIP="$OUT_DIR/LaneTowerWars-v${VERSION}-windows.zip"
SERVER_ZIP="$OUT_DIR/LaneTowerWars-v${VERSION}-server-linux.zip"
SUMS="$OUT_DIR/LaneTowerWars-v${VERSION}-SHA256SUMS.txt"

echo "== release.sh =="
echo "root:    $ROOT"
echo "godot:   $GODOT_BIN"
echo "version: v$VERSION"
echo "output:  $OUT_DIR"
echo "（呢個 script 唔會 commit / push / tag / 改版本；只會產生本機檔案）"

mkdir -p "$OUT_DIR/logs"

# ---------------------------------------------------------------------------
# 1) 測試
# ---------------------------------------------------------------------------
if [ "$SKIP_TESTS" -eq 0 ]; then
	echo ""
	echo "== 1/5 tests =="
	for t in test_sim test_ai test_ui test_meta test_net_protocol test_net_snapshot test_net_match test_ui_online test_perf_log test_draw_cache; do
		echo "-- $t"
		set +e
		"$GODOT_BIN" --headless --path "$ROOT" -s "res://tests/$t.gd" \
			> "$OUT_DIR/logs/$t.log" 2>&1
		code=$?
		set -e
		tail -n 2 "$OUT_DIR/logs/$t.log" | sed 's/^/   /'
		if [ "$code" -ne 0 ]; then
			echo "release.sh: $t 失敗（exit $code）；完整 log：$OUT_DIR/logs/$t.log" >&2
			exit 1
		fi
	done
else
	echo ""
	echo "== 1/5 tests (skipped) =="
fi

# ---------------------------------------------------------------------------
# 2) 截圖
# ---------------------------------------------------------------------------
if [ "$SKIP_SCREENSHOTS" -eq 0 ]; then
	echo ""
	echo "== 2/5 screenshots =="
	if [ -n "${DISPLAY:-}" ]; then
		GODOT="$GODOT_BIN" "$ROOT/tools/capture_screenshots.sh"
	elif command -v xvfb-run >/dev/null 2>&1; then
		GODOT="$GODOT_BIN" xvfb-run -s "-screen 0 1600x900x24" "$ROOT/tools/capture_screenshots.sh"
	else
		echo "release.sh: 冇 DISPLAY 亦冇 xvfb-run；請喺有顯示器環境行，或加 --skip-screenshots" >&2
		exit 1
	fi
else
	echo ""
	echo "== 2/5 screenshots (skipped) =="
fi

# ---------------------------------------------------------------------------
# 3) 匯出 Linux / Windows
# ---------------------------------------------------------------------------
if [ "$SKIP_EXPORT" -eq 0 ]; then
	echo ""
	echo "== 3/5 export =="
	mkdir -p "$ROOT/build/linux" "$ROOT/build/windows" "$ROOT/build/server"
	"$GODOT_BIN" --headless --path "$ROOT" --export-release "Windows Desktop" "$WIN_BIN"
	"$GODOT_BIN" --headless --path "$ROOT" --export-release "Linux" "$LINUX_BIN"
	"$GODOT_BIN" --headless --path "$ROOT" --export-release "Linux Dedicated Server" "$SERVER_BIN"
else
	echo ""
	echo "== 3/5 export (skipped — reuse existing binaries) =="
fi
for f in "$LINUX_BIN" "$WIN_BIN" "$SERVER_BIN"; do
	if [ ! -f "$f" ]; then
		echo "release.sh: 缺少匯出檔：$f（移除 --skip-export 再行，或先匯出）" >&2
		exit 1
	fi
done

# ---------------------------------------------------------------------------
# 4) zip
# ---------------------------------------------------------------------------
make_zip() {
	local src="$1"
	local dst="$2"
	rm -f "$dst"
	if command -v zip >/dev/null 2>&1; then
		(cd "$(dirname "$src")" && zip -q -j "$dst" "$(basename "$src")")
	elif command -v python3 >/dev/null 2>&1; then
		python3 -I - "$src" "$dst" <<'PY'
import sys, zipfile
src, dst = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dst, "w", compression=zipfile.ZIP_DEFLATED) as z:
    z.write(src, arcname=src.rsplit("/", 1)[-1])
PY
	else
		echo "release.sh: 需要 zip 或 python3 嚟建立 zip" >&2
		return 1
	fi
}

echo ""
echo "== 4/5 zip =="
make_zip "$LINUX_BIN" "$LINUX_ZIP"
make_zip "$WIN_BIN" "$WIN_ZIP"
make_zip "$SERVER_BIN" "$SERVER_ZIP"
echo "  $(basename "$LINUX_ZIP")"
echo "  $(basename "$WIN_ZIP")"
echo "  $(basename "$SERVER_ZIP")"

# ---------------------------------------------------------------------------
# 5) SHA-256
# ---------------------------------------------------------------------------
echo ""
echo "== 5/5 sha256 =="
if command -v sha256sum >/dev/null 2>&1; then
	( cd "$OUT_DIR" && sha256sum "$(basename "$LINUX_ZIP")" "$(basename "$WIN_ZIP")" "$(basename "$SERVER_ZIP")" > "$(basename "$SUMS")" )
elif command -v shasum >/dev/null 2>&1; then
	( cd "$OUT_DIR" && shasum -a 256 "$(basename "$LINUX_ZIP")" "$(basename "$WIN_ZIP")" "$(basename "$SERVER_ZIP")" > "$(basename "$SUMS")" )
else
	echo "release.sh: 需要 sha256sum 或 shasum" >&2
	exit 1
fi
cat "$SUMS"

echo ""
echo "== done =="
ls -lh "$LINUX_ZIP" "$WIN_ZIP" "$SERVER_ZIP" "$SUMS"
echo "未做亦唔會自動做：git commit / push / tag / 版本 bump / 上載發佈。"
echo "發佈時記得：push port-line-td、fast-forward main（git push origin port-line-td:main）、gh release create；GitHub 預設分支 main 決定 README 顯示版本。"
