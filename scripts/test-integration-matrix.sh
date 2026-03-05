#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE_FILE="${COMPOSE_FILE:-$ROOT/docker/postgres.compose.yml}"
UNIT_TARGET="${UNIT_TARGET:-$ROOT/tests/unit}"
INTEGRATION_TARGET="${INTEGRATION_TARGET:-$ROOT/tests/integration}"

VERSIONS_CSV="${VERSIONS_CSV:-16}"
AUTH_MODES_CSV="${AUTH_MODES_CSV:-scram-sha-256}"
TLS_MODES_CSV="${TLS_MODES_CSV:-disable}"
FAILURE_MODES_CSV="${FAILURE_MODES_CSV:-none}"

HOST_PORT="${PGPORT_HOST:-55432}"
PG_USER="${PGUSER:-aic}"
PG_PASSWORD="${PGPASSWORD:-aicpass}"
PG_DB="${PGDATABASE:-aicdb}"
CONTAINER_NAME="${PG_CONTAINER_NAME:-aic-postgres-client-it}"

SKIP_UNIT=0
SKIP_INTEGRATION=0
DRY_RUN=0
KEEP_CONTAINERS=0
LIST_SCENARIOS=0
FAIL_FAST="${MATRIX_FAIL_FAST:-0}"
FAIL_ON_SKIP="${MATRIX_FAIL_ON_SKIP:-0}"

declare -a SCENARIO_FILTERS=()
declare -a SCENARIO_GLOB_FILTERS=()

PRE_UP_HOOK_CMD="${MATRIX_PRE_UP_HOOK_CMD:-}"
PRE_TEST_HOOK_CMD="${MATRIX_PRE_TEST_HOOK_CMD:-}"
POST_TEST_HOOK_CMD="${MATRIX_POST_TEST_HOOK_CMD:-}"
TLS_SETUP_HOOK_CMD="${MATRIX_TLS_SETUP_HOOK_CMD:-}"
CUSTOM_FAILURE_HOOK_CMD="${MATRIX_FAILURE_HOOK_CMD:-}"
REPORT_FILE="${MATRIX_REPORT_FILE:-}"
ARTIFACT_DIR="${MATRIX_ARTIFACT_DIR:-$ROOT/.tmp/integration-matrix}"
DOCKER_LOG_TAIL_LINES="${MATRIX_DOCKER_LOG_TAIL_LINES:-200}"

usage() {
  cat <<'EOF'
Usage: scripts/test-integration-matrix.sh [options]

Options:
  --versions <csv>        PostgreSQL major versions (default: 16)
  --auth-modes <csv>      Auth modes: scram-sha-256, md5 (default: scram-sha-256)
  --tls-modes <csv>       TLS modes: disable, prefer, require, verify-full (default: disable)
  --failure-modes <csv>   Failure modes: none, restart-before-tests, pause-before-tests, custom (default: none)
  --scenario <name>       Run only matching scenario name (repeatable)
  --scenario-glob <glob>  Run scenarios matching shell glob (repeatable; quote globs)
  --list-scenarios        List available scenarios and exit
  --skip-unit             Skip unit tests
  --skip-integration      Skip integration tests
  --fail-fast             Stop on first scenario failure
  --fail-on-skip          Treat skipped scenarios as failures
  --dry-run               Print selected scenarios only
  --keep-containers       Keep Docker stack up after the final scenario
  --report-file <path>    Write CSV summary report
  --artifact-dir <path>   Failure diagnostics directory (default: .tmp/integration-matrix)
  --docker-log-lines <n>  Container log lines collected on failure (default: 200)
  --compose-file <path>   Compose file override
  --host-port <port>      Host port for PostgreSQL (default: 55432)
  --help                  Show this help

Hook env vars:
  MATRIX_PRE_UP_HOOK_CMD       Command run before `docker compose up`
  MATRIX_PRE_TEST_HOOK_CMD     Command run after container healthcheck, before tests
  MATRIX_POST_TEST_HOOK_CMD    Command run after tests for each scenario
  MATRIX_TLS_SETUP_HOOK_CMD    Required when tls-mode != disable
  MATRIX_FAILURE_HOOK_CMD      Used when failure-mode=custom
  MATRIX_FAIL_FAST             Set to 1 to stop on first scenario failure
  MATRIX_FAIL_ON_SKIP          Set to 1 to treat skip as failure
  MATRIX_REPORT_FILE           CSV report output path
  MATRIX_ARTIFACT_DIR          Failure diagnostics root directory
  MATRIX_DOCKER_LOG_TAIL_LINES Docker/compose log lines captured on failure
EOF
}

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

