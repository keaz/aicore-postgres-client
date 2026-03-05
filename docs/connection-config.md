# Connection Config Parsing

This module now exposes three config parsing entry points:

- `parse_kv_conninfo(text)`
- `parse_uri_conninfo(text)`
- `parse_conninfo(text)` (auto-detect)

For multi-host failover there are dedicated helpers:

- `parse_failover_conninfo(text)`
- `parse_failover_conninfo_with_base(base, text)`
- `normalize_failover_config(config)`

For precedence composition, there are base-aware helpers:

- `parse_kv_conninfo_with_base(base, text)`
- `parse_uri_conninfo_with_base(base, text)`
- `parse_conninfo_with_base(base, text)`
- `apply_env_overrides(config, env_vars)` (pure helper for explicit env inputs)

## `parse_kv_conninfo`

Parses legacy key/value conninfo text (`host=... port=... user=...`).

- Behavior is unchanged.
- Unknown keys are ignored.
- Invalid numeric KV values are ignored and leave defaults/previous values unchanged.
- Final output is validated through `normalize`.

## `parse_uri_conninfo`

Parses PostgreSQL URI connstrings with scheme:

- `postgres://`
- `postgresql://`

Supported URI parts:

- authority: `user[:password]@host[:port]`
- IPv6 host literals: `[2001:db8::1]:5432`
- database path: `/dbname`
- query options (recognized):
  - `sslmode`
  - `timeout` (maps to both `connect_timeout_ms` and `io_timeout_ms`)
  - `connect_timeout` (seconds -> `connect_timeout_ms`)
  - `connect_timeout_ms`
  - `io_timeout_ms`
  - `application_name`
  - `host`, `port`, `user`, `password`, `dbname`, `database`
  - `prefer_tls`, `require_tls`, `tls_verify_server`, `tls_verify_hostname`
  - `sslrootcert`, `sslcert`, `sslkey`
  - `tls_ca_cert_path`, `tls_client_cert_path`, `tls_client_key_path`

Percent-decoding is applied to URI username, password, host, database path, and query key/value pairs.

## URI Override Order

Within URI parsing, values are applied in this order:

1. defaults (`default_config`)
2. authority (`user/password/host/port`)
3. database path (`/dbname`)
4. query options

So query options take precedence over authority/path fields.

When using `parse_uri_conninfo_with_base(base, text)`, step 1 is the supplied `base` config instead of defaults.

## Environment Loading

`apply_env_overrides(config, env_vars)` applies env vars to any provided base config and is useful for deterministic tests or explicit composition.

### Env Variable Matrix

| Env var | PgConfig field(s) | Validation | Notes |
| --- | --- | --- | --- |
| `PGHOST` | `host` | non-empty (after trim) | Overrides host |
| `PGPORT` | `port` | integer in `1..65535` | |
| `PGUSER` | `user` | non-empty (after trim) | |
| `PGPASSWORD` | `password` | none | Empty is allowed |
| `PGDATABASE` | `database` | non-empty (after trim) | |
| `PGSSLMODE` | `prefer_tls`, `require_tls`, `tls_verify_server`, `tls_verify_hostname` | one of `disable`, `allow`, `prefer`, `require`, `verify-ca`, `verify-full` | `verify_ca` and `verify_full` are also accepted |
| `PGSSLROOTCERT` | `tls_ca_cert_path` | non-empty path | |
| `PGSSLCERT` | `tls_client_cert_path` | non-empty path | |
| `PGSSLKEY` | `tls_client_key_path` | non-empty path | |
| `PGSSLVERIFYHOSTNAME` | `tls_verify_hostname` | boolean (`true/false/1/0/yes/no/on/off`) | |
| `PGCONNECT_TIMEOUT` | `connect_timeout_ms` | positive integer (seconds) | Converted to milliseconds |
| `PGCONNECT_TIMEOUT_MS` | `connect_timeout_ms` | positive integer (milliseconds) | Non-standard override; takes precedence over `PGCONNECT_TIMEOUT` |
| `PGIO_TIMEOUT_MS` | `io_timeout_ms` | positive integer (milliseconds) | Non-standard override |

Env application order is deterministic:

1. `PGHOST`
2. `PGPORT`
3. `PGUSER`
4. `PGPASSWORD`
5. `PGDATABASE`
6. `PGSSLMODE`
7. `PGSSLROOTCERT`
8. `PGSSLCERT`
9. `PGSSLKEY`
10. `PGSSLVERIFYHOSTNAME`
11. `PGCONNECT_TIMEOUT`
12. `PGCONNECT_TIMEOUT_MS`
13. `PGIO_TIMEOUT_MS`

This makes timeout precedence deterministic (`PGCONNECT_TIMEOUT_MS` wins when both timeout vars are present).

## Precedence Composition

Use the helpers to enforce:

1. code overrides
2. URI overrides
3. env overrides
4. defaults

Example:

```aic
let cfg_env = match apply_env_overrides(default_config(), vec.vec_of(PgEnvVar {
    key: "PGHOST",
    value: "env-host",
})) {
    Ok(cfg) => cfg,
    Err(err) => panic(message(err)),
};
let cfg_uri = match parse_uri_conninfo_with_base(cfg_env, "postgresql://user@host/app?connect_timeout=3") {
    Ok(cfg) => cfg,
    Err(err) => panic(message(err)),
};
let cfg_final = set_host_port(cfg_uri, "127.0.0.1", 55432); // code override
```

## Multi-Host Failover (PCFG-004)

Failover is modeled separately from `PgConfig` through `PgFailoverConfig`:

