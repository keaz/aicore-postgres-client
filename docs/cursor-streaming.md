# Cursor Streaming

`PPROTO-002` adds cursor APIs for bounded-memory reads over large result sets.

## APIs

- `open_cursor(client, cursor_name, sql, fetch_size)`
- `fetch_cursor(client, cursor)`
- `fetch_cursor_n(client, cursor, fetch_count)`
- `close_cursor(client, cursor)`

## Behavior

- Validates cursor names (`[A-Za-z_][A-Za-z0-9_]{0,62}`).
- Starts a transaction automatically when the connection is idle.
- Uses `DECLARE ... CURSOR`, then paged `FETCH FORWARD`.
- `fetch_cursor` marks `done = true` when a fetch returns zero rows.
- `close_cursor` issues `CLOSE`, then commits the transaction if opened by `open_cursor`.

## Usage Pattern

1. Open cursor with a fixed fetch window.
2. Repeatedly call `fetch_cursor` until `done` is true.
3. Process rows per chunk and discard them before the next fetch.
4. Close cursor.
