# Session Parameter Helpers

`PCTRL-004` adds typed wrappers for common PostgreSQL session settings.

## APIs

- `set_session_parameter(client, key, value)`
- `show_session_parameter(client, key)`
- `set_statement_timeout_ms(client, timeout_ms)`
- `set_application_name(client, value)`
- `set_search_path(client, schema_names)`

## Notes

- Parameter keys are validated with identifier-safe rules.
- Values are SQL-escaped before being sent via `SET`.
- `set_search_path` requires at least one schema entry.
