#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE_FILE="${COMPOSE_FILE:-$ROOT/docker/postgres.compose.yml}"
CONTAINER_NAME="${PQA003_CONTAINER_NAME:-aic-postgres-client-it}"
REPORT_DIR="${PQA003_REPORT_DIR:-$ROOT/.tmp/perf/pqa_003}"

DB_USER="${PQA003_DB_USER:-aic}"
DB_PASSWORD="${PQA003_DB_PASSWORD:-aicpass}"
DB_NAME="${PQA003_DB_NAME:-aicdb}"

SIMPLE_DURATION_SEC="${PQA003_SIMPLE_DURATION_SEC:-10}"
PREPARED_DURATION_SEC="${PQA003_PREPARED_DURATION_SEC:-10}"
POOL_DURATION_SEC="${PQA003_POOL_DURATION_SEC:-10}"

SIMPLE_CLIENTS="${PQA003_SIMPLE_CLIENTS:-1}"
PREPARED_CLIENTS="${PQA003_PREPARED_CLIENTS:-1}"
POOL_SIZE="${PQA003_POOL_SIZE:-8}"

SIMPLE_JOBS="${PQA003_SIMPLE_JOBS:-1}"
PREPARED_JOBS="${PQA003_PREPARED_JOBS:-1}"
POOL_JOBS="${PQA003_POOL_JOBS:-4}"

STREAM_ROWS="${PQA003_STREAM_ROWS:-50000}"

SIMPLE_MIN_TPS="${PQA003_SIMPLE_MIN_TPS:-1000}"
PREPARED_MIN_TPS="${PQA003_PREPARED_MIN_TPS:-1000}"
POOL_MIN_TPS="${PQA003_POOL_MIN_TPS:-3000}"
STREAM_MIN_ROWS_PER_SEC="${PQA003_STREAM_MIN_ROWS_PER_SEC:-50000}"

ENFORCE_BUDGETS="${PQA003_ENFORCE_BUDGETS:-0}"

SKIP_DOCKER=0
KEEP_DOCKER=0

usage() {
  cat <<'USAGE'
Usage: scripts/perf/run-pqa-003.sh [options]

Runs PQA-003 load/performance scenarios and emits budget artifacts.

Options:
  --report-dir <path>        Report output dir (default: .tmp/perf/pqa_003)
  --skip-docker              Do not manage Docker postgres lifecycle
  --keep-docker              Keep Docker postgres running after completion
  --enforce-budgets          Fail when any scenario throughput is below budget
  --help                     Show this help

Env knobs:
  PQA003_SIMPLE_DURATION_SEC, PQA003_PREPARED_DURATION_SEC, PQA003_POOL_DURATION_SEC
  PQA003_SIMPLE_CLIENTS, PQA003_PREPARED_CLIENTS, PQA003_POOL_SIZE
  PQA003_SIMPLE_JOBS, PQA003_PREPARED_JOBS, PQA003_POOL_JOBS
  PQA003_STREAM_ROWS
  PQA003_SIMPLE_MIN_TPS, PQA003_PREPARED_MIN_TPS, PQA003_POOL_MIN_TPS, PQA003_STREAM_MIN_ROWS_PER_SEC
USAGE
}

while (($# > 0)); do
  case "$1" in
    --report-dir)
      REPORT_DIR="${2:-}"
      shift 2
      ;;
    --skip-docker)
      SKIP_DOCKER=1
      shift
      ;;
    --keep-docker)
      KEEP_DOCKER=1
      shift
      ;;
    --enforce-budgets)
      ENFORCE_BUDGETS=1
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      printf 'unknown option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if ((POOL_JOBS > POOL_SIZE)); then
  POOL_JOBS="$POOL_SIZE"
fi
if ((POOL_JOBS < 1)); then
  POOL_JOBS=1
fi

mkdir -p "$REPORT_DIR"
RAW_LOG="$REPORT_DIR/raw.log"
CSV_REPORT="$REPORT_DIR/results.csv"
JSONL_REPORT="$REPORT_DIR/results.jsonl"
MD_REPORT="$REPORT_DIR/summary.md"
ENV_REPORT="$REPORT_DIR/run.env"

: > "$RAW_LOG"

cleanup() {
  if [[ "$SKIP_DOCKER" -eq 0 && "$KEEP_DOCKER" -eq 0 ]]; then
    docker compose -f "$COMPOSE_FILE" down -v >/dev/null 2>&1 || true
  fi
}

if [[ "$SKIP_DOCKER" -eq 0 ]]; then
  trap cleanup EXIT
  docker compose -f "$COMPOSE_FILE" down -v >/dev/null 2>&1 || true
  docker compose -f "$COMPOSE_FILE" up -d --wait
fi

emit_raw() {
  printf '%s\n' "$1" | tee -a "$RAW_LOG"
}

now_ms() {
  perl -MTime::HiRes=time -e 'printf("%.0f\n", time()*1000)'
}

