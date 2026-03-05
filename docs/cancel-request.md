# Cancel Request

`PCTRL-001` adds PostgreSQL protocol-level cancel support.

## API

- `cancel_request(client)`

## Behavior

- Uses the caller `client.config` to open a **separate** TCP/TLS connection.
- Encodes and sends PostgreSQL `CancelRequest` (`len=16`, cancel code `80877102`, backend pid, backend key).
- Closes the temporary cancel connection immediately after sending.
- Returns the original client unchanged on success.

## Validation and Errors

- Returns `Closed` when called on a closed client.
- Returns `Protocol("cancel request requires backend pid and backend key")` when backend key data is missing.
- Returns network/protocol errors when the temporary cancel connection cannot be opened/sent/closed.

## Operational Notes

- PostgreSQL does not send a response on the cancel connection; cancel is fire-and-forget.
- `cancel_request(client)` returning `Ok(client)` only confirms the cancel frame was sent.
- Cancellation is confirmed only on the target query connection (typically SQLSTATE `57014`, e.g. `canceling statement due to user request`).
- If the target query already finished, cancel has no effect.

## Live Verification Semantics (`PCTRL-001`)

- Start a deterministic in-flight `COPY OUT` query via `open_copy_out(...)` using:
  - `COPY (SELECT repeat('x', 4096) FROM generate_series(1, 1000000) AS s(i) WHERE NOT (pg_sleep(0.0005) IS NULL)) TO STDOUT WITH (FORMAT CSV)`
- Perform one warmup `read_copy_out(...)` before sending cancel so the stream is confirmed active.
- Build a control client with the same backend pid/key and call `cancel_request(control)`.
- Confirm cancellation strictly with bounded `read_copy_out(...)` calls on the target stream and require a `Server` error with SQLSTATE `57014`.
- Keep the bounded loop deterministic and finite (`max_attempts=128`, retry-cancel interval `4`) so failure exits quickly when `57014` is not observed.
- Treat any non-`57014` outcome as failure, including:
  - stream completion (`CopyDone`) before `57014`
  - bounded-read exhaustion without observing `57014`
  - non-`Server` errors (for example timeout/transport failures)
- Edge-path assertions remain deterministic:
  - closed client returns `Closed`
  - missing backend key data returns `Protocol(\"cancel request requires backend pid and backend key\")`
  - unreachable cancel endpoint returns transport-class error (`Net`/`Stream`)

## Current Limitations

- Presence validation uses `backend_pid != 0 && backend_key != 0` sentinels; this matches current client state tracking.
