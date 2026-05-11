# devin-claude

> A pre-wired template that turns **Claude Code (Opus 4.7)** into a Devin-like
> agent in any project. Clone, run `./start.sh`, then `claude`.

```bash
git clone https://github.com/thanhtinpro/devin-claude
cd devin-claude
./start.sh
claude
```

That's the whole setup. No additional config, no manual MCP wiring, no skill
copying. `start.sh` is idempotent — rerun it any time to re-verify the stack.

## What you get

Claude Code is already a strong agent; this repo only fills the **four gaps**
where it falls short of Devin:

1. **Persistent memory across sessions** — via [`claude-mem`](https://github.com/thedotmack/claude-mem)
   (user-global hooks; benefits every project).
2. **Long-horizon plan persistence** — via the vendored
   [`planning-with-files`](https://github.com/OthmanAdi/planning-with-files)
   skill. Plans live on disk as `task_plan.md` + `progress.md` + `findings.md`
   so the agent never drifts after `/clear` or a long context.
3. **Deterministic workflow loop** — four slash commands (`/feature`,
   `/bugfix`, `/refactor`, `/status`) that enforce the
   `discover → plan → implement → verify → review → handoff` cycle.
4. **Semantic codebase search** — [`serena`](https://github.com/oraios/serena)
   MCP server, auto-registered for the project via `.mcp.json`.

Everything else (cloud VM, multi-agent swarm, mobile UI, sprint pipeline,
Kanban board, cost routing) is **intentionally out of scope**. See
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the reasoning.

## Requirements

- Linux or macOS (Windows via WSL works)
- `curl`, `bash`, `git`
- Node.js ≥ 18 (for `npx`)
- Internet access on first run (to install `uv`, `bun`, `serena`, `claude-mem`)
- Claude Code CLI authenticated (see [Anthropic docs](https://docs.claude.com/en/docs/claude-code/overview))

`start.sh` installs `uv` and `bun` itself if missing.

## Usage

After `./start.sh`, inside Claude Code:

```
/status                           # health check
/feature add JWT auth, keep session compat
/bugfix login 500 on emoji password
/refactor split UserService, no behavior change
```

See [docs/USAGE.md](docs/USAGE.md) for the full cheatsheet, including how to
copy this harness into **any other project**.

## Repo layout

```
.
├── start.sh                  one-shot bootstrap
├── CLAUDE.md                 rules for Claude Code
├── AGENTS.md                 same rules for Codex/OpenCode/Gemini-CLI
├── .mcp.json                 registers serena MCP for this project
├── .claude/
│   ├── settings.json         tool permissions
│   ├── commands/             slash commands (feature/bugfix/refactor/status)
│   └── skills/
│       └── planning-with-files/   vendored, MIT (Othman Adi)
├── scripts/
│   ├── install-deps.sh       uv + bun + serena + claude-mem installer
│   ├── verify.sh             green/yellow/red status of all four pillars
│   └── update-skills.sh      refresh vendored upstream skills
└── docs/
    ├── ARCHITECTURE.md
    └── USAGE.md
```

## How this compares to Devin

| Capability | Devin Cloud | devin-claude |
|------------|:-----------:|:------------:|
| Interactive planning | native | `/feature`, `/bugfix`, `/refactor` |
| Auto-execute | native | Claude Code YOLO + Auto Mode |
| Persistent memory | Devin Wiki | `claude-mem` |
| Plan persistence | internal state machine | `planning-with-files` skill |
| Codebase search | Devin Search | `serena` MCP |
| Cloud VM | yes | **no** (local + `git worktree`) |
| Multi-agent parallel | yes | **no** (single agent) |
| Mobile control | yes | **no** |
| Sprint autonomy | yes | **no** |
| Monthly cost | ~$500 | $20–200 Claude Code |
| Setup time | 5 min | ~5 min `./start.sh` |

`devin-claude` deliberately targets **solo research / single-agent** use.
For higher-end setups (multi-agent swarm, sprint pipeline, mobile control),
layer in `ruvnet/ruflo`, `bmad-autonomous-development`, or `slopus/happy`
on top later.

## Credits

- [`thedotmack/claude-mem`](https://github.com/thedotmack/claude-mem) — Apache-2.0
- [`OthmanAdi/planning-with-files`](https://github.com/OthmanAdi/planning-with-files) — MIT (vendored, see [ATTRIBUTION](.claude/skills/planning-with-files/ATTRIBUTION.md))
- [`oraios/serena`](https://github.com/oraios/serena) — MIT
- [Anthropic Claude Code](https://github.com/anthropics/claude-code)

## License

MIT. See [LICENSE](LICENSE).
