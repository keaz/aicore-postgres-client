# PostgreSQL Client Library - Remaining Work Plan

## Goal
Make this library production-grade for building real clients (DB/Kafka/Redis-style) by closing current gaps in protocol coverage, typed values, reliability, observability, and test depth.

## Current Gaps (Snapshot)
1. Typed APIs exist and are stable, but builtin OID coverage is still curated (`60` tracked OIDs) and still misses several PostgreSQL scalar families needed for full parity (`xid`, `cid`, `tid`, `pg_lsn`, `jsonpath`, and others).
2. Typed getters are incomplete: helper accessors exist for a scalar subset only, with no first-class getter suite for network/bit/xml/money/tsvector/tsquery, arrays, ranges, geometric, enum/domain/composite, and extension values.
3. Typed parameter encoding parity is incomplete in binary mode: only a subset of params are binary-encoded; many typed params still rely on text-path fallback.
4. Array coverage is partial and type-specific (`_text`, `_int4`, `_uuid`, `_timestamp`, `_jsonb` plus 2D text/int variants) rather than generalized across mainstream scalar families and dimensions.
5. Extended protocol still has core gaps: prepared statement cache and optional pipeline mode are not implemented.
6. Session/control gaps remain: cancel request and LISTEN/NOTIFY are still missing.
7. Config/security surface is still incomplete for production: URI connstring support now exists, but env-driven config precedence, richer TLS modes, and multi-host failover/pooling are still pending.
8. Error model and observability are basic: limited SQLSTATE enrichment and no metrics/tracing hooks.
9. Test matrix is still narrow: no PostgreSQL-version/auth/TLS matrix, fuzzing, or load/perf gates.

---

## Execution Plan (Ordered Waves)

### Wave 0 - Correctness and API Safety (Do First)
[x] `PCORE-001` Fix connection lifecycle semantics.
Task: Change close semantics to return an updated client state (or explicit close token) and enforce `Closed` on post-close operations.
Depends on: None.
Done when: `close()` is idempotent; all APIs reject closed clients deterministically; unit/integration tests cover repeated close + operation-after-close.

[x] `PCORE-002` Add deterministic unknown-message handling policy.
Task: Stop silently ignoring critical protocol tags; explicitly classify tags as handled/ignored-with-reason/error.
Depends on: None.
Done when: unexpected tags in query/startup loops are surfaced with actionable protocol errors; notice tags are safely handled.

[x] `PCORE-003` Add multi-result support.
Task: Introduce batch result type for multiple `CommandComplete`/`RowDescription` segments in one query string.
Depends on: `PCORE-002`.
Done when: `SELECT 1; SELECT 2;` returns two result objects with independent columns/rows/command tags.

[x] `PCORE-004` Harden frame/message boundary behavior.
Task: Validate edge cases for frame length, partial sends/reads, server disconnects, and timeout classification.
Depends on: None.
Done when: targeted tests validate all failure paths and retryability classification.
Status update: timeout retry classification for `Stream(ByteStreamError)` is implemented; boundary tests for negative length, oversize frame, and disconnect paths are implemented and passing in integration tests.

### Wave 1 - Typed Data Model and Codecs
[x] `PTYPE-001` Introduce typed value model.
Task: Add `PgValue`/`PgParam` model with null + scalar + structured variants (Bool, Int, Float, Numeric, Text, Bytes, Json, Jsonb, Uuid, Date, Time, Timestamp, Timestamptz, Array, etc.).
Depends on: `PCORE-001`.
Done when: public APIs can accept/return typed values without breaking existing string APIs (compat layer allowed).
Status update: Completed. Public APIs now support typed value input/output (`PgParam`, `PgValue`, `PgTypedResult`) while preserving legacy string compatibility; `execute_prepared(Vec[Option[String]])` remains a compatibility wrapper over the typed bind path, and unit/integration coverage now verifies bridge parity plus failure-edge fallback behavior.

