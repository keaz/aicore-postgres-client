# CI Integration Matrix

Use `scripts/test-integration-matrix.sh` as the single non-TLS integration matrix runner for local and CI execution.

## Dimensions

- PostgreSQL versions: `14`, `15`, `16`, `17`
- Auth modes: `scram-sha-256`, `md5`
- TLS modes: `disable`, `prefer`, `require`, `verify-full`
- Failure modes: `none`, `restart-before-tests`, `pause-before-tests`, `custom`

## Deterministic Scenario Selection

```bash
# List all deterministic scenario names
scripts/test-integration-matrix.sh --list-scenarios

# Select by exact deterministic scenario name
scripts/test-integration-matrix.sh --scenario "pg16-authscram-sha-256-tlsdisable-finone" --dry-run

# Select by glob (quote to avoid shell expansion)
scripts/test-integration-matrix.sh --scenario-glob "pg1*-authmd5-*" --dry-run
```

`--scenario` and `--scenario-glob` can be combined.

## CI Gating Profile (Balanced Cost)

The PR/push workflow runs one scenario per matrix job with `--fail-on-skip` so silent skips fail the gate.
Workflow: `.github/workflows/integration-matrix.yml` (`integration-gating-matrix` job).

| Scenario | Version | Auth | TLS | Failure |
|---|---:|---|---|---|
| `pg14-authscram-sha-256-tlsdisable-finone` | 14 | scram-sha-256 | disable | none |
| `pg15-authmd5-tlsdisable-finone` | 15 | md5 | disable | none |
| `pg16-authscram-sha-256-tlsdisable-firestart-before-tests` | 16 | scram-sha-256 | disable | restart-before-tests |
| `pg16-authmd5-tlsdisable-fipause-before-tests` | 16 | md5 | disable | pause-before-tests |
This set covers all supported PG versions, both auth modes, and both built-in failure injections with practical runtime.

TLS mode parity (`disable/prefer/require/verify-ca/verify-full`) is gated separately by the dedicated workflow job:

- `.github/workflows/integration-matrix.yml` -> `integration-tls-pcfg003`
- runner script: `scripts/tls/run-pcfg-003-live.sh`

## Failure Reporting

The matrix runner writes per-failure diagnostics under `.tmp/integration-matrix/<scenario>/`:

- `diagnostics.txt` (scenario metadata + `docker compose ps`)
- `docker.log` (`docker logs` tail)
- `compose.log` (`docker compose logs` tail)

Use `--report-file` to emit machine-readable CSV:

```bash
scripts/test-integration-matrix.sh \
  --versions "16" \
  --auth-modes "scram-sha-256" \
  --tls-modes "disable" \
  --failure-modes "none" \
  --report-file ".tmp/integration-matrix/smoke.csv"
```

## Local Validation

Dry-run matrix planning:

```bash
scripts/test-integration-matrix.sh \
  --versions "14,16" \
  --auth-modes "scram-sha-256,md5" \
  --tls-modes "disable,prefer" \
  --failure-modes "none,restart-before-tests" \
  --dry-run
```

Single real scenario run:

```bash
scripts/test-integration-matrix.sh \
  --versions "16" \
  --auth-modes "scram-sha-256" \
  --tls-modes "disable" \
  --failure-modes "none" \
  --scenario "pg16-authscram-sha-256-tlsdisable-finone" \
  --report-file ".tmp/integration-matrix/local-smoke.csv"
```

Dedicated TLS parity gate run:

```bash
scripts/tls/run-pcfg-003-live.sh
```

## TLS `require` / `verify-full` and `custom` Failure Mode

Non-default TLS matrix scenarios inside `scripts/test-integration-matrix.sh` still require an explicit hook command, and `custom` failure mode needs a failure hook command:

```bash
export MATRIX_TLS_SETUP_HOOK_CMD='<deterministic tls setup command>'
export MATRIX_FAILURE_HOOK_CMD='<deterministic failure injection command>'
```

Without these hooks, those scenarios are deterministically skipped; with `--fail-on-skip`, skips fail the run.

By default, the matrix runner sets `AIC_PG_TLS_LIVE=0` for `tls=disable` scenarios so TLS-specific integration tests are no-ops in non-TLS jobs. TLS live tests are enabled explicitly by running `scripts/tls/run-pcfg-003-live.sh`, which sets `AIC_PG_TLS_LIVE=1`.

The workflow has an optional extended job (`integration-extended-hooks`) that runs only when both repository variables are set:

- `AIC_MATRIX_TLS_SETUP_HOOK_CMD`
- `AIC_MATRIX_FAILURE_HOOK_CMD`
