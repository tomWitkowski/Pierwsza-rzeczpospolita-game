#!/usr/bin/env bash
# Buduje debug APK: build/pod_choragwia.apk
# Wymaga: Godot 4.8 w PATH (lub GODOT=...), szablonów eksportu 4.8,
# Android SDK (platform-tools, build-tools) w ANDROID_HOME, JDK 17+ i debug keystore.
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT="${GODOT:-godot}"
: "${ANDROID_HOME:=${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
KEYSTORE="${GODOT_ANDROID_KEYSTORE_DEBUG_PATH:-$HOME/.android/debug.keystore}"
VER="$("$GODOT" --version | sed -E 's/^([0-9]+\.[0-9]+(\.[0-9]+)?)\.([a-z]+).*/\1.\3/')"
TPL_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$VER"

missing=()
command -v "$GODOT" >/dev/null || missing+=("Godot 4.8 (https://godotengine.org/download) w PATH albo zmienna GODOT")
[ -f "$TPL_DIR/android_debug.apk" ] || missing+=("szablony eksportu Godota $VER w $TPL_DIR (Godot_v*_export_templates.tpz)")
[ -d "$ANDROID_HOME/platform-tools" ] || missing+=("Android SDK platform-tools w $ANDROID_HOME (sdkmanager 'platform-tools')")
ls "$ANDROID_HOME"/build-tools/*/apksigner >/dev/null 2>&1 || missing+=("Android SDK build-tools w $ANDROID_HOME (sdkmanager 'build-tools;35.0.1')")
command -v keytool >/dev/null || missing+=("JDK 17+ (keytool, java)")
[ -f "$KEYSTORE" ] || missing+=("debug keystore: keytool -genkeypair -keystore $KEYSTORE -storepass android -alias androiddebugkey -keypass android -keyalg RSA -validity 10000 -dname 'CN=Android Debug,O=Android,C=US'")

if [ ${#missing[@]} -gt 0 ]; then
  echo "Brakuje:" >&2
  printf '  - %s\n' "${missing[@]}" >&2
  exit 1
fi

export ANDROID_HOME
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KEYSTORE"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER="${GODOT_ANDROID_KEYSTORE_DEBUG_USER:-androiddebugkey}"
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="${GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD:-android}"

mkdir -p build
# Godot bierze ścieżkę SDK z ustawień edytora; ustawiamy ją jawnie.
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --export-debug "Android" build/pod_choragwia.apk
ls -lh build/pod_choragwia.apk
