#!/usr/bin/env bash
# ============================================================================
#  CrossDesk - Android build script (branch: android, baseline v1.7.9-1)
#
#  !!! UNVERIFIED DRAFT !!!
#  This script has NOT been tested on real hardware yet. It is written
#  from the official CI (build-android.yml) but may need fixes.
#  Please validate on your build machine, then commit any fixes back
#  to the android branch. Until then, treat it as a starting point.
#
#  Mirrors the official CI (build-android.yml):
#    - Android SDK: platform-tools, platforms;android-36.1,
#      build-tools;36.0.0, ndk;28.2.13676358
#    - Java 17
#    - xmake >= 3.1.1
#    - ./gradlew :app:assembleDebug :app:assembleRelease
#
#  Usage:
#    ./build_android.sh            Build debug + release APKs
#    ./build_android.sh debug      Build debug APK only
#    ./build_android.sh release    Build release (unsigned) APK only
#    ./build_android.sh clean      Clean then build both
#    ./build_android.sh sdk        Print required SDK/NDK versions
#
#  Env overrides:
#    ANDROID_HOME / ANDROID_SDK_ROOT   Android SDK dir
#    JAVA_HOME                          JDK 17
#    CROSSDESK_VERSION                  (default: 1.7.9)
#
#  Output: apps/android/app/build/outputs/apk/{debug,release}/
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="${SRC_DIR:-$SCRIPT_DIR}"
ANDROID_DIR="$SRC_DIR/apps/android"
CROSSDESK_VERSION="${CROSSDESK_VERSION:-1.7.9}"

ACTION="${1:-all}"

if [[ "$ACTION" == "sdk" ]]; then
    cat <<'EOF'
Required Android SDK components (install with sdkmanager):
  platform-tools
  platforms;android-36.1
  build-tools;36.0.0
  ndk;28.2.13676358
Required: JDK 17, xmake >= 3.1.1
EOF
    exit 0
fi

# --- sanity checks ----------------------------------------------------------
if [[ -z "${ANDROID_HOME:-}" && -z "${ANDROID_SDK_ROOT:-}" ]]; then
    echo "[ERROR] ANDROID_HOME / ANDROID_SDK_ROOT not set." >&2
    echo "        Run './build_android.sh sdk' to see required components." >&2
    exit 1
fi
export ANDROID_HOME="${ANDROID_HOME:-$ANDROID_SDK_ROOT}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"

if ! command -v java >/dev/null 2>&1; then
    echo "[ERROR] java not found; JDK 17 required." >&2
    exit 1
fi
java -version 2>&1 | head -1

if ! command -v xmake >/dev/null 2>&1; then
    echo "[ERROR] xmake not found; >= 3.1.1 required." >&2
    exit 1
fi
xmake --version | head -1

cd "$ANDROID_DIR"

if [[ "$ACTION" == "clean" ]]; then
    echo "==== gradle clean ===="
    ./gradlew --no-daemon clean
    ACTION=all
fi

case "$ACTION" in
    all)
        TASKS=":app:assembleDebug :app:assembleRelease"
        ;;
    debug)
        TASKS=":app:assembleDebug"
        ;;
    release)
        TASKS=":app:assembleRelease"
        ;;
    *)
        echo "Unknown action: $ACTION" >&2
        exit 1
        ;;
esac

echo "==== gradle build: $TASKS ===="
./gradlew --no-daemon --stacktrace $TASKS

echo "==== done ===="
echo "APKs:"
echo "  $ANDROID_DIR/app/build/outputs/apk/debug/app-debug.apk"
echo "  $ANDROID_DIR/app/build/outputs/apk/release/app-release-unsigned.apk"
