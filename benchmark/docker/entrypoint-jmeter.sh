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

read -ra IMPL_ARGS <<< "${IMPLS:-thymeleaf htmlflow-datastar react}"
wait_for_services "${IMPL_ARGS[@]}"

print_info "Starting benchmark..."
exec ./jmeter/run-jmeter.sh
