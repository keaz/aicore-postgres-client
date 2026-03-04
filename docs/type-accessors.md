# Typed Accessors (`PgTypedRow` / `PgValue`)

`postgres-client` exposes dedicated typed getters for every modeled `PgScalarValue` family.

## Getter Contract

All row getters follow the same contract:

- Signature: `typed_row_get_* (row, column_index) -> Result[T, String]`
- Success: returns the requested typed value.
- Failure (deterministic):
  - Index error: `column index out of bounds: <index> (len=<len>)`
  - Null error: `value is NULL`
  - Type mismatch: `expected <type>, got <actual>`

This behavior is shared across legacy and newly added getters.

## Scalar Getters

Existing scalar getters remain unchanged:

- `typed_row_get_bool`
- `typed_row_get_int`
- `typed_row_get_float`
- `typed_row_get_numeric`
- `typed_row_get_text`
- `typed_row_get_bytes`
- `typed_row_get_json`
- `typed_row_get_jsonb`
- `typed_row_get_uuid`
- `typed_row_get_date`
- `typed_row_get_time`
- `typed_row_get_timestamp`
- `typed_row_get_timestamptz`

Additional scalar getters:

- `typed_row_get_timetz`
- `typed_row_get_interval`
- `typed_row_get_inet`
- `typed_row_get_cidr`
- `typed_row_get_macaddr`
- `typed_row_get_bit`
- `typed_row_get_varbit`
- `typed_row_get_xml`
- `typed_row_get_money`
- `typed_row_get_tsvector`
- `typed_row_get_tsquery`

## Range and Multirange Getters

Range:

- `typed_row_get_int4_range`
- `typed_row_get_int8_range`
- `typed_row_get_num_range`
- `typed_row_get_ts_range`
- `typed_row_get_tstz_range`
- `typed_row_get_date_range`

Multirange:

- `typed_row_get_int4_multirange`
- `typed_row_get_int8_multirange`
- `typed_row_get_num_multirange`
- `typed_row_get_ts_multirange`
- `typed_row_get_tstz_multirange`
- `typed_row_get_date_multirange`

## Geometric Getters

- `typed_row_get_point`
- `typed_row_get_line`
- `typed_row_get_lseg`
- `typed_row_get_box`
- `typed_row_get_path`
- `typed_row_get_polygon`
- `typed_row_get_circle`

## Array Getters

- `typed_row_get_text_array`
- `typed_row_get_int_array`
- `typed_row_get_uuid_array`
- `typed_row_get_timestamp_array`
- `typed_row_get_jsonb_array`
- `typed_row_get_text_array2d`
- `typed_row_get_int_array2d`

## UDT and Extension Getters

- `typed_row_get_enum`
- `typed_row_get_domain`
- `typed_row_get_composite`
- `typed_row_get_extension`

## `PgValue` Accessors

For direct `PgValue` handling:

- Enum: `value_as_enum`, `value_as_enum_label`
- Domain: `value_as_domain`, `value_as_domain_text`
- Composite: `value_as_composite`, `value_as_composite_fields`
- Extension: `value_as_extension`, `value_as_extension_text`, `value_as_extension_codec_name`

## Runnable Example

See [`examples/typed_accessors.aic`](../examples/typed_accessors.aic) for end-to-end usage against Docker Postgres.