#### Wave 1A - Explicit PostgreSQL Type Coverage Gaps (Detailed)
[x] `PTYPE-008` Cover missing scalar families in `PgValue`/`PgParam`.
Task: Add first-class typed variants for `timetz`, `interval`, `inet`, `cidr`, `macaddr`, `bit`, `varbit`, `xml`, `money`, `tsvector`, `tsquery`.
Depends on: `PTYPE-001`.
Done when: public typed model and outbound text encoding accept these types without dropping to untyped `String`.
Status update: Completed. Added typed scalar + param variants and `param_to_text` support with unit coverage.

[x] `PTYPE-009` Add array type support in typed model and codecs.
Task: Add array representation and encode/decode support for common element families (`int`, `text`, `uuid`, `timestamp`, `jsonb`), including NULL elements.
Depends on: `PTYPE-001`, `PTYPE-008`.
Done when: typed bind + typed row decode pass integration tests for 1D arrays, nested arrays, and arrays containing NULLs.
Status update: Completed. Outbound typed array param encoding and inbound typed array decode are implemented for text/int/uuid/timestamp/jsonb arrays with NULL-element handling and nested 2D support where applicable. Unit and live integration tests validate typed prepared binds and typed result decoding for 1D and 2D arrays.

[x] `PTYPE-010` Add range and multirange type support.
Task: Add typed models and codecs for `int4range`, `int8range`, `numrange`, `tsrange`, `tstzrange`, `daterange` and multirange variants.
Depends on: `PTYPE-002`, `PTYPE-003`.
Done when: inbound/outbound typed operations succeed for inclusive/exclusive bounds, unbounded sides, and empty ranges.
Status update: Completed. Added typed range/multirange value and parameter variants, text encoders, and typed inbound decoding by OID. Unit tests cover range encode/decode behavior and live integration validates prepared range binds and result decoding, including multirange text round-trip checks.

[x] `PTYPE-011` Add geometric type support.
Task: Add typed models/codecs for `point`, `line`, `lseg`, `box`, `path`, `polygon`, `circle`.
Depends on: `PTYPE-002`, `PTYPE-003`.
Done when: typed decode and bind are validated with integration tests for round-trip fidelity.
Status update: Completed. Added typed geometric models and parameter variants, text encoders, and inbound OID-based typed decoders for `point`, `line`, `lseg`, `box`, `path`, `polygon`, and `circle`. Unit tests verify param/decode behavior and docker-based integration tests validate live typed round-trip inserts and reads.

[x] `PTYPE-012` Add enum/domain/composite handling.
Task: Resolve and expose base-type/label metadata for enum/domain/composite columns and provide safe typed accessors.
Depends on: `PTYPE-002`, `PTYPE-006`.
Done when: enum labels preserve type identity, domain constraints surface clear errors, and composite columns are accessible by field name/index.
Status update: Completed in core with type-hint loading, typed enum/domain/composite decode/accessors, typed prepared parameter support, and unit + live integration coverage.

[x] `PTYPE-013` Add extension-type pluggable codec registry.
Task: Introduce user-extensible codec registration keyed by OID/type name for extensions such as `hstore`, `citext`, PostGIS, and custom types.
Depends on: `PTYPE-002`, `PTYPE-005`.
Done when: application code can register codecs without forking core library and integration tests prove custom codec dispatch.
Status update: Completed. Added pluggable extension codec registry (`register_extension_codec_by_oid/name` and client-level registration APIs), typed decode dispatch to `ExtensionValue`, accessor helpers, and unit + live integration coverage using `citext` and `hstore`.

[x] `PTYPE-014` Complete binary protocol parity for typed values.
Task: Implement and test binary inbound/outbound codecs for all baseline + new scalar families (not only text path).
Depends on: `PTYPE-004`, `PTYPE-005`, `PTYPE-008`.
Done when: binary-format integration tests pass for bytes, numeric, temporal, uuid, jsonb, arrays, network, and range families.
Status update: Completed. Binary decode parity now covers scalar expansion, arrays, geometric, network, range, and multirange families in live Docker integration (`test_live_ptype_014_binary_*`). Added binary decode handling for `regtype` metadata used by typed extended-path checks, and completed non-sandbox end-to-end validation via `scripts/test-integration.sh` with all integration tests passing.

