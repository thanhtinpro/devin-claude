#!/usr/bin/env bash
# benchmark/agents/_lib.sh
#
# Shared helpers for agent adapters. Source this from agents/<name>.sh.
#
# An "agent adapter" is a bash script that exports four functions:
#
#   agent_name           -> short identifier echoed into agent_meta.json
#   agent_default_model  -> the model name to record when none is overridden
#   agent_check          -> rc=0 if this agent is usable on this machine
#   agent_run            -> actually runs the agent against a workspace
#
# `agent_run` is invoked with positional args:
#   $1 workspace_dir   absolute path to the per-run worktree
#   $2 prompt_file     absolute path to .prompt.txt
#   $3 log_dir         absolute path to per-run log dir
#   $4 venv_python     absolute path to the per-instance venv python binary
#   $5 max_budget_usd  per-run dollar cap (informational; cli flag for some agents)
#   $6 max_turns       per-run turn cap (informational; cli flag for some agents)
#   $7 extra_flags     extra CLI flags supplied by the config script
#   $8 model           model alias to use (caller-resolved)
#
# Side effects required by run.sh:
#   - agent_run MUST write $log_dir/agent_meta.json before returning.
#     emit_agent_meta() below is a stable way to do that.
#   - agent_run MAY write any additional logs alongside (claude.jsonl, raw.txt,
#     etc.) for human inspection.
#   - Final exit code: 0 = agent finished, nonzero = agent errored/skipped.

set -uo pipefail

# Emit standardized agent_meta.json. Field names are stable across adapters so
# score.py can aggregate them uniformly.
#
# Args:
#   $1  log_dir
#   $2  agent_name           (e.g. "claude-code", "manual", "patch")
#   $3  model                (e.g. "opus", "gpt-5.2-codex", "devin-cloud")
#   $4  duration_seconds
#   $5  exit_code
#   $6  tokens_input
#   $7  tokens_output
#   $8  tokens_cache_read
#   $9  tokens_cache_creation
#   $10 cost_usd
#   $11 cost_source          (e.g. "operator_reported", "computed_from_tokens",
#                                  "claude_code_total_cost_usd", "unknown")
#   $12 result_preview       optional, truncated to 500 chars
emit_agent_meta() {
    local log_dir="$1" agent="$2" model="$3" duration="$4" exit_code="$5"
    local ti="${6:-0}" to="${7:-0}" tcr="${8:-0}" tcc="${9:-0}"
    local cost="${10:-0}" src="${11:-unknown}" preview="${12:-}"
    python3 - "$log_dir" "$agent" "$model" "$duration" "$exit_code" \
                "$ti" "$to" "$tcr" "$tcc" "$cost" "$src" "$preview" <<'PY'
import json, sys, pathlib
(ld, agent, model, dur, rc, ti, to, tcr, tcc, cost, src, preview) = sys.argv[1:]
out = {
    "agent": agent,
    "model": model,
    "duration_seconds": int(dur),
    "exit_code": int(rc),
    "tokens": {
        "input": int(ti),
        "output": int(to),
        "cache_read": int(tcr),
        "cache_creation": int(tcc),
    },
    "cost_usd": float(cost),
    "cost_source": src,
    "result_preview": preview[:500],
}
pathlib.Path(ld).mkdir(parents=True, exist_ok=True)
(pathlib.Path(ld) / "agent_meta.json").write_text(json.dumps(out, indent=2))
PY
}
