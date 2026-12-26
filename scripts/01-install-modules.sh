#!/bin/bash
# Stage 1: build dependencies + three camera modules for the CURRENT kernel only.
# Stock kernel image and stock module files are not modified.
set -euo pipefail
[ "$EUID" -eq 0 ] || { echo "Run with sudo"; exit 1; }
K=6.19.8-surface-3
R="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$R/build/modules"; DST="/lib/modules/$K/updates/surface-camera"
[ "$(uname -r)" = "$K" ] || { echo "STOP: running kernel is $(uname -r), expected $K"; exit 1; }
for m in ipu-bridge ipu3-cio2 ov9734; do
    case "$(modinfo -F vermagic "$SRC/$m.ko")" in "$K "*) ;; *) echo "STOP: bad vermagic in $m"; exit 1;; esac
done
kstate() { sha256sum "/boot/vmlinuz-$K"; dpkg-query -W -f '${Package} ${Version} ${Status}\n' 'linux-image*' 'linux-headers*' 'linux-modules*' 2>/dev/null | sort; }
before="$(kstate)"

PKGS=(v4l-utils meson ninja-build pkg-config python3-yaml python3-ply python3-jinja2
      libyaml-dev libssl-dev libudev-dev libevent-dev
      libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev)
sim="$(apt-get -s install --no-install-recommends --no-remove "${PKGS[@]}")"
if grep -E '^(Inst|Remv) linux-' <<<"$sim"; then echo "STOP: apt would touch kernel packages"; exit 1; fi
new="$(awk '/^Inst/{print $2}' <<<"$sim")"
mkdir -p "$R/backup"
[ -s "$R/backup/apt-new-packages.txt" ] || echo "$new" > "$R/backup/apt-new-packages.txt"
apt-get install -y --no-install-recommends --no-remove "${PKGS[@]}"

install -d "$DST"
install -m 644 "$SRC"/{ipu-bridge,ipu3-cio2,ov9734}.ko "$DST/"
depmod "$K"
for m in ipu_bridge ipu3_cio2 ov9734; do echo "$m -> $(modinfo -k "$K" -n "$m")"; done

[ "$before" = "$(kstate)" ] && echo "OK: kernel image and kernel packages unchanged" || { echo "WARNING: kernel state changed"; exit 1; }
echo "DONE. Reboot is needed to load the new modules."
