#!/usr/bin/env bash
# ============================================================================
#  CrossDesk - Linux build script (branch: linux-arm64-v1.7.10)
#
#  VALIDATED on: OrangePi 5 Plus (RK3588, Ubuntu 24.04, aarch64, system GCC 13,
#  CMake 3.28, Ninja 1.11, xmake 3.1.3). This script reproduces the artifacts
#  published in release crossdesk-linux-arm64-20261212.
#
#  Usage:
#    ./build_linux.sh              configure + build + package .deb
#    ./build_linux.sh config       configure only
#    ./build_linux.sh build        build only (reuse the existing config)
#    ./build_linux.sh deb          package .deb from an existing release binary
#    ./build_linux.sh clean        remove build/ then configure + build + deb
#    ./build_linux.sh deps         install apt build dependencies
#    ./build_linux.sh help         show this text
#
#  Env overrides:
#    CROSSDESK_VERSION   (default 1.7.10)
#    USE_WAYLAND         (default true; required for Wayland capture)
#    USE_CUDA            (default false; needs the NVIDIA toolkit when true)
#    USE_DRM             (default false; true adds DRM/KMS capture)
#    CC / CXX            optional; when unset the system GCC is used, which is
#                        how the released arm64 binary was built
#    DRY_RUN=1           print commands instead of executing them
#
#  Output:
#    build/linux/<xmake-arch>/release/crossdesk
#    crossdesk-linux-<deb-arch>-<version>.deb
#    crossdesk-virtual-desktop-xfce-linux-<deb-arch>-<version>.deb
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="${SRC_DIR:-$SCRIPT_DIR}"
CROSSDESK_VERSION="${CROSSDESK_VERSION:-1.7.10}"
USE_WAYLAND="${USE_WAYLAND:-true}"
USE_CUDA="${USE_CUDA:-false}"
USE_DRM="${USE_DRM:-false}"
DRY_RUN="${DRY_RUN:-0}"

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

xmake_arch() {
    case "$(uname -m)" in
        aarch64|arm64) echo arm64 ;;
        x86_64|amd64)  echo x86_64 ;;
        *) uname -m ;;
    esac
}

deb_arch() {
    case "$(uname -m)" in
        aarch64|arm64) echo arm64 ;;
        x86_64|amd64)  echo amd64 ;;
        *) uname -m ;;
    esac
}

usage() {
    awk 'NR==1{next} /^#/{sub(/^# ?/,""); print; next} {exit}' "${BASH_SOURCE[0]}"
}

install_deps() {
    echo "==== installing apt build dependencies ===="
    sudo apt-get update
    sudo apt-get install -y --no-install-recommends \
        build-essential cmake ninja-build ccache pkg-config autoconf automake libtool nasm \
        libdbus-1-dev libsystemd-dev libfribidi-dev libdrm-dev libfuse-dev libfuse3-dev \
        libwayland-dev libxkbcommon-dev libatspi2.0-dev \
        libpipewire-0.3-dev libspa-0.2-dev \
        libasound2-dev libpulse-dev libsndio-dev libgl-dev \
        libx11-dev libxext-dev libxrender-dev libxft-dev libxrandr-dev libxfixes-dev \
        libxcursor-dev libxi-dev libxv-dev libxtst-dev libxcb1-dev libxcb-randr0-dev \
        libxcb-xtest0-dev libxcb-xinerama0-dev libxcb-shape0-dev libxcb-xkb-dev \
        libxcb-xfixes0-dev libxcb-shm0-dev \
        dpkg-dev binutils \
        xvfb xfce4 dbus
    cat <<'EOF'

NOTE: USE_CUDA=true additionally requires the CUDA toolkit (nvcc) and a driver
      that provides libcuda. The released arm64 artifacts were built with
      USE_CUDA=false; see BUILD_NOTES.md for details.
EOF
}

if [[ "$ACTION" == "help" || "$ACTION" == "-h" || "$ACTION" == "--help" ]]; then
    usage
    exit 0
fi

if [[ "$ACTION" == "deps" ]]; then
    install_deps
    exit 0
fi

case "$ACTION" in
    all|config|build|deb|clean) ;;
    *)
        echo "Unknown action: $ACTION (try ./build_linux.sh help)" >&2
        exit 2
        ;;
esac

cd "$SRC_DIR"
if [[ ! -f xmake.lua ]]; then
    echo "ERROR: $SRC_DIR is not the CrossDesk source root (xmake.lua missing)." >&2
    exit 1
fi

if [[ "$ACTION" == "clean" ]]; then
    echo "==== removing build directory ===="
    rm -rf build
    ACTION=all
fi

BINARY="$SRC_DIR/build/linux/$(xmake_arch)/release/crossdesk"

if [[ "$ACTION" == "all" || "$ACTION" == "config" ]]; then
    command -v xmake >/dev/null 2>&1 || { echo "ERROR: xmake not found (>= 3.1.1 required)." >&2; exit 1; }
    echo "==== toolchain ===="
    echo "host arch : $(uname -m)"
    echo "xmake     : $(xmake --version | head -1)"
    cmake --version | head -1 || true
    ninja --version || true
    echo "CC        : ${CC:-<system default>}   CXX: ${CXX:-<system default>}"

    configure_args=(-v
        --CROSSDESK_VERSION="$CROSSDESK_VERSION"
        --USE_WAYLAND="$USE_WAYLAND"
        --USE_CUDA="$USE_CUDA"
        --USE_DRM="$USE_DRM"
        -m release -y)
    [[ -n "${CC:-}" ]] && configure_args+=(--cc="$CC")
    [[ -n "${CXX:-}" ]] && configure_args+=(--cxx="$CXX")

    echo "==== xmake configure ===="
    run xmake f "${configure_args[@]}"
fi

if [[ "$ACTION" == "all" || "$ACTION" == "build" ]]; then
    echo "==== xmake build ===="
    run xmake b -vy crossdesk
fi

if [[ "$ACTION" == "all" || "$ACTION" == "deb" ]]; then
    echo "==== package .deb ===="
    run bash "$SRC_DIR/apps/desktop/scripts/linux/package_deb.sh" \
        "$(deb_arch)" "$(xmake_arch)" "$CROSSDESK_VERSION"
fi

if [[ "$DRY_RUN" != "1" ]]; then
    if [[ ! -x "$BINARY" ]]; then
        echo "ERROR: expected binary missing: $BINARY" >&2
        exit 1
    fi
    echo "==== done ===="
    echo "binary: $BINARY"
    if [[ "$ACTION" == "all" || "$ACTION" == "deb" ]]; then
        for package_name in crossdesk crossdesk-virtual-desktop-xfce; do
            deb="$SRC_DIR/${package_name}-linux-$(deb_arch)-${CROSSDESK_VERSION}.deb"
            if [[ ! -s "$deb" ]]; then
                echo "ERROR: expected package missing: $deb" >&2
                exit 1
            fi
            dpkg-deb --info "$deb" | sed -n '1,4p'
            sha256sum "$deb"
        done
    fi
fi