[x] `PTYPE-015` Promote typed row results as first-class query output.
Task: Add typed query APIs returning `PgTypedResult`/`PgTypedRow` directly, with compatibility bridge to current string rows.
Depends on: `PTYPE-003`, `PTYPE-006`.
Done when: production examples primarily use typed rows/getters, and string rows remain available as migration path.
Status update: Completed. Added typed-first client aliases (`execute_typed`, `execute_prepared_typed_result`) and reversible bridge helpers (`value_to_text`, `typed_row_to_row`, `typed_result_to_result`) so typed and legacy string result flows can coexist. Unit coverage now validates typed->string->typed compatibility, and the full example/integration typed helpers use the typed-first execution path while legacy APIs remain unchanged.

[x] `PTYPE-016` Add strict type-coverage verification suite.
Task: Build a matrix test schema + assertions that validate coverage for every supported PostgreSQL type family in both text and binary modes.
Depends on: `PTYPE-008` to `PTYPE-015`.
Done when: CI fails on regressions in type support coverage and unsupported types are explicitly documented.
Status update: Completed. Added strict OID family-count and format-matrix unit tests (`test_ptype_016_*`) covering all builtin tracked families (scalar/array/range/geometry), plus text-vs-binary family decode assertions. Added explicit unsupported binary-gap documentation in `docs/type-support-matrix.md` so support regressions are test-gated and documented.

[x] `PTYPE-017` Expand core scalar OID coverage to PostgreSQL mainstream numeric/character/identity families.
Task: Add first-class OID + typed decode/encode coverage for `int2`, `int8`, `float4`, `varchar`, `bpchar`, `name`, `oid` and high-value `reg*` identity types used in metadata queries.
Depends on: `PTYPE-016`.
Done when: typed APIs round-trip these families (text + binary where available), docs/type matrix are updated, and integration tests validate real-server behavior.
Status update: Completed. Added scalar OIDs/type mapping/dispatch for `int2`, `int8`, `float4`, `varchar`, `bpchar`, `name`, `oid`, and `reg*` families (`regclass`, `regtype`, `regprocedure`, `regnamespace`, `regrole`) with typed text decode support. Updated `docs/type-support-matrix.md` counts and added unit + live integration coverage (`tests/unit/ptype_017_tests.aic`, `tests/integration/ptype_017_live_tests.aic`).

[x] `PTYPE-018` Generalize array coverage beyond fixed families.
Task: Introduce a generalized typed array model and codecs that support additional common arrays (`bool[]`, `int2[]`, `int8[]`, `float4[]`, `float8[]`, `numeric[]`, `bytea[]`, `date[]`, `timestamptz[]`, `inet[]`) and consistent N-dimensional decode behavior.
Depends on: `PTYPE-017`.
Done when: both bind and row decode work for 1D/2D+ arrays with NULL elements and dimension metadata checks.
Status update: Completed. Generalized array model + codecs now cover the listed families for 1D/2D structures with NULL elements, with deterministic typed getters and parameter encoding paths. Unit coverage (`tests/unit/ptype_018_tests.aic`) and live Docker integration coverage (`tests/integration/ptype_018_live_tests.aic`) both pass in the current harness.

[x] `PTYPE-019` Complete typed getter/accessor parity across all modeled `PgValue` variants.
Task: Add dedicated getters for currently uncovered scalar families, arrays, range/multirange, geometric, enum/domain/composite, and extension values with deterministic mismatch/null/index errors.
Depends on: `PTYPE-017`, `PTYPE-018`.
Done when: examples/tests no longer require manual pattern matching for supported types.
Status update: Completed. Fixed-width byte/buffer migration and codegen hazards are resolved; getter/accessor suite is verified by unit and live integration coverage (`tests/unit/ptype_019_tests.aic`, `tests/integration/ptype_019_live_tests.aic`) with full unit (`70/70`) and integration (`25/25`) passes on 2026-03-04. `docs/type-accessors.md` and `examples/typed_accessors.aic` remain aligned. Note: PostgreSQL `RowDescription` exposes domain outputs as base types (e.g., `integer`) in live queries, so domain getter behavior is covered as deterministic mismatch (`expected domain, got int`) while enum/composite/extension live identity remains validated.

