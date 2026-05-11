---
description: Reproduce, fix, and regression-test a bug using a tight verify-first loop.
---

You are running the **/bugfix** workflow. The defining property of this
workflow is that **the failing test comes before the fix**.

## Phase 1 — Reproduce

1. Read the bug report carefully. Restate it in one sentence.
2. Use `serena` (`find_symbol`, `find_referencing_symbols`) to locate the
   code path involved.
3. Try to reproduce locally. If you cannot reproduce without more info,
   ask the user **one** consolidated question.

## Phase 2 — Failing test (mandatory before fix)

1. Write or modify a test that **fails** because of this bug.
2. Run the test suite and confirm the new test is red.
3. Do **not** start fixing until you have a red test. If the project has no
   test framework, document the manual reproduction steps in
   `findings.md` and note explicitly that no automated regression test
   exists.

## Phase 3 — Plan

Use `planning-with-files` skill to create `task_plan.md` capturing:
- Root cause hypothesis
- Fix approach (smallest viable change)
- Why the fix won't break related code paths
- Files / symbols expected to change

## Phase 4 — Fix

1. Implement the minimum change to make the failing test pass.
2. Resist unrelated refactors. If you spot one, jot it under "Future work"
   in `findings.md` and move on.

## Phase 5 — Verify

1. The new regression test passes.
2. **All** existing tests still pass (`npm test` / `pytest` / etc.).
3. Lint + typecheck clean.
4. If the bug had a manual reproduction, repeat it and confirm it no longer
   reproduces.

## Phase 6 — Handoff

PR description must include:
- The original bug symptom
- Root cause (1–2 sentences)
- The regression test that now exists
- Any side-effects worth knowing

---

## User input

$ARGUMENTS

If no input was given, ask the user once for the bug report (symptom +
reproduction steps + expected behaviour) before starting Phase 1.
