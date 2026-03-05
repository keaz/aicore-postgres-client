# Structured Logging Adapters (`POBS-004`)

`POBS-004` adds a stable adapter layer that converts `PgHookEvent` / `PgQueryHooks` data into structured records and JSON lines suitable for log pipelines.

## API

- `hook_event_kind_name(kind) -> String`
- `hook_event_family(kind) -> String`
- `retry_hint_name(hint) -> String`
- `sql_operation_name(sql) -> String`
- `count_sql_positional_params(sql) -> Int`
- `redact_sql_for_logs(sql) -> String`
- `hook_event_to_structured_log_event(event, event_index, cumulative_bytes_sent, cumulative_bytes_received) -> PgStructuredLogEvent`
- `structured_log_batch_from_hooks(hooks) -> PgStructuredLogBatch`
- `structured_log_event_to_json(event) -> String`
- `structured_log_batch_to_json_lines(batch) -> Vec[String>`
- `structured_log_json_lines_from_hooks(hooks) -> Vec[String]`

## Structured Record Model

`PgStructuredLogEvent` includes stable fields:

- `schema_version`
- `event_index`
- `event_name`
- `event_family`
- `sql_operation`
- `sql_redacted`
- `sql_param_count`
- `latency_ms`
- `success`
- `bytes`
- `cumulative_bytes_sent`
- `cumulative_bytes_received`
- `sqlstate`
- `notice_severity`
- `notice_message`
- `retry_hint`
- `retryable`

`PgStructuredLogBatch` includes:

- `schema_version`
- `total_bytes_sent`
- `total_bytes_received`
- `events`

## Coverage by Hook Family

The adapter preserves all hook families:

- query lifecycle: `query_start`, `query_end`
- notice: `notice_observed` + SQLSTATE/severity/message
- bytes: `bytes_sent`, `bytes_received` + cumulative counters
- retry hints: `retry_hint` + retryability

## Redaction and Metadata

For log safety and routing:

- `sql_redacted` masks quoted literals and numeric digits.
- `sql_operation` extracts the first SQL token (lowercase, or `unknown`).
- `sql_param_count` counts positional placeholders (`$1`, `$2`, ...).

## JSON Sink Usage

```aic
let hooks = register_all_query_hooks(empty_query_hooks());
let observed = simple_query_with_hooks(client, "SELECT 1", hooks);

let batch = structured_log_batch_from_hooks(observed.hooks);
let lines = structured_log_batch_to_json_lines(batch);
```

Each line is a deterministic JSON object with escaped string fields for log collectors.

## Runnable Example

See:

- `examples/structured_logging_adapters.aic`
