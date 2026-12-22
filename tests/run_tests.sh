#!/usr/bin/env bash
# Menjalankan tes otomatis dengan renderer OpenGL software (Mesa llvmpipe) di Xvfb.
# Pemakaian:  GODOT=/path/ke/godot tests/run_tests.sh
# Tes memakai jendela nyata (1280x720); mode --headless tidak cocok karena jendelanya
# tidak bisa diubah ukurannya dan renderer-nya dummy.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"

export LIBGL_ALWAYS_SOFTWARE=1
xvfb-run -a -s "-screen 0 1280x720x24" \
  "$GODOT" --rendering-driver opengl3 --resolution 1280x720 --path . \
  --script res://tests/stage1_test.gd 2>&1 \
  | grep -v -E '^ALSA|audio|V-Sync|set_use_vsync|OpenGL API|init_output_device|status < 0|^$'
exit "${PIPESTATUS[0]}"
