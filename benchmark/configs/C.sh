#!/usr/bin/env bash
# Config C — devin-claude-full (the harness shipped on `main`).
#
# Hypothesis: heavy scaffolding (vendored planning skill + slash-command
# workflow + memory + search) yields higher pass rate / quality than the
# raw or lite configurations.
#
# What we drop in (verbatim from the repo root):
#   - .claude/  (settings.json, commands/, skills/planning-with-files/)
#   - .mcp.json with `serena` registered for the workspace
#   - CLAUDE.md  (full project rules)
#   - AGENTS.md  (mirror for non-Claude harnesses)
#
# Effective scaffolding: infrastructure + decision-scaffolding (full Devin-style).

config_name() { echo "C"; }
config_description() { echo "Full devin-claude harness (commands + skill + serena + CLAUDE.md)"; }

# Resolve the repo root once. This file lives in benchmark/configs/, so two parents up.
_C_REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

prepare_workspace() {
  local run_dir="$1"

  cp -r "$_C_REPO_ROOT/.claude" "$run_dir/.claude"
  cp    "$_C_REPO_ROOT/CLAUDE.md" "$run_dir/CLAUDE.md"
  cp    "$_C_REPO_ROOT/AGENTS.md" "$run_dir/AGENTS.md"

  # Rewrite the project-scoped .mcp.json so serena points at this workspace,
  # not the harness repo itself.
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

  # Append a note to CLAUDE.md telling the agent how to run sympy tests here,
  # so the comparison is fair (config B also gets this hint).
  cat >> "$run_dir/CLAUDE.md" <<EOF

---

## This benchmark run

- This workspace is a clone of sympy. Keep changes minimal and focused on the issue.
- Run tests with: \`\${BENCHMARK_VENV_PYTHON:-python} -m pytest <path>::<testname>\`.
EOF
}

claude_flags() {
  # Normal mode — Claude Code picks up CLAUDE.md + .mcp.json + skills/commands automatically.
  echo ""
}
