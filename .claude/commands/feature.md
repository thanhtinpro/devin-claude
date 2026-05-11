---
description: Build a new feature using the full devin-claude workflow (discover → plan → implement → verify → review → handoff).
---

You are running the **/feature** workflow. Follow every phase. Do not skip.

## Phase 1 — Discover

1. Use `serena` tools (`get_symbols_overview`, `find_symbol`,
   `find_referencing_symbols`) to map the part of the codebase the feature
   touches.
2. Read any existing tests / docs / configuration relevant to the feature.
3. If you need to clarify scope from the user, ask **one** consolidated
   question now; otherwise proceed.

## Phase 2 — Plan (mandatory)

1. Invoke the `planning-with-files` skill explicitly: create `task_plan.md`,
   `findings.md`, and `progress.md` in the current working directory using
   the skill's templates.
2. The plan **must** include:
   - Goal (1 sentence)
   - 3–7 phases with status (`pending` / `in_progress` / `complete`)
   - Validation strategy per phase (how you will know it works)
   - Risks / open questions
3. Show the plan to the user. Pause for approval **only** if the user did
   not pass `--yolo` style intent; otherwise proceed.

## Phase 3 — Implement

1. Work phase-by-phase. Update `task_plan.md` status as you go.
2. After **every** Edit/Write, append a 1-line entry to `progress.md`
   (the skill's PostToolUse hook will remind you).
3. Use git worktrees if the change is large enough to warrant isolation:
   `git worktree add ../$(basename $(pwd))-<slug> -b devin/<ts>-<slug>`.
4. Keep commits small and labelled by phase.

## Phase 4 — Verify (mandatory)

Run whichever apply in this project:
- Tests (`npm test`, `bun test`, `pytest`, `cargo test`, `go test`)
- Lint (`npm run lint`, `ruff`, `cargo clippy`)
- Typecheck (`tsc --noEmit`, `mypy`, `cargo check`)
- Build (`npm run build`, `cargo build --release`)

If a check fails, **stop**, debug, fix, re-run. Do not advance to Phase 5
with red tests.

## Phase 5 — Review

1. Diff the full change vs the merge base. Re-read against `task_plan.md`.
2. Look for: dead code, leftover TODOs, accidentally-committed secrets,
   missing tests for new code paths, missing error handling.
3. Fix issues found; loop back through verify if anything material changed.

## Phase 6 — Handoff

1. Create a PR with a body that references each completed phase from
   `task_plan.md`.
2. State explicitly what was tested and what wasn't.
3. Append a closing summary the user can paste into `claude-mem` so future
   sessions remember the key decisions.

---

## User input

$ARGUMENTS

If no input was given, ask the user once for the feature description and
acceptance criteria before starting Phase 1.
