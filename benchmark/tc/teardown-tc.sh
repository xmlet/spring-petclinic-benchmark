#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "This script must be run as root (sudo)." >&2
  exit 1
fi

# Remove tc from lo and the ifb device used for shaping.
tc qdisc del dev lo clsact 2>/dev/null || true
tc qdisc del dev ifb0 root 2>/dev/null || true
ip link set dev ifb0 down 2>/dev/null || true
ip link del ifb0 2>/dev/null || true
echo "tc shaping removed"
