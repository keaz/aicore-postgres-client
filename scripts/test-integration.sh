#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE_FILE="$ROOT/docker/postgres.compose.yml"

cleanup() {
  docker compose -f "$COMPOSE_FILE" down -v >/dev/null 2>&1 || true
}
trap cleanup EXIT

docker compose -f "$COMPOSE_FILE" up -d --wait

# Unit tests first to fail fast before live IO tests.
aic test "$ROOT/tests/unit"

# Live integration tests against Docker PostgreSQL.
AIC_TEST_NO_REAL_IO=0 AIC_TEST_IO_CAPTURE=0 aic test "$ROOT/tests/integration"
