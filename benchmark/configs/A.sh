#!/usr/bin/env bash
# Config A — Raw Claude Code.
#
# Hypothesis: minimal scaffolding (Claude Code's own philosophy) is enough.
# This is the *control* in the experiment.
#
# What we do:
#   - Drop NO files into the workspace (no CLAUDE.md, no .claude/, no .mcp.json).
#   - Launch claude with --bare so it also skips:
#       hooks, plugin sync, attribution, auto-memory, CLAUDE.md auto-discovery,
#       background prefetches, keychain reads.
#     This bypasses any user-global claude-mem hooks too — pure raw Claude Code.
#
# Effective scaffolding: ZERO.

config_name() { echo "A"; }
config_description() { echo "Raw Claude Code (--bare, no CLAUDE.md, no MCP, no skill)"; }

prepare_workspace() {
  local run_dir="$1"
  # Intentionally empty — we want absolutely nothing under run_dir besides the
  # cloned sympy worktree.
  :
}

claude_flags() {
  # --bare skips hooks + CLAUDE.md auto-discovery + auto-memory + keychain.
  echo "--bare"
}
