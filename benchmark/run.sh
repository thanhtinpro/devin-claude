#!/usr/bin/env bash
# benchmark/run.sh — execute one or more benchmark runs.
#
# Usage:
#   ./run.sh <config>     <instance_id>  [num_runs=1]
#   ./run.sh all          <instance_id>  [num_runs=1]      # runs A, B, C
#   ./run.sh <config>     all            [num_runs=1]      # all instances
#   ./run.sh all          all            [num_runs=1]
#
# Required env:
#   ANTHROPIC_API_KEY    your Anthropic key (Opus 4.7-capable account)
#
# Optional env:
#   BENCHMARK_MODEL          claude model alias (default: opus)
#   BENCHMARK_MAX_BUDGET_USD per-run dollar cap     (default: 1.5)
#   BENCHMARK_MAX_TURNS      per-run turn cap       (default: 60)
#
# Each run produces logs/<config>-<instance>-<idx>/:
#   claude.jsonl              raw stream-json output (includes per-message usage)
#   claude.err                stderr
#   agent.diff                git diff after agent finished
#   test_zero.out             pytest output for FAIL_TO_PASS tests
#   pass_to_pass_sample.out   pytest output for PASS_TO_PASS sample
#   summary.json              machine-readable result row (consumed by score.py)

set -uo pipefail

CFG_ARG="${1:?usage: ./run.sh <A|B|C|all> <instance_id|all> [num_runs]}"
INST_ARG="${2:?usage: ./run.sh <A|B|C|all> <instance_id|all> [num_runs]}"
NUM_RUNS="${3:-1}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$ROOT/.." && pwd)"
TARGETS="$ROOT/.targets"
INSTANCES_DIR="$ROOT/instances"
LOGS_DIR="$ROOT/logs"
CONFIGS_DIR="$ROOT/configs"

MODEL="${BENCHMARK_MODEL:-opus}"
MAX_BUDGET="${BENCHMARK_MAX_BUDGET_USD:-1.5}"
MAX_TURNS="${BENCHMARK_MAX_TURNS:-60}"

mkdir -p "$LOGS_DIR"

c_blue()  { printf '\033[1;34m%s\033[0m\n' "$*" >&2; }
c_green() { printf '\033[1;32m%s\033[0m\n' "$*" >&2; }
c_red()   { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }
c_yell()  { printf '\033[1;33m%s\033[0m\n' "$*" >&2; }

if [ -z "${ANTHROPIC_API_KEY:-}" ]; then
  c_red "ANTHROPIC_API_KEY is required."; exit 2
fi
if ! command -v claude >/dev/null 2>&1; then
  c_red "claude CLI missing — run ./setup.sh first."; exit 2
fi

# Resolve configs to run
if [ "$CFG_ARG" = "all" ]; then CONFIGS=(A B C); else CONFIGS=("$CFG_ARG"); fi

