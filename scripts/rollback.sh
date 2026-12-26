#!/bin/bash
# Undo stages 1 and 2. Stock modules were never overwritten, so removing ours restores them.
#   --packages  also remove the apt packages that stage 1 added
set -euo pipefail
[ "$EUID" -eq 0 ] || { echo "Run with sudo"; exit 1; }
K=6.19.8-surface-3
R="$(cd "$(dirname "$0")/.." && pwd)"
U="$(stat -c %U "$R")"
runuser -u "$U" -- env XDG_RUNTIME_DIR="/run/user/$(id -u "$U")" systemctl --user disable --now surface-camera.service 2>/dev/null || true
rm -f /etc/modprobe.d/surface-camera.conf /etc/modules-load.d/surface-camera.conf
rm -rf "/lib/modules/$K/updates/surface-camera"
rmdir "/lib/modules/$K/updates" 2>/dev/null || true
depmod "$K"
for m in ipu_bridge ipu3_cio2 ov9734; do echo "$m -> $(modinfo -k "$K" -n "$m")"; done
if [ "${1:-}" = "--packages" ] && [ -s "$R/backup/apt-new-packages.txt" ]; then
    xargs -a "$R/backup/apt-new-packages.txt" apt-get remove
fi
echo "DONE. Reboot to return to the stock drivers."
