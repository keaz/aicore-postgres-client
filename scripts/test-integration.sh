#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MATRIX_SCRIPT="$ROOT/scripts/test-integration-matrix.sh"
PROFILE="${INTEGRATION_MATRIX_PROFILE:-smoke}"

case "$PROFILE" in
  smoke)
    exec "$MATRIX_SCRIPT" \
      --versions "16" \
      --auth-modes "scram-sha-256" \
      --tls-modes "disable" \
      --failure-modes "none" \
      "$@"
    ;;
  ci-gate)
    exec "$MATRIX_SCRIPT" \
      --versions "14,15,16,17" \
      --auth-modes "scram-sha-256,md5" \
      --tls-modes "disable,prefer" \
      --failure-modes "none,restart-before-tests,pause-before-tests" \
      --scenario "pg14-authscram-sha-256-tlsdisable-finone" \
      --scenario "pg15-authmd5-tlsdisable-finone" \
      --scenario "pg16-authscram-sha-256-tlsdisable-firestart-before-tests" \
      --scenario "pg16-authmd5-tlsdisable-fipause-before-tests" \
      --fail-on-skip \
      "$@"
    ;;
  *)
    printf 'unsupported INTEGRATION_MATRIX_PROFILE: %s (supported: smoke, ci-gate)\n' "$PROFILE" >&2
    exit 2
    ;;
esac
