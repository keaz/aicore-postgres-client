# Multi-Worker Ownership + Handoff Pattern

This document defines how parallel workers implement production-readiness issues without stepping on each other.

## Core Rules

1. Single-owner file responsibility per issue wave.
2. No worker edits another worker's owned files in the same wave.
3. Every handoff must include:
   - code changes
   - tests (unit/integration as applicable)
   - docs/example updates when behavior is user-facing
   - exact commands run and results
4. Issues remain open until full `AGENTS.md` Definition of Done is met.

## Wave W1 (Current)

### Worker W1 - `PTYPE-022` unsupported-type classification
- Owns:
  - `src/pg/types.aic`
  - `tests/unit/core_tests.aic` (only `PTYPE-022` cases)
  - `docs/type-support-matrix.md`
- Scope:
  - Add explicit typed decode support classification API:
    - native builtin decode
    - extension-registry decode
    - text fallback / unsupported
  - Add strict-mode decision helper(s) callers can enforce.

### Worker W2 - `POBS-002` retry/error classification
- Owns:
  - `src/pg/errors.aic`
  - `tests/unit/pobs_001_tests.aic` (or split `pobs_002_tests.aic`)
  - `docs/error-diagnostics.md`
- Scope:
  - Add SQLSTATE-class-aware retry classification helpers.
  - Preserve existing `is_retryable` behavior for transport timeout compatibility.

### Worker W3 - `PCTRL-001` cancel semantics completion
- Owns:
  - `src/pg/client.aic` (cancel path only)
  - `tests/integration/pctrl_001_live_tests.aic`
  - `docs/cancel-request.md`
- Scope:
  - Complete strict long-running query cancel verification behavior.
  - Add deterministic assertions for cancellation outcome semantics.

## Handoff Format (Required per worker)

Each worker hands off with:

1. Summary of exact behavior implemented.
2. File list touched.
3. Tests added/updated.
4. Commands run + pass/fail output summary.
5. Any remaining limitations (if any remain, issue stays open).

## Merge Order for W1

1. `PTYPE-022` (W1)
2. `POBS-002` (W2)
3. `PCTRL-001` (W3)

After each merge:
- run targeted tests for touched scope
- run `aic test tests/unit`
- run integration subset for changed feature

At wave completion:
- run full checks (`make ci` + integration suite)
- update issue statuses with evidence
