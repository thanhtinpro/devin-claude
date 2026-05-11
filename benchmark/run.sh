#!/usr/bin/env bash
# benchmark/run.sh — execute one or more benchmark runs.
#
# Usage:
#   ./run.sh <config>     <instance_id>  [num_runs=1]
#   ./run.sh all          <instance_id>  [num_runs=1]      # all configs A,B,C
#   ./run.sh <config>     all            [num_runs=1]      # all instances
#   ./run.sh all          all            [num_runs=1]
#
# Agent selection (no agent key is required by default):
#   AGENT=claude-code   default — needs ANTHROPIC_API_KEY + `claude` CLI
#   AGENT=manual        operator-driven; use for Devin / Cursor / ChatGPT /
#                       Aider / OpenHands / any other agent the harness
#                       cannot launch directly. Set AGENT_NAME=devin (etc)
#                       to label the runs.
#   AGENT=patch         apply a pre-made diff. Set PATCH_FILE=/abs/path or
#                       PATCHES_DIR=/abs/dir (resolved to <CFG>-<INST>-<IDX>.diff).
#
# Optional env:
#   BENCHMARK_MODEL          model alias to record (default per agent; "opus"
#                            for claude-code, "unknown" otherwise)
#   BENCHMARK_MAX_BUDGET_USD per-run dollar cap     (default: 1.5)
#   BENCHMARK_MAX_TURNS      per-run turn cap       (default: 60)
#
# Outputs per run, under logs/<config>-<instance>-<idx>/:
#   agent_meta.json           agent-recorded run metadata (stable schema)
#   agent.diff                git diff after agent finished
#   test_patch_apply.err      (only if test_patch failed to apply)
#   test_zero.out             pytest output for FAIL_TO_PASS tests
#   pass_to_pass_sample.out   pytest output for PASS_TO_PASS sample
#   summary.json              merged result row (consumed by score.py)
#
#   Plus any agent-specific raw output (e.g. claude.jsonl for claude-code).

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
AGENTS_DIR="$ROOT/agents"

AGENT="${AGENT:-claude-code}"
MAX_BUDGET="${BENCHMARK_MAX_BUDGET_USD:-1.5}"
MAX_TURNS="${BENCHMARK_MAX_TURNS:-60}"

mkdir -p "$LOGS_DIR"

c_blue()  { printf '\033[1;34m%s\033[0m\n' "$*" >&2; }
c_green() { printf '\033[1;32m%s\033[0m\n' "$*" >&2; }
c_red()   { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }
c_yell()  { printf '\033[1;33m%s\033[0m\n' "$*" >&2; }