parse_csv() {
  local csv="$1"
  local out_name="$2"
  local -a raw=()
  local item=""
  IFS=',' read -r -a raw <<<"$csv"
  eval "$out_name=()"
  for item in "${raw[@]}"; do
    item="$(trim "$item")"
    if [[ -n "$item" ]]; then
      eval "$out_name+=(\"\$item\")"
    fi
  done
}

contains() {
  local needle="$1"
  shift
  local value=""
  for value in "$@"; do
    if [[ "$value" == "$needle" ]]; then
      return 0
    fi
  done
  return 1
}

slugify() {
  local value="$1"
  value="$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]')"
  value="$(printf '%s' "$value" | tr -c 'a-z0-9' '-')"
  value="$(printf '%s' "$value" | sed -e 's/^-*//' -e 's/-*$//' -e 's/--*/-/g')"
  if [[ -z "$value" ]]; then
    value="na"
  fi
  printf '%s' "$value"
}

run_optional_hook() {
  local label="$1"
  local cmd="$2"
  if [[ -n "$cmd" ]]; then
    printf '[hook] %s: %s\n' "$label" "$cmd"
    bash -lc "$cmd"
  fi
}

cleanup_stack() {
  docker compose -f "$COMPOSE_FILE" down -v >/dev/null 2>&1 || true
}

timestamp_seconds() {
  date +%s
}

capture_failure_diagnostics() {
  local scenario_name="$1"
  local reason="$2"
  local scenario_dir="$ARTIFACT_DIR/$scenario_name"
  mkdir -p "$scenario_dir"
  {
    printf 'scenario=%s\n' "$scenario_name"
    printf 'reason=%s\n' "$reason"
    date -u '+timestamp=%Y-%m-%dT%H:%M:%SZ'
    printf '\n# docker compose ps\n'
    docker compose -f "$COMPOSE_FILE" ps || true
  } >"$scenario_dir/diagnostics.txt" 2>&1
  docker logs --tail "$DOCKER_LOG_TAIL_LINES" "$CONTAINER_NAME" >"$scenario_dir/docker.log" 2>&1 || true
  docker compose -f "$COMPOSE_FILE" logs --no-color --tail "$DOCKER_LOG_TAIL_LINES" >"$scenario_dir/compose.log" 2>&1 || true
  printf '[diag] captured failure diagnostics in %s\n' "$scenario_dir"
}

run_failure_mode() {
  local failure_mode="$1"
  case "$failure_mode" in
    none)
      ;;
    restart-before-tests)
      docker compose -f "$COMPOSE_FILE" restart postgres >/dev/null
      docker compose -f "$COMPOSE_FILE" up -d --wait >/dev/null
      ;;
    pause-before-tests)
      docker pause "$CONTAINER_NAME" >/dev/null
      sleep 2
      docker unpause "$CONTAINER_NAME" >/dev/null
      ;;
    custom)
      if [[ -z "$CUSTOM_FAILURE_HOOK_CMD" ]]; then
        printf 'failure-mode=custom requires MATRIX_FAILURE_HOOK_CMD\n' >&2
        return 1
      fi
      bash -lc "$CUSTOM_FAILURE_HOOK_CMD"
      ;;
    *)
      printf 'unsupported failure mode: %s\n' "$failure_mode" >&2
      return 1
      ;;
  esac
}

