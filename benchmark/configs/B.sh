#!/usr/bin/env bash
# Config B — devin-claude-lite.
#
# Hypothesis: filling the *infrastructure* gaps (memory + semantic search) is
# enough; *decision scaffolding* (slash commands, rigid phase gates) is
# unnecessary or counter-productive given a strong base model.
#
# What we drop in:
#   - .mcp.json registering the `serena` MCP server for the workspace.
#   - A minimal CLAUDE.md (~5 lines) hinting "use serena for code nav".
# What we deliberately omit:
#   - .claude/commands/*.md   (no /feature, /bugfix, /refactor)
#   - .claude/skills/planning-with-files/  (no SKILL.md forcing plans)
#   - .claude/settings.json   (no permission allowlist scaffolding)
#
# Effective scaffolding: infrastructure only.
#
# claude-mem hooks are *user-global*; whether they fire depends on the host
# machine. For a single-shot benchmark they inject no past context, so their
# presence is equivalent to absence here.

config_name() { echo "B"; }
config_description() { echo "Lite: serena MCP + minimal CLAUDE.md, no commands/skills"; }

prepare_workspace() {
  local run_dir="$1"
  cat > "$run_dir/CLAUDE.md" <<EOF
# Project notes

- This is a clone of sympy. Keep changes minimal and focused on the reported issue.
- Use the \`serena\` MCP tools (\`find_symbol\`, \`find_referencing_symbols\`,
  \`get_symbols_overview\`) for code navigation when available; they are faster
  and more accurate than grepping.
- Run tests with the project Python: \`\${BENCHMARK_VENV_PYTHON:-python} -m pytest <path>::<testname>\`.
EOF

  cat > "$run_dir/.mcp.json" <<EOF
{
  "mcpServers": {
    "serena": {
      "command": "serena",
      "args": ["start-mcp-server", "--context", "ide-assistant", "--project", "$run_dir"]
    }
  }
}
EOF
}

claude_flags() {
  # Normal mode — Claude Code picks up CLAUDE.md + .mcp.json automatically.
  echo ""
}
