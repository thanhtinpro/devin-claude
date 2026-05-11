#!/usr/bin/env bash
# install-deps.sh — install the runtime tools devin-claude depends on.
#
# Idempotent: rerunning is safe. Each step either skips when the tool is
# already present at a usable version or installs / upgrades it.
#
# Tools handled here:
#   - uv     (used by `serena`)
#   - bun    (used by `claude-mem` worker)
#   - serena (semantic codebase search MCP)
#   - claude-mem (persistent memory hooks)
#
# Slash commands and the `planning-with-files` skill are vendored in the
# repo itself; no install step needed for those.

set -euo pipefail

log()  { printf '\033[1;34m[devin-claude]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[devin-claude]\033[0m %s\n' "$*" >&2; }
err()  { printf '\033[1;31m[devin-claude]\033[0m %s\n' "$*" >&2; }

have() { command -v "$1" >/dev/null 2>&1; }

# ---- uv ---------------------------------------------------------------
install_uv() {
  if have uv; then
    log "uv already installed ($(uv --version 2>/dev/null || echo unknown))"
    return 0
  fi
  log "Installing uv (astral-sh/uv) ..."
  curl -LsSf https://astral.sh/uv/install.sh | sh
  # uv installs into $HOME/.local/bin or $HOME/.cargo/bin depending on env.
  export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
  have uv || { err "uv install failed"; return 1; }
}

# ---- bun --------------------------------------------------------------
install_bun() {
  if have bun; then
    log "bun already installed ($(bun --version 2>/dev/null || echo unknown))"
    return 0
  fi
  log "Installing bun (required by claude-mem worker) ..."
  curl -fsSL https://bun.sh/install | bash
  export BUN_INSTALL="${BUN_INSTALL:-$HOME/.bun}"
  export PATH="$BUN_INSTALL/bin:$PATH"
  have bun || { err "bun install failed"; return 1; }
}

# ---- serena -----------------------------------------------------------
install_serena() {
  export PATH="$HOME/.local/bin:$PATH"
  if have serena; then
    log "serena already installed ($(serena --version 2>/dev/null | head -1 || echo unknown))"
    return 0
  fi
  log "Installing serena-agent via uv ..."
  uv tool install -p 3.13 serena-agent@latest --prerelease=allow
  have serena || { err "serena not on PATH after install — add ~/.local/bin to PATH"; return 1; }
  log "Running 'serena init' ..."
  serena init || warn "'serena init' returned non-zero — continuing (rerun manually if needed)"
}

# ---- claude-mem -------------------------------------------------------
install_claude_mem() {
  if [ -d "$HOME/.claude/plugins" ] && find "$HOME/.claude" -maxdepth 3 -name 'claude-mem*' 2>/dev/null | grep -q .; then
    log "claude-mem hooks already present in ~/.claude"
  else
    log "Installing claude-mem (user-global hooks) ..."
  fi
  # `claude-mem install` is idempotent on its own.
  if have npx; then
    npx -y claude-mem@latest install || warn "claude-mem install returned non-zero — verify manually"
  else
    warn "npx not found — install Node.js >= 18 first, then run: npx claude-mem install"
    return 1
  fi
}

main() {
  log "Step 1/4: uv";          install_uv
  log "Step 2/4: bun";         install_bun
  log "Step 3/4: serena";      install_serena
  log "Step 4/4: claude-mem";  install_claude_mem
  log "All dependencies installed."
}

main "$@"
