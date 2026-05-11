# Usage

After `./start.sh` succeeds, you have a Devin-like Claude Code experience
in any project. This page is a cheatsheet.

## First run

```bash
git clone https://github.com/thanhtinpro/devin-claude
cd devin-claude
./start.sh        # installs uv, bun, serena, claude-mem
claude            # opens Claude Code in this repo
```

In Claude Code:

```
/status           # confirm all four pillars are green
```

If `/status` shows red, run `./scripts/verify.sh` directly for full output.

## Daily workflows

### Build a feature

```
/feature add JWT-based auth to the API, keep session backward compat
```

Claude will:
1. Map the affected modules with `serena`.
2. Create `task_plan.md` via `planning-with-files`.
3. Implement phase by phase, updating `progress.md`.
4. Run tests + lint + typecheck.
5. Self-review against the plan.
6. Open a PR.

### Fix a bug

```
/bugfix Login returns 500 when password contains emoji. Repro: ...
```

Claude will write the **failing test first**, then fix, then verify.

### Refactor

```
/refactor split UserService into AuthService + ProfileService, no behaviour change
```

Tests must stay green at every commit; behaviour change forces escalation
to `/feature`.

### Just talk

You can also use Claude Code normally. The harness still helps:

- `claude-mem` injects context from past sessions automatically.
- If you mention a task that will take 5+ steps, the `planning-with-files`
  skill kicks in.
- `serena` tools are always available to the agent.

## Working in another project

`claude-mem` is installed user-globally, so its memory hooks apply
everywhere. To get the **planning + slash commands + serena MCP** in another
project, copy these into the target project:

```bash
# from your other project's root:
cp -r /path/to/devin-claude/.claude .
cp /path/to/devin-claude/.mcp.json .
cp /path/to/devin-claude/CLAUDE.md ./CLAUDE.md   # or merge with existing
cp /path/to/devin-claude/AGENTS.md ./AGENTS.md
```

A future version may ship a `dc init` script for this; for now it is one
manual copy.

## Common operations

| Task | Command |
|------|---------|
| Health check | `./scripts/verify.sh` or `/status` in Claude |
| Refresh `planning-with-files` from upstream | `./scripts/update-skills.sh` |
| Refresh `claude-mem` | `npx claude-mem@latest install` |
| Refresh `serena` | `uv tool upgrade serena-agent` |
| See current plan | `cat task_plan.md` |
| See work log | `cat progress.md` |
| See research findings | `cat findings.md` |
| Resume after `/clear` | just keep talking — SKILL re-injects the plan |

## Privacy

`claude-mem` stores compressed session summaries on your machine (SQLite +
Chroma in `~/.claude/`). To exclude sensitive content from storage, wrap it
with `<private>...</private>` in your messages. To wipe stored memory:

```bash
rm -rf ~/.claude/plugins/*claude-mem*
npx claude-mem@latest install   # reinstall a clean state
```

## Troubleshooting

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| `/status` says `serena not on PATH` | `~/.local/bin` not in PATH | add `export PATH="$HOME/.local/bin:$PATH"` to your shell rc, rerun `./start.sh` |
| `claude-mem` artefacts not found | Node.js too old | install Node.js ≥ 18 |
| Plan auto-injection feels noisy | skill is doing its job | use `<private>` tags or delete `task_plan.md` when done |
| Slash command not found | new shell hasn't reloaded Claude Code | restart `claude` |
| serena fails to start | language server missing for your language | see [Serena language support](https://oraios.github.io/serena/01-about/020_programming-languages.html) |
