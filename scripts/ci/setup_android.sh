#!/usr/bin/env bash
# Menyiapkan Android SDK + keystore untuk export Godot di CI.
#   setup_android.sh debug     -> membuat keystore debug sementara
#   setup_android.sh release   -> memakai RELEASE_KEYSTORE_BASE64 (dari GitHub Secrets)
# Prasyarat: JAVA_HOME (setup-java), ANDROID_HOME (preinstalled di runner ubuntu-24.04).
set -euo pipefail

MODE="${1:?pemakaian: setup_android.sh debug|release}"
GODOT_VERSION="${GODOT_VERSION:-4.3}"
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}}"
JDK="${JAVA_HOME:?JAVA_HOME belum diset; jalankan actions/setup-java dulu}"
KEYDIR="${RUNNER_TEMP:-/tmp}/fatix-keys"

[ -d "$SDK" ] || { echo "Android SDK tidak ditemukan di $SDK"; exit 1; }

# Komponen yang dibutuhkan export Godot 4.3 tanpa Gradle: platform, build-tools (apksigner), platform-tools.
SDKMANAGER="$(command -v sdkmanager || true)"
[ -n "$SDKMANAGER" ] || SDKMANAGER="$SDK/cmdline-tools/latest/bin/sdkmanager"
if [ -x "$SDKMANAGER" ]; then
  yes | "$SDKMANAGER" --sdk_root="$SDK" --licenses >/dev/null || true
  "$SDKMANAGER" --sdk_root="$SDK" "platform-tools" "platforms;android-34" "build-tools;34.0.0"
else
  echo "::warning::sdkmanager tidak ditemukan; memakai komponen SDK yang sudah ada di runner."
fi
ls "$SDK/build-tools" || { echo "Folder build-tools kosong"; exit 1; }

mkdir -p "$KEYDIR"
chmod 700 "$KEYDIR"

if [ "$MODE" = "debug" ]; then
  DEBUG_KS="$KEYDIR/debug.keystore"
  keytool -genkeypair -v -keystore "$DEBUG_KS" -storetype PKCS12 \
    -storepass android -keypass android -alias androiddebugkey \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US" >/dev/null
  export_env() { echo "$1=$2" >> "${GITHUB_ENV:-/dev/null}"; echo "$1 diset"; }
  export_env GODOT_ANDROID_KEYSTORE_DEBUG_PATH "$DEBUG_KS"
  export_env GODOT_ANDROID_KEYSTORE_DEBUG_USER androiddebugkey
  export_env GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD android
elif [ "$MODE" = "release" ]; then
  : "${RELEASE_KEYSTORE_BASE64:?RELEASE_KEYSTORE_BASE64 kosong}"
  : "${GODOT_ANDROID_KEYSTORE_RELEASE_USER:?alias keystore release kosong}"
  : "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:?password keystore release kosong}"
  RELEASE_KS="$KEYDIR/release.keystore"
  printf '%s' "$RELEASE_KEYSTORE_BASE64" | base64 -d > "$RELEASE_KS"
  chmod 600 "$RELEASE_KS"
  echo "GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$RELEASE_KS" >> "${GITHUB_ENV:-/dev/null}"
else
  echo "Mode tidak dikenal: $MODE"; exit 2
fi

# Godot membaca lokasi SDK dan JDK dari pengaturan editor, jadi tulis berkas pengaturannya.
CFG_DIR="$HOME/.config/godot"
mkdir -p "$CFG_DIR"
{
  echo '[gd_resource type="EditorSettings" format=3]'
  echo
  echo '[resource]'
  echo "export/android/android_sdk_path = \"$SDK\""
  echo "export/android/java_sdk_path = \"$JDK\""
  if [ "$MODE" = "debug" ]; then
    echo "export/android/debug_keystore = \"$KEYDIR/debug.keystore\""
    echo 'export/android/debug_keystore_user = "androiddebugkey"'
    echo 'export/android/debug_keystore_pass = "android"'
  fi
} > "$CFG_DIR/editor_settings-${GODOT_VERSION}.tres"
echo "Pengaturan editor Godot ditulis ke $CFG_DIR/editor_settings-${GODOT_VERSION}.tres"
