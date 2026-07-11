#!/bin/bash
# Shared functions for benchmark scripts.
# Sourced by run-benchmark.sh and entrypoint-jmeter.sh.
# Provides colored output helpers and TCP-based service health checks.

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

print_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
print_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
print_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Return the host name to use for readiness checks.
# Host scripts should probe localhost; containers should probe peer services by name.
check_host_for() {
    local service=$1
    if [ -f /.dockerenv ] || [ "${IN_DOCKER:-false}" = "true" ]; then
        echo "$service"
    else
        echo "localhost"
    fi
}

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
            thymeleaf) wait_for "$(check_host_for petclinic-thymeleaf)" 8080 "Petclinic-Thymeleaf" 300 & pids+=($!) ;;
            htmlflow-datastar)  wait_for "$(check_host_for petclinic-htmlflow-datastar)" 8081 "Petclinic-HtmlFlow-DataStar" 300 & pids+=($!) ;;
            react)     wait_for "$(check_host_for petclinic-react-backend)" 8082 "Petclinic-React-Backend" 300 & pids+=($!)
                       wait_for "$(check_host_for petclinic-react-frontend)" 4444 "Petclinic-React-Frontend" 300 & pids+=($!) ;;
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

# Backward-compatible alias (waits for all 3 implementations)
wait_for_all_services() {
    wait_for_services thymeleaf htmlflow-datastar react
}
