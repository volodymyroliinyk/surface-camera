#!/bin/bash
# Stage 2: v4l2loopback module for the CURRENT kernel, loaded at boot as /dev/video20.
set -euo pipefail
[ "$EUID" -eq 0 ] || { echo "Run with sudo"; exit 1; }
K=6.19.8-surface-3
R="$(cd "$(dirname "$0")/.." && pwd)"
[ "$(uname -r)" = "$K" ] || { echo "STOP: running kernel is $(uname -r), expected $K"; exit 1; }
M="$R/build/v4l2loopback/v4l2loopback.ko"
case "$(modinfo -F vermagic "$M")" in "$K "*) ;; *) echo "STOP: bad vermagic"; exit 1;; esac
[ ! -e /dev/video20 ] || lsmod | grep -q '^v4l2loopback ' || { echo "STOP: /dev/video20 is taken"; exit 1; }
install -D -m 644 "$M" "/lib/modules/$K/updates/surface-camera/v4l2loopback.ko"
echo 'options v4l2loopback devices=1 video_nr=20 card_label="Surface Camera" exclusive_caps=1' > /etc/modprobe.d/surface-camera.conf
echo v4l2loopback > /etc/modules-load.d/surface-camera.conf
depmod "$K"
modprobe v4l2loopback
udevadm settle
ls -l /dev/video20; cat /sys/class/video4linux/video20/name
sha256sum "/boot/vmlinuz-$K"
echo "DONE. No reboot needed."
