#!/usr/bin/env bash
# benchmark/agents/patch.sh
#
# Adapter: apply a pre-made patch (unified diff) to the workspace. Use this
# when the agent ran somewhere else (a Devin cloud session, a ChatGPT
# conversation, an Aider session on a different machine, ...) and produced a
# single git diff. Drop the diff into a file, then point this adapter at it.
#
# Inputs (one of):
#   PATCH_FILE=<absolute path>          (preferred; per-invocation)
#   PATCHES_DIR=<absolute dir path>     (auto-resolve to
#                                        $PATCHES_DIR/<CFG>-<INST>-<IDX>.diff)
#
# Optional annotations (forwarded verbatim into agent_meta.json):
#   AGENT_NAME, AGENT_MODEL,
#   AGENT_TOKENS_INPUT/OUTPUT/CACHE_READ/CACHE_CREATION,
#   AGENT_COST_USD, AGENT_COST_SOURCE.

# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

agent_name()          { echo "${AGENT_NAME:-patch}"; }
agent_default_model() { echo "${AGENT_MODEL:-unknown}"; }

agent_check() {
    if [ -z "${PATCH_FILE:-}" ] && [ -z "${PATCHES_DIR:-}" ]; then
        echo "[patch] either PATCH_FILE or PATCHES_DIR must be set." >&2
        return 2
    fi
}

agent_run() {
    local workspace="$1" prompt="$2" log_dir="$3" venv_py="$4"
    local max_budget="$5" max_turns="$6" extra_flags="$7" model="$8"
    local agent_label="${AGENT_NAME:-patch}"

    local patch_file="${PATCH_FILE:-}"
    if [ -z "$patch_file" ] && [ -n "${PATCHES_DIR:-}" ]; then
        # Resolve via convention: $PATCHES_DIR/<CFG>-<INST>-<IDX>.diff
        local key
        key="$(basename "$log_dir")"
        patch_file="$PATCHES_DIR/$key.diff"
    fi

    local start end duration rc
    start=$(date +%s)

    if [ -z "$patch_file" ] || [ ! -f "$patch_file" ]; then
        echo "[patch] patch file not found: '$patch_file'" >&2
        end=$(date +%s); duration=$((end-start))
        emit_agent_meta "$log_dir" "$agent_label" "$model" "$duration" 2 \
            0 0 0 0 0 "missing_patch_file" "(no patch file at $patch_file)"
        return 2
    fi

    if ( cd "$workspace" && git apply --whitespace=nowarn "$patch_file" ) \
            > "$log_dir/patch_apply.log" 2>&1; then
        rc=0
    else
        rc=1
        cat "$log_dir/patch_apply.log" >&2
    fi
    end=$(date +%s); duration=$((end-start))

    local diff_lines preview
    diff_lines="$(wc -l < "$patch_file" | tr -d ' ')"
    preview="(applied $diff_lines-line patch from $patch_file, rc=$rc)"

    emit_agent_meta "$log_dir" "$agent_label" "$model" "$duration" "$rc" \
        "${AGENT_TOKENS_INPUT:-0}" \
        "${AGENT_TOKENS_OUTPUT:-0}" \
        "${AGENT_TOKENS_CACHE_READ:-0}" \
        "${AGENT_TOKENS_CACHE_CREATION:-0}" \
        "${AGENT_COST_USD:-0}" \
        "${AGENT_COST_SOURCE:-operator_reported}" \
        "$preview"
    return $rc
}
