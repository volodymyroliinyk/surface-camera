#!/bin/bash
# Fetch pinned third-party sources, apply the patches and build. Run WITHOUT sudo.
#   modules    kernel modules -> build/modules, build/v4l2loopback (before stage 1)
#   libcamera  patched libcamera -> opt/ (after stage 1, which installs its build tools)
# Refuses to touch an existing build.
set -euo pipefail
[ "$EUID" -ne 0 ] || { echo "Run without sudo"; exit 1; }
R="$(cd "$(dirname "$0")/.." && pwd)"; K="$(uname -r)"
A_URL=https://github.com/amirhusseinzia/surface-laptop-ipu3-camera
A_REV=bab8cdd4d04e2291d9f3c634bcb42b889d64de5b
L_URL=https://github.com/v4l2loopback/v4l2loopback
L_REV=0f9ee86760b7f2bea174b7e3e7a1d38845da0ab4
C_TAR=libcamera-v0.7.0.tar.gz
C_URL=https://gitlab.freedesktop.org/camera/libcamera/-/archive/v0.7.0/$C_TAR
C_SHA=e27e78b58e6c86c59e8474c6718f35103df5443c333f648e41a50322850c42ff

fresh() { [ ! -e "$1" ] || { echo "STOP: $1 already exists, remove it to build again"; exit 1; }; }
fetch() { # url revision directory
    [ -d "$3" ] || git clone --no-checkout "$1" "$3"
    git -C "$3" checkout -q --detach "$2"
}

case "${1:-}" in
modules)
    case "$K" in 6.19.*) ;; *) echo "STOP: sources are for 6.19.x, this is $K"; exit 1;; esac
    M="$R/build/modules"; L="$R/build/v4l2loopback"
    fresh "$M"; fresh "$L"
    fetch "$A_URL" "$A_REV" "$R/src/A"
    fetch "$L_URL" "$L_REV" "$R/src/v4l2loopback"
    mkdir -p "$M" "$L"
    D="$R/src/A/kernel/dkms"
    cp "$D/ipu-bridge-6.19.c" "$M/ipu-bridge.c"
    cp "$D"/{ipu3-cio2.c,ipu3-cio2.h,ov9734.c} "$M/"
    patch -d "$M" -p1 < "$R/patches/0001-ov9734-runtime-pm-only.patch"
    echo 'obj-m := ipu-bridge.o ipu3-cio2.o ov9734.o' > "$M/Makefile"
    cp "$R"/src/v4l2loopback/{v4l2loopback.c,v4l2loopback.h,v4l2loopback_formats.h} "$L/"
    echo 'obj-m := v4l2loopback.o' > "$L/Makefile"
    for d in "$M" "$L"; do make -C "/lib/modules/$K/build" M="$d" modules; done
    ;;
libcamera)
    B="$R/build/libcamera"; T="$R/src/libcamera-dl/$C_TAR"
    fresh "$B"; fresh "$R/opt"
    fetch "$A_URL" "$A_REV" "$R/src/A"
    mkdir -p "$R/src/libcamera-dl" "$B"
    [ -f "$T" ] || curl -fL -o "$T" "$C_URL"
    echo "$C_SHA  $T" | sha256sum -c -
    tar xzf "$T" -C "$B" --strip-components=1
    for p in "$R/src/A/libcamera/libcamera-ov9734.patch" "$R"/patches/000[23]-libcamera-*.patch; do
        patch -d "$B" -p1 < "$p"
    done
    meson setup "$B/build" "$B" --prefix="$R/opt" --libdir=lib --buildtype=release \
        --wrap-mode=nodownload -Dpipelines=ipu3 -Dipas=ipu3 -Dcam=enabled \
        -Dgstreamer=enabled -Dqcam=disabled -Dv4l2=disabled -Dlc-compliance=disabled \
        -Dtest=false -Ddocumentation=disabled -Dpycamera=disabled
    ninja -C "$B/build" install
    ;;
*) echo "Usage: $0 modules|libcamera"; exit 1;;
esac
echo "DONE: $1"
