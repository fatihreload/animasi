#!/usr/bin/env bash
# Memasang Godot (dan opsional export templates) dari rilis resmi GitHub, dengan verifikasi SHA-512.
# Variabel:  GODOT_VERSION (mis. 4.3)   INSTALL_TEMPLATES=1 untuk memasang export templates.
# Di GitHub Actions, path binary diekspor sebagai GODOT lewat $GITHUB_ENV.
set -euo pipefail

GODOT_VERSION="${GODOT_VERSION:-4.3}"
BASE="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
BIN_ZIP="Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
TPZ="Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
DEST="${GODOT_HOME:-$HOME/godot}"

mkdir -p "$DEST"
cd "$DEST"

fetch() {
  curl -fsSL --retry 4 --retry-delay 3 -o "$1" "$BASE/$1"
}

verify() {
  # SHA512-SUMS.txt memuat "<hash>  <nama-file>"; periksa hanya baris untuk file ini.
  grep -F "  $1" SHA512-SUMS.txt | sha512sum -c -
}

fetch SHA512-SUMS.txt

if [ ! -x "$DEST/godot" ]; then
  fetch "$BIN_ZIP"
  verify "$BIN_ZIP"
  unzip -q -o "$BIN_ZIP"
  mv "Godot_v${GODOT_VERSION}-stable_linux.x86_64" godot
  chmod +x godot
  rm -f "$BIN_ZIP"
fi

if [ "${INSTALL_TEMPLATES:-0}" = "1" ]; then
  TPL_DIR="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
  if [ ! -f "$TPL_DIR/version.txt" ]; then
    fetch "$TPZ"
    verify "$TPZ"
    mkdir -p "$TPL_DIR"
    unzip -q -o "$TPZ" -d tpl_tmp
    mv tpl_tmp/templates/* "$TPL_DIR/"
    rm -rf tpl_tmp "$TPZ"
  fi
  echo "Export templates terpasang di $TPL_DIR"
fi

"$DEST/godot" --version
if [ -n "${GITHUB_ENV:-}" ]; then
  echo "GODOT=$DEST/godot" >> "$GITHUB_ENV"
fi
echo "GODOT=$DEST/godot"
