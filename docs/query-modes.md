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