# Resolve instances to run
shopt -s nullglob
if [ "$INST_ARG" = "all" ]; then
  INSTANCES=()
  for d in "$INSTANCES_DIR"/*/ ; do INSTANCES+=("$(basename "$d")"); done
else
  INSTANCES=("$INST_ARG")
fi

claude_version="$(claude --version 2>/dev/null || echo unknown)"

run_one() {
  local cfg="$1" inst_id="$2" idx="$3"
  local inst_dir="$INSTANCES_DIR/$inst_id"
  local meta="$inst_dir/metadata.json"
  local base_dir="$TARGETS/${inst_id}-base"
  local venv_dir="$TARGETS/${inst_id}-venv"
  local run_dir="$ROOT/.runs/${cfg}-${inst_id}-${idx}"
  local log_dir="$LOGS_DIR/${cfg}-${inst_id}-${idx}"

  if [ ! -f "$meta" ];      then c_red "missing metadata for $inst_id"; return 1; fi
  if [ ! -d "$base_dir" ];  then c_red "missing base clone for $inst_id — run ./setup.sh"; return 1; fi
  if [ ! -x "$venv_dir/bin/python" ]; then c_red "missing venv for $inst_id — run ./setup.sh"; return 1; fi

  local cfg_script="$CONFIGS_DIR/$cfg.sh"
  if [ ! -f "$cfg_script" ]; then c_red "missing config $cfg.sh"; return 1; fi

  mkdir -p "$log_dir"
  rm -rf "$run_dir"
  mkdir -p "$(dirname "$run_dir")"

  c_blue "==> [$cfg-$inst_id-$idx] preparing worktree at $run_dir"
  git -C "$base_dir" worktree prune >/dev/null 2>&1 || true
  git -C "$base_dir" worktree add --force --detach "$run_dir" HEAD >"$log_dir/worktree.log" 2>&1

  # Load and apply config
  # shellcheck disable=SC1090
  source "$cfg_script"
  prepare_workspace "$run_dir"
  local extra_flags
  extra_flags="$(claude_flags)"
  local cfg_desc
  cfg_desc="$(config_description)"

  # Build the prompt
  local prompt_file="$run_dir/.prompt.txt"
  local py_path="$venv_dir/bin/python"
  {
    echo "You are working inside a clone of the target repository at:"
    echo "  $run_dir"
    echo
    echo "Use this Python interpreter for the project's tests:"
    echo "  $py_path"
    echo
    echo "Run the relevant tests with, for example:"
    local first_test
    first_test="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['FAIL_TO_PASS'][0])" "$meta")"
    echo "  $py_path -m pytest $first_test -x --tb=short"
    echo
    echo "Task: investigate and fix the bug described below. When you believe"
    echo "the fix is in place, run the relevant test(s) to confirm. Do not"
    echo "modify any test files — only modify production code."
    echo
    echo "----- BEGIN ISSUE -----"
    cat "$inst_dir/problem.txt"
    echo "----- END ISSUE -----"
  } > "$prompt_file"

  c_blue "==> [$cfg-$inst_id-$idx] launching claude --print (model=$MODEL, budget=\$$MAX_BUDGET, turns=$MAX_TURNS)"
  c_blue "    cfg: $cfg_desc"
  local start end duration rc
  start=$(date +%s)
  (
    cd "$run_dir"
    # shellcheck disable=SC2086
    claude \
      --print \
      --model "$MODEL" \
      --dangerously-skip-permissions \
      --output-format stream-json \
      --verbose \
      --max-turns "$MAX_TURNS" \
      --max-budget-usd "$MAX_BUDGET" \
      $extra_flags \
      < "$prompt_file" \
      > "$log_dir/claude.jsonl" 2> "$log_dir/claude.err"
  )
  rc=$?
  end=$(date +%s)
  duration=$((end - start))
  c_blue "==> [$cfg-$inst_id-$idx] claude exited rc=$rc duration=${duration}s"

  # Capture agent diff (before applying test_patch)
  ( cd "$run_dir" && git diff HEAD ) > "$log_dir/agent.diff"

  # Apply test_patch
  local test_patch_rc=0
  if ! ( cd "$run_dir" && git apply "$inst_dir/test_patch.diff" ) 2> "$log_dir/test_patch_apply.err"; then
    test_patch_rc=1
    c_yell "==> [$cfg-$inst_id-$idx] test_patch apply FAILED — agent likely modified test files"
  fi

  # Run FAIL_TO_PASS tests
  local fail_to_pass_args
  fail_to_pass_args="$(python3 -c "import json,sys; print(' '.join(json.load(open(sys.argv[1]))['FAIL_TO_PASS']))" "$meta")"
  ( cd "$run_dir" && "$venv_dir/bin/python" -m pytest $fail_to_pass_args -x --tb=short ) \
      > "$log_dir/test_zero.out" 2>&1
  local test_zero_rc=$?

  # Run PASS_TO_PASS sample
  local pass_to_pass_args
  pass_to_pass_args="$(python3 -c "import json,sys; print(' '.join(json.load(open(sys.argv[1]))['PASS_TO_PASS_SAMPLE']))" "$meta")"
  ( cd "$run_dir" && "$venv_dir/bin/python" -m pytest $pass_to_pass_args -x --tb=short ) \
      > "$log_dir/pass_to_pass_sample.out" 2>&1
  local pass_to_pass_rc=$?

  # Tally usage from JSONL
  python3 - "$log_dir/claude.jsonl" "$log_dir" <<'PY'
import json, sys, pathlib
log_path = sys.argv[1]
log_dir  = pathlib.Path(sys.argv[2])
# Per Claude Code stream-json:
#   - each `assistant` event carries per-turn `message.usage`
#   - the final `result` event reports the *cumulative* `usage` for the run
# So we accumulate per-turn assistant usage, and use `result.usage` only as a
# fallback when no assistant events were seen. We also prefer
# `result.total_cost_usd` when Claude Code reports it.
turn_totals    = {"input": 0, "output": 0, "cache_read": 0, "cache_creation": 0}
result_totals  = None
result_cost    = None
turns          = 0
result_text    = ""
try:
    with open(log_path) as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except Exception:
                continue
            if not isinstance(obj, dict):
                continue
            if obj.get("type") == "assistant" and isinstance(obj.get("message"), dict):
                u = obj["message"].get("usage")
                if isinstance(u, dict):
                    turn_totals["input"]          += int(u.get("input_tokens", 0) or 0)
                    turn_totals["output"]         += int(u.get("output_tokens", 0) or 0)
                    turn_totals["cache_read"]     += int(u.get("cache_read_input_tokens", 0) or 0)
                    turn_totals["cache_creation"] += int(u.get("cache_creation_input_tokens", 0) or 0)
                    turns += 1
            elif obj.get("type") == "result":
                if isinstance(obj.get("usage"), dict):
                    u = obj["usage"]
                    result_totals = {
                        "input":          int(u.get("input_tokens", 0) or 0),
                        "output":         int(u.get("output_tokens", 0) or 0),
                        "cache_read":     int(u.get("cache_read_input_tokens", 0) or 0),
                        "cache_creation": int(u.get("cache_creation_input_tokens", 0) or 0),
                    }
                if isinstance(obj.get("total_cost_usd"), (int, float)):
                    result_cost = float(obj["total_cost_usd"])
                elif isinstance(obj.get("cost_usd"), (int, float)):
                    result_cost = float(obj["cost_usd"])
                result_text = obj.get("result") or obj.get("text") or ""
except FileNotFoundError:
    pass

# Prefer per-turn sum (verifiable); fall back to result totals (which Claude Code
# sometimes only emits in `result` if the run was a single round-trip).
if turns > 0:
    totals = turn_totals
else:
    totals = result_totals or turn_totals

# Approx Opus 4.7 pricing (USD per token):
#   input: $15/1M, output: $75/1M, cache_read: $1.50/1M, cache_creation: $18.75/1M
priced_cost = (totals["input"] * 15
        + totals["output"] * 75
        + totals["cache_read"] * 1.5
        + totals["cache_creation"] * 18.75) / 1_000_000

cost = result_cost if result_cost is not None else priced_cost

(log_dir / "tokens.json").write_text(json.dumps({
    "tokens": totals,
    "turns_assistant": turns,
    "cost_usd_estimate": round(cost, 4),
    "cost_source": "claude_code_total_cost_usd" if result_cost is not None else "computed_from_tokens",
    "result_preview": result_text[:500],
}, indent=2))
PY

  # Emit summary.json
  python3 - "$log_dir" "$cfg" "$inst_id" "$idx" "$duration" "$rc" "$test_zero_rc" "$pass_to_pass_rc" "$test_patch_rc" "$MODEL" "$claude_version" "$cfg_desc" <<'PY'
import json, sys, pathlib, os
log_dir   = pathlib.Path(sys.argv[1])
cfg       = sys.argv[2]
inst_id   = sys.argv[3]
idx       = int(sys.argv[4])
duration  = int(sys.argv[5])
claude_rc = int(sys.argv[6])
ftp_rc    = int(sys.argv[7])
ptp_rc    = int(sys.argv[8])
test_patch_rc = int(sys.argv[9])
model     = sys.argv[10]
cc_ver    = sys.argv[11]
cfg_desc  = sys.argv[12]

tokens = {}
try:
    tokens = json.loads((log_dir / "tokens.json").read_text())
except Exception:
    pass

diff_lines = 0
try:
    diff_lines = len((log_dir / "agent.diff").read_text().splitlines())
except Exception:
    pass

summary = {
    "config": cfg,
    "config_description": cfg_desc,
    "instance": inst_id,
    "run_index": idx,
    "model": model,
    "claude_code_version": cc_ver,
    "duration_seconds": duration,
    "claude_exit_code": claude_rc,
    "test_patch_apply_failed": bool(test_patch_rc),
    "fail_to_pass_passed": ftp_rc == 0,
    "pass_to_pass_sample_passed": ptp_rc == 0,
    "resolved": (ftp_rc == 0 and ptp_rc == 0 and not test_patch_rc),
    "agent_diff_lines": diff_lines,
    **{k: v for k, v in tokens.items() if k != "result_preview"},
}
(log_dir / "summary.json").write_text(json.dumps(summary, indent=2))
print("--- summary ---")
print(json.dumps(summary, indent=2))
PY

  c_green "==> [$cfg-$inst_id-$idx] DONE — logs at $log_dir"
}

# ---- main loop ----
TOTAL_RUNS=0
for inst_id in "${INSTANCES[@]}"; do
  for cfg in "${CONFIGS[@]}"; do
    for ((i=1; i<=NUM_RUNS; i++)); do
      TOTAL_RUNS=$((TOTAL_RUNS+1))
      run_one "$cfg" "$inst_id" "$i" || c_red "run failed: $cfg / $inst_id / $i"
    done
  done
done

c_green "==> all $TOTAL_RUNS run(s) finished. Aggregate with: python3 score.py"
