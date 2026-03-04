# Transaction Helpers

`PCTRL-002` introduces savepoint operations and transaction helper APIs.

## APIs

- `savepoint(client, name)`
- `rollback_to_savepoint(client, name)`
- `release_savepoint(client, name)`
- `with_transaction_simple(client, sql)`
- `with_transaction_simple_typed(client, sql)`

## Savepoint Flow

1. Start a transaction (`begin`).
2. Create a savepoint.
3. Run risky operations.
4. Roll back to savepoint if needed, or release it.
5. Commit transaction.

## Transaction Helper Flow

`with_transaction_simple` and `with_transaction_simple_typed` provide a one-call transaction wrapper for single SQL statements:

- starts transaction
- executes query
- commits on success
- rolls back on failure
