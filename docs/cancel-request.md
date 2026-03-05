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

## Live Verification Semantics (`PCTRL-001` current)

- Start a long-running in-flight `COPY OUT` query via `open_copy_out(...)` on the target client.
- Build a control client with the same backend pid/key and call `cancel_request(control)`.
- Continue reading the target stream with bounded attempts to verify:
  - cancel path does not corrupt stream state
  - query does not unexpectedly complete during verification window
  - edge failures are deterministic:
    - closed client returns `Closed`
    - missing backend key data returns `Protocol(\"cancel request requires backend pid and backend key\")`

Strict SQLSTATE `57014` confirmation remains tracked as the final `PCTRL-001` completion criterion.

## Current Limitations

- Presence validation uses `backend_pid != 0 && backend_key != 0` sentinels; this matches current client state tracking.
