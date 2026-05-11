#!/usr/bin/env bash
# benchmark/agents/claude-code.sh
#
# Adapter: Anthropic Claude Code (`claude` CLI in headless --print mode).
#
# Requires:
#   - `claude` CLI on PATH (npm install -g @anthropic-ai/claude-code)
#   - ANTHROPIC_API_KEY env var
#
# Honors the per-run cost/turn caps via Claude Code's built-in flags
# (--max-budget-usd, --max-turns). Parses tokens from stream-json output and
# prefers `result.total_cost_usd` when Claude Code reports it; falls back to
# pricing per token (Opus 4.7).

# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

agent_name()          { echo "claude-code"; }
agent_default_model() { echo "opus"; }

agent_check() {
    if ! command -v claude >/dev/null 2>&1; then
        echo "[claude-code] 'claude' CLI not found." >&2
        echo "[claude-code] install with: npm install -g @anthropic-ai/claude-code" >&2
        return 127
    fi
    if [ -z "${ANTHROPIC_API_KEY:-}" ]; then
        echo "[claude-code] ANTHROPIC_API_KEY is not set." >&2
        return 2
    fi
}

agent_run() {
    local workspace="$1" prompt="$2" log_dir="$3" venv_py="$4"
    local max_budget="$5" max_turns="$6" extra_flags="$7" model="$8"
    local start end duration rc

    start=$(date +%s)
    (
        cd "$workspace"
        # shellcheck disable=SC2086
        claude \
            --print \
            --model "$model" \
            --dangerously-skip-permissions \
            --output-format stream-json \
            --verbose \
            --max-turns "$max_turns" \
            --max-budget-usd "$max_budget" \
            $extra_flags \
            < "$prompt" \
            > "$log_dir/claude.jsonl" 2> "$log_dir/claude.err"
    )
    rc=$?
    end=$(date +%s)
    duration=$((end - start))

    # Parse stream-json -> agent_meta.json
    python3 - "$log_dir/claude.jsonl" "$log_dir" "$model" "$duration" "$rc" <<'PY'
import json, sys, pathlib
log_path = sys.argv[1]
log_dir  = pathlib.Path(sys.argv[2])
model    = sys.argv[3]
duration = int(sys.argv[4])
rc       = int(sys.argv[5])

# Claude Code stream-json semantics:
#   - each `assistant` event carries per-turn `message.usage`
#   - the final `result` event reports the *cumulative* `usage` + total_cost_usd
# Summing both double-counts. We accumulate per-turn assistant usage and only
# fall back to result.usage when no assistant events were seen.
turn_totals   = {"input": 0, "output": 0, "cache_read": 0, "cache_creation": 0}
result_totals = None
result_cost   = None
turns         = 0
result_text   = ""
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

if turns > 0:
    totals = turn_totals
else:
    totals = result_totals or turn_totals

# Opus 4.7 pricing (per token): input $15/1M, output $75/1M,
# cache_read $1.5/1M, cache_creation $18.75/1M.
priced = (totals["input"] * 15
        + totals["output"] * 75
        + totals["cache_read"] * 1.5
        + totals["cache_creation"] * 18.75) / 1_000_000
cost = result_cost if result_cost is not None else priced
src  = "claude_code_total_cost_usd" if result_cost is not None else "computed_from_tokens"

(log_dir / "agent_meta.json").write_text(json.dumps({
    "agent": "claude-code",
    "model": model,
    "duration_seconds": duration,
    "exit_code": rc,
    "tokens": totals,
    "turns_assistant": turns,
    "cost_usd": round(cost, 4),
    "cost_source": src,
    "result_preview": result_text[:500],
}, indent=2))
PY
    return $rc
}