agent_script="$AGENTS_DIR/$AGENT.sh"
if [ ! -f "$agent_script" ]; then
    c_red "Unknown agent '$AGENT'. Available adapters:"
    for f in "$AGENTS_DIR"/*.sh; do
        b="$(basename "$f")"; [ "$b" = "_lib.sh" ] && continue
        echo "    AGENT=${b%.sh}" >&2
    done
    exit 2
fi
# shellcheck disable=SC1090
source "$agent_script"
if ! agent_check; then
    c_red "Agent '$AGENT' is not ready on this machine. See messages above."
    exit 2
fi
MODEL="${BENCHMARK_MODEL:-$(agent_default_model)}"
AGENT_LABEL="$(agent_name)"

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

run_one() {
    local cfg="$1" inst_id="$2" idx="$3"
    local inst_dir="$INSTANCES_DIR/$inst_id"
    local meta="$inst_dir/metadata.json"
    local base_dir="$TARGETS/${inst_id}-base"
    local venv_dir="$TARGETS/${inst_id}-venv"
    local run_dir="$ROOT/.runs/${cfg}-${inst_id}-${idx}"
    local log_dir="$LOGS_DIR/${cfg}-${inst_id}-${idx}"

    if [ ! -f "$meta" ];                 then c_red "missing metadata for $inst_id"; return 1; fi
    if [ ! -d "$base_dir" ];             then c_red "missing base clone for $inst_id — run ./setup.sh"; return 1; fi
    if [ ! -x "$venv_dir/bin/python" ];  then c_red "missing venv for $inst_id — run ./setup.sh"; return 1; fi

    local cfg_script="$CONFIGS_DIR/$cfg.sh"
    if [ ! -f "$cfg_script" ]; then c_red "missing config $cfg.sh"; return 1; fi

    mkdir -p "$log_dir"
    rm -rf "$run_dir"
    mkdir -p "$(dirname "$run_dir")"

    c_blue "==> [$cfg-$inst_id-$idx] agent=$AGENT_LABEL model=$MODEL  preparing worktree"
    git -C "$base_dir" worktree prune >/dev/null 2>&1 || true
    git -C "$base_dir" worktree add --force --detach "$run_dir" HEAD >"$log_dir/worktree.log" 2>&1

    # Apply config (drops CLAUDE.md, .mcp.json, .claude/, etc. depending on config)
    # shellcheck disable=SC1090
    source "$cfg_script"
    prepare_workspace "$run_dir"
    local extra_flags cfg_desc
    extra_flags="$(claude_flags)"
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

    c_blue "==> [$cfg-$inst_id-$idx] launching agent ($AGENT_LABEL) ..."
    c_blue "    cfg: $cfg_desc"
    local agent_rc
    agent_run "$run_dir" "$prompt_file" "$log_dir" "$py_path" "$MAX_BUDGET" "$MAX_TURNS" "$extra_flags" "$MODEL"
    agent_rc=$?
    c_blue "==> [$cfg-$inst_id-$idx] agent exited rc=$agent_rc"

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

    # Merge agent_meta.json + test outcomes into summary.json
    python3 - "$log_dir" "$cfg" "$cfg_desc" "$inst_id" "$idx" "$agent_rc" \
              "$test_zero_rc" "$pass_to_pass_rc" "$test_patch_rc" <<'PY'
import json, sys, pathlib
log_dir   = pathlib.Path(sys.argv[1])
cfg       = sys.argv[2]
cfg_desc  = sys.argv[3]
inst_id   = sys.argv[4]
idx       = int(sys.argv[5])
agent_rc  = int(sys.argv[6])
ftp_rc    = int(sys.argv[7])
ptp_rc    = int(sys.argv[8])
tp_rc     = int(sys.argv[9])

meta = {}
mpath = log_dir / "agent_meta.json"
if mpath.exists():
    try:
        meta = json.loads(mpath.read_text())
    except Exception:
        meta = {}

tokens = meta.get("tokens") or {}
diff_lines = 0
try:
    diff_lines = len((log_dir / "agent.diff").read_text().splitlines())
except Exception:
    pass

summary = {
    "config":                       cfg,
    "config_description":           cfg_desc,
    "instance":                     inst_id,
    "run_index":                    idx,
    "agent":                        meta.get("agent", "unknown"),
    "model":                        meta.get("model", "unknown"),
    "duration_seconds":             int(meta.get("duration_seconds", 0)),
    "agent_exit_code":              int(meta.get("exit_code", agent_rc)),
    "test_patch_apply_failed":      bool(tp_rc),
    "fail_to_pass_passed":          ftp_rc == 0,
    "pass_to_pass_sample_passed":   ptp_rc == 0,
    "resolved":                     (ftp_rc == 0 and ptp_rc == 0 and not tp_rc),
    "agent_diff_lines":             diff_lines,
    "turns_assistant":              int(meta.get("turns_assistant", 0)),
    "cost_usd_estimate":            float(meta.get("cost_usd", 0.0)),
    "cost_source":                  meta.get("cost_source", "unknown"),
    "tokens": {
        "input":          int(tokens.get("input", 0)),
        "output":         int(tokens.get("output", 0)),
        "cache_read":     int(tokens.get("cache_read", 0)),
        "cache_creation": int(tokens.get("cache_creation", 0)),
    },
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
