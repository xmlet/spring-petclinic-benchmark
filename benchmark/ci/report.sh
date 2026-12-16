#!/bin/bash
set -euo pipefail
export LC_ALL=C

report_dir=$1
statistics="$report_dir/report/statistics.json"
request_counts="$report_dir/http-requests.tsv"

printf '## Petclinic Benchmark\n\n'
if [[ "${BENCHMARK_OUTCOME:-}" == failure ]]; then
    printf '**Benchmark failed:** Check that the selected versions work together and see the benchmark logs.\n\n'
fi
printf 'Runner: [GitHub-hosted `ubuntu-latest` specifications](https://docs.github.com/en/actions/reference/runners/github-hosted-runners#supported-runners-and-hardware-resources).\n\n'

cat <<EOF
### Requested dependency versions

- JMeter toolchain: ${JMETER_TOOLCHAIN:-chromium-156}
- HtmlFlow Datastar: ${HTMLFLOW_DATASTAR_VERSION:-repository default}
- Datastar Kotlin SDK: ${DATASTAR_SDK_VERSION:-repository default}
- Datastar JavaScript: ${DATASTAR_VERSION:-repository default}

EOF

if [[ ! -s "$statistics" ]]; then
    printf 'No JMeter statistics were generated. See the benchmark logs.\n'
    exit 0
fi

if [[ ! -f "$request_counts" ]]; then
    request_counts=/dev/null
fi

cat <<'EOF'
### Task completion time

One browser session at a time; warm-up runs are excluded.

| Scenario | Runs | Median (ms) | p95 (ms) | p99 (ms) | Error rate | HTTP requests/run (median, min–max) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
EOF

jq -r --rawfile requests "$request_counts" '
    def counts_by_scenario:
        reduce (
            split("\n")[]
            | capture("^(?<scenario>[^\t\r]+)\t(?<count>[0-9]+)\r?$")
        ) as $sample ({}; .[$sample.scenario] += [($sample.count | tonumber)]);

    def request_summary($runs):
        length as $captured
        | if $captured == 0 or $captured != $runs then
              "N/A (\($captured)/\($runs) captured)"
          else
              sort
              | (($captured - 1) / 2 | floor) as $lower
              | ($captured / 2 | floor) as $upper
              | ((.[$lower] + .[$upper]) / 2) as $median
              | "\($median) (\(first)–\(last))"
          end;

    ($requests | counts_by_scenario) as $counts
    | to_entries | sort_by(.key)[] | select(.key != "Total")
    | .key as $scenario | .value
    | .sampleCount as $runs
    | [$scenario, $runs, .medianResTime, .pct2ResTime, .pct3ResTime, .errorPct,
       ($counts[$scenario] // [] | request_summary($runs))]
    | @tsv
' "$statistics" | while IFS=$'\t' read -r scenario runs median p95 p99 errors requests; do
    printf '| %s | %d | %.2f | %.2f | %.2f | %.2f%% | %s |\n' \
        "$scenario" "$runs" "$median" "$p95" "$p99" "$errors" "$requests"
done

cat <<'EOF'

#### How to read the results

- **Scenario:** The combination of an implementation and a browser task: Create Pet or Find Owners.
- **Runs:** Number of measured task runs, including failed runs and excluding warm-ups.
- **Median (ms):** The 50th percentile of the elapsed task time. About half the measured runs took this long or less.
- **p95 (ms):** The 95th percentile of elapsed task time. About 95% of measured runs took this long or less.
- **p99 (ms):** The 99th percentile of elapsed task time. About 99% of measured runs took this long or less.
- **Error rate:** The percentage of measured runs that JMeter marked unsuccessful.
- **HTTP requests/run (median, min–max):** Chrome counts HTTP(S) request starts within each timed run, including navigations, API calls, redirects, and assets. Cache-served requests can count too. `11 (10–13)` means the median was 11 requests per run, with a minimum of 10 and a maximum of 13. `N/A` means counts were not available for every measured run.

### What each run measures

JMeter starts timing before the task script and stops after the final check and the sampler's page-source and URL reads.

| Implementation | Create Pet: first page → final check | Find Owners: first page → final check |
| --- | --- | --- |
| Thymeleaf | Owner details → open and submit the pet form → new pet appears after the redirect | Find Owners page → type `es` and submit → both matching owners appear after navigation |
| HtmlFlow Datastar | Owner details → open and submit the pet form → new pet appears in the patched DOM | Owners page with an empty table → dispatch one `es` input event → both matching owners appear in the patched table |
| React | Owner details → open and submit the pet form → new pet appears in the client-rendered owner view | Owners list page → type `es` into the filter → both matching owners appear in the client-rendered table |

The full JMeter dashboard and logs are in the `petclinic-benchmark-report` artifact.
EOF
