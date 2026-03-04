# Connection Config Parsing

This module now exposes three config parsing entry points:

- `parse_kv_conninfo(text)`
- `parse_uri_conninfo(text)`
- `parse_conninfo(text)` (auto-detect)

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
  - `prefer_tls`, `require_tls`, `tls_verify_server`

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
| `PGSSLMODE` | `prefer_tls`, `require_tls`, `tls_verify_server` | one of `disable`, `allow`, `prefer`, `require`, `verify-ca`, `verify-full` | `verify_ca` and `verify_full` are also accepted |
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
7. `PGCONNECT_TIMEOUT`
8. `PGCONNECT_TIMEOUT_MS`
9. `PGIO_TIMEOUT_MS`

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

## `sslmode` Mapping

Because `PgConfig` has `prefer_tls`, `require_tls`, and `tls_verify_server`, `sslmode` maps as:

- `disable` -> `prefer_tls=false`, `require_tls=false`, `tls_verify_server=false`
- `allow` -> `prefer_tls=false`, `require_tls=false`, `tls_verify_server=false`
- `prefer` -> `prefer_tls=true`, `require_tls=false`, `tls_verify_server=false`
- `require` -> `prefer_tls=true`, `require_tls=true`, `tls_verify_server=false`
- `verify-ca` / `verify-full` -> `prefer_tls=true`, `require_tls=true`, `tls_verify_server=true`

## Error Behavior

`parse_uri_conninfo` is strict and returns deterministic `Config(...)` errors for malformed URI input (unsupported scheme, malformed host/port, invalid percent encoding, invalid recognized option values, unsupported fragments, etc.).

Env parsing is also strict for recognized vars and returns deterministic `Config(...)` errors (for example: `env var 'PGPORT' must be an integer in 1..65535`).

`parse_conninfo` dispatches by input prefix (`parse_conninfo_with_base` does the same using the supplied base):

- URI prefix (`postgres://`, `postgresql://`) -> `parse_uri_conninfo`
- otherwise -> `parse_kv_conninfo`