[x] `PTYPE-020` Complete outbound binary param parity for typed binds.
Task: Add binary encoders (or explicit policy decisions) for remaining typed params now falling back to text, including temporal/network/range/array/geometric families where protocol format is stable.
Depends on: `PTYPE-017`, `PTYPE-018`.
Done when: binary prepared execution path can be selected for all parity-covered types with integration verification.
Status update: Completed. Binary typed bind parity is now implemented and verified via unit + live Docker integration for temporal/network, range/multirange (`int4range`, `tsrange`, `int4multirange`), broad array families (`bool[]`, `int2[]`, `int8[]`, `bytea[]`, `date[]`, `timestamptz[]`, `inet[]`, `text[]`, `int4[]`, `uuid[]`, `timestamp[]`, `jsonb[]`, `text[][]`, `int4[][]`), and geometric families (`point`, `line`, `lseg`, `box`, `path`, `polygon`, `circle`). `examples/full_database_ops.aic` now includes end-to-end parity usage. Numeric-family range/array outbound remains explicit text-path policy (`numrange`, `nummultirange`, `numeric[]`) until dedicated numeric binary encoder parity is implemented.

[ ] `PTYPE-021` Add strong type identity for enum/domain/composite outbound params.
Task: Extend typed param model to carry type identity (`oid`/type name) for user-defined types so prepared binds do not depend on SQL casts/manual hints in common paths.
Depends on: `PTYPE-017`.
Done when: enum/domain/composite writes succeed with typed params plus automatic or cached type-hint resolution.

[x] `PTYPE-022` Add explicit unsupported-type classification and graceful decode policy.
Task: Distinguish between "supported natively", "supported via extension registry", and "unsupported/fallback text" in typed result metadata, with clear programmatic APIs.
Depends on: `PTYPE-017`.
Done when: callers can reliably detect fallback decoding and enforce strict-mode if desired.
Status update: Completed. Added typed decode-origin model (`NativeBuiltin`, `ExtensionCodec`, `FallbackTextUnsupported`) and strict-policy helpers for row/result inspection (`typed_*_decode_origin_at`, `typed_*_is_fallback_value_at`, `typed_*_has_fallback_values`, `typed_*_is_strict_safe`) without breaking existing typed decode/getter behavior. Added unit coverage in `tests/unit/core_tests.aic::test_ptype_022_*` and documented policy APIs in `docs/type-support-matrix.md`.

[x] `PTYPE-002` Add OID/type metadata registry. Status update: Completed. Added centralized OID + format registry helpers, default param OID mapping utilities, and OID/format-driven decode dispatch wiring to remove scattered magic OIDs from decode paths.
Task: Add OID constants and mapping utilities for inbound/outbound codec dispatch.
Depends on: `PTYPE-001`.
Done when: each decoded column can resolve to codec behavior by OID and format.

[x] `PTYPE-003` Implement inbound text decoders.
Task: Decode common PostgreSQL text representations into typed values.
Depends on: `PTYPE-001`, `PTYPE-002`.
Done when: typed reads work for baseline scalar types and json/jsonb.
Status update: Completed. Added inbound text decoders for scalar OID families (bool/int/float/numeric/text/bytea/json/jsonb/uuid/date/time/timetz/interval/timestamp/timestamptz and other scalar textual families), wired scalar dispatch into OID-based typed decode, and preserved safe fallback to `Text` for malformed payloads. Unit and live integration tests now verify successful scalar/json/jsonb typed reads plus malformed fallback behavior.

