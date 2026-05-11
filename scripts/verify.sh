#!/usr/bin/env bash
# verify.sh — health check for the devin-claude harness.
#
# Prints a green/yellow/red status for each of the four core components.
# Exit code: 0 if everything is green, 1 if anything is red.

set -u

GREEN='\033[1;32m'
YELL='\033[1;33m'
RED='\033[1;31m'
DIM='\033[2m'
OFF='\033[0m'

PASS=0
WARN=0
FAIL=0

ok()   { printf "  ${GREEN}OK${OFF}   %s\n" "$*"; PASS=$((PASS+1)); }
warn() { printf "  ${YELL}WARN${OFF} %s\n" "$*"; WARN=$((WARN+1)); }
fail() { printf "  ${RED}FAIL${OFF} %s\n" "$*"; FAIL=$((FAIL+1)); }
hdr()  { printf "\n${DIM}---${OFF} %s\n" "$*"; }

have() { command -v "$1" >/dev/null 2>&1; }

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

hdr "1. claude-mem (persistent memory)"
if have npx; then
  ok "npx available"
else
  fail "npx missing — install Node.js >= 18"
fi
if [ -d "$HOME/.claude" ]; then
  if find "$HOME/.claude" -maxdepth 4 -type f \( -name 'claude-mem*' -o -path '*claude-mem*' \) 2>/dev/null | grep -q .; then
    ok "claude-mem artefacts found in ~/.claude"
  else
    warn "no claude-mem artefacts in ~/.claude — run ./start.sh"
  fi
else
  warn "~/.claude does not exist yet — run ./start.sh"
fi

hdr "2. planning-with-files (plan persistence)"
SKILL="$ROOT/.claude/skills/planning-with-files/SKILL.md"
if [ -f "$SKILL" ]; then
  ok "vendored SKILL.md present"
else
  fail "SKILL.md missing at $SKILL — run scripts/update-skills.sh"
fi
if [ -x "$ROOT/.claude/skills/planning-with-files/scripts/init-session.sh" ]; then
  ok "skill scripts are executable"
else
  warn "skill scripts not executable — running chmod +x"
  chmod +x "$ROOT/.claude/skills/planning-with-files/scripts/"*.sh 2>/dev/null || true
fi
if [ -f "$PWD/task_plan.md" ]; then
  ok "active plan: $PWD/task_plan.md"
else
  warn "no active plan in $PWD (this is normal between tasks)"
fi

hdr "3. serena (semantic codebase search)"
if have serena; then
  ok "serena on PATH ($(serena --version 2>/dev/null | head -1 || echo version-unknown))"
else
  fail "serena not on PATH — run ./start.sh, then ensure ~/.local/bin is in PATH"
fi
if [ -f "$ROOT/.mcp.json" ] && grep -q '"serena"' "$ROOT/.mcp.json"; then
  ok ".mcp.json registers serena for this project"
else
  fail ".mcp.json missing or does not register serena"
fi

hdr "4. Slash commands (deterministic workflows)"
for cmd in feature bugfix refactor status; do
  if [ -f "$ROOT/.claude/commands/$cmd.md" ]; then
    ok "/$cmd available"
  else
    fail "/$cmd missing"
  fi
done

hdr "Toolchain"
for tool in uv bun node git; do
  if have "$tool"; then
    ok "$tool on PATH"
  else
    warn "$tool missing"
  fi
done

hdr "Git"
if [ -d "$ROOT/.git" ]; then
  branch=$(git -C "$ROOT" branch --show-current 2>/dev/null || echo unknown)
  dirty=$(git -C "$ROOT" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  ok "branch=$branch dirty_files=$dirty"
else
  warn "$ROOT is not a git repo"
fi

echo
printf "Summary: ${GREEN}%d pass${OFF}, ${YELL}%d warn${OFF}, ${RED}%d fail${OFF}\n" "$PASS" "$WARN" "$FAIL"
[ "$FAIL" -eq 0 ]
