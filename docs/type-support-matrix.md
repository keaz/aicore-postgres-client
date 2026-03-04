# PostgreSQL Type Support Matrix

This document records the current builtin PostgreSQL type-family coverage in `postgres-client` and is enforced by unit tests (`test_ptype_016_*`, `test_ptype_017_*`).

## Builtin Family Coverage

- Scalar families: `36`
- Array families: `5`
- Range + multirange families: `12`
- Geometric families: `7`
- Total builtin OIDs tracked: `60`

## Decode Mode Coverage

Text format (`format = 0`):
- All tracked builtin OIDs are decodable through typed dispatch.

Binary format (`format = 1`):
- Supported scalar/builtin OIDs:
  - `bool`, `bytea`, `int4`, `numeric`, `json`, `jsonb`, `uuid`, `regtype`
  - `date`, `time`, `timetz`, `timestamp`, `timestamptz`
  - `inet`, `cidr`, `macaddr`
- Supported range/multirange OIDs:
  - `int4range`, `int8range`, `numrange`, `tsrange`, `tstzrange`, `daterange`
  - `int4multirange`, `int8multirange`, `nummultirange`, `tsmultirange`, `tstzmultirange`, `datemultirange`

Binary currently falls back to text-value preservation for:
- Text-only scalars: `text`, `float8`, `money`, `xml`, `interval`, `bit`, `varbit`, `tsvector`, `tsquery`, `int2`, `int8`, `float4`, `varchar`, `bpchar`, `name`, `oid`, `regclass`, `regprocedure`, `regnamespace`, `regrole`
- Arrays: `_text`, `_int4`, `_uuid`, `_timestamp`, `_jsonb`
- Geometric: `point`, `line`, `lseg`, `box`, `path`, `polygon`, `circle`

## Regression Gate

Coverage is gated by:
- `tests/unit/core_tests.aic::test_ptype_016_oid_family_counts_remain_stable`
- `tests/unit/core_tests.aic::test_ptype_016_oid_text_binary_support_matrix_is_strict`
- `tests/unit/core_tests.aic::test_ptype_016_family_decode_matrix_for_text_vs_binary_modes`
- `tests/unit/ptype_017_tests.aic::test_ptype_017_oid_constants_and_names_are_registered`
- `tests/unit/ptype_017_tests.aic::test_ptype_017_new_oids_are_scalar_and_builtin`
- `tests/unit/ptype_017_tests.aic::test_ptype_017_text_decode_dispatch_for_new_scalar_families`
- `tests/unit/ptype_017_tests.aic::test_ptype_017_binary_support_flags_are_explicit`

Any change to supported OIDs or format behavior must update both this file and those tests.
