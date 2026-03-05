#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REPORT_DIR="${REPORT_DIR:-$ROOT/.tmp/perf/pqa_003-verify}"

cd "$ROOT"

printf '[check] shell syntax\n'
bash -n scripts/perf/run-pqa-003.sh scripts/perf/verify-pqa-003.sh

printf '[run] quick perf smoke\n'
PQA003_SIMPLE_DURATION_SEC=2 \
PQA003_PREPARED_DURATION_SEC=2 \
PQA003_POOL_DURATION_SEC=2 \
PQA003_SIMPLE_CLIENTS=1 \
PQA003_PREPARED_CLIENTS=1 \
PQA003_POOL_SIZE=4 \
PQA003_POOL_JOBS=2 \
PQA003_STREAM_ROWS=8000 \
PQA003_SIMPLE_MIN_TPS=500 \
PQA003_PREPARED_MIN_TPS=500 \
PQA003_POOL_MIN_TPS=1000 \
PQA003_STREAM_MIN_ROWS_PER_SEC=5000 \
"$ROOT/scripts/perf/run-pqa-003.sh" --report-dir "$REPORT_DIR" --enforce-budgets

CSV_REPORT="$REPORT_DIR/results.csv"

for scenario in simple_query prepared_query pool_throughput large_result_streaming; do
  if ! grep -q "^${scenario}," "$CSV_REPORT"; then
    printf 'missing scenario row in report: %s\n' "$scenario" >&2
    exit 1
  fi
done

printf '[ok] report contains all required scenarios\n'