[x] `PTYPE-004` Implement inbound binary decoders.
Task: Support binary row decoding path for key types and BYTEA without lossy conversion.
Depends on: `PTYPE-002`, `PTYPE-003`.
Done when: binary mode integration tests pass for bytea, numeric, timestamp, uuid.
Status update: Completed. Added column-aware binary `DataRow` parsing, deterministic inbound binary decoders for `bytea`/`numeric`/`timestamp`/`uuid` with safe hex fallback for unsupported binary OIDs, and explicit binary-result execution for typed prepared-row reads. Unit tests now cover binary decoder behavior + format-aware dispatch, and live integration verifies binary typed roundtrip for bytea/numeric/timestamp/uuid.

[x] `PTYPE-005` Implement outbound typed encoders.
Task: Encode `PgParam` values in text/binary with explicit format selection.
Depends on: `PTYPE-001`, `PTYPE-002`.
Done when: prepared execution supports native bytes/json/uuid/timestamp parameters.
Status update: Completed. Typed bind encoding now selects explicit parameter formats (binary for `ParamBytes`, text-safe encoding for json/jsonb/uuid/timestamp and other scalar families), preserves legacy text API compatibility, and is covered by unit + live integration round-trip tests including NULL behavior.

[x] `PTYPE-006` Add row access helpers.
Task: Add typed getters (`get_int`, `get_json`, `get_bytes`, `get_uuid`, etc.) with safe conversion errors.
Depends on: `PTYPE-001`, `PTYPE-003`.
Done when: examples and tests use typed getters instead of manual string parsing.
Status update: Completed. Added first-class typed access helpers (`typed_result_row_at`, `typed_row_value_at`, and scalar getters for bool/int/float/numeric/text/bytes/json/jsonb/uuid/date/time/timestamp/timestamptz) with deterministic error messages for out-of-bounds, NULL, and type mismatch cases. Unit tests now cover success and failure paths, and the full example plus live integration typed-read paths were migrated to getter-based assertions.

[x] `PTYPE-007` Improve prepared statement typing.
Task: Use parameter OIDs and optional explicit type hints to avoid ambiguous/null typing failures.
Depends on: `PTYPE-002`, `PTYPE-005`.
Done when: prepared NULL-heavy and polymorphic queries are stable without SQL casts in common paths.
Status update: Completed. Added prepare-time parameter typing adoption via `prepare_with_param_oids`, `prepare_with_param_hints`, and `prepare_with_params`, with new `ptype_007` live integration coverage for NULL-heavy polymorphic `COALESCE` and runnable example validation in `full_database_ops.aic` without parameter SQL casts.

### Wave 2 - Extended Protocol Feature Completion
[x] `PPROTO-001` Add explicit simple vs extended query APIs.
Task: Separate high-level APIs for simple SQL text and extended Parse/Bind/Execute flows.
Depends on: `PCORE-003`, `PTYPE-005`.
Done when: API docs and examples clearly distinguish both modes.
Status update: Completed. Added explicit query-mode APIs (`execute_simple*`, `prepare_extended*`, `execute_extended_prepared*`) while keeping existing names fully backward-compatible. Added live integration coverage (`test_live_pproto_001_simple_and_extended_apis_are_explicit`) and a dedicated runnable example (`examples/query_modes.aic`) with accompanying docs (`docs/query-modes.md`).

[x] `PPROTO-002` Add portal/cursor streaming API.
Task: Add cursor fetch (`DECLARE/FETCH` helper or portal-backed fetch) with row pagination.
Depends on: `PPROTO-001`.
Done when: large result sets can be processed with bounded memory.
Status update: Completed. Added cursor streaming APIs (`open_cursor`, `fetch_cursor`, `fetch_cursor_n`, `close_cursor`) with transaction-safe lifecycle and bounded fetch windows. Added live integration coverage (`test_live_pproto_002_cursor_streams_with_bounded_fetch_windows`) and runnable example/docs (`examples/cursor_streaming.aic`, `docs/cursor-streaming.md`).

[x] `PPROTO-003` Add COPY OUT support.
Task: Implement COPY response handling and streaming read API.
Depends on: `PPROTO-001`.
Done when: COPY TO STDOUT integration tests pass.
Status update: Completed. Added COPY protocol tags/response parsing and COPY OUT client APIs (`open_copy_out`, `read_copy_out`, `collect_copy_out`, `copy_out`) with streaming frame handling (`CopyData`/`CopyDone` + completion/ready sync), plus unit protocol coverage and live Docker integration coverage (`test_live_pproto_003_copy_out_streaming_reads_csv_output`).

