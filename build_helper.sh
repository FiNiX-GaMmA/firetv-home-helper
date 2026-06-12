#!/usr/bin/env bash
set -euo pipefail

# Build script for Home to Projectivy Accessibility Helper.
# Uses local Android Studio JBR (Java) and Android SDK build-tools.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SDK_ROOT="$HOME/Library/Android/sdk"
BUILD_TOOLS_VER="34.0.0"

# Locate Android Studio Java
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export JAVA_HOME
export PATH="$JAVA_HOME/bin:$PATH"

log() {
    printf '[build] %s\n' "$*"
}

log "Verifying build prerequisites..."
if [[ ! -d "$JAVA_HOME" ]]; then
    log "Error: Android Studio Java Runtime not found at $JAVA_HOME"
    exit 1
fi

if [[ ! -d "$SDK_ROOT" ]]; then
    log "Error: Android SDK not found at $SDK_ROOT"
    exit 1
fi

AAPT="$SDK_ROOT/build-tools/$BUILD_TOOLS_VER/aapt"
D8="$SDK_ROOT/build-tools/$BUILD_TOOLS_VER/d8"
ZIPALIGN="$SDK_ROOT/build-tools/$BUILD_TOOLS_VER/zipalign"
APKSIGNER="$SDK_ROOT/build-tools/$BUILD_TOOLS_VER/apksigner"
ANDROID_JAR="$SDK_ROOT/platforms/android-34/android.jar"

# Verify SDK tools
for tool in "$AAPT" "$D8" "$ZIPALIGN" "$APKSIGNER" "$ANDROID_JAR"; do
    if [[ ! -f "$tool" ]]; then
        log "Error: Required SDK file not found: $tool"
        exit 1
    fi
done

log "Cleaning previous builds..."
rm -rf "$SCRIPT_DIR/gen" "$SCRIPT_DIR/obj" "$SCRIPT_DIR/build"
mkdir -p "$SCRIPT_DIR/gen" "$SCRIPT_DIR/obj" "$SCRIPT_DIR/build/dex"

log "Generating R.java from resources..."
"$AAPT" package -f -m \
    -J "$SCRIPT_DIR/gen" \
    -M "$SCRIPT_DIR/AndroidManifest.xml" \
    -S "$SCRIPT_DIR/res" \
    -I "$ANDROID_JAR"

log "Compiling Java sources..."
javac -d "$SCRIPT_DIR/obj" \
    -classpath "$ANDROID_JAR" \
    -source 1.8 -target 1.8 \
    "$SCRIPT_DIR/gen/com/codex/firetvhome/R.java" \
    "$SCRIPT_DIR/src/com/codex/firetvhome/HomeRedirectService.java"

log "Converting class files to dex (D8)..."
"$D8" --output "$SCRIPT_DIR/build/dex" \
    --lib "$ANDROID_JAR" \
    --min-api 23 \
    "$SCRIPT_DIR/obj/com/codex/firetvhome/R.class" \
    "$SCRIPT_DIR/obj/com/codex/firetvhome/HomeRedirectService.class" \
    "$SCRIPT_DIR/obj/com/codex/firetvhome/HomeRedirectService\$RedirectRunnable.class"

log "Packaging initial unsigned APK..."
"$AAPT" package -f \
    -F "$SCRIPT_DIR/build/home-to-projectivy-unsigned.apk" \
    -M "$SCRIPT_DIR/AndroidManifest.xml" \
    -S "$SCRIPT_DIR/res" \
    -I "$ANDROID_JAR"

log "Adding classes.dex into APK..."
cd "$SCRIPT_DIR/build/dex"
"$AAPT" add "$SCRIPT_DIR/build/home-to-projectivy-unsigned.apk" classes.dex
cd "$SCRIPT_DIR"

log "Aligning APK..."
"$ZIPALIGN" -f 4 \
    "$SCRIPT_DIR/build/home-to-projectivy-unsigned.apk" \
    "$SCRIPT_DIR/build/home-to-projectivy-aligned.apk"

log "Verifying/generating sign keystore..."
KEYSTORE="$SCRIPT_DIR/build/debug.keystore"
if [[ ! -f "$KEYSTORE" ]]; then
    log "Generating debug keystore..."
    keytool -genkeypair -v \
        -keystore "$KEYSTORE" \
        -alias androiddebugkey \
        -keyalg RSA \
        -keysize 2048 \
        -validity 10000 \
        -storepass android \
        -keypass android \
        -dname "CN=Android Debug,O=Android,C=US"
fi

log "Signing APK..."
"$APKSIGNER" sign \
    --ks "$KEYSTORE" \
    --ks-pass pass:android \
    --key-pass pass:android \
    --ks-key-alias androiddebugkey \
    --out "$SCRIPT_DIR/build/home-to-projectivy.apk" \
    "$SCRIPT_DIR/build/home-to-projectivy-aligned.apk"

log "APK build successful! Location: $SCRIPT_DIR/build/home-to-projectivy.apk"
