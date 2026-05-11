#!/usr/bin/env bash
# benchmark/setup.sh — one-time setup for the benchmark harness.
#
# Idempotent. Safe to re-run.
#
# What it does:
#   1. Ensures `claude` CLI (Claude Code) is on PATH (npm install if missing).
#   2. Ensures `uv` is on PATH.
#   3. Clones each instance's target repo at the pinned base_commit into
#      benchmark/.targets/<instance_id>-base/ as a shallow checkout.
#   4. Creates a per-instance Python venv (uv) at benchmark/.targets/<instance_id>-venv/
#      and installs the target repo + test deps (pytest, mpmath, etc.).
#   5. Verifies the FAIL_TO_PASS tests pass on a clean base (sanity check) and
#      fail once test_patch is applied (signal check). Reverts cleanly.
#
# Total disk usage: a couple hundred MB per instance (sympy is ~44MB shallow).

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGETS="$ROOT/.targets"
INSTANCES_DIR="$ROOT/instances"

c_blue()  { printf '\033[1;34m%s\033[0m\n' "$*"; }
c_green() { printf '\033[1;32m%s\033[0m\n' "$*"; }
c_red()   { printf '\033[1;31m%s\033[0m\n' "$*"; }
c_yell()  { printf '\033[1;33m%s\033[0m\n' "$*"; }

have() { command -v "$1" >/dev/null 2>&1; }

ensure_uv() {
  if have uv; then return 0; fi
  c_blue "[setup] installing uv (astral-sh/uv) ..."
  curl -LsSf https://astral.sh/uv/install.sh | sh
  export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
}

ensure_claude() {
  if have claude; then
    c_green "[setup] claude CLI already installed ($(claude --version 2>/dev/null || echo unknown))"
    return 0
  fi
  if ! have npm; then
    c_red "[setup] npm not found. Install Node.js >=18 then re-run."; exit 2
  fi
  c_blue "[setup] installing @anthropic-ai/claude-code globally ..."
  npm install -g @anthropic-ai/claude-code
}

prepare_instance() {
  local inst_dir="$1"
  local meta="$inst_dir/metadata.json"
  if [ ! -f "$meta" ]; then
    c_red "[setup] missing $meta"; return 1
  fi

  local instance_id repo base_commit py_version
  instance_id="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['instance_id'])" "$meta")"
  repo="$(python3        -c "import json,sys; print(json.load(open(sys.argv[1]))['repo'])"        "$meta")"
  base_commit="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['base_commit'])" "$meta")"
  py_version="$(python3  -c "import json,sys; print(json.load(open(sys.argv[1]))['python_version'])" "$meta")"

  local base_dir="$TARGETS/${instance_id}-base"
  local venv_dir="$TARGETS/${instance_id}-venv"

  c_blue "[setup] === instance $instance_id (repo=$repo, base=${base_commit:0:8}, py=$py_version) ==="

  # 1. Clone target repo at base_commit (shallow, blob-filtered)
  if [ -d "$base_dir/.git" ]; then
    c_green "[setup] base repo already cloned at $base_dir"
  else
    mkdir -p "$base_dir"
    git clone --depth 1 --filter=blob:none --no-checkout "https://github.com/$repo" "$base_dir"
    git -C "$base_dir" fetch --depth 1 origin "$base_commit"
    git -C "$base_dir" checkout "$base_commit"
  fi

  # 2. Per-instance venv
  if [ -x "$venv_dir/bin/python" ]; then
    c_green "[setup] venv already exists at $venv_dir"
  else
    uv venv "$venv_dir" --python "$py_version"
  fi

  # 3. Install target + test deps. Use the instance's metadata.install_command if set,
  #    else a reasonable default for Python repos.
  local install_cmd
  install_cmd="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1])).get('install_command','pip install pytest && pip install -e .'))" "$meta")"
  c_blue "[setup] installing into venv: $install_cmd"
  ( cd "$base_dir" && \
    PATH="$venv_dir/bin:$PATH" \
    bash -c "uv pip install --python '$venv_dir/bin/python' --quiet pytest && \
             cd '$base_dir' && uv pip install --python '$venv_dir/bin/python' --quiet -e ." )

  # mpmath etc. — let install_command override; for sympy we also need mpmath
  if [[ "$install_cmd" == *mpmath* ]]; then
    uv pip install --python "$venv_dir/bin/python" --quiet mpmath || true
  fi

  # 4. Sanity check: FAIL_TO_PASS passes on clean base
  local first_test
  first_test="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['FAIL_TO_PASS'][0])" "$meta")"
  c_blue "[setup] sanity: clean base — $first_test should PASS"
  if ( cd "$base_dir" && "$venv_dir/bin/python" -m pytest "$first_test" -x --tb=no -q ) >/dev/null 2>&1; then
    c_green "  -> PASS (good)"
  else
    c_yell "  -> did not pass; the base_commit setup may need additional deps. Continuing."
  fi

  # 5. Signal check: with test_patch applied, FAIL_TO_PASS should FAIL
  c_blue "[setup] signal: + test_patch — $first_test should FAIL"
  if ( cd "$base_dir" && git apply "$inst_dir/test_patch.diff" ); then
    if ( cd "$base_dir" && "$venv_dir/bin/python" -m pytest "$first_test" -x --tb=no -q ) >/dev/null 2>&1; then
      c_red   "  -> still PASS — test_patch didn't introduce a regression. Check instance data."
    else
      c_green "  -> FAIL (good — patch correctly demonstrates the bug)"
    fi
    # Revert
    ( cd "$base_dir" && git checkout -- . )
  else
    c_red "  -> failed to apply test_patch; skipping signal check."
  fi

  echo
}

main() {
  ensure_uv
  ensure_claude
  mkdir -p "$TARGETS"

  shopt -s nullglob
  for d in "$INSTANCES_DIR"/*/ ; do
    prepare_instance "$d"
  done

  c_green "[setup] done. To run a benchmark:"
  echo "  export ANTHROPIC_API_KEY=sk-..."
  echo "  ./run.sh all <instance_id> [num_runs]"
  echo "  python score.py"
}

main "$@"