[x] `PPROTO-004` Add COPY IN support.
Task: Implement COPY data writer + done/fail control frames.
Depends on: `PPROTO-003`.
Done when: COPY FROM STDIN integration tests pass.
Status update: Completed. Added COPY IN writer/control APIs (`open_copy_in`, `write_copy_in`, `finish_copy_in`, `fail_copy_in`) including server-error fail-path synchronization and ready-state recovery, with live Docker integration coverage for both success and abort flows (`test_live_pproto_004_copy_in_writes_and_fail_path_control`).

[ ] `PPROTO-005` Add prepared statement cache.
Task: LRU cache keyed by SQL + param signature; auto-close on eviction.
Depends on: `PPROTO-001`, `PTYPE-007`.
Done when: repeated execute-prepared calls avoid repeated parse/describe roundtrips.

[ ] `PPROTO-006` Add pipeline mode (optional but high impact).
Task: Allow sending multiple extended requests before waiting for each response with ordering guarantees.
Depends on: `PPROTO-001`, `PPROTO-005`.
Done when: benchmark shows latency improvement for high RTT scenarios.

### Wave 3 - Session, Control, and Runtime Features
[ ] `PCTRL-001` Add cancel request API.
Task: Use backend PID/secret to issue protocol cancel on separate connection.
Depends on: `PCORE-001`.
Done when: long-running query can be canceled and returns deterministic cancellation error.
Status update: In progress. Baseline protocol support is implemented: `encode_cancel_request_message` + `cancel_request(client)` now open a separate connection and send PostgreSQL CancelRequest with deterministic validation/errors and unit/live send-path tests (`tests/unit/pctrl_001_tests.aic`, `tests/integration/pctrl_001_live_tests.aic`). Added live edge-path coverage for closed-client and missing-backend-key validation and hardened long-running COPY verification loop semantics. Remaining work is strict SQLSTATE-`57014` deterministic confirmation for long-running cancellation.

[x] `PCTRL-002` Add transaction helper APIs.
Task: Add savepoint, rollback-to-savepoint, release-savepoint, and transactional closure helpers.
Depends on: None.
Done when: nested transaction patterns are test-covered.
Status update: Completed. Added transaction helper APIs (`savepoint`, `rollback_to_savepoint`, `release_savepoint`) plus transactional wrappers (`with_transaction_simple`, `with_transaction_simple_typed`) for automatic begin/commit/rollback around single-statement closures. Added live integration coverage (`test_live_pctrl_002_savepoint_and_transaction_helpers`) and runnable docs/examples (`docs/transaction-helpers.md`, `examples/transaction_helpers.aic`).

[ ] `PCTRL-003` Add LISTEN/NOTIFY support.
Task: Add subscribe/unsubscribe and notification polling/stream callback API.
Depends on: `PCORE-002`.
Done when: integration tests verify async notifications across two clients.

[x] `PCTRL-004` Add session parameter helpers.
Task: Provide typed wrappers for common session options (`statement_timeout`, `application_name`, `search_path`, etc.).
Depends on: `PTYPE-006`.
Done when: helpers are documented and tested.
Status update: Completed. Added session control APIs (`set_session_parameter`, `show_session_parameter`, `set_statement_timeout_ms`, `set_application_name`, `set_search_path`) with identifier validation and SQL-literal escaping. Added live integration coverage (`test_live_pctrl_004_session_parameter_helpers`) and runnable docs/examples (`docs/session-helpers.md`, `examples/session_helpers.aic`).

### Wave 4 - Configuration, Security, and Connectivity
[x] `PCFG-001` Add PostgreSQL URI parser.
Task: Support `postgres://` and `postgresql://` URIs with query options.
Depends on: None.
Done when: URI parser covers host, port, db, user, password, ssl mode, timeouts.
Status update: Completed. Added `parse_uri_conninfo` and `parse_conninfo` auto-detect with URI parsing for scheme/authority/user/password/host/port/database/query options, percent-decoding, deterministic error behavior, and `sslmode`/timeout/application_name mappings into current config fields. Added unit tests and docs (`tests/unit/pcfg_001_tests.aic`, `docs/connection-config.md`).

