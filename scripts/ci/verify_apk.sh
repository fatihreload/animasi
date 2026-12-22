#!/usr/bin/env bash
# Pemeriksaan dasar APK hasil export: ada, bukan kosong, struktur zip valid, memuat manifest dan
# pustaka native arm64, dan tertandatangani (apksigner verify). Gagal = exit non-nol.
set -euo pipefail

APK="${1:?pemakaian: verify_apk.sh path/ke.apk}"
[ -s "$APK" ] || { echo "APK tidak ada atau kosong: $APK"; exit 1; }
echo "Ukuran: $(du -h "$APK" | cut -f1)"

unzip -tq "$APK" >/dev/null || { echo "Struktur zip APK rusak"; exit 1; }
LIST="$(unzip -Z1 "$APK")"
echo "$LIST" | grep -qx "AndroidManifest.xml" || { echo "AndroidManifest.xml tidak ada"; exit 1; }
echo "$LIST" | grep -q "^lib/arm64-v8a/libgodot_android.so$" || { echo "libgodot_android.so arm64 tidak ada"; exit 1; }

SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}}"
APKSIGNER="$(ls -d "$SDK"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1 || true)"
if [ -n "$APKSIGNER" ]; then
  "$APKSIGNER" verify --verbose "$APK" | head -8
else
  echo "::warning::apksigner tidak ditemukan; tanda tangan tidak diperiksa."
fi
echo "APK lolos pemeriksaan dasar."
