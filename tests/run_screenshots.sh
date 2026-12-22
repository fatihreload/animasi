#!/usr/bin/env bash
# Tangkapan layar landscape dan portrait berukuran ponsel (2400x1080, skala UI 2.7x).
# Pemakaian:  GODOT=/path/ke/godot tests/run_screenshots.sh OUT_DIR
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
OUT="${1:-build/screenshots}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"

export LIBGL_ALWAYS_SOFTWARE=1
filter='^ALSA|audio|V-Sync|set_use_vsync|OpenGL API|init_output_device|status < 0|^$'

echo "== landscape 2400x1080 =="
xvfb-run -a -s "-screen 0 2400x2400x24" \
  "$GODOT" --rendering-driver opengl3 --resolution 2400x1080 --path . \
  --script res://tests/screenshots.gd -- "$OUT/landscape" 2.7 2>&1 | grep -v -E "$filter" || true

echo "== portrait 1080x2400 =="
xvfb-run -a -s "-screen 0 2400x2400x24" \
  "$GODOT" --rendering-driver opengl3 --resolution 1080x2400 --path . \
  --script res://tests/screenshots.gd -- "$OUT/portrait" 2.7 2>&1 | grep -v -E "$filter" || true
