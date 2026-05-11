#!/usr/bin/env bash
# update-skills.sh — refresh vendored skills from upstream.
#
# Currently vendors:
#   - planning-with-files (OthmanAdi/planning-with-files, MIT)

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/.claude/skills/planning-with-files"
UPSTREAM="https://raw.githubusercontent.com/OthmanAdi/planning-with-files/HEAD/skills/planning-with-files"

log() { printf '\033[1;34m[update-skills]\033[0m %s\n' "$*"; }

log "Refreshing planning-with-files from $UPSTREAM ..."
mkdir -p "$DEST/scripts" "$DEST/templates"

for f in SKILL.md examples.md reference.md; do
  log "  fetch $f"
  curl -fsSL "$UPSTREAM/$f" -o "$DEST/$f"
done

for f in attest-plan.sh check-complete.sh init-session.sh resolve-plan-dir.sh set-active-plan.sh session-catchup.py; do
  log "  fetch scripts/$f"
  curl -fsSL "$UPSTREAM/scripts/$f" -o "$DEST/scripts/$f"
done

for f in findings.md progress.md task_plan.md; do
  log "  fetch templates/$f"
  curl -fsSL "$UPSTREAM/templates/$f" -o "$DEST/templates/$f"
done

chmod +x "$DEST/scripts/"*.sh
log "Done. Review the diff and commit if accepted."
