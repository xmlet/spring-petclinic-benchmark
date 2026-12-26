#!/bin/bash
# Unified benchmark runner.
#
# Usage:
#   ./run-benchmark.sh                                                 Run all implementations and tests
#   ./run-benchmark.sh [implementation(s)]                             Specific implementations
#   ./run-benchmark.sh --tests [cp|fo]                                 Specific test (all implementations)
#   ./run-benchmark.sh [implementation] --tests [cp|fo]                Specific implementation and test
#   ./run-benchmark.sh --manual                                        Start servers only (no auto-benchmark)
#
# Implementations: thymeleaf, htmlflow-datastar, react
# Test types:       cp (create pet), fo (find owners)

set -eo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

source "$SCRIPT_DIR/lib/common.sh"

# ========================================
# Parse arguments
# ========================================
IMPLS=()
TESTS=""

MANUAL=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --manual) MANUAL=true; shift ;;
        --tests|-t)
            shift
            case $1 in
                cp|fo) TESTS="$1"; shift ;;
                *) print_error "Invalid test: $1 (use cp or fo)"; exit 1 ;;
            esac
            ;;
        thymeleaf|htmlflow-datastar|react)
            IMPLS+=("$1")
            shift ;;
        *) print_error "Unknown option: $1"; exit 1 ;;
    esac
done

if [ ${#IMPLS[@]} -eq 0 ]; then
    IMPLS=(thymeleaf htmlflow-datastar react)
fi

# Map impl names to Docker service names
impl_to_services() {
    case $1 in
        thymeleaf) echo "petclinic-thymeleaf" ;;
        htmlflow-datastar)  echo "petclinic-htmlflow-datastar" ;;
        react)     echo "petclinic-react-backend petclinic-react-frontend" ;;
    esac
}

# ========================================
# Runner
# ========================================
run() {
    TIMESTAMP="${TIMESTAMP:-$(date +"%Y%m%d_%H%M%S")}"
    export TIMESTAMP
    local -ra selected_impls=("${IMPLS[@]}")
    export IMPLS_STR="${IMPLS[*]}"
    export TESTS
    REPORT_DIR="./results/report_${TIMESTAMP}"

    save_results() {
        mkdir -p "$REPORT_DIR/server_logs"
        print_info "Saving server logs..."
        for impl in "${IMPLS[@]}"; do
            docker compose logs $(impl_to_services "$impl") > "$REPORT_DIR/server_logs/${impl}.log" 2>&1 || true
        done
        print_info "Extracting benchmark results..."
        docker compose cp "jmeter:/benchmark/results/report_${TIMESTAMP}/." "$REPORT_DIR/"
    }

    # Build service list from selected impls
    SERVICES=()
    for impl in "${selected_impls[@]}"; do
        SERVICES+=($(impl_to_services "$impl"))
    done

    if [ "$MANUAL" = true ]; then
        # Display user-friendly names in output
        display_impls() {
            local out=()
            for i in "${selected_impls[@]}"; do
                case $i in
                    htmlflow-datastar) out+=("htmlflow-datastar") ;;
                    thymeleaf|react) out+=("$i") ;;
                esac
            done
            echo "${out[*]}"
        }
        print_info "Starting server containers for: $(display_impls)..."
        docker compose up -d "${SERVICES[@]}"
        echo ""
        print_info "Services are running. To run the benchmark manually:"
        echo "  docker compose up -d jmeter"
        echo "  docker compose logs -f jmeter"
        echo ""
        print_info "To stop all services when done:"
        echo "  docker compose down -v"
        echo ""
        print_info "Server ports:"
        for impl in "${selected_impls[@]}"; do
            case $impl in
                thymeleaf) echo "  http://127.0.0.1:8080" ;;
                htmlflow-datastar)  echo "  http://127.0.0.1:8081" ;;
                react)     echo "  http://127.0.0.1:8082 (backend)  http://127.0.0.1:4444 (frontend)" ;;
            esac
        done
    else
        mkdir -p results
        mkdir "$REPORT_DIR"

        cleanup() {
            kill $(jobs -p) 2>/dev/null || true
            print_info "Cleaning up Docker containers..."
            docker compose down -v 2>/dev/null || true
        }
        trap cleanup EXIT
        trap 'save_results || true; exit 0' SIGINT SIGTERM

        docker compose down -v 2>/dev/null || true

        print_info "Starting services for: ${selected_impls[*]}..."
        docker compose up -d "${SERVICES[@]}"

        print_info "Starting JMeter (Ctrl+C to stop)..."
        local jmeter_status=0
        docker compose up --exit-code-from jmeter jmeter || jmeter_status=$?

        local copy_status=0
        save_results || copy_status=$?
        if [ "$jmeter_status" -ne 0 ]; then
            print_error "JMeter exited with status $jmeter_status. See $REPORT_DIR for results and logs."
            return "$jmeter_status"
        fi
        if [ "$copy_status" -ne 0 ] || [ ! -s "$REPORT_DIR/report/statistics.json" ] || [ ! -s "$REPORT_DIR/report/index.html" ]; then
            print_error "Could not collect a complete JMeter report. See $REPORT_DIR for results and logs."
            return 1
        fi

        print_info "Done. Results in: $REPORT_DIR"
    fi
}

run
