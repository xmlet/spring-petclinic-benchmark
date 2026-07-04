#!/bin/bash
# Runs the JMeter benchmark.
# Expects services to already be running.
#
# Usage: ./jmeter/run-jmeter.sh

set -eo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

source "$SCRIPT_DIR/../lib/common.sh"

# ========================================
# Configuration
# ========================================
OWNER_ID=1
TEST_THREADS=1
TEST_LOOPS=250
WARMUP_LOOPS=25
OUTPUT_DIR="$(cd "$SCRIPT_DIR/../results" && pwd)"

# ========================================
# Pre-flight checks
# ========================================
if ! command -v jmeter &> /dev/null; then
    print_error "JMeter is not installed or not on PATH."
    exit 1
fi

if ! command -v google-chrome &> /dev/null && ! command -v chromium-browser &> /dev/null && ! command -v chromium &> /dev/null; then
    print_error "Chrome/Chromium is not installed."
    exit 1
fi

# ========================================
# Single invocation with per-group warmup+bench
# ========================================
if [ -z "$REPORT_DIR" ]; then
    TS="${TIMESTAMP:-$(date +"%Y%m%d_%H%M%S")}"
    REPORT_DIR="$OUTPUT_DIR/report_${TS}"
fi
RESULTS_FILE="$REPORT_DIR/results.jtl"
LOG_FILE="$REPORT_DIR/jmeter.log"
HTML_DIR="$REPORT_DIR/report"

mkdir -p "$REPORT_DIR"

TOTAL_LOOPS=$((WARMUP_LOOPS + TEST_LOOPS))
print_info "Running benchmark (${TEST_LOOPS} iterations + ${WARMUP_LOOPS} warmup = ${TOTAL_LOOPS} total)..."
# Set jmeter.logfile via JVM_ARGS so log4j2 uses it before -j is processed,
# preventing stray jmeter.log in CWD and home directory.
JVM_ARGS="-Djmeter.logfile=$LOG_FILE" \
jmeter -n -t "$SCRIPT_DIR/petclinic_create_pet_webdriver.jmx" \
    -Jjmeter.reportgenerator.enabled=false \
    -JOWNER_ID=$OWNER_ID \
    -JTEST_THREADS=$TEST_THREADS \
    -JTEST_LOOPS=$TOTAL_LOOPS \
    -JWARMUP_LOOPS=$WARMUP_LOOPS \
    -l "$RESULTS_FILE" \
    -j "$LOG_FILE" \
    2>&1 | tee -a "$LOG_FILE"

if [ -s "$RESULTS_FILE" ] && [ "$(wc -l < "$RESULTS_FILE")" -gt 1 ]; then
    print_info "Generating HTML report..."
    mkdir -p "$HTML_DIR"
    JVM_ARGS="-Djmeter.logfile=$LOG_FILE" jmeter -g "$RESULTS_FILE" -o "$HTML_DIR" 2>&1 | tee -a "$LOG_FILE"
    print_info "HTML Report: $HTML_DIR/index.html"
fi

# Clean up stray jmeter.log files from previous runs (pre-fix)
rm -f "$SCRIPT_DIR/jmeter.log" "$HOME/jmeter.log"

print_info "Done. Results: $REPORT_DIR"
