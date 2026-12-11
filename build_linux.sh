#!/usr/bin/env bash
# ============================================================================
#  CrossDesk - Linux build script (baseline v1.7.9-1)
#
#  !!! UNVERIFIED DRAFT !!!
#  This script has NOT been tested on real Linux/arm64 hardware yet.
#  It is written from the official CI (build.yml) but may need fixes.
#  Please validate on your OrangePi 5 Plus, then commit any fixes back
#  to the linux-arm64 branch. Until then, treat it as a starting point.
#
#  Mirrors the official CI (build.yml build-linux job):
#    xmake f --CROSSDESK_VERSION=... --USE_CUDA=true --USE_WAYLAND=true \
#            --cc=gcc-10 --cxx=g++-10
#    xmake b crossdesk
#
#  Usage:
#    ./build_linux.sh              Configure + build (release)
#    ./build_linux.sh config       Configure only
#    ./build_linux.sh build        Build only (reuse existing config)
#    ./build_linux.sh clean        Clean build dir then configure + build
#    ./build_linux.sh deps         Install apt build dependencies only
#
#  Env overrides:
#    SRC_DIR        source dir (default: script dir / crossdesk)
#    CROSSDESK_VERSION  (default: 1.7.9)
#    USE_CUDA       true|false (default: true)
#    USE_WAYLAND    true|false (default: true)
#    CC / CXX       compiler (default: gcc-10 / g++-10 if present, else gcc/g++)
#
#  Output: build/linux/<arch>/release/crossdesk
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="${SRC_DIR:-$SCRIPT_DIR/crossdesk}"
CROSSDESK_VERSION="${CROSSDESK_VERSION:-1.7.9}"
USE_CUDA="${USE_CUDA:-true}"
USE_WAYLAND="${USE_WAYLAND:-true}"

# Prefer gcc-10 (official CI baseline), fall back to default gcc.
if [[ -z "${CC:-}" ]]; then
    if command -v gcc-10 >/dev/null 2>&1; then CC=gcc-10; else CC=gcc; fi
fi
if [[ -z "${CXX:-}" ]]; then
    if command -v g++-10 >/dev/null 2>&1; then CXX=g++-10; else CXX=g++; fi
fi

ACTION="${1:-all}"

install_deps() {
    echo "==== installing apt build dependencies ===="
    sudo apt-get update
    sudo apt-get install -y --no-install-recommends \
        build-essential cmake ninja-build pkg-config autoconf automake libtool nasm \
        libdbus-1-dev libsystemd-dev libfribidi-dev libdrm-dev libfuse-dev libfuse3-dev \
        libwayland-dev libxkbcommon-dev libatspi2.0-dev \
        libpipewire-0.3-dev libspa-0.2-dev \
        xvfb xfce4 dbus
    echo "NOTE: CUDA toolkit (nvcc) is required when USE_CUDA=true."
    echo "      Install CUDA 12.x from NVIDIA if not already present."
}

if [[ "$ACTION" == "deps" ]]; then
    install_deps
    exit 0
fi

cd "$SRC_DIR"

if [[ "$ACTION" == "clean" ]]; then
    echo "==== cleaning build dir ===="
    rm -rf build
    ACTION=all
fi

echo "==== toolchain ===="
echo "CC=$CC CXX=$CXX"
command -v xmake && xmake --version | head -1
command -v cmake && cmake --version | head -1
command -v ninja && ninja --version
uname -m

if [[ "$ACTION" == "all" ]]; then
    echo "==== xmake configure ===="
    xmake f -v --CROSSDESK_VERSION="$CROSSDESK_VERSION" \
        --USE_CUDA="$USE_CUDA" --USE_WAYLAND="$USE_WAYLAND" \
        --cc="$CC" --cxx="$CXX" --root -y
fi

if [[ "$ACTION" == "all" || "$ACTION" == "build" ]]; then
    echo "==== xmake build ===="
    xmake b -vy --root crossdesk
    echo "==== done ===="
    echo "Output: $SRC_DIR/build/linux/$(uname -m)/release/crossdesk"
fi
