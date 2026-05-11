#!/usr/bin/env bash
# start.sh — one-shot bootstrap for devin-claude.
#
# Run this once after cloning the repo. It is idempotent — rerunning re-checks
# everything and only installs what is missing.
#
#   git clone https://github.com/thanhtinpro/devin-claude
#   cd devin-claude
#   ./start.sh
#   claude

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
log()  { printf '\033[1;34m[devin-claude]\033[0m %s\n' "$*"; }

bold ""
bold "================================================================"
bold "  devin-claude — bootstrapping Devin-like harness for Claude Code"
bold "================================================================"
bold ""

log "Step 1: install runtime dependencies (uv, bun, serena, claude-mem)"
bash "$ROOT/scripts/install-deps.sh"

log "Step 2: ensure skill scripts are executable"
chmod +x "$ROOT/.claude/skills/planning-with-files/scripts/"*.sh

log "Step 3: verify harness health"
if bash "$ROOT/scripts/verify.sh"; then
  STATUS_RC=0
else
  STATUS_RC=$?
fi

bold ""
if [ "$STATUS_RC" -eq 0 ]; then
  bold "Setup complete."
  echo
  echo "Next steps:"
  echo "  1. Restart any open Claude Code session so the hooks load."
  echo "  2. cd into the project you want to work on (this repo or another)."
  echo "  3. Run: claude"
  echo "  4. Try a workflow: /feature, /bugfix, /refactor, /status"
else
  bold "Setup finished with warnings — see the [WARN]/[FAIL] lines above."
  echo "Rerun ./start.sh after addressing them, or open docs/USAGE.md."
fi
bold ""
exit "$STATUS_RC"