[x] `PCFG-002` Add env-based config loading.
Task: Support `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD`, `PGDATABASE`, `PGSSLMODE`, etc.
Depends on: `PCFG-001`.
Done when: precedence rules (code > URI > env > defaults) are documented and tested.
Status update: Completed. Env override model/parser and precedence composition helpers (`PgEnvVar`, `apply_env_overrides`, `parse_*_with_base`) are implemented and validated in `tests/unit/pcfg_002_tests.aic` with precedence semantics documented in `docs/connection-config.md` and exampled in `examples/config_from_env.aic`. Verified in full unit pass (`70/70`) on 2026-03-04.

[ ] `PCFG-003` Expand TLS configuration.
Task: Add CA file, client cert, client key, hostname verification modes, and sslmode mapping.
Depends on: `PCFG-001`.
Done when: TLS integration matrix passes for disable/prefer/require/verify-ca/verify-full semantics.

[ ] `PCFG-004` Add multi-host failover config.
Task: Accept host lists and retry/failover strategy with target-session-attributes support.
Depends on: `PCFG-001`, `PCORE-004`.
Done when: failover simulation tests prove predictable reconnect behavior.

[ ] `PCFG-005` Add connection pooling package.
Task: Add pool with min/max size, idle timeout, max lifetime, health checks, and leak detection.
Depends on: `PCORE-001`, `PCTRL-001`.
Done when: concurrency tests confirm correctness under saturation and failure.

### Wave 5 - Error Semantics and Observability
[x] `POBS-001` Expand server error details.
Task: Parse and expose extra `ErrorResponse` fields (position, where, schema, table, column, datatype, constraint, file/line/routine).
Depends on: None.
Done when: error objects carry full diagnostics and are covered by parser tests.
Status update: Completed. `PgServerError` now includes full diagnostics (`S/V/C/M/D/H/P/p/q/W/s/t/c/d/n/F/L/R`) with parser dispatch, docs, and examples in place (`docs/error-diagnostics.md`, `tests/unit/pobs_001_tests.aic`, `examples/error_diagnostics.aic`). Verified in full unit pass (`70/70`) on 2026-03-04.

[x] `POBS-002` Improve retry/error classification.
Task: Add SQLSTATE class mapping (serialization failures, deadlocks, connection exceptions) and retry hints.
Depends on: `POBS-001`.
Done when: retry policies can use typed classification rather than string matching.
Status update: Completed. Added SQLSTATE class and retry-hint classification APIs (`PgSqlStateClass`, `PgRetryHint`, `PgServerErrorClassification`) with helpers (`classify_sqlstate`, `classify_server_error`, `sqlstate_retry_hint`, `is_server_error_retryable`, `retry_hint`, `is_retryable_with_server_hints`) while preserving existing `is_retryable` transport-timeout behavior for backward compatibility. Added dedicated unit coverage in `tests/unit/pobs_002_tests.aic` and updated `docs/error-diagnostics.md`.

[ ] `POBS-003` Add instrumentation hooks.
Task: Add pluggable callbacks for query start/end, latency, bytes sent/received, retries, and server notices.
Depends on: `PCORE-002`.
Done when: metrics/tracing integration example exists.

[ ] `POBS-004` Add structured logging adapters.
Task: Emit structured events with redaction-safe SQL/param metadata.
Depends on: `POBS-003`.
Done when: logs are stable and documented for production debugging.

### Wave 6 - Testing, Benchmarks, and Documentation
[ ] `PQA-001` Expand integration test matrix.
Task: Test PostgreSQL versions (14/15/16/17), auth modes (SCRAM/MD5), TLS modes, and failure injection.
Depends on: Waves 0-5 as features land.
Done when: CI matrix gates merges.

