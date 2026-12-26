#!/bin/bash
# Rebuild the four modules for the running kernel (6.19.x only). Run WITHOUT sudo.
# To install the result afterwards, set K in scripts 01, 02 and rollback.sh to `uname -r`.
set -euo pipefail
K="$(uname -r)"; R="$(cd "$(dirname "$0")/.." && pwd)"
case "$K" in 6.19.*) ;; *) echo "STOP: sources are for 6.19.x, this is $K"; exit 1;; esac
for d in modules v4l2loopback; do
    make -C "/lib/modules/$K/build" M="$R/build/$d" clean
    make -C "/lib/modules/$K/build" M="$R/build/$d" modules
done
echo "Built for $K"
