#!/bin/bash
# Stops all Petclinic server implementations.
#
# Usage: ./stop-all.sh

set -eo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$SCRIPT_DIR/lib/common.sh"

print_info "Shutting down all services..."

# Kill by saved PIDs first
PIDS_FILE="/tmp/petclinic-server-pids"
if [ -f "$PIDS_FILE" ]; then
    while read -r pid; do
        kill "$pid" 2>/dev/null || true
    done < "$PIDS_FILE"
    rm -f "$PIDS_FILE"
fi

# Kill any stragglers by process name
for pid in $(pgrep -f "PetClinicApplicationKt|springframework.samples.petclinic" 2>/dev/null); do
    kill "$pid" 2>/dev/null || true
done

# Kill any remaining processes on target ports
for port in 8080 8081 8082 4444; do
    pids=$(lsof -ti :"$port" 2>/dev/null) || true
    if [ -n "$pids" ]; then
        kill -9 $pids 2>/dev/null || true
    fi
done

wait 2>/dev/null || true
print_info "All services stopped."