while (($# > 0)); do
  case "$1" in
    --versions)
      VERSIONS_CSV="${2:-}"
      shift 2
      ;;
    --auth-modes)
      AUTH_MODES_CSV="${2:-}"
      shift 2
      ;;
    --tls-modes)
      TLS_MODES_CSV="${2:-}"
      shift 2
      ;;
    --failure-modes)
      FAILURE_MODES_CSV="${2:-}"
      shift 2
      ;;
    --scenario)
      SCENARIO_FILTERS+=("${2:-}")
      shift 2
      ;;
    --scenario-glob)
      SCENARIO_GLOB_FILTERS+=("${2:-}")
      shift 2
      ;;
    --list-scenarios)
      LIST_SCENARIOS=1
      shift
      ;;
    --skip-unit)
      SKIP_UNIT=1
      shift
      ;;
    --skip-integration)
      SKIP_INTEGRATION=1
      shift
      ;;
    --fail-fast)
      FAIL_FAST=1
      shift
      ;;
    --fail-on-skip)
      FAIL_ON_SKIP=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --keep-containers)
      KEEP_CONTAINERS=1
      shift
      ;;
    --report-file)
      REPORT_FILE="${2:-}"
      shift 2
      ;;
    --artifact-dir)
      ARTIFACT_DIR="${2:-}"
      shift 2
      ;;
    --docker-log-lines)
      DOCKER_LOG_TAIL_LINES="${2:-}"
      shift 2
      ;;
    --compose-file)
      COMPOSE_FILE="${2:-}"
      shift 2
      ;;
    --host-port)
      HOST_PORT="${2:-}"
      shift 2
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

declare -a ALLOWED_VERSIONS=(14 15 16 17)
declare -a ALLOWED_AUTH=(scram-sha-256 md5)
declare -a ALLOWED_TLS=(disable prefer require verify-full)
declare -a ALLOWED_FAILURE=(none restart-before-tests pause-before-tests custom)

declare -a VERSIONS=()
declare -a AUTH_MODES=()
declare -a TLS_MODES=()
declare -a FAILURE_MODES=()

parse_csv "$VERSIONS_CSV" VERSIONS
parse_csv "$AUTH_MODES_CSV" AUTH_MODES
parse_csv "$TLS_MODES_CSV" TLS_MODES
parse_csv "$FAILURE_MODES_CSV" FAILURE_MODES

