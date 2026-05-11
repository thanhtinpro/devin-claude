# Devin-Claude — Project Instructions for Claude Code

This repo is a **template** turning Claude Code into a Devin-like agent for any
project. It pre-wires four core capabilities:

1. **Persistent memory** across sessions (`claude-mem` — user-global install)
2. **Plan persistence** on disk (`planning-with-files` skill — vendored in
   `.claude/skills/`)
3. **Deterministic workflow** via slash commands (`/feature`, `/bugfix`,
   `/refactor`, `/status` in `.claude/commands/`)
4. **Codebase semantic search** (`serena` MCP — registered in `.mcp.json`)

> Read `docs/ARCHITECTURE.md` and `docs/USAGE.md` for a deeper map.
> Read `README.md` for end-user setup.

---

## Operating Rules

### When a user asks for non-trivial work (5+ tool calls expected)

1. **Always run a workflow command** rather than going freeform. Use
   `/feature`, `/bugfix`, or `/refactor`. If none fit, default to `/feature`.
2. Each workflow command enforces the same phased loop:
   `discover → plan → implement → verify → review → handoff`.
3. Do **not** skip the **verify** phase. If you cannot run tests, lint, or
   typecheck, state explicitly that you skipped them and why.

### Plan persistence (`planning-with-files`)

- Whenever a task needs 5+ tool calls, create `task_plan.md`, `progress.md`,
  `findings.md` in the **task working directory** (not repo root unless that
  is the working dir).
- After every Edit/Write, append to `progress.md` (the skill's PostToolUse
  hook reminds you).
- On session resume (after `/clear` or a new session), the skill auto-injects
  the plan via SessionStart hook. Trust it.

### Memory (`claude-mem`)

- `claude-mem` runs as user-global hooks (installed by `./start.sh`). You do
  not need to invoke it manually. Past-session context is injected
  automatically at SessionStart.
- If a decision matters for future sessions ("we chose lib X because Y",
  "this file is auto-generated, never edit"), state it explicitly in a final
  summary. `claude-mem` compresses and stores it.
- Sensitive data: wrap with `<private>...</private>` tags so `claude-mem` excludes
  it from storage.

### Semantic search (`serena` MCP)

- Prefer `serena` tools (`find_symbol`, `find_referencing_symbols`,
  `get_symbols_overview`, etc.) over `grep` for code navigation.
- For text-only files (markdown, JSON, configs) use `Grep` / `Glob` as normal.
- Serena auto-starts when Claude Code launches in this repo (via `.mcp.json`).

### Git hygiene

- Never push to `main` directly. Always use a feature branch named
  `devin/<unix-timestamp>-<short-slug>`.
- Never `git push --force` on shared branches. `--force-with-lease` is OK on
  your own feature branch after a rebase.
- Never commit `.env`, secrets, `task_plan.md`, `findings.md`, or
  `progress.md` (already in `.gitignore`).

### Verification gate

Before reporting a task as "done", run **whichever apply**:
- Tests: `npm test` / `bun test` / `pytest` / `cargo test` / `go test`
- Lint: `npm run lint` / `ruff` / `cargo clippy`
- Typecheck: `npm run typecheck` / `tsc --noEmit` / `mypy` / `cargo check`

If a check fails, fix it before handoff. If none exist in this project,
document that in the PR description.

---

## Don't do

- Don't install new global tooling in `start.sh` without bumping
  `scripts/install-deps.sh` together. They must stay in sync.
- Don't modify files under `.claude/skills/planning-with-files/` — that is a
  vendored upstream. Refresh via `scripts/update-skills.sh` instead.
- Don't add per-language opinionated tooling here. This repo is the harness;
  language-specific config belongs in the consuming project.
- Don't add new MCP servers without updating `docs/ARCHITECTURE.md`.

---

## Quick reference

| Want to … | Use |
|----------|-----|
| Build a feature | `/feature` slash command |
| Fix a bug | `/bugfix` slash command |
| Refactor code | `/refactor` slash command |
| Check setup health | `./scripts/verify.sh` or `/status` |
| Search code semantically | `serena` tools (auto-available) |
| Recall past sessions | Ask normally — `claude-mem` injects context |
| Resume an interrupted task | Just talk — `planning-with-files` restores it |
