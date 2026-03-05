# Example Recipes Index

This index maps common client tasks to runnable examples.

## Prerequisites

Default local PostgreSQL stack (port `55432`):

```bash
docker compose -f docker/postgres.compose.yml up -d --wait
```

Run an example:

```bash
aic run examples/<example>.aic
```

Stop default stack when finished:

```bash
docker compose -f docker/postgres.compose.yml down -v
```

## Core Recipes

| Recipe | Example | Run command |
| --- | --- | --- |
| Typed values and typed getters | `examples/typed_accessors.aic` | `aic run examples/typed_accessors.aic` |
| JSON and BYTEA typed bind/decode | `examples/json_bytea_values.aic` | `aic run examples/json_bytea_values.aic` |
| COPY OUT/COPY IN streaming | `examples/copy_protocol.aic` | `aic run examples/copy_protocol.aic` |
| LISTEN/NOTIFY two-client flow | `examples/listen_notify.aic` | `aic run examples/listen_notify.aic` |
| Protocol cancel request (`57014`) | `examples/cancel_request.aic` | `aic run examples/cancel_request.aic` |
| Connection pooling | `examples/connection_pooling.aic` | `aic run examples/connection_pooling.aic` |
| Multi-host failover | `examples/failover_connect.aic` | `aic run examples/failover_connect.aic` |
| TLS mode parity (`disable/prefer/require/verify-ca/verify-full`) | `examples/tls_config_parity.aic` | `aic run examples/tls_config_parity.aic` |

## TLS Recipe Setup

`examples/tls_config_parity.aic` uses the TLS harness (`docker/tls`, port `55442`).

```bash
scripts/tls/generate-local-certs.sh
docker compose -f docker/tls/postgres.tls.compose.yml up -d --wait
aic run examples/tls_config_parity.aic
docker compose -f docker/tls/postgres.tls.compose.yml down -v
```

## Optional Full End-to-End Walkthrough

`examples/full_database_ops.aic` demonstrates many features together, including typed binds, arrays, and COPY workflows.

```bash
aic run examples/full_database_ops.aic
```
