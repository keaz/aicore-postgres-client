# Error Diagnostics (`POBS-001`)

`PgServerError` now captures PostgreSQL `ErrorResponse` diagnostics beyond the baseline `severity/code/message/detail/hint` set.

## API Surface

No API was removed.

- `parse_server_error(payload)` still returns `Result[PgServerError, PgError]`.
- Existing fields remain:
  - `severity`
  - `code` (`SQLSTATE`)
  - `message`
  - `detail`
  - `hint`
- Added diagnostics fields:
  - `severity_localized`
  - `position`
  - `internal_position`
  - `internal_query`
  - `where_context`
  - `schema`
  - `table`
  - `column`
  - `datatype`
  - `constraint`
  - `file`
  - `source_line`
  - `routine`

## Wire Key Mapping

`parse_server_error` dispatches these PostgreSQL `ErrorResponse` field tags:

- `S` (`83`) -> `severity_localized` (and fallback `severity` when `V` is absent)
- `V` (`86`) -> `severity` (non-localized)
- `C` (`67`) -> `code`
- `M` (`77`) -> `message`
- `D` (`68`) -> `detail`
- `H` (`72`) -> `hint`
- `P` (`80`) -> `position`
- `p` (`112`) -> `internal_position`
- `q` (`113`) -> `internal_query`
- `W` (`87`) -> `where_context`
- `s` (`115`) -> `schema`
- `t` (`116`) -> `table`
- `c` (`99`) -> `column`
- `d` (`100`) -> `datatype`
- `n` (`110`) -> `constraint`
- `F` (`70`) -> `file`
- `L` (`76`) -> `source_line`
- `R` (`82`) -> `routine`

Unknown tags are ignored, preserving prior behavior.

## Constructor Defaults

- `empty_server_error()` initializes all diagnostics fields to empty strings.
- `server_error_with_message(message)` still returns `Server(PgServerError)` with:
  - `severity = "ERROR"`
  - `severity_localized = "ERROR"`
  - `message = message`
  - all other fields empty

## Example

See [`examples/error_diagnostics.aic`](../examples/error_diagnostics.aic) for a runnable payload parser/formatter.
