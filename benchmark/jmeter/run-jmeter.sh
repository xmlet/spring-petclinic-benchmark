#!/bin/bash
# JMeter benchmark runner.
# Expects services to already be running.
# Called by entrypoint-jmeter.sh (inside the jmeter container) or directly for testing.
#
# Environment:
#   IMPLS      — space-separated implementations (default: all 3)
#   TESTS      — test filter (cp, fo) — optional
#   TIMESTAMP  — run timestamp — optional (auto-generated if unset)
#
# Usage: ./jmeter/run-jmeter.sh

set -eo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

source "$SCRIPT_DIR/../lib/common.sh"
if [[ -r /opt/jmeter-toolchain.env ]]; then
    source /opt/jmeter-toolchain.env
fi

# ========================================
# Configuration
# ========================================
OWNER_ID=1
TEST_THREADS=1
TEST_LOOPS="${TEST_LOOPS:-250}"
WARMUP_LOOPS="${WARMUP_LOOPS:-25}"
OUTPUT_DIR="$(cd "$SCRIPT_DIR/../results" && pwd)"

# ========================================
# Single invocation with per-group warmup+bench
# ========================================
if [ -z "$REPORT_DIR" ]; then
    TS="${TIMESTAMP:-$(date +"%Y%m%d_%H%M%S")}"
    REPORT_DIR="$OUTPUT_DIR/report_${TS}"
fi
RESULTS_FILE="$REPORT_DIR/results.jtl"
REQUEST_COUNTS_FILE="$REPORT_DIR/http-requests.tsv"
REQUEST_DETAILS_FILE="$REPORT_DIR/http-request-details.tsv"
LOG_FILE="$REPORT_DIR/jmeter.log"
HTML_DIR="$REPORT_DIR/report"

mkdir -p "$REPORT_DIR"
: > "$REQUEST_COUNTS_FILE"
printf 'scenario\trun\tcategory\tresource_type\tmethod\turl\tdelivery\tstatus\n' > "$REQUEST_DETAILS_FILE"

TOTAL_LOOPS=$((WARMUP_LOOPS + TEST_LOOPS))
print_info "Running benchmark (${TEST_LOOPS} iterations + ${WARMUP_LOOPS} warmup = ${TOTAL_LOOPS} total)..."
jmeter -n -t "$SCRIPT_DIR/petclinic_benchmark.jmx" \
    -Jjmeter.reportgenerator.enabled=false \
    -Jsample_variables=httpRequests \
    "-JREQUEST_COUNTS_FILE=$REQUEST_COUNTS_FILE" \
    "-JREQUEST_DETAILS_FILE=$REQUEST_DETAILS_FILE" \
    "-JCHROME_BINARY=${CHROME_BINARY:-}" \
    "-JCHROME_EXTRA_ARGS=${CHROME_EXTRA_ARGS:-}" \
    -JOWNER_ID=$OWNER_ID \
    -JTEST_THREADS=$TEST_THREADS \
    -JTEST_LOOPS=$TOTAL_LOOPS \
    -JWARMUP_LOOPS=$WARMUP_LOOPS \
    -JIMPLS="${IMPLS:-thymeleaf htmlflow-datastar react}" \
    ${TESTS:+-JTESTS=${TESTS}} \
    -l "$RESULTS_FILE" \
    -j "$LOG_FILE" \
    2>&1 | tee -a "$LOG_FILE"

if [ -s "$RESULTS_FILE" ] && [ "$(wc -l < "$RESULTS_FILE")" -gt 1 ]; then
    print_info "Generating HTML report..."
    mkdir -p "$HTML_DIR"
    jmeter -g "$RESULTS_FILE" -o "$HTML_DIR" -j "$LOG_FILE" 2>&1 | tee -a "$LOG_FILE"
    print_info "HTML Report: $HTML_DIR/index.html"
fi

print_info "Done. Results: $REPORT_DIR"
