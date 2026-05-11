# Agent Instructions

See `CLAUDE.md` for the canonical instructions. This file mirrors it so other
agent harnesses (Codex CLI, OpenCode, Gemini CLI, Cursor) that read
`AGENTS.md` get the same guidance.

The four-component stack works across these harnesses to varying degrees:
- `claude-mem` supports Claude Code, Codex, Gemini CLI, OpenCode, Hermes,
  Copilot, OpenClaw.
- `planning-with-files` is a Claude Code skill; equivalent skills exist for
  Codex / Cursor in the upstream repo.
- `serena` is MCP — any MCP-capable client can use it.
- Slash commands under `.claude/commands/` are Claude Code-specific; other
  harnesses can read the markdown body as a prompt template.

For full operating rules, see [CLAUDE.md](./CLAUDE.md).
