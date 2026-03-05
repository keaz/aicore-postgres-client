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

## Decode Origin + Strict Policy APIs

Typed results now expose explicit decode origin classification:
- `NativeBuiltin`: decoded by builtin typed codecs (including builtin text families)
- `ExtensionCodec`: decoded via registered extension codec dispatch
- `FallbackTextUnsupported`: preserved as text fallback due unsupported or undecodable payload

Policy helper APIs:
- `typed_result_decode_origin_at` / `typed_row_decode_origin_at`
- `typed_result_is_fallback_value_at` / `typed_row_is_fallback_value_at`
- `typed_result_has_fallback_values` / `typed_row_has_fallback_values`
- `typed_result_is_strict_safe` / `typed_row_is_strict_safe`

Backwards compatibility is preserved: existing typed decode behavior and all typed getters remain unchanged.

## Outbound UDT Param Identity (PTYPE-021)

Typed prepare inference for user-defined enum/domain/composite params now supports explicit outbound type identity:
- New constructors:
  - `param_enum_typed(label, type_oid, type_name)`
  - `param_domain_typed(text, type_oid, type_name, domain_base_oid)`
  - `param_composite_typed(fields, type_oid, type_name)`
- These carry stable type identity into `prepare_with_params` / `prepare_with_param_hints` OID inference, so common polymorphic SQL paths no longer require inline casts or manual hint vectors.
- Existing API remains backward compatible:
  - `ParamEnum`, `ParamDomain`, `ParamComposite` still work exactly as before.
  - Legacy variants continue to infer unresolved OID (`0`) when no explicit hint is provided.
- Non-positive identity OIDs (`<= 0`) are normalized to unresolved (`0`) at inference time.
- Live regression coverage focuses on deterministic prepare behavior:
  - Legacy unresolved polymorphic prepare failure.
  - Typed prepare success without manual casts/hint vectors.

## Regression Gate

Coverage is gated by:
- `tests/unit/core_tests.aic::test_ptype_016_oid_family_counts_remain_stable`
- `tests/unit/core_tests.aic::test_ptype_016_oid_text_binary_support_matrix_is_strict`
- `tests/unit/core_tests.aic::test_ptype_016_family_decode_matrix_for_text_vs_binary_modes`
- `tests/unit/ptype_017_tests.aic::test_ptype_017_oid_constants_and_names_are_registered`
- `tests/unit/ptype_017_tests.aic::test_ptype_017_new_oids_are_scalar_and_builtin`
- `tests/unit/ptype_017_tests.aic::test_ptype_017_text_decode_dispatch_for_new_scalar_families`
- `tests/unit/ptype_017_tests.aic::test_ptype_017_binary_support_flags_are_explicit`
- `tests/unit/core_tests.aic::test_ptype_022_decode_origin_classifies_builtin_extension_and_fallback`
- `tests/unit/core_tests.aic::test_ptype_022_strict_policy_detects_and_blocks_fallback_values`
- `tests/unit/core_tests.aic::test_ptype_022_strict_policy_success_and_failure_paths`
- `tests/unit/core_tests.aic::test_ptype_021_udt_param_type_identity_infers_prepare_oids_without_manual_hints`
- `tests/unit/core_tests.aic::test_ptype_021_udt_param_type_identity_null_and_invalid_fallback_paths`
- `tests/integration/ptype_021_live_tests.aic::test_live_ptype_021_udt_param_identity_stabilizes_prepare_without_casts_or_hints`

Any change to supported OIDs or format behavior must update both this file and those tests.
