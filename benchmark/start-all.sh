#!/bin/bash
# Starts all Petclinic server implementations.
# Kills any lingering processes on target ports first for fresh databases.
#
# Usage: ./start-all.sh [--log-dir <path>]

set -eo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$SCRIPT_DIR/lib/common.sh"

LOG_DIR="$SCRIPT_DIR/results/server_logs"
if [ "$1" = "--log-dir" ] && [ -n "$2" ]; then
    LOG_DIR="$2"
fi
mkdir -p "$LOG_DIR"

# Kill lingering processes on target ports to ensure fresh databases
for port in 8080 8081 8082 4444; do
    pids=$(lsof -ti :"$port" 2>/dev/null) || true
    if [ -n "$pids" ]; then
        print_warn "Killing process(es) on port $port: $pids"
        kill -9 $pids 2>/dev/null || true
    fi
done

PIDS_FILE="/tmp/petclinic-server-pids"

print_info "Starting petclinic-thymeleaf on port 8080..."
"$SCRIPT_DIR/../petclinic-thymeleaf/gradlew" -p "$SCRIPT_DIR/../petclinic-thymeleaf" bootRun --no-daemon > "$LOG_DIR/thymeleaf.log" 2>&1 &
echo $! >> "$PIDS_FILE"

print_info "Starting petclinic-htmlflow-datastar on port 8081..."
"$SCRIPT_DIR/../petclinic-htmlflow-datastar/gradlew" -p "$SCRIPT_DIR/../petclinic-htmlflow-datastar" bootRun --args='--server.port=8081' --no-daemon > "$LOG_DIR/htmlflow-datastar.log" 2>&1 &
echo $! >> "$PIDS_FILE"

print_info "Starting petclinic-react backend on port 8082..."
cd "$SCRIPT_DIR/../petclinic-react"
./mvnw spring-boot:run -Dspring-boot.run.arguments='--server.port=8082' > "$LOG_DIR/react-backend.log" 2>&1 &
echo $! >> "$PIDS_FILE"
cd "$SCRIPT_DIR"

print_info "Starting petclinic-react frontend on port 4444..."
cd "$SCRIPT_DIR/../petclinic-react/client"
PORT=4444 npm start > "$LOG_DIR/react-frontend.log" 2>&1 &
echo $! >> "$PIDS_FILE"
cd "$SCRIPT_DIR"

wait_for_all_services

print_info "All servers running. Logs in $LOG_DIR"
