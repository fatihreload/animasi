#!/usr/bin/env bash
# Menjalankan tes otomatis dengan renderer OpenGL software (Mesa llvmpipe) di Xvfb.
# Pemakaian:  GODOT=/path/ke/godot tests/run_tests.sh [stage1|stage2|stage3|all]   (bawaan: all)
# Tes memakai jendela nyata (1280x720); mode --headless tidak cocok karena jendelanya
# tidak bisa diubah ukurannya dan renderer-nya dummy.
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
WHICH="${1:-all}"

export LIBGL_ALWAYS_SOFTWARE=1
filter='^ALSA|audio|V-Sync|set_use_vsync|OpenGL API|init_output_device|status < 0|Unicode parsing error|^$'

run_one() {
  local script="$1"
  xvfb-run -a -s "-screen 0 1280x720x24" \
    "$GODOT" --rendering-driver opengl3 --resolution 1280x720 --path . \
    --script "res://tests/${script}.gd" 2>&1 \
    | grep -v -E "$filter"
  return "${PIPESTATUS[0]}"
}

status=0
if [[ "$WHICH" == "stage1" || "$WHICH" == "all" ]]; then
  echo "=== Stage 1 ==="
  run_one stage1_test || status=1
fi
if [[ "$WHICH" == "stage2" || "$WHICH" == "all" ]]; then
  echo "=== Stage 2 ==="
  run_one stage2_test || status=1
fi
if [[ "$WHICH" == "stage3" || "$WHICH" == "all" ]]; then
  echo "=== Stage 3 ==="
  run_one stage3_test || status=1
fi
exit $status
