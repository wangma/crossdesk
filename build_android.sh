#!/usr/bin/env bash
# ============================================================================
#  CrossDesk - Android build script (branch: android-v1.7.10)
#
#  VALIDATED on: aarch64 Linux host (OrangePi 5 Plus, Ubuntu 24.04) with box64
#  wrapping the x86_64-only Android build tools; Android SDK with
#  platform-tools, platforms;android-36.1, build-tools;36.0.0,
#  ndk;28.2.13676358; JDK 17; xmake 3.1.3. Produces the artifacts published in
#  release crossdesk-android-arm64-20261212.
#
#  Usage:
#    ./build_android.sh            native + debug + release + verify + stage
#    ./build_android.sh native     build the native library only
#    ./build_android.sh debug      native + debug APK
#    ./build_android.sh release    native + release (unsigned) APK
#    ./build_android.sh verify     verify the APKs in the gradle output dir
#    ./build_android.sh stage      copy the APKs to dist/ with release names
#    ./build_android.sh clean      gradle clean, then rebuild everything
#    ./build_android.sh sdk        print the required SDK/NDK components
#    ./build_android.sh help       show this text
#
#  Env overrides:
#    ANDROID_HOME / ANDROID_SDK_ROOT   Android SDK directory (required)
#    JAVA_HOME                         JDK 17
#    CROSSDESK_VERSION                 default 1.7.10
#    CROSSDESK_VERSION_CODE            default 9
#    BOX64_BIN                         box64 executable (default: PATH, else
#                                      $HOME/box64/bin/box64)
#    SKIP_HOST_CHECK=1                 bypass the aarch64/box64 preflight
#    DRY_RUN=1                         print commands instead of executing them
#
#  Output:
#    apps/android/app/build/outputs/apk/{debug,release}/
#    dist/crossdesk-android-arm64-unsigned-<version>.apk
#    dist/crossdesk-android-arm64-debug-<version>.apk
#    dist/SHA256SUMS
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="${SRC_DIR:-$SCRIPT_DIR}"
ANDROID_DIR="$SRC_DIR/apps/android"
CROSSDESK_VERSION="${CROSSDESK_VERSION:-1.7.10}"
CROSSDESK_VERSION_CODE="${CROSSDESK_VERSION_CODE:-9}"
DRY_RUN="${DRY_RUN:-0}"

NDK_VERSION="28.2.13676358"
BUILD_TOOLS_VERSION="36.0.0"

ACTION="${1:-all}"

run() {
    if [[ "$DRY_RUN" == "1" ]]; then
        printf '[dry-run]'
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

usage() {
    awk 'NR==1{next} /^#/{sub(/^# ?/,""); print; next} {exit}' "${BASH_SOURCE[0]}"
}

RELEASE_APK="$ANDROID_DIR/app/build/outputs/apk/release/app-release-unsigned.apk"
DEBUG_APK="$ANDROID_DIR/app/build/outputs/apk/debug/app-debug.apk"

if [[ "$ACTION" == "help" || "$ACTION" == "-h" || "$ACTION" == "--help" ]]; then
    usage
    exit 0
fi

if [[ "$ACTION" == "sdk" ]]; then
    cat <<EOF
Required Android SDK components (install with sdkmanager):
  platform-tools
  platforms;android-36.1
  build-tools;$BUILD_TOOLS_VERSION
  ndk;$NDK_VERSION
Required: JDK 17, xmake >= 3.1.1

This branch was validated with the versions above. Other versions may work but
are not what the published APKs were built with.
EOF
    exit 0
fi

case "$ACTION" in
    all|native|debug|release|verify|stage|clean) ;;
    *)
        echo "Unknown action: $ACTION (try ./build_android.sh help)" >&2
        exit 2
        ;;
esac

# --- environment preflight ---------------------------------------------------
if [[ -z "${ANDROID_HOME:-}" && -z "${ANDROID_SDK_ROOT:-}" ]]; then
    echo "ERROR: ANDROID_HOME / ANDROID_SDK_ROOT is not set." >&2
    echo "       Run './build_android.sh sdk' to see the required components." >&2
    exit 1
fi
export ANDROID_HOME="${ANDROID_HOME:-$ANDROID_SDK_ROOT}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"

if [[ ! -d "$ANDROID_HOME/ndk/$NDK_VERSION" ]]; then
    echo "ERROR: Android NDK $NDK_VERSION not found under $ANDROID_HOME/ndk." >&2
    exit 1
fi

if ! command -v java >/dev/null 2>&1; then
    echo "ERROR: java not found; JDK 17 is required." >&2
    exit 1
fi
JAVA_MAJOR="$(java -version 2>&1 | sed -n 's/.*version "\([0-9][0-9]*\).*/\1/p' | head -1)"
if [[ -n "$JAVA_MAJOR" && "$JAVA_MAJOR" != "17" ]]; then
    echo "WARNING: JDK $JAVA_MAJOR found; the published APKs were built with JDK 17." >&2
fi

if ! command -v xmake >/dev/null 2>&1; then
    echo "ERROR: xmake not found (>= 3.1.1 required)." >&2
    exit 1
fi

