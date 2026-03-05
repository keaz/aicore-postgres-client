# Error Diagnostics (`POBS-001`, `POBS-002`)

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

## Retry/Error Classification (`POBS-002`)

Server errors can now be classified by SQLSTATE class and retryability hints.

### Compatibility

- `is_retryable(err: PgError)` is unchanged and remains transport-timeout-only:
  - `Net(Timeout)`
  - `Tls(Timeout)`
  - `Stream(Net(Timeout) | Tls(Timeout))`
- To include SQLSTATE-based server retry policy, use `is_retryable_with_server_hints(err)`.

### New API Surface

- `sqlstate_class_code(sqlstate)` -> first two SQLSTATE characters (`""` when unavailable)
- `sqlstate_class(sqlstate)` -> `PgSqlStateClass`
- `sqlstate_retry_hint(sqlstate)` -> `PgRetryHint`
- `sqlstate_is_retryable(sqlstate)` -> `Bool`
- `classify_sqlstate(sqlstate)` -> `PgServerErrorClassification`
- `classify_server_error(err)` -> `PgServerErrorClassification`
- `is_server_error_retryable(err)` -> `Bool`
- `is_connection_exception(err)` -> `Bool`
- `is_serialization_failure(err)` -> `Bool`
- `is_deadlock_detected(err)` -> `Bool`
- `retry_hint(err: PgError)` -> `PgRetryHint`
- `is_retryable_with_server_hints(err: PgError)` -> `Bool`

`PgServerErrorClassification` contains:

- `sqlstate` (normalized lowercase)
- `sqlstate_class_code`
- `sqlstate_class`
- `retry_hint`
- `retryable`

### SQLSTATE Class Mapping

`sqlstate_class` recognizes PostgreSQL class families and returns a typed enum (`PgSqlStateClass`), including:

- `08` -> `ConnectionException`
- `23` -> `IntegrityConstraintViolation`
- `40` -> `TransactionRollback`
- `42` -> `SyntaxErrorOrAccessRuleViolation`
- `53` -> `InsufficientResources`
- `55` -> `ObjectNotInPrerequisiteState`
- `57` -> `OperatorIntervention`
- `XX` -> `InternalError`

Unknown or malformed class codes map to `Unknown`.

### Retry Hint Policy

`sqlstate_retry_hint` uses exact-code overrides first, then class defaults:

- Exact-code retryable hints:
  - `40001` -> `SerializationFailure`
  - `40P01` -> `DeadlockDetected`
  - `40003` -> `StatementCompletionUnknown`
  - `55P03` -> `LockNotAvailable`
  - `53300` -> `TooManyConnections`
  - `57P01` -> `AdminShutdown`
  - `57P02` -> `CrashShutdown`
  - `57P03` -> `CannotConnectNow`
- Class-level retryable hints:
  - class `08` -> `ConnectionException`
  - class `40` -> `TransactionRollback`
- Everything else -> `NotRetryable`

Example outcomes:

- `23505` (`unique_violation`) => non-retryable
- `42601` (`syntax_error`) => non-retryable
- `57014` (`query_canceled`) => non-retryable by default policy
