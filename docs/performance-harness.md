# Performance Harness (PQA-003)

`PQA-003` provides a runnable load/performance harness with deterministic scenario reporting and budget checks.

## Scenarios

- `simple_query`: `pgbench` custom script in simple protocol mode (`SELECT 1`)
- `prepared_query`: `pgbench` custom script in prepared mode (`SELECT 1`)
- `pool_throughput`: `pgbench` custom script in prepared mode with concurrent clients (pool-size style load)
- `large_result_streaming`: `psql` `COPY (...) TO STDOUT` streaming benchmark

## Files

- Runner script: `scripts/perf/run-pqa-003.sh`
- Quick verification script: `scripts/perf/verify-pqa-003.sh`
- Workloads: `tests/perf/pqa_003_simple.sql`, `tests/perf/pqa_003_prepared.sql`, `tests/perf/pqa_003_pool.sql`, `tests/perf/pqa_003_streaming.sql`

## Requirements

- Docker
- PostgreSQL container from `docker/postgres.compose.yml`
- `pgbench` and `psql` available inside the container (official `postgres` image provides both)

## Run

Full baseline run (script controls Docker lifecycle):

```bash
scripts/perf/run-pqa-003.sh
```

Quick smoke verification:

```bash
scripts/perf/verify-pqa-003.sh
```

Use an already-running DB/container without Docker lifecycle management:

```bash
scripts/perf/run-pqa-003.sh --skip-docker
```

Enforce budgets:

```bash
scripts/perf/run-pqa-003.sh --enforce-budgets
```

## Config Knobs

- DB: `PQA003_DB_USER`, `PQA003_DB_PASSWORD`, `PQA003_DB_NAME`, `PQA003_CONTAINER_NAME`
- Durations: `PQA003_SIMPLE_DURATION_SEC`, `PQA003_PREPARED_DURATION_SEC`, `PQA003_POOL_DURATION_SEC`
- Concurrency: `PQA003_SIMPLE_CLIENTS`, `PQA003_PREPARED_CLIENTS`, `PQA003_POOL_SIZE`
- Jobs: `PQA003_SIMPLE_JOBS`, `PQA003_PREPARED_JOBS`, `PQA003_POOL_JOBS`
- Streaming size: `PQA003_STREAM_ROWS`
- Budgets: `PQA003_SIMPLE_MIN_TPS`, `PQA003_PREPARED_MIN_TPS`, `PQA003_POOL_MIN_TPS`, `PQA003_STREAM_MIN_ROWS_PER_SEC`
- Budget enforcement: `PQA003_ENFORCE_BUDGETS` (`0`/`1`)

## Baseline Budget Artifact Format

Default report directory: `.tmp/perf/pqa_003`.

Artifacts:

- `raw.log` - canonical run trace (`PQA003_META`, `PQA003_STEP`, `PQA003_RESULT`, `PQA003_SUMMARY`)
- `results.csv` - machine-readable baseline table:
  - `scenario,unit,operations,elapsed_ms,throughput,budget_min,budget_ok`
- `results.jsonl` - one JSON object per scenario
- `summary.md` - human-readable table
- `run.env` - exact knobs used for the run

### `results.csv` example

```csv
scenario,unit,operations,elapsed_ms,throughput,budget_min,budget_ok
simple_query,tps,54620,2016,27093.253787,1000,true
prepared_query,tps,53245,2014,26420.158693,1000,true
pool_throughput,tps,148280,2040,72686.274510,3000,true
large_result_streaming,rows_per_sec,8000,54,148148.148148,5000,true
```

## Interpreting Results

- `throughput` is the comparison field for regression tracking.
- `budget_ok=false` indicates a budget miss for that scenario.
- For `large_result_streaming`, `operations` is total streamed row count.
- Persist `results.csv` and `run.env` per run to make trend comparisons reproducible.