write_env_report() {
  cat > "$ENV_REPORT" <<ENVVARS
PQA003_DB_USER=${DB_USER}
PQA003_DB_NAME=${DB_NAME}
PQA003_SIMPLE_DURATION_SEC=${SIMPLE_DURATION_SEC}
PQA003_PREPARED_DURATION_SEC=${PREPARED_DURATION_SEC}
PQA003_POOL_DURATION_SEC=${POOL_DURATION_SEC}
PQA003_SIMPLE_CLIENTS=${SIMPLE_CLIENTS}
PQA003_PREPARED_CLIENTS=${PREPARED_CLIENTS}
PQA003_POOL_SIZE=${POOL_SIZE}
PQA003_SIMPLE_JOBS=${SIMPLE_JOBS}
PQA003_PREPARED_JOBS=${PREPARED_JOBS}
PQA003_POOL_JOBS=${POOL_JOBS}
PQA003_STREAM_ROWS=${STREAM_ROWS}
PQA003_SIMPLE_MIN_TPS=${SIMPLE_MIN_TPS}
PQA003_PREPARED_MIN_TPS=${PREPARED_MIN_TPS}
PQA003_POOL_MIN_TPS=${POOL_MIN_TPS}
PQA003_STREAM_MIN_ROWS_PER_SEC=${STREAM_MIN_ROWS_PER_SEC}
PQA003_ENFORCE_BUDGETS=${ENFORCE_BUDGETS}
ENVVARS
}

copy_workloads() {
  docker cp "$ROOT/tests/perf/pqa_003_simple.sql" "$CONTAINER_NAME:/tmp/pqa_003_simple.sql"
  docker cp "$ROOT/tests/perf/pqa_003_prepared.sql" "$CONTAINER_NAME:/tmp/pqa_003_prepared.sql"
  docker cp "$ROOT/tests/perf/pqa_003_pool.sql" "$CONTAINER_NAME:/tmp/pqa_003_pool.sql"
}

float_ge() {
  local left="$1"
  local right="$2"
  awk -v a="$left" -v b="$right" 'BEGIN { if (a + 0 >= b + 0) print "true"; else print "false" }'
}

run_pgbench() {
  local scenario="$1"
  local mode="$2"
  local sql_file="$3"
  local clients="$4"
  local jobs="$5"
  local duration="$6"
  local budget_min="$7"

  local started_ms ended_ms elapsed_ms run_output run_status

  emit_raw "PQA003_STEP|scenario=${scenario}|mode=${mode}|clients=${clients}|jobs=${jobs}|duration_sec=${duration}"

  started_ms="$(now_ms)"
  set +e
  run_output="$(docker exec -e PGPASSWORD="$DB_PASSWORD" "$CONTAINER_NAME" pgbench -n -M "$mode" -f "$sql_file" -T "$duration" -c "$clients" -j "$jobs" -U "$DB_USER" "$DB_NAME" 2>&1)"
  run_status=$?
  set -e
  ended_ms="$(now_ms)"

  printf '%s\n' "$run_output" | tee -a "$RAW_LOG"

  if [[ "$run_status" -ne 0 ]]; then
    emit_raw "PQA003_ERROR|scenario=${scenario}|exit_status=${run_status}"
    return "$run_status"
  fi

  elapsed_ms=$((ended_ms - started_ms))
  if ((elapsed_ms <= 0)); then
    elapsed_ms=1
  fi

  local operations throughput budget_ok
  operations="$(printf '%s\n' "$run_output" | awk -F': ' '/number of transactions actually processed:/ {print $2}' | awk '{print $1}' | tail -n 1)"
  throughput="$(printf '%s\n' "$run_output" | awk -F'= ' '/^tps = / {split($2, p, " "); print p[1]}' | tail -n 1)"

  if [[ -z "$operations" || -z "$throughput" ]]; then
    emit_raw "PQA003_ERROR|scenario=${scenario}|reason=parse-failure"
    return 1
  fi

  budget_ok="$(float_ge "$throughput" "$budget_min")"

  emit_raw "PQA003_RESULT|scenario=${scenario}|unit=tps|operations=${operations}|elapsed_ms=${elapsed_ms}|throughput=${throughput}|budget_min=${budget_min}|budget_ok=${budget_ok}"
}