- `base`: baseline `PgConfig` used for auth/tls/timeouts
- `hosts`: ordered host list (`PgFailoverHost { host, port }`)
- `max_retries_per_host`: retries before moving to next host
- `retry_delay_ms`: configured delay budget (currently advisory)
- `strategy`: `Sequential` or `Random`
- `target_session_attributes`: `Any`, `ReadWrite`, `ReadOnly`

### Conninfo Options

`parse_failover_conninfo*` recognizes these additional options (URI query or KV):

- `hosts` (comma-separated host list, supports IPv6 literals)
- `failover_strategy` (`sequential` or `random`)
- `failover_max_retries` (non-negative integer)
- `failover_retry_delay_ms` (non-negative integer)
- `target_session_attributes` (`any`, `read-write`, `read-only`)

Example:

```aic
let failover = parse_failover_conninfo(
    "postgresql://aic:aicpass@127.0.0.1:55432/aicdb?hosts=127.0.0.1:65530,127.0.0.1:55432&failover_strategy=sequential&failover_max_retries=1&target_session_attributes=read-write"
);
```

### Connect API

Use `connect_failover(failover_cfg)` to attempt hosts according to the strategy.

- `Sequential`: tries hosts in list order.
- `Random`: starts from a deterministic random offset and wraps.
- `target_session_attributes` is verified after startup with `SHOW transaction_read_only`:
  - `ReadWrite` requires `off`
  - `ReadOnly` requires `on`
  - `Any` skips this check

If no host satisfies connectivity + attribute policy, `connect_failover` returns the last deterministic failure.

## `sslmode` Mapping

Because `PgConfig` has `prefer_tls`, `require_tls`, `tls_verify_server`, and `tls_verify_hostname`, `sslmode` maps as:

- `disable` -> `prefer_tls=false`, `require_tls=false`, `tls_verify_server=false`, `tls_verify_hostname=false`
- `allow` -> `prefer_tls=false`, `require_tls=false`, `tls_verify_server=false`, `tls_verify_hostname=false`
- `prefer` -> `prefer_tls=true`, `require_tls=false`, `tls_verify_server=false`, `tls_verify_hostname=false`
- `require` -> `prefer_tls=true`, `require_tls=true`, `tls_verify_server=false`, `tls_verify_hostname=false`
- `verify-ca` -> `prefer_tls=true`, `require_tls=true`, `tls_verify_server=true`, `tls_verify_hostname=false`
- `verify-full` -> `prefer_tls=true`, `require_tls=true`, `tls_verify_server=true`, `tls_verify_hostname=true`

## TLS Path and Hostname Controls

- CA bundle path: `sslrootcert` (URI/KV), `PGSSLROOTCERT` (env), or `tls_ca_cert_path`.
- Client cert path: `sslcert` (URI/KV), `PGSSLCERT` (env), or `tls_client_cert_path`.
- Client key path: `sslkey` (URI/KV), `PGSSLKEY` (env), or `tls_client_key_path`.
- Hostname verification can be explicitly toggled with `tls_verify_hostname` (URI/KV) or `PGSSLVERIFYHOSTNAME` (env); `sslmode=verify-full` enables it and `sslmode=verify-ca` disables it.
- Normalize-time guardrails:
  - `tls_verify_hostname` requires `tls_verify_server=true`.
  - `tls_client_cert_path` and `tls_client_key_path` must be provided together.

## Error Behavior

`parse_uri_conninfo` is strict and returns deterministic `Config(...)` errors for malformed URI input (unsupported scheme, malformed host/port, invalid percent encoding, invalid recognized option values, unsupported fragments, etc.).

Env parsing is also strict for recognized vars and returns deterministic `Config(...)` errors (for example: `env var 'PGPORT' must be an integer in 1..65535`).

`parse_conninfo` dispatches by input prefix (`parse_conninfo_with_base` does the same using the supplied base):

- URI prefix (`postgres://`, `postgresql://`) -> `parse_uri_conninfo`
- otherwise -> `parse_kv_conninfo`

## Live TLS Matrix (PCFG-003)

The repository now includes a deterministic Docker TLS harness for live integration coverage of `sslmode` semantics:

- Compose stack: `docker/tls/postgres.tls.compose.yml`
- Cert bootstrap: `scripts/tls/generate-local-certs.sh`
- End-to-end runner: `scripts/tls/run-pcfg-003-live.sh`
- Live tests: `tests/integration/pcfg_003_live_tests.aic`

The TLS stack uses a real local CA + server certificate chain and enforces TLS with `hostnossl ... reject` plus `hostssl ... trust` for deterministic sslmode coverage (auth negotiation is not part of this matrix).

### Mode Expectations Against the TLS-Enforced Harness

| sslmode | Expected result |
| --- | --- |
| `disable` | connection rejected (`hostnossl` path, SQLSTATE `28000` / no-encryption reject) |
| `prefer` | connect succeeds over TLS |
| `require` | connect succeeds over TLS |
| `verify-ca` | connect succeeds only when `sslrootcert` points at `docker/tls/certs/ca.crt` |
| `verify-full` | connect succeeds with hostname match (`localhost`) and fails on hostname mismatch |

### Run It

```bash
scripts/tls/run-pcfg-003-live.sh
```

Equivalent manual flow:

```bash
scripts/tls/generate-local-certs.sh
docker compose -f docker/tls/postgres.tls.compose.yml down -v
docker compose -f docker/tls/postgres.tls.compose.yml up -d --wait
AIC_PG_TLS_LIVE=1 AIC_TEST_NO_REAL_IO=0 AIC_TEST_IO_CAPTURE=0 aic test tests/integration --filter pcfg_003
docker compose -f docker/tls/postgres.tls.compose.yml down -v
```
