# Query Modes: Simple vs Extended

This client now exposes explicit API families for PostgreSQL query protocol modes.

## Simple Query Mode

Simple mode sends SQL text directly using PostgreSQL's `Query` message.

- `execute_simple(client, sql)`
- `execute_simple_typed(client, sql)`
- `execute_simple_batch(client, sql)`

Use this path for:

- plain SQL execution
- multi-statement scripts (`SELECT 1; SELECT 2`)
- quick admin/session commands

## Extended Query Mode

Extended mode uses Parse/Bind/Describe/Execute/Sync frames with prepared statements.

- `prepare_extended(client, statement_name, sql)`
- `prepare_extended_with_param_oids(...)`
- `prepare_extended_with_param_hints(...)`
- `prepare_extended_with_params(...)`
- `execute_extended_prepared(client, statement_name, params_text)`
- `execute_extended_prepared_typed(client, statement_name, params_typed)`
- `execute_extended_prepared_rows(client, statement_name, params_typed)`

Use this path for:

- typed parameter binding
- repeated execution of the same statement
- typed row decoding from prepared execution

## Compatibility

Existing APIs remain supported and are direct aliases:

- `simple_query*` == simple-mode aliases
- `prepare*` and `execute_prepared*` == extended-mode aliases
- `execute*` remains simple-query shorthand

## Prepared Statement Cache (PPROTO-005)

Prepared statement caching is opt-in and does not change existing APIs.

- `prepared_statement_cache_disabled()`
- `prepared_statement_cache_with_size(max_entries)`
- `prepare_cached(...)`
- `prepare_cached_with_param_oids(...)`
- `prepare_cached_with_param_hints(...)`
- `prepare_cached_with_params(...)`
- `prepare_extended_cached*` (extended-mode aliases)

Behavior:

- cache key is deterministic: SQL text + parameter OID signature
- LRU policy: lookup hits move entries to most-recently-used
- on miss: a generated statement name (`pcache_<id>`) is prepared and cached
- on eviction: least-recently-used statement is closed with `close_prepared`
- if eviction close fails, the failure is ignored and query flow continues with the current client

## Pipeline Mode (PPROTO-006)

Pipeline mode is an opt-in extended-protocol API that submits multiple prepared operations before waiting for all responses.

- `execute_prepared_pipeline(client, operations_text)`
- `execute_prepared_pipeline_typed(client, operations_typed)`
- `execute_extended_prepared_pipeline(...)` / `execute_extended_prepared_pipeline_typed(...)` (aliases)
- `encode_prepared_pipeline_frames_typed(...)` (frame-plan helper)

Behavior:

- each operation contributes `Bind + Describe + Execute`; a single trailing `Sync` flushes the full batch
- result ordering is guaranteed to match operation submission order (`PgBatchQueryOutcome.results`)
- empty operation lists fail deterministically with config validation
- server-side pipeline errors return the first error deterministically after draining to `ReadyForQuery`
