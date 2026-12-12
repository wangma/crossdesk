#!/usr/bin/env bash
# ============================================================================
#  Run the x86_64-only Android SDK/NDK host tools on an aarch64 host via box64.
#
#  The Android NDK ships only a linux-x86_64 LLVM toolchain and the SDK build
#  tools (aapt2, aidl, zipalign) are x86_64 binaries as well. On aarch64 boxes
#  they have to be executed through box64. qemu-user is NOT sufficient here:
#  this kernel has no binfmt_misc, and clang spawns children (cc1, ld.lld) that
#  qemu-user can only exec through the kernel binfmt handler, while box64
#  intercepts execve itself.
#
#  What it does (idempotent, modifies the SDK in place):
#    1. NDK toolchains/llvm/prebuilt/linux-x86_64/
#         bin/        -> wrapper scripts
#         bin.x86_64/ -> original binaries (renamed on first run)
#    2. build-tools/<version>/{aapt2,aidl,zipalign}
#         <tool>        -> wrapper script
#         <tool>.x86_64 -> original binary (renamed on first run)
#    3. ~/android-box64/aapt2 + ~/.gradle/gradle.properties
#         Android Gradle Plugin downloads its own aapt2, so it needs an
#         explicit override: android.aapt2FromMavenOverride=<wrapper>
#
#  Usage:
#    ./scripts/setup_box64_android.sh            apply wrappers
#    ./scripts/setup_box64_android.sh --check    report status only
#
#  Env:
#    ANDROID_HOME / ANDROID_SDK_ROOT   SDK dir (required)
#    BOX64_BIN                         box64 executable (default: PATH, else
#                                      $HOME/box64/bin/box64)
#    NDK_VERSION                       default 28.2.13676358
#    BUILD_TOOLS_VERSION               default 36.0.0
#    WRAPPER_DIR                       default $HOME/android-box64
# ============================================================================
set -euo pipefail

NDK_VERSION="${NDK_VERSION:-28.2.13676358}"
BUILD_TOOLS_VERSION="${BUILD_TOOLS_VERSION:-36.0.0}"
WRAPPER_DIR="${WRAPPER_DIR:-$HOME/android-box64}"
GRADLE_PROPS="$HOME/.gradle/gradle.properties"
CHECK_ONLY=0
[[ "${1:-}" == "--check" ]] && CHECK_ONLY=1

if [[ -z "${ANDROID_HOME:-}" && -z "${ANDROID_SDK_ROOT:-}" ]]; then
    echo "ERROR: ANDROID_HOME / ANDROID_SDK_ROOT is not set." >&2
    exit 1
fi
SDK="${ANDROID_HOME:-$ANDROID_SDK_ROOT}"
NDK_BIN="$SDK/ndk/$NDK_VERSION/toolchains/llvm/prebuilt/linux-x86_64/bin"
BUILD_TOOLS="$SDK/build-tools/$BUILD_TOOLS_VERSION"

BOX64_BIN="${BOX64_BIN:-$(command -v box64 || true)}"
if [[ -z "$BOX64_BIN" && -x "$HOME/box64/bin/box64" ]]; then
    BOX64_BIN="$HOME/box64/bin/box64"
fi

echo "host      : $(uname -m)"
echo "sdk       : $SDK"
echo "ndk bin   : $NDK_BIN"
echo "box64     : ${BOX64_BIN:-<missing>}"
echo "wrappers  : $WRAPPER_DIR"

problems=0
[[ -x "$BOX64_BIN" ]] || { echo "ERROR: box64 not found; set BOX64_BIN." >&2; problems=1; }
[[ -d "$NDK_BIN" ]] || { echo "ERROR: NDK bin dir missing: $NDK_BIN" >&2; problems=1; }
[[ -d "$BUILD_TOOLS" ]] || { echo "ERROR: build-tools dir missing: $BUILD_TOOLS" >&2; problems=1; }
(( problems == 0 )) || exit 1