run_streaming() {
  local scenario="large_result_streaming"
  local budget_min="$1"

  local started_ms ended_ms elapsed_ms output run_status throughput budget_ok

  emit_raw "PQA003_STEP|scenario=${scenario}|rows=${STREAM_ROWS}"

  started_ms="$(now_ms)"
  set +e
  output="$(docker exec -i -e PGPASSWORD="$DB_PASSWORD" "$CONTAINER_NAME" psql -v ON_ERROR_STOP=1 -U "$DB_USER" -d "$DB_NAME" -v stream_rows="$STREAM_ROWS" -f - < "$ROOT/tests/perf/pqa_003_streaming.sql" > /dev/null 2>&1)"
  run_status=$?
  set -e
  ended_ms="$(now_ms)"

  if [[ "$run_status" -ne 0 ]]; then
    printf '%s\n' "$output" | tee -a "$RAW_LOG"
    emit_raw "PQA003_ERROR|scenario=${scenario}|exit_status=${run_status}"
    return "$run_status"
  fi

  elapsed_ms=$((ended_ms - started_ms))
  if ((elapsed_ms <= 0)); then
    elapsed_ms=1
  fi

  throughput="$(awk -v rows="$STREAM_ROWS" -v ms="$elapsed_ms" 'BEGIN { printf "%.6f", (rows * 1000.0) / ms }')"
  budget_ok="$(float_ge "$throughput" "$budget_min")"

  emit_raw "PQA003_RESULT|scenario=${scenario}|unit=rows_per_sec|operations=${STREAM_ROWS}|elapsed_ms=${elapsed_ms}|throughput=${throughput}|budget_min=${budget_min}|budget_ok=${budget_ok}"
}

generate_reports() {
  awk -F'|' '
BEGIN {
  print "scenario,unit,operations,elapsed_ms,throughput,budget_min,budget_ok"
}
$1 == "PQA003_RESULT" {
  delete kv
  for (i = 2; i <= NF; i++) {
    split($i, pair, "=")
    key = pair[1]
    value = substr($i, length(key) + 2)
    kv[key] = value
  }
  printf "%s,%s,%s,%s,%s,%s,%s\n", kv["scenario"], kv["unit"], kv["operations"], kv["elapsed_ms"], kv["throughput"], kv["budget_min"], kv["budget_ok"]
}
' "$RAW_LOG" > "$CSV_REPORT"

  awk -F'|' '
$1 == "PQA003_RESULT" {
  delete kv
  for (i = 2; i <= NF; i++) {
    split($i, pair, "=")
    key = pair[1]
    value = substr($i, length(key) + 2)
    kv[key] = value
  }
  printf "{\"scenario\":\"%s\",\"unit\":\"%s\",\"operations\":%s,\"elapsed_ms\":%s,\"throughput\":%s,\"budget_min\":%s,\"budget_ok\":%s}\n", kv["scenario"], kv["unit"], kv["operations"], kv["elapsed_ms"], kv["throughput"], kv["budget_min"], kv["budget_ok"]
}
' "$RAW_LOG" > "$JSONL_REPORT"

  {
    printf '# PQA-003 Performance Report\n\n'
    printf 'Generated by `scripts/perf/run-pqa-003.sh`.\n\n'
    printf '## Inputs\n\n'
    printf '```\n'
    cat "$ENV_REPORT"
    printf '```\n\n'
    printf '## Results\n\n'
    printf '| Scenario | Unit | Ops | Elapsed ms | Throughput | Budget Min | Budget OK |\n'
    printf '| --- | --- | ---: | ---: | ---: | ---: | --- |\n'
    awk -F',' 'NR > 1 { printf "| %s | %s | %s | %s | %s | %s | %s |\n", $1, $2, $3, $4, $5, $6, $7 }' "$CSV_REPORT"
    printf '\n'
    printf 'Raw log: `%s`\n\n' "$RAW_LOG"
    printf 'CSV: `%s`\n\n' "$CSV_REPORT"
    printf 'JSONL: `%s`\n' "$JSONL_REPORT"
  } > "$MD_REPORT"
}

overall_budget_ok() {
  awk -F',' 'NR > 1 && $7 != "true" { failed = 1 } END { if (failed) print "false"; else print "true" }' "$CSV_REPORT"
}

write_env_report
copy_workloads

emit_raw "PQA003_META|db=${DB_USER}@${CONTAINER_NAME}/${DB_NAME}|enforce_budgets=${ENFORCE_BUDGETS}"

run_pgbench "simple_query" "simple" "/tmp/pqa_003_simple.sql" "$SIMPLE_CLIENTS" "$SIMPLE_JOBS" "$SIMPLE_DURATION_SEC" "$SIMPLE_MIN_TPS"
run_pgbench "prepared_query" "prepared" "/tmp/pqa_003_prepared.sql" "$PREPARED_CLIENTS" "$PREPARED_JOBS" "$PREPARED_DURATION_SEC" "$PREPARED_MIN_TPS"
run_pgbench "pool_throughput" "prepared" "/tmp/pqa_003_pool.sql" "$POOL_SIZE" "$POOL_JOBS" "$POOL_DURATION_SEC" "$POOL_MIN_TPS"
run_streaming "$STREAM_MIN_ROWS_PER_SEC"

generate_reports

OVERALL_OK="$(overall_budget_ok)"
emit_raw "PQA003_SUMMARY|overall_budget_ok=${OVERALL_OK}"

printf '[report] %s\n' "$CSV_REPORT"
printf '[report] %s\n' "$JSONL_REPORT"
printf '[report] %s\n' "$MD_REPORT"

if [[ "$ENFORCE_BUDGETS" == "1" && "$OVERALL_OK" != "true" ]]; then
  exit 2
fi
