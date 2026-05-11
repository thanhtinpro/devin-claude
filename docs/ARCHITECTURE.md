# Architecture

`devin-claude` turns Claude Code (Opus 4.7) into a Devin-like agent by filling
the four gaps where Claude Code falls short of Devin. Each gap maps to one
small upstream component. None of the four are rewritten — we pin them and
wire them together.

## The four gaps

| Gap | Claude Code default | Devin baseline | This repo's solution |
|-----|---------------------|----------------|----------------------|
| Cross-session memory | Empty CLAUDE.md only | Devin Wiki / Knowledge | `claude-mem` user-global hooks |
| Long-horizon fidelity | Drifts past 200k tokens | Internal state machine | `planning-with-files` SKILL (`task_plan.md` + `progress.md` + `findings.md`) |
| Deterministic loop | One free-form agent loop | Hard-coded `plan → impl → verify → review → PR` | `.claude/commands/{feature,bugfix,refactor}.md` |
| Semantic codebase search | grep + read | Devin Search | `serena` MCP server |

## Component map

```
User
  │
  ▼
Claude Code (Opus 4.7) ──── reads ─── CLAUDE.md  (project rules)
  │                                   AGENTS.md  (mirror for other harnesses)
  │
  ├── slash commands  ◄── .claude/commands/feature.md, bugfix.md, refactor.md, status.md
  │
  ├── skills          ◄── .claude/skills/planning-with-files/
  │                       └── hooks: SessionStart, UserPromptSubmit,
  │                                  PreToolUse, PostToolUse, Stop
  │
  ├── MCP servers     ◄── .mcp.json
  │                       └── serena → semantic search/edit tools
  │
  └── user-global hooks ◄── ~/.claude/  (installed by claude-mem)
                          └── memory capture/inject across sessions
```

## Why these four and not more

- **`claude-mem`** fills the single biggest gap (cross-session memory). It is
  installed user-globally so every project benefits, not just this repo.

- **`planning-with-files`** is the smallest workable answer to drift on
  long-horizon tasks. The plan lives on disk, so even after `/clear` the
  agent picks up exactly where it left off.

- **Slash commands** encode Archon's "YAML workflow" idea (plan → impl →
  verify → review → PR) in the medium Claude Code already understands.
  We avoid pulling in Archon's docker/web stack since this repo targets
  the solo-research stage.

- **`serena`** is the only general-purpose semantic code search that runs
  out of the box via MCP across language ecosystems.

Anything else (multi-agent swarm, cloud VM, mobile UI, Kanban board,
sprint pipeline, cost router) is intentionally **out of scope** until the
core four are proven on real tasks.

## File layout

```
.
├── start.sh                              one-shot bootstrap
├── CLAUDE.md                             rules for Claude Code
├── AGENTS.md                             same rules, other harness compat
├── README.md                             end-user setup
├── LICENSE                               MIT + third-party notices
├── .gitignore
├── .mcp.json                             registers serena MCP
├── .claude/
│   ├── settings.json                     Claude Code permissions
│   ├── commands/
│   │   ├── feature.md                    /feature workflow
│   │   ├── bugfix.md                     /bugfix workflow
│   │   ├── refactor.md                   /refactor workflow
│   │   └── status.md                     /status health summary
│   └── skills/
│       └── planning-with-files/          vendored, MIT, Othman Adi
│           ├── SKILL.md
│           ├── ATTRIBUTION.md
│           ├── scripts/                  bash + python (no .ps1)
│           └── templates/                task_plan, progress, findings
├── scripts/
│   ├── install-deps.sh                   uv, bun, serena, claude-mem
│   ├── verify.sh                         green/yellow/red status
│   └── update-skills.sh                  refresh planning-with-files
└── docs/
    ├── ARCHITECTURE.md                   this file
    └── USAGE.md                          cheatsheet
```

## What is intentionally left out

- **Cloud / sandbox VM** — for early research, run on your laptop. Use `git
  worktree` (built-in) for isolation if you really need parallel branches.
- **Multi-agent parallel** — premature for solo research. Add `wshobson/agents`
  or `ruvnet/ruflo` later if needed.
- **Mobile UI / dashboard** — add `slopus/happy` later if useful.
- **Cost routing** — Opus 4.7 is the assumption; revisit only if pricing pain
  arises.
- **Sprint autonomy (`bmad-autonomous-development`)** — opt in only when you
  have a real sprint backlog.

## Refreshing upstream

- `planning-with-files`: `./scripts/update-skills.sh`
- `claude-mem`: `npx claude-mem@latest install` (re-runs the installer)
- `serena`: `uv tool upgrade serena-agent`

All four are pinned by *latest at install time*, not by SHA. If you need
reproducibility for a research run, snapshot the versions from
`./scripts/verify.sh` output.
