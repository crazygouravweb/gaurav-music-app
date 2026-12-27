#!/usr/bin/env bash
set -euo pipefail

# Compile-check and package an unsigned APK from android/ using standard Android SDK tools.
# Usage: ANDROID_HOME=/path/to/sdk ./android/build.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
BUILD_TOOLS_VERSION="${BUILD_TOOLS_VERSION:-35.0.1}"
PLATFORM_VERSION="${PLATFORM_VERSION:-android-35}"

BT="$SDK/build-tools/$BUILD_TOOLS_VERSION"
ANDROID_JAR="$SDK/platforms/$PLATFORM_VERSION/android.jar"
OUT_DIR="${OUT_DIR:-$SCRIPT_DIR/build}"

if [[ ! -x "$BT/aapt2" ]]; then
  echo "Error: aapt2 not found at $BT/aapt2 (set ANDROID_HOME / BUILD_TOOLS_VERSION)." >&2
  exit 1
fi
if [[ ! -f "$ANDROID_JAR" ]]; then
  echo "Error: android.jar not found at $ANDROID_JAR (set ANDROID_HOME / PLATFORM_VERSION)." >&2
  exit 1
fi

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/compiled" "$OUT_DIR/gen" "$OUT_DIR/classes" "$OUT_DIR/dex"

echo "1/4 Compiling resources with aapt2..."
"$BT/aapt2" compile --dir "$SCRIPT_DIR/res" -o "$OUT_DIR/compiled/res.zip"

echo "2/4 Linking resources and generating R.java..."
"$BT/aapt2" link \
  -o "$OUT_DIR/unsigned.apk" \
  -I "$ANDROID_JAR" \
  --manifest "$SCRIPT_DIR/AndroidManifest.xml" \
  --java "$OUT_DIR/gen" \
  "$OUT_DIR/compiled/res.zip"

echo "3/4 Compiling Java sources..."
JAVA_FILES=()
while IFS= read -r f; do
  JAVA_FILES+=("$f")
done < <(find "$OUT_DIR/gen" "$SCRIPT_DIR/src" -name "*.java" | sort)
javac --release 8 -cp "$ANDROID_JAR" -d "$OUT_DIR/classes" "${JAVA_FILES[@]}"

echo "4/4 Dexing bytecode with d8..."
CLASS_FILES=()
while IFS= read -r f; do
  CLASS_FILES+=("$f")
done < <(find "$OUT_DIR/classes" -name "*.class" | sort)
"$BT/d8" --min-api 24 --lib "$ANDROID_JAR" --output "$OUT_DIR/dex" "${CLASS_FILES[@]}"

echo "Build succeeded: $OUT_DIR/unsigned.apk and $OUT_DIR/dex/classes.dex"
