#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
COMPOSE_FILE="${COMPOSE_FILE:-$ROOT/docker/tls/postgres.tls.compose.yml}"
TEST_TARGET="${TEST_TARGET:-$ROOT/tests/integration}"
TEST_FILTER="${TEST_FILTER:-pcfg_003}"
COMPOSE_PROJECT_NAME="${COMPOSE_PROJECT_NAME:-pcfg003_tls}"

cleanup() {
  COMPOSE_PROJECT_NAME="$COMPOSE_PROJECT_NAME" docker compose -f "$COMPOSE_FILE" down -v >/dev/null 2>&1 || true
}

"$ROOT/scripts/tls/generate-local-certs.sh"

trap cleanup EXIT
cleanup

COMPOSE_PROJECT_NAME="$COMPOSE_PROJECT_NAME" docker compose -f "$COMPOSE_FILE" up -d --wait
AIC_PG_TLS_LIVE=1 AIC_TEST_NO_REAL_IO=0 AIC_TEST_IO_CAPTURE=0 aic test "$TEST_TARGET" --filter "$TEST_FILTER"
