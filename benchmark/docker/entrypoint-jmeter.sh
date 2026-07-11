#!/bin/bash
# JMeter container entrypoint.
# Waits for selected services, then runs the benchmark.
# Environment (set by docker-compose):
#   IMPLS  — space-separated list of implementations (default: all 3)
#   TESTS  — optional test filter (cp, fo)
#   TIMESTAMP — run timestamp for result directory

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

# Wait for a TCP port to be open.
# Usage: wait_for <host> <port> <name> [timeout_seconds]
wait_for() {
    local host=$1 port=$2 name=$3 timeout=${4:-120}
    local elapsed=0
    trap 'exit 1' TERM
    while ! bash -c "echo >/dev/tcp/$host/$port" 2>/dev/null; do
        if [ "$elapsed" -ge "$timeout" ]; then
            print_error "$name not ready after ${timeout}s"
            return 1
        fi
        echo "  Waiting for $name on $host:$port..."
        sleep 5
        elapsed=$((elapsed + 5))
    done
    echo "  $name ready."
}

# Wait for specific services (in parallel).
# Usage: wait_for_services thymeleaf htmlflow-datastar react
# If no args given, waits for all services.
wait_for_services() {
    local impls=("$@")
    if [ ${#impls[@]} -eq 0 ]; then
        impls=(thymeleaf htmlflow-datastar react)
    fi
    print_info "Waiting for services: ${impls[*]}..."
    local pids=()
    for impl in "${impls[@]}"; do
        case $impl in
            thymeleaf) wait_for petclinic-thymeleaf 8080 "Petclinic-Thymeleaf" 300 & pids+=($!) ;;
            htmlflow-datastar)  wait_for petclinic-htmlflow-datastar 8081 "Petclinic-HtmlFlow-DataStar" 300 & pids+=($!) ;;
            react)     wait_for petclinic-react-backend 8082 "Petclinic-React-Backend" 300 & pids+=($!)
                       wait_for petclinic-react-frontend 4444 "Petclinic-React-Frontend" 300 & pids+=($!) ;;
        esac
    done
    local fail=0
    for pid in "${pids[@]}"; do
        wait "$pid" || fail=1
    done
    if [ "$fail" -ne 0 ]; then
        print_error "Some services failed to start."
        return 1
    fi
    print_info "Selected services ready."
}

read -ra IMPL_ARGS <<< "${IMPLS:-thymeleaf htmlflow-datastar react}"
wait_for_services "${IMPL_ARGS[@]}"

print_info "Starting benchmark..."
exec ./jmeter/run-jmeter.sh
