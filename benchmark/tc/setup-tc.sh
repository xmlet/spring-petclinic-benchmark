#!/usr/bin/env bash
set -euo pipefail

# Constrains traffic on lo for ports 8080,8081,8082,4444 by redirecting
# matching packets to an ifb device and applying netem there.
#
# More reliable than a root qdisc + u32 filter chain on lo because
# loopback traffic can be inconsistent across IPv4/IPv6 and request/response
# directions. The flower classifier with clsact handles both cleanly.
#
# Both IPv4 and IPv6 filters are installed for robustness.
#
# Port 4444 (ChromeDriver) is included — all three implementations share
# the same ChromeDriver, so it's a constant offset that keeps comparisons
# fair and aligns local results with Docker mode.

PORTS=(8080 8081 8082 4444)
DELAY="${1:-300}"       # ms
JITTER="${2:-50}"       # ms
LOSS="${3:-2}"          # percent
RATE="${4:-750kbit}"
LO_DEV="${LO_DEV:-lo}"
IFB_DEV="${IFB_DEV:-ifb0}"

if [[ $EUID -ne 0 ]]; then
  echo "This script must be run as root (sudo)." >&2
  exit 1
fi

# Prepare ifb for redirected traffic.
modprobe ifb numifbs=1 2>/dev/null || true
ip link add "$IFB_DEV" type ifb 2>/dev/null || true
ip link set dev "$IFB_DEV" up

# Remove any previous tc state.
tc qdisc del dev "$LO_DEV" clsact 2>/dev/null || true
tc qdisc del dev "$IFB_DEV" root 2>/dev/null || true

# Catch matching loopback traffic and redirect it to ifb0.
tc qdisc replace dev "$LO_DEV" clsact

# netem on ifb0
tc qdisc replace dev "$IFB_DEV" root handle 10: netem \
    delay "${DELAY}ms" "${JITTER}ms" \
    loss "${LOSS}%" \
    rate "${RATE}"

# flower filters: match TCP traffic to/from each app port and redirect it
# to ifb0 so both request and response packets are delayed.
# Filters are duplicated for IPv4 and IPv6 to handle both protocols.
for port in "${PORTS[@]}"; do
  # --- IPv4 ---
  tc filter add dev "$LO_DEV" egress protocol ip flower \
    ip_proto tcp dst_port "$port" \
    action mirred egress redirect dev "$IFB_DEV"
  tc filter add dev "$LO_DEV" egress protocol ip flower \
    ip_proto tcp src_port "$port" \
    action mirred egress redirect dev "$IFB_DEV"
  tc filter add dev "$LO_DEV" ingress protocol ip flower \
    ip_proto tcp dst_port "$port" \
    action mirred egress redirect dev "$IFB_DEV"
  tc filter add dev "$LO_DEV" ingress protocol ip flower \
    ip_proto tcp src_port "$port" \
    action mirred egress redirect dev "$IFB_DEV"
  # --- IPv6 ---
  tc filter add dev "$LO_DEV" egress protocol ipv6 flower \
    ip_proto tcp dst_port "$port" \
    action mirred egress redirect dev "$IFB_DEV"
  tc filter add dev "$LO_DEV" egress protocol ipv6 flower \
    ip_proto tcp src_port "$port" \
    action mirred egress redirect dev "$IFB_DEV"
  tc filter add dev "$LO_DEV" ingress protocol ipv6 flower \
    ip_proto tcp dst_port "$port" \
    action mirred egress redirect dev "$IFB_DEV"
  tc filter add dev "$LO_DEV" ingress protocol ipv6 flower \
    ip_proto tcp src_port "$port" \
    action mirred egress redirect dev "$IFB_DEV"
done

# Verification
echo "=== qdisc ==="
tc -s qdisc show dev "$LO_DEV"
echo ""
tc -s qdisc show dev "$IFB_DEV"
echo ""
echo "=== filters ==="
tc -s filter show dev "$LO_DEV" egress
echo ""
tc -s filter show dev "$LO_DEV" ingress
echo ""
echo "tc netem delay ${DELAY}ms ±${JITTER}ms loss ${LOSS}% rate ${RATE} applied on lo (via ifb0) for ports: ${PORTS[*]}"
echo ""
echo "NOTE: Run 'curl -w \"%{time_total}\\n\" -o /dev/null -s http://127.0.0.1:8080/owners' to verify ~${DELAY}ms+ latency."
