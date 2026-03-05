# Query Observability Hooks (`POBS-003`)

`POBS-003` adds opt-in query instrumentation hooks without changing existing query APIs.

## Backward Compatibility

- Existing APIs (`simple_query`, `execute`, `execute_simple`, etc.) are unchanged.
- Instrumentation is opt-in via a new hook registration model and `simple_query_with_hooks(...)`.

## API Surface

### Hook State

- `empty_query_hooks() -> PgQueryHooks`
- `register_query_start_hook(hooks)`
- `register_query_end_hook(hooks)`
- `register_query_notice_hook(hooks)`
- `register_query_bytes_sent_hook(hooks)`
- `register_query_bytes_received_hook(hooks)`
- `register_query_retry_hint_hook(hooks)`
- `register_query_lifecycle_hooks(hooks)`
- `register_query_bytes_hooks(hooks)`
- `register_all_query_hooks(hooks)`

`PgQueryHooks` includes:

- feature toggles for each hook
- `events: Vec[PgHookEvent]` (ordered callback log)
- `total_bytes_sent` and `total_bytes_received`

### Event Model

Each `PgHookEvent` records:

- `kind: PgHookEventKind`:
  - `QueryStart`
  - `QueryEnd`
  - `NoticeObserved`
  - `BytesSent`
  - `BytesReceived`
  - `RetryHint`
- `sql`
- `latency_ms`
- `success`
- `bytes`
- `notice`
- `retry_hint`
- `retryable`

### Instrumented Query Entry Point

- `simple_query_with_hooks(client, sql, hooks) -> PgObservedQueryOutcome`

`PgObservedQueryOutcome` returns both:

- `hooks` (with ordered events and byte counters)
- `outcome: Result[PgQueryOutcome, PgError]`

## Minimum Event Coverage

`simple_query_with_hooks` emits:

- query start (`QueryStart`)
- query end (`QueryEnd`) with latency (`latency_ms`)
- notice observed (`NoticeObserved`) for `NoticeResponse`
- bytes sent/received (`BytesSent`, `BytesReceived`) + cumulative counters
- retry hint compatibility (`RetryHint`) using existing `retry_hint(err)` classification

## Usage

```aic
let mut hooks = empty_query_hooks();
hooks = register_all_query_hooks(hooks);

let observed = simple_query_with_hooks(client, "SELECT 1", hooks);
let total_outbound = observed.hooks.total_bytes_sent;
let total_inbound = observed.hooks.total_bytes_received;

match observed.outcome {
    Ok(outcome) => {
        client = outcome.client;
    },
    Err(err) => {
        // retry policy can inspect observed.hooks.events RetryHint records
        panic(message(err));
    },
}
```
