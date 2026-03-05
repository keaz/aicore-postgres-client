# Testing Notes

## Deterministic Property + Corpus Tests

`tests/unit/pqa_002_tests.aic` adds deterministic robustness coverage for codec/frame boundaries without runtime randomness:

- frame encoder properties (`encode_typed_message`) across fixed tag/length corpora
- parse round-trip invariants for row description, data row, parameter description, and copy response payloads
- malformed payload corpus checks (truncation, invalid format/count, count/payload mismatch)

All cases are bounded and deterministic to keep CI runtime practical.

## Run Targeted Suite

```bash
aic test tests/unit --filter pqa_002
```

## Performance Harness (`PQA-003`)

Load/performance coverage is provided via:

- `tests/perf/pqa_003_*.sql` workload files
- `scripts/perf/run-pqa-003.sh`
- `scripts/perf/verify-pqa-003.sh`

Detailed usage, budgets, and artifact format:

- `docs/performance-harness.md`