if (( CHECK_ONLY )); then
    grep -qs '^[[:space:]]*android\.aapt2FromMavenOverride' "$GRADLE_PROPS" \
        && echo "gradle override : set" || echo "gradle override : MISSING"
    [[ -x "$WRAPPER_DIR/aapt2" ]] \
        && echo "wrapper aapt2   : present" || echo "wrapper aapt2   : MISSING"
    echo "ndk wrappers    : $(grep -ls BOX64_NOBANNER "$NDK_BIN"/* 2>/dev/null | wc -l) / $(ls "$NDK_BIN" 2>/dev/null | wc -l)"
    exit 0
fi

[[ "$(uname -m)" == "x86_64" ]] && echo "NOTE: host is x86_64; wrapping is usually unnecessary." >&2

# --- NDK LLVM toolchain ------------------------------------------------------
if [[ ! -d "$NDK_BIN.x86_64" ]]; then
    mv "$NDK_BIN" "$NDK_BIN.x86_64"
    mkdir -p "$NDK_BIN"
    echo "moved original NDK tools to $NDK_BIN.x86_64"
fi
count=0
for tool in "$NDK_BIN.x86_64"/*; do
    name="$(basename "$tool")"
    [[ -f "$tool" ]] || continue
    cat > "$NDK_BIN/$name" <<EOF
#!/bin/sh
BASE=\$(dirname "\$0")
BOX64_NOBANNER=1 BOX64_LOG=0 exec "$BOX64_BIN" "\$BASE/../bin.x86_64/$name" "\$@"
EOF
    chmod +x "$NDK_BIN/$name"
    count=$((count + 1))
done
echo "NDK wrappers: $count"

# --- SDK build tools ---------------------------------------------------------
wrap_build_tool() {
    local tool="$1"
    local real="$tool.x86_64"
    if [[ ! -f "$BUILD_TOOLS/$real" ]]; then
        cp -p "$BUILD_TOOLS/$tool" "$BUILD_TOOLS/$real"
    fi
    cat > "$BUILD_TOOLS/$tool" <<EOF
#!/bin/sh
SELF=\$(readlink -f "\$0")
BOX64_NOBANNER=1 BOX64_LOG=0 exec "$BOX64_BIN" "\${SELF}.x86_64" "\$@"
EOF
    chmod +x "$BUILD_TOOLS/$tool"
    echo "wrapped $BUILD_TOOLS/$tool"
}
for tool in aapt2 aidl zipalign; do
    [[ -f "$BUILD_TOOLS/$tool" ]] && wrap_build_tool "$tool"
done

# --- AGP aapt2 override ------------------------------------------------------
mkdir -p "$WRAPPER_DIR"
if [[ ! -f "$WRAPPER_DIR/aapt2.x86_64" ]]; then
    cp -p "$BUILD_TOOLS/aapt2.x86_64" "$WRAPPER_DIR/aapt2.x86_64"
fi
cat > "$WRAPPER_DIR/aapt2" <<EOF
#!/bin/sh
SELF=\$(readlink -f "\$0")
BOX64_NOBANNER=1 BOX64_LOG=0 exec "$BOX64_BIN" "\${SELF}.x86_64" "\$@"
EOF
chmod +x "$WRAPPER_DIR/aapt2"

mkdir -p "$(dirname "$GRADLE_PROPS")"
if ! grep -qs '^[[:space:]]*android\.aapt2FromMavenOverride' "$GRADLE_PROPS"; then
    {
        echo "# AGP ships an x86_64-only aapt2; point it at the box64 wrapper."
        echo "android.aapt2FromMavenOverride=$WRAPPER_DIR/aapt2"
    } >> "$GRADLE_PROPS"
    echo "added android.aapt2FromMavenOverride to $GRADLE_PROPS"
else
    echo "aapt2 override already present in $GRADLE_PROPS"
fi

cat <<EOF

Done. Next:
  export ANDROID_HOME=$SDK
  ./build_android.sh            # native + APKs + verify + stage
EOF
