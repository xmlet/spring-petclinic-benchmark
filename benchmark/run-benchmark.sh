#!/bin/bash
# Unified benchmark runner.
#
# Usage:
#   ./run-benchmark.sh --docker          Run via Docker containers
#   ./run-benchmark.sh --local           Run locally (default)
#   ./run-benchmark.sh --docker --tc     Run with network constraints (tc on lo via ifb redirect)
#   ./run-benchmark.sh --local --tc      Run with network constraints (local mode, needs root/sudo)

set -eo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

source "$SCRIPT_DIR/lib/common.sh"

# ========================================
# Parse arguments
# ========================================
MODE=""
TC_ENABLED=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --docker) MODE="docker"; shift ;;
        --local) MODE="local"; shift ;;
        --tc) TC_ENABLED=true; shift ;;
        *) print_error "Unknown option: $1"; exit 1 ;;
    esac
done

# Default to local if no mode specified
MODE="${MODE:-local}"

# ========================================
# tc helpers (tc on lo via ifb redirect, needs sudo)
# ========================================
tc_setup() {
    if [ "$TC_ENABLED" = true ]; then
        print_info "Setting up tc network constraints on lo..."
        if [ "$EUID" -eq 0 ]; then
            bash "$SCRIPT_DIR/tc/setup-tc.sh"
        else
            sudo bash "$SCRIPT_DIR/tc/setup-tc.sh"
        fi
    fi
}

tc_teardown() {
    if [ "$TC_ENABLED" = true ]; then
        print_info "Removing network constraints..."
        if [ "$EUID" -eq 0 ]; then
            bash "$SCRIPT_DIR/tc/teardown-tc.sh"
        else
            sudo bash "$SCRIPT_DIR/tc/teardown-tc.sh"
        fi
    fi
}

verify_tc_effect() {
    if [ "$TC_ENABLED" != true ]; then
        return 0
    fi

    local min_seconds="${TC_MIN_TOTAL_SECONDS:-0.15}"
    local elapsed

    print_info "Verifying tc effect with localhost curl..."
    elapsed="$(curl -w '%{time_total}' -o /dev/null -s http://127.0.0.1:8080/owners)"
    print_info "Loopback curl time: ${elapsed}s"

    if awk -v elapsed="$elapsed" -v min="$min_seconds" 'BEGIN { exit !(elapsed >= min) }'; then
        return 0
    fi

    print_error "tc validation failed: expected curl to take at least ${min_seconds}s, got ${elapsed}s"
    print_error "Check benchmark/tc/setup-tc.sh and tc filter counters before running the benchmark."
    exit 1
}

# ========================================
# Docker mode
# ========================================
run_docker() {
    tc_setup

    TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
    export TIMESTAMP
    REPORT_DIR="./results/report_${TIMESTAMP}"

    save_results() {
        mkdir -p "$REPORT_DIR/server_logs"
        print_info "Saving server logs..."
        docker compose logs petclinic-thymeleaf > "$REPORT_DIR/server_logs/thymeleaf.log" 2>&1 || true
        docker compose logs petclinic-htmlflow-datastar > "$REPORT_DIR/server_logs/htmlflow-datastar.log" 2>&1 || true
        docker compose logs petclinic-react-backend > "$REPORT_DIR/server_logs/react-backend.log" 2>&1 || true
        docker compose logs petclinic-react-frontend > "$REPORT_DIR/server_logs/react-frontend.log" 2>&1 || true

        print_info "Extracting benchmark results..."
        docker compose cp jmeter:/benchmark/results/report_${TIMESTAMP}/. "$REPORT_DIR/" 2>/dev/null || true
    }

    docker_cleanup() {
        save_results
        print_info "Cleaning up Docker containers..."
        docker compose down -v 2>/dev/null || true
        tc_teardown
    }
    trap docker_cleanup EXIT SIGINT SIGTERM

    docker compose down -v 2>/dev/null || true

    print_info "Starting all services via Docker..."
    docker compose up -d
    wait_for_all_services
    verify_tc_effect

    print_info "Following JMeter output (Ctrl+C to stop)..."
    docker compose logs -f jmeter || true

    save_results
    docker compose down -v

    print_info "Done. Results in: $REPORT_DIR"
}

# ========================================
# Local mode
# ========================================

run_local() {
    tc_setup

    TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
    export REPORT_DIR="$SCRIPT_DIR/results/report_${TIMESTAMP}"
    mkdir -p "$REPORT_DIR/server_logs"

    cleanup() {
        bash "$SCRIPT_DIR/stop-all.sh"
        tc_teardown
    }
    trap cleanup EXIT SIGINT SIGTERM

    bash "$SCRIPT_DIR/start-all.sh" --log-dir "$REPORT_DIR/server_logs"
    verify_tc_effect

    print_info "Running benchmark..."
    if ! ./jmeter/run-jmeter.sh; then
        print_error "Benchmark failed. Check logs in $REPORT_DIR"
        exit 1
    fi

    print_info "Benchmark complete."
}

# ========================================
# Main
# ========================================
case "$MODE" in
    docker) run_docker ;;
    local)  run_local ;;
    *)      print_error "Invalid mode: $MODE"; exit 1 ;;
esac
