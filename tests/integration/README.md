# Integration Harness Matrix

This directory contains live PostgreSQL integration tests. The core matrix harness supports a repeatable non-TLS sweep across:

- PostgreSQL version (`14`, `15`, `16`, `17`)
- auth mode (`scram-sha-256`, `md5`)
- TLS mode selection (`disable`, `prefer`, `require`, `verify-full`) with explicit hooks
- failure mode (`none`, `restart-before-tests`, `pause-before-tests`, `custom`)

## Default Local Run

```bash
scripts/test-integration.sh
```

`scripts/test-integration.sh` defaults to `INTEGRATION_MATRIX_PROFILE=smoke`:

- `postgres:16`
- `scram-sha-256` host/local auth
- TLS mode `disable`
- no failure injection
- `aic test tests/unit` then `aic test tests/integration`
- Exports `AIC_PG_TLS_LIVE=0` for non-TLS matrix runs, so TLS-only live tests are skipped unless explicitly enabled.

For CI-aligned selection locally:

```bash
INTEGRATION_MATRIX_PROFILE=ci-gate scripts/test-integration.sh --dry-run
```

## Matrix Runner

Use `scripts/test-integration-matrix.sh` for subsets or full sweeps.

### Scenario discovery

```bash
# Full deterministic scenario catalog
scripts/test-integration-matrix.sh --list-scenarios

# Scenario matching by glob
scripts/test-integration-matrix.sh --scenario-glob "pg16-*" --dry-run
```

### Subset examples

```bash
# Version/auth subset
scripts/test-integration-matrix.sh \
  --versions "15,16" \
  --auth-modes "scram-sha-256,md5" \
  --tls-modes "disable" \
  --failure-modes "none" \
  --dry-run
```

```bash
# Single scenario by deterministic name
scripts/test-integration-matrix.sh \
  --versions "16" \
  --auth-modes "scram-sha-256" \
  --tls-modes "disable" \
  --failure-modes "restart-before-tests" \
  --scenario "pg16-authscram-sha-256-tlsdisable-firestart-before-tests"
```

### Full scaffold sweep

```bash
scripts/test-integration-matrix.sh \
  --versions "14,15,16,17" \
  --auth-modes "scram-sha-256,md5" \
  --tls-modes "disable,prefer" \
  --failure-modes "none,restart-before-tests,pause-before-tests"
```

## TLS/Fault Hooks

Non-`disable` TLS matrix modes require a setup hook command because the base compose service does not enforce TLS policy on its own.

```bash
MATRIX_TLS_SETUP_HOOK_CMD='echo "install TLS certs + postgres ssl config here"' \
scripts/test-integration-matrix.sh --tls-modes "require"
```

Custom failure mode requires a hook command:

```bash
MATRIX_FAILURE_HOOK_CMD='docker compose -f docker/postgres.compose.yml restart postgres' \
scripts/test-integration-matrix.sh --failure-modes "custom"
```

## Strict CI-style behavior

```bash
scripts/test-integration-matrix.sh \
  --versions "16" \
  --auth-modes "scram-sha-256" \
  --tls-modes "prefer" \
  --failure-modes "none" \
  --fail-on-skip
```

With `--fail-on-skip`, skipped scenarios fail the run (recommended for CI).

## Dedicated TLS Parity Gate (`PCFG-003`)

Run full TLS mode parity (`disable`, `prefer`, `require`, `verify-ca`, `verify-full`) with:

```bash
scripts/tls/run-pcfg-003-live.sh
```

This script:

- boots the TLS-enforced compose stack (`docker/tls/postgres.tls.compose.yml`)
- sets `AIC_PG_TLS_LIVE=1`
- runs `tests/integration/pcfg_003_live_tests.aic`
- cleans up the stack on exit

## Diagnostics and Reports

On scenario failure, diagnostics are written to `.tmp/integration-matrix/<scenario>/`.

CSV summary output:

```bash
scripts/test-integration-matrix.sh \
  --versions "16" \
  --auth-modes "scram-sha-256" \
  --tls-modes "disable" \
  --failure-modes "none" \
  --report-file ".tmp/integration-matrix/local.csv"
```

## Dry Run

```bash
scripts/test-integration-matrix.sh --versions "14,16" --auth-modes "md5" --dry-run
```