HOST_ARCH="$(uname -m)"
if [[ "$HOST_ARCH" != "x86_64" && "${SKIP_HOST_CHECK:-0}" != "1" ]]; then
    # The Android SDK build tools (aapt2, aidl, zipalign) are x86_64-only, so a
    # non-x86_64 host needs an emulation layer plus an explicit aapt2 override.
    BOX64_BIN="${BOX64_BIN:-$(command -v box64 || true)}"
    if [[ -z "$BOX64_BIN" && -x "$HOME/box64/bin/box64" ]]; then
        BOX64_BIN="$HOME/box64/bin/box64"
    fi
    if [[ -z "$BOX64_BIN" || ! -x "$BOX64_BIN" ]]; then
        cat >&2 <<'EOF'
ERROR: this is a non-x86_64 host and box64 is not installed.
       The Android SDK ships x86_64-only build tools, so they cannot run here
       natively. Either run the build on an x86_64 machine, or install box64 and
       follow the "aarch64 host" section of BUILD_NOTES.md.
       Set SKIP_HOST_CHECK=1 to bypass this check at your own risk.
EOF
        exit 1
    fi
    GRADLE_PROPS="$HOME/.gradle/gradle.properties"
    if ! grep -qs '^[[:space:]]*android\.aapt2FromMavenOverride' "$GRADLE_PROPS"; then
        cat >&2 <<'EOF'
ERROR: box64 is present but Gradle is not pointed at an emulated aapt2.
       Android Gradle Plugin uses its own aapt2 binary, so wrapping the SDK
       copy is not enough. Add to ~/.gradle/gradle.properties:
         android.aapt2FromMavenOverride=/path/to/box64-wrapped/aapt2
       See the "aarch64 host" section of BUILD_NOTES.md for the full script.
EOF
        exit 1
    fi
fi

# --- build steps -------------------------------------------------------------
build_native() {
    echo "==== native library (xmake, NDK $NDK_VERSION) ===="
    run python3 -B "$ANDROID_DIR/scripts/build_native.py"
    if [[ "$DRY_RUN" != "1" ]]; then
        native_lib="$ANDROID_DIR/build/native/arm64-v8a/libcrossdesk_android.so"
        if [[ ! -s "$native_lib" ]]; then
            echo "ERROR: native library missing: $native_lib" >&2
            exit 1
        fi
        ls -l "$native_lib"
        file "$native_lib"
    fi
}

build_gradle() {
    echo "==== gradle: $1 (versionName=$CROSSDESK_VERSION versionCode=$CROSSDESK_VERSION_CODE) ===="
    ( cd "$ANDROID_DIR" && run ./gradlew --no-daemon --stacktrace \
        -PcrossdeskVersionName="$CROSSDESK_VERSION" \
        -PcrossdeskVersionCode="$CROSSDESK_VERSION_CODE" \
        $1 )
}

verify_apks() {
    local aapt2="$ANDROID_HOME/build-tools/$BUILD_TOOLS_VERSION/aapt2"
    local apksigner="$ANDROID_HOME/build-tools/$BUILD_TOOLS_VERSION/apksigner"
    echo "==== verifying APKs ===="
    for apk in "$RELEASE_APK" "$DEBUG_APK"; do
        if [[ ! -s "$apk" ]]; then
            echo "ERROR: missing APK: $apk" >&2
            exit 1
        fi
        ( cd "$ANDROID_DIR" && run python3 -B test/verify_apk.py "$apk" \
            --aapt2 "$aapt2" \
            --version-name "$CROSSDESK_VERSION" \
            --version-code "$CROSSDESK_VERSION_CODE" )
        if [[ "$DRY_RUN" != "1" ]]; then
            echo "OK  $apk"
        fi
    done
    if [[ -x "$apksigner" ]]; then
        echo "==== apksigner verify (debug) ===="
        run "$apksigner" verify "$DEBUG_APK"
    fi
}

stage_apks() {
    local dist="$SRC_DIR/dist"
    echo "==== staging APKs into dist/ ===="
    run mkdir -p "$dist"
    run cp "$RELEASE_APK" "$dist/crossdesk-android-arm64-unsigned-$CROSSDESK_VERSION.apk"
    run cp "$DEBUG_APK" "$dist/crossdesk-android-arm64-debug-$CROSSDESK_VERSION.apk"
    if [[ "$DRY_RUN" != "1" ]]; then
        ( cd "$dist" && sha256sum ./*.apk > SHA256SUMS && cat SHA256SUMS )
    fi
}

cd "$SRC_DIR"
if [[ ! -f xmake.lua ]]; then
    echo "ERROR: $SRC_DIR is not the CrossDesk source root (xmake.lua missing)." >&2
    exit 1
fi
if [[ ! -f "$ANDROID_DIR/scripts/build_native.py" ]]; then
    echo "ERROR: missing apps/android/scripts/build_native.py." >&2
    echo "       Run 'git submodule update --init --recursive' first." >&2
    exit 1
fi

case "$ACTION" in
    native)
        build_native
        ;;
    debug)
        build_native
        build_gradle ":app:assembleDebug"
        ;;
    release)
        build_native
        build_gradle ":app:assembleRelease"
        ;;
    verify)
        verify_apks
        ;;
    stage)
        stage_apks
        ;;
    all|clean)
        if [[ "$ACTION" == "clean" ]]; then
            ( cd "$ANDROID_DIR" && run ./gradlew --no-daemon clean )
        fi
        build_native
        build_gradle ":app:assembleDebug :app:assembleRelease"
        verify_apks
        stage_apks
        ;;
esac

echo "==== done ($ACTION) ===="
