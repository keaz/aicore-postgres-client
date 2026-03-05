# Compatibility and Migration Guide

This guide is for external adopters upgrading from string-only usage to typed APIs while keeping existing behavior stable.

## Supported PostgreSQL Compatibility

Validated compatibility coverage (CI/live matrix):

| Dimension | Supported |
| --- | --- |
| PostgreSQL server versions | `14`, `15`, `16`, `17` |
| Auth modes | `scram-sha-256`, `md5` |
| TLS modes | `disable`, `prefer`, `require`, `verify-full` in matrix jobs; full parity (`disable`, `prefer`, `require`, `verify-ca`, `verify-full`) in dedicated TLS gate |
| Failure-injection test modes | `none`, `restart-before-tests`, `pause-before-tests`, `custom` (hook-driven) |

References:
- [CI integration matrix](./integration-matrix-ci.md)
- [Connection + TLS/failover config](./connection-config.md)

## Feature Compatibility (Current Public Surface)

| Capability | Status | Primary reference |
| --- | --- | --- |
| Simple query mode | Supported | [Query modes](./query-modes.md) |
| Extended prepared mode | Supported | [Query modes](./query-modes.md) |
| Prepared statement cache (LRU, opt-in) | Supported | [Query modes](./query-modes.md) |
| Pipeline mode (opt-in extended batches) | Supported | [Query modes](./query-modes.md) |
| Typed row/value getters | Supported | [Typed accessors](./type-accessors.md) |
| Builtin/UDT decode and strict fallback classification | Supported | [Type support matrix](./type-support-matrix.md) |
| Cancel request | Supported | [Cancel request](./cancel-request.md) |
| LISTEN/NOTIFY helpers | Supported | [LISTEN/NOTIFY](./listen-notify.md) |
| Cursor streaming | Supported | [Cursor streaming](./cursor-streaming.md) |
| Session/transaction helpers | Supported | [Session helpers](./session-helpers.md), [Transaction helpers](./transaction-helpers.md) |
| Pooling | Supported | [Pooling](./pooling.md) |
| Observability hooks/log adapters | Supported | [Observability hooks](./observability-hooks.md), [Structured logging adapters](./structured-logging-adapters.md) |

## Type Compatibility Summary

Current builtin OID/type-family tracking:

- Scalar families: `36`
- Array families: `5`
- Range + multirange families: `12`
- Geometric families: `7`
- Total builtin OIDs tracked: `60`

Decode behavior:

- Text format: all tracked builtin OIDs decode through typed dispatch.
- Binary format: selected builtin/range families decode natively; unsupported binary payloads preserve deterministic text fallback values.

UDT outbound parameter identity:

- Enum/domain/composite params support explicit type identity for robust prepare inference without inline SQL casts on common paths.
- Legacy string/untyped behavior remains available.

Reference:
- [Type support matrix](./type-support-matrix.md)

## Known Limitations and Caveats

1. Binary decode is intentionally partial; several families remain text-fallback in binary format (see matrix for exact list).
2. Array family support is currently narrower than scalar coverage; use the matrix/getters list to confirm family-level availability.
3. Typed getters are strict by design: NULL and type mismatches return deterministic errors instead of implicit coercion.
4. Non-default TLS matrix modes may require explicit hook commands in custom matrix runs.
5. Legacy unresolved UDT params can still require manual casts/hints in polymorphic SQL; use typed identity constructors when needed.

## Migration: String-Only to Typed APIs

The migration is additive. Existing string-based APIs stay valid.

### Step 1: Keep existing execution path, add typed reads

Old style:

```aic
let out = execute(client, "SELECT 42");
```

Typed read path:

```aic
let out = execute_typed(client, "SELECT 42");
let row = typed_result_row_at(out.result, 0);
let value = typed_row_get_int(row, 0);
```

Reference example:
- [typed_accessors.aic](../examples/typed_accessors.aic)

### Step 2: Migrate prepared params from text to typed params

String params:

```aic
execute_prepared(client, "stmt_name", vec.vec_of("42"));
```

Typed params:

```aic
execute_prepared_typed(client, "stmt_name", vec.vec_of(ParamInt(42)));
```

Extended API family reference:
- [Query modes](./query-modes.md)
- [query_modes.aic](../examples/query_modes.aic)

### Step 3: Use explicit identity for enum/domain/composite params where needed

For user-defined enum/domain/composite binds in polymorphic paths, prefer typed identity constructors so prepare OID inference is deterministic.

Reference:
- [Type support matrix](./type-support-matrix.md)

### Step 4: Adopt optional performance/runtime features incrementally

- Statement cache: opt-in per config/path.
- Pipeline mode: submit multiple extended ops before waiting, with ordered outcomes.
- Pooling: opt-in for high-concurrency workloads.

References:
- [Query modes](./query-modes.md)
- [Pooling](./pooling.md)
- [pipeline_mode.aic](../examples/pipeline_mode.aic)
- [connection_pooling.aic](../examples/connection_pooling.aic)

## Breaking vs Non-Breaking Notes

Non-breaking:

1. Existing simple/extended string APIs remain supported.
2. Alias families remain stable (`simple_query*`, `prepare*`, `execute_prepared*` compatibility aliases).
3. New capabilities (cache, pipeline, hooks) are opt-in.

Potential migration-impact changes (behavioral, not API breaks):

1. Typed getters surface deterministic errors for NULL/type mismatch; legacy text path did not enforce typed contracts.
2. Typed/binary decode paths can expose fallback-origin metadata; strict-mode checks may reject fallback values if you opt in.
3. UDT param inference is stronger when identity is provided; legacy unresolved behavior remains unchanged.

## Upgrade Checklist

1. Confirm your target PostgreSQL fleet is within `14..17`.
2. Decide whether your production path remains string-only or moves to typed reads/writes incrementally.
3. For prepared statements, replace text params with typed `PgParam` variants where practical.
4. For enum/domain/composite params, adopt explicit typed identity constructors in polymorphic SQL paths.
5. Validate NULL/type-mismatch handling in application logic when switching to typed getters.
6. If enabling TLS verify modes, validate certificate paths/hostname settings in your deployment config.
7. If enabling statement cache or pipeline mode, run targeted load/error tests in your environment.
8. Keep links below as operational runbooks for each feature area.

## Related Examples and Runbooks

- [basic_client_flow.aic](../examples/basic_client_flow.aic)
- [query_modes.aic](../examples/query_modes.aic)
- [pipeline_mode.aic](../examples/pipeline_mode.aic)
- [typed_accessors.aic](../examples/typed_accessors.aic)
- [connection_pooling.aic](../examples/connection_pooling.aic)
- [failover_connect.aic](../examples/failover_connect.aic)
- [tls_config_parity.aic](../examples/tls_config_parity.aic)
- [instrumentation_hooks.aic](../examples/instrumentation_hooks.aic)
