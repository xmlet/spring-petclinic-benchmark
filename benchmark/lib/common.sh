#!/bin/bash
# Shared functions for benchmark scripts.
# Sourced by run-benchmark.sh and entrypoint-jmeter.sh.
# Provides colored output helpers.

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

print_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
print_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
print_error() { echo -e "${RED}[ERROR]${NC} $1"; }
