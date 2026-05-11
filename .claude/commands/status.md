---
description: Print the devin-claude harness health (memory, planning, search, commands).
---

Run `./scripts/verify.sh` and summarise the result for the user. Cover:

1. **claude-mem** — is the hook installed? Is the worker running? Quote the
   last few lines of `claude-mem` log if relevant.
2. **planning-with-files** — does `.claude/skills/planning-with-files/SKILL.md`
   exist? Is there an active plan (`task_plan.md` in the current dir)?
3. **serena** — is the `serena` command on PATH? Is `.mcp.json` registered
   for this project?
4. **Slash commands** — list the commands available under `.claude/commands/`.
5. **Git** — current branch, dirty state.

Finish with a short "next-step" suggestion (e.g. "memory hook missing — run
`./start.sh`").