if [[ ${#VERSIONS[@]} -eq 0 || ${#AUTH_MODES[@]} -eq 0 || ${#TLS_MODES[@]} -eq 0 || ${#FAILURE_MODES[@]} -eq 0 ]]; then
  printf 'matrix dimensions must not be empty\n' >&2
  exit 2
fi

if ! [[ "$DOCKER_LOG_TAIL_LINES" =~ ^[0-9]+$ ]]; then
  printf 'docker-log-lines must be a non-negative integer\n' >&2
  exit 2
fi

validate_dimension() {
  local label="$1"
  local allowed_name="$2"
  local values_name="$3"
  local -a allowed=()
  local -a values=()
  local value=""
  eval "allowed=(\"\${${allowed_name}[@]}\")"
  eval "values=(\"\${${values_name}[@]}\")"
  for value in "${values[@]}"; do
    if ! contains "$value" "${allowed[@]}"; then
      printf 'invalid %s value: %s\n' "$label" "$value" >&2
      exit 2
    fi
  done
}

validate_dimension "version" "ALLOWED_VERSIONS" "VERSIONS"
validate_dimension "auth-mode" "ALLOWED_AUTH" "AUTH_MODES"
validate_dimension "tls-mode" "ALLOWED_TLS" "TLS_MODES"
validate_dimension "failure-mode" "ALLOWED_FAILURE" "FAILURE_MODES"

declare -a SCENARIOS=()

build_scenarios() {
  local version=""
  local auth=""
  local tls=""
  local failure=""
  local name=""
  for version in "${VERSIONS[@]}"; do
    for auth in "${AUTH_MODES[@]}"; do
      for tls in "${TLS_MODES[@]}"; do
        for failure in "${FAILURE_MODES[@]}"; do
          name="pg${version}-auth$(slugify "$auth")-tls$(slugify "$tls")-fi$(slugify "$failure")"
          SCENARIOS+=("${name}|${version}|${auth}|${tls}|${failure}")
        done
      done
    done
  done
}

matches_glob_filter() {
  local scenario_name="$1"
  local pattern=""
  local glob_count="${#SCENARIO_GLOB_FILTERS[@]}"
  if [[ "$glob_count" -eq 0 ]]; then
    return 1
  fi
  for pattern in "${SCENARIO_GLOB_FILTERS[@]}"; do
    if [[ "$scenario_name" == $pattern ]]; then
      return 0
    fi
  done
  return 1
}

is_selected_scenario() {
  local scenario_name="$1"
  local exact_match=1
  local glob_match=1
  local scenario_filter_count="${#SCENARIO_FILTERS[@]}"
  local scenario_glob_filter_count="${#SCENARIO_GLOB_FILTERS[@]}"
  if [[ "$scenario_filter_count" -gt 0 ]]; then
    exact_match=0
    if contains "$scenario_name" "${SCENARIO_FILTERS[@]}"; then
      exact_match=1
    fi
  fi
  if [[ "$scenario_glob_filter_count" -gt 0 ]]; then
    glob_match=0
    if matches_glob_filter "$scenario_name"; then
      glob_match=1
    fi
  fi
  [[ "$exact_match" -eq 1 && "$glob_match" -eq 1 ]]
}

validate_requested_scenarios() {
  local -a names=()
  local requested=""
  local entry=""
  local name=""
  local missing=0
  local scenario_filter_count="${#SCENARIO_FILTERS[@]}"
  for entry in "${SCENARIOS[@]}"; do
    IFS='|' read -r name _rest <<<"$entry"
    names+=("$name")
  done
  if [[ "$scenario_filter_count" -gt 0 ]]; then
    for requested in "${SCENARIO_FILTERS[@]}"; do
      if ! contains "$requested" "${names[@]}"; then
        printf 'unknown scenario: %s\n' "$requested" >&2
        missing=1
      fi
    done
  fi
  if [[ "$missing" -eq 1 ]]; then
    printf 'run with --list-scenarios to inspect valid names\n' >&2
    exit 2
  fi
}

build_scenarios
validate_requested_scenarios

if [[ "$LIST_SCENARIOS" -eq 1 ]]; then
  printf 'Available scenarios (%d):\n' "${#SCENARIOS[@]}"
  for entry in "${SCENARIOS[@]}"; do
    IFS='|' read -r scenario_name version auth tls failure <<<"$entry"
    printf '  - %s [version=%s auth=%s tls=%s failure=%s]\n' "$scenario_name" "$version" "$auth" "$tls" "$failure"
  done
  exit 0
fi

declare -a SELECTED=()
for entry in "${SCENARIOS[@]}"; do
  IFS='|' read -r scenario_name _rest <<<"$entry"
  if is_selected_scenario "$scenario_name"; then
    SELECTED+=("$entry")
  fi
done

if [[ ${#SELECTED[@]} -eq 0 ]]; then
  printf 'no scenarios selected\n' >&2
  exit 2
fi

printf 'Selected scenarios (%d):\n' "${#SELECTED[@]}"
for entry in "${SELECTED[@]}"; do
  IFS='|' read -r scenario_name version auth tls failure <<<"$entry"
  printf '  - %s [version=%s auth=%s tls=%s failure=%s]\n' "$scenario_name" "$version" "$auth" "$tls" "$failure"
done

if [[ "$DRY_RUN" -eq 1 ]]; then
  exit 0
fi

CLEANUP_ON_EXIT=1
on_exit() {
  if [[ "$CLEANUP_ON_EXIT" -eq 1 ]]; then
    cleanup_stack
  fi
}
trap on_exit EXIT

mkdir -p "$ARTIFACT_DIR"

if [[ "$SKIP_UNIT" -eq 0 ]]; then
  printf '[run] unit tests: aic test %s\n' "$UNIT_TARGET"
  aic test "$UNIT_TARGET"
fi

declare -a RESULT_NAMES=()
declare -a RESULT_STATUSES=()
declare -a RESULT_REASONS=()
declare -a RESULT_DURATIONS=()

record_result() {
  local scenario_name="$1"
  local status="$2"
  local reason="$3"
  local duration="$4"
  RESULT_NAMES+=("$scenario_name")
  RESULT_STATUSES+=("$status")
  RESULT_REASONS+=("$reason")
  RESULT_DURATIONS+=("$duration")
}

write_report_file() {
  local report_path="$1"
  local idx=0
  local reason=""
  mkdir -p "$(dirname "$report_path")"
  printf 'scenario,status,reason,duration_seconds\n' >"$report_path"
  for idx in "${!RESULT_NAMES[@]}"; do
    reason="${RESULT_REASONS[$idx]}"
    reason="${reason//,/;}"
    printf '%s,%s,%s,%s\n' \
      "${RESULT_NAMES[$idx]}" \
      "${RESULT_STATUSES[$idx]}" \
      "$reason" \
      "${RESULT_DURATIONS[$idx]}" >>"$report_path"
  done
}

passes=0
failures=0
skips=0

for idx in "${!SELECTED[@]}"; do
  entry="${SELECTED[$idx]}"
  IFS='|' read -r scenario_name version auth tls failure <<<"$entry"
  scenario_start="$(timestamp_seconds)"
  scenario_status="PASS"
  scenario_reason=""

  export PG_IMAGE="postgres:${version}"
  export PG_AUTH_HOST="$auth"
  export PG_AUTH_LOCAL="$auth"
  export PGPORT_HOST="$HOST_PORT"
  export PGUSER="$PG_USER"
  export PGPASSWORD="$PG_PASSWORD"
  export PGDATABASE="$PG_DB"
  export PG_CONTAINER_NAME="$CONTAINER_NAME"
  export AIC_PG_MATRIX_SCENARIO="$scenario_name"
  export AIC_PG_MATRIX_TLS_MODE="$tls"
  export AIC_PG_MATRIX_FAILURE_MODE="$failure"

  printf '\n[scenario] %s\n' "$scenario_name"

  cleanup_stack
  if ! run_optional_hook "pre-up" "$PRE_UP_HOOK_CMD"; then
    scenario_status="FAIL"
    scenario_reason="pre-up-hook"
  fi

  if [[ "$scenario_status" == "PASS" ]]; then
    printf '[docker] up (%s)\n' "$PG_IMAGE"
    if ! docker compose -f "$COMPOSE_FILE" up -d --wait; then
      scenario_status="FAIL"
      scenario_reason="docker-up"
    fi
  fi

  if [[ "$scenario_status" == "PASS" && "$tls" != "disable" ]]; then
    if [[ -z "$TLS_SETUP_HOOK_CMD" ]]; then
      printf '[skip] tls mode %s requires MATRIX_TLS_SETUP_HOOK_CMD\n' "$tls"
      scenario_status="SKIP"
      scenario_reason="tls-setup-missing"
    elif ! run_optional_hook "tls-setup" "$TLS_SETUP_HOOK_CMD"; then
      scenario_status="FAIL"
      scenario_reason="tls-setup-hook"
    fi
  fi

  if [[ "$scenario_status" == "PASS" ]]; then
    if ! run_failure_mode "$failure"; then
      printf '[fail] failure hook failed for %s\n' "$scenario_name" >&2
      scenario_status="FAIL"
      scenario_reason="failure-hook"
    fi
  fi

  if [[ "$scenario_status" == "PASS" ]]; then
    if ! run_optional_hook "pre-test" "$PRE_TEST_HOOK_CMD"; then
      scenario_status="FAIL"
      scenario_reason="pre-test-hook"
    fi
  fi

  if [[ "$scenario_status" == "PASS" ]]; then
    if [[ "$SKIP_INTEGRATION" -eq 0 ]]; then
      if [[ "$tls" == "disable" ]]; then
        export AIC_PG_TLS_LIVE=0
      else
        export AIC_PG_TLS_LIVE=1
      fi
      printf '[run] integration tests: aic test %s\n' "$INTEGRATION_TARGET"
      if ! AIC_TEST_NO_REAL_IO=0 AIC_TEST_IO_CAPTURE=0 aic test "$INTEGRATION_TARGET"; then
        scenario_status="FAIL"
        scenario_reason="integration-tests"
      fi
    else
      scenario_reason="skip-integration"
    fi
  fi

  if ! run_optional_hook "post-test" "$POST_TEST_HOOK_CMD"; then
    if [[ "$scenario_status" == "PASS" ]]; then
      scenario_status="FAIL"
      scenario_reason="post-test-hook"
    else
      printf '[warn] post-test hook failed after non-pass status for %s\n' "$scenario_name" >&2
    fi
  fi

  scenario_end="$(timestamp_seconds)"
  scenario_duration="$((scenario_end - scenario_start))"
  record_result "$scenario_name" "$scenario_status" "$scenario_reason" "$scenario_duration"

  case "$scenario_status" in
    PASS)
      passes=$((passes + 1))
      ;;
    SKIP)
      skips=$((skips + 1))
      ;;
    FAIL)
      failures=$((failures + 1))
      capture_failure_diagnostics "$scenario_name" "$scenario_reason"
      ;;
  esac

  is_last=$((idx == ${#SELECTED[@]} - 1 ? 1 : 0))
  if [[ "$KEEP_CONTAINERS" -eq 1 && "$is_last" -eq 1 && "$scenario_status" == "PASS" ]]; then
    printf '[docker] keeping stack up for final scenario\n'
    CLEANUP_ON_EXIT=0
  else
    cleanup_stack
  fi

  if [[ "$FAIL_FAST" -eq 1 && "$scenario_status" == "FAIL" ]]; then
    printf '[stop] fail-fast is enabled; stopping after %s\n' "$scenario_name"
    break
  fi
done

printf '\nMatrix summary:\n'
for idx in "${!RESULT_NAMES[@]}"; do
  status="${RESULT_STATUSES[$idx]}"
  reason="${RESULT_REASONS[$idx]}"
  duration="${RESULT_DURATIONS[$idx]}"
  if [[ -n "$reason" ]]; then
    printf '  - %s:%s(%s) [%ss]\n' "${RESULT_NAMES[$idx]}" "$status" "$reason" "$duration"
  else
    printf '  - %s:%s [%ss]\n' "${RESULT_NAMES[$idx]}" "$status" "$duration"
  fi
done

printf 'Totals: pass=%d fail=%d skip=%d\n' "$passes" "$failures" "$skips"

if [[ -n "$REPORT_FILE" ]]; then
  write_report_file "$REPORT_FILE"
  printf 'Report written: %s\n' "$REPORT_FILE"
fi

if [[ "$failures" -gt 0 ]]; then
  exit 1
fi

if [[ "$FAIL_ON_SKIP" -eq 1 && "$skips" -gt 0 ]]; then
  printf 'skipped scenarios are treated as failures (--fail-on-skip)\n' >&2
  exit 1
fi
