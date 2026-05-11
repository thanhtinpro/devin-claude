---
description: Refactor code with no behavioural change. Tests must stay green at every step.
---

You are running the **/refactor** workflow. The invariant is:
**behaviour must not change**. If you cannot prove that with tests, the
refactor must add the missing tests **first**.

## Phase 1 — Map the blast radius

1. Use `serena` (`find_symbol`, `find_referencing_symbols`,
   `get_symbols_overview`) to enumerate every call site / consumer of the
   code being refactored.
2. List internal vs public API boundaries. Public-API changes are not
   allowed in a `/refactor` — escalate to `/feature` if needed.

## Phase 2 — Coverage check

1. Run the test suite. Note current pass/fail count.
2. For every symbol you plan to change, confirm at least one test exercises
   the relevant behaviour. If not, **add tests first** (these go in their
   own commit before refactoring).

## Phase 3 — Plan

Use `planning-with-files` to create `task_plan.md` listing:
- Target shape (new structure / signature / name)
- Strict step-by-step migration (one symbol at a time, ideally)
- Rollback strategy if mid-refactor reveals a behaviour assumption

## Phase 4 — Refactor in small steps

1. Each step ends with **all tests green**. If a step turns tests red, that
   step is the wrong granularity — split it.
2. Use git commits per step so a rollback is a single revert.
3. Do not rename + change behaviour in the same commit.

## Phase 5 — Verify (continuous)

After each step:
- Tests green
- Lint / typecheck green
- No new TODOs

After the final step:
- Full test suite green
- Build succeeds (`npm run build` / `cargo build` / etc.)
- Quick semantic spot-check via `serena find_referencing_symbols` to confirm
  no missed call sites.

## Phase 6 — Handoff

PR description must include:
- Before / after sketch of the structure
- Explicit "no behavioural change intended" statement
- Test pass count before vs after (should match exactly)

---

## User input

$ARGUMENTS

If no input was given, ask the user once for the scope and target shape of
the refactor before starting Phase 1.