[ ] `PQA-002` Add codec property/fuzz tests.
Task: Fuzz frame parsing and type codec round-trips for robustness.
Depends on: `PTYPE-005`, `POBS-001`.
Done when: fuzz corpus runs cleanly and catches malformed-frame regressions.

[ ] `PQA-003` Add load/performance tests.
Task: Benchmark simple query, prepared execution, pool throughput, and large-result streaming.
Depends on: `PPROTO-002`, `PCFG-005`.
Done when: baseline performance budgets are documented and tracked.

[ ] `PQA-004` Expand examples and recipes.
Task: Add runnable examples for typed values, JSON/BYTEA, COPY, LISTEN/NOTIFY, cancel, pooling, failover, and TLS.
Depends on: feature tasks above.
Done when: each major API has a verified example.

[ ] `PQA-005` Publish compatibility and migration guide.
Task: Document supported PostgreSQL features/types, limitations, and upgrade notes from string-only APIs.
Depends on: all finalized API work.
Done when: docs are sufficient for external adopters to implement production clients.

---

## Delivery Gates
1. Gate A (after Wave 0): safe lifecycle + deterministic protocol behavior + multi-result correctness.
2. Gate B (after Wave 1): typed read/write support for mainstream PostgreSQL types including JSON and BYTEA.
3. Gate C (after Wave 2/3): full client capability for streaming, COPY, cancel, notifications, and robust transaction controls.
4. Gate D (after Wave 4/5): production connectivity/security/observability.
5. Gate E (after Wave 6): release readiness with CI matrix, benchmarks, docs, and runnable examples.

## Recommended Next Sprint Scope
1. `PTYPE-017`, `PTYPE-021`, `PTYPE-022` (type/OID foundation and strict fallback visibility)
2. `PTYPE-018` and `PTYPE-019` (array generalization + getter parity)
3. `PTYPE-020` then `PPROTO-005` (binary bind parity before statement-cache optimization)

This scope delivers immediate data-type coverage gains while keeping implementation dependencies linear.

---

## Multi-Worker Execution Plan (Current)

### Wave A - Type Foundation (parallel, low conflict)
- Worker A1: `PTYPE-017` scalar OID expansion + base decode paths.
- Worker A2: `PTYPE-021` UDT param identity model/design spike + tests on enum/domain/composite binds.
- Worker A3: `PTYPE-022` fallback classification API + strict-mode behavior.
- Merge order: `A1` -> (`A2`, `A3` rebase on `A1`) -> integration.

### Wave B - Type Surface Expansion (parallel, medium conflict)
- Worker B1: `PTYPE-018` generalized arrays (model + text codecs + decode path).
- Worker B2: `PTYPE-019` getter/accessor parity for all `PgValue` variants.
- Worker B3: docs + matrix updates for new families while B1/B2 land incrementally.
- Merge order: `B1` first (schema foundation), then `B2`, then `B3`.

### Wave C - Binary Parity and Protocol (ordered)
- Worker C1: `PTYPE-020` binary param parity implementation and live integration matrix.
- Worker C2: `PPROTO-005` prepared statement cache.
- Worker C3: `PPROTO-006` optional pipeline mode (after C2 API stabilizes).
- Merge order: `C1` -> `C2` -> `C3`.

### Wave D - Runtime Capabilities (parallel where possible)
- Worker D1: `PCTRL-001` cancel request.
- Worker D2: `PCTRL-003` LISTEN/NOTIFY.
- Worker D3: `PCFG-001` to `PCFG-004` (URI/env/TLS/failover).
- Worker D4: `PCFG-005` pooling (starts after D1 + D3 base interfaces).
- Merge order: `D1` + `D3` -> `D2` -> `D4`.

### Wave E - Production Readiness Gates
- Worker E1: `POBS-001` + `POBS-002` error semantics.
- Worker E2: `POBS-003` + `POBS-004` instrumentation/logging.
- Worker E3: `PQA-001` to `PQA-005` CI matrix, fuzz, perf, examples, migration docs.
- Merge order: `E1` -> `E2`; `E3` runs continuously and finalizes after all feature waves.
