#!/usr/bin/env bash
# benchmark/agents/manual.sh
#
# Adapter: human-driven. Prepares the workspace, prints clear instructions,
# waits for the operator to confirm completion. Use this when running any
# agent that this harness cannot launch directly: Devin, Cursor, ChatGPT,
# Aider, OpenHands, Roo, Cline, browser-based assistants — anything.
#
# Workflow per run:
#   1. The harness prepares benchmark/.runs/<CFG>-<INST>-<IDX>/ with the
#      right config files.
#   2. This adapter prints the workspace path + prompt + venv python.
#   3. Operator opens another terminal / agent window, points their agent at
#      the workspace, lets it work.
#   4. Operator types `d` (done) at this prompt to score the run, `s` to
#      skip it, or `q` to abort the benchmark.
#
# Operators may optionally annotate the run by exporting any of:
#   AGENT_NAME            e.g. "devin", "cursor", "chatgpt-opus", "aider"
#   AGENT_TOKENS_INPUT    integer
#   AGENT_TOKENS_OUTPUT   integer
#   AGENT_TOKENS_CACHE_READ      integer
#   AGENT_TOKENS_CACHE_CREATION  integer
#   AGENT_COST_USD        float
#   AGENT_COST_SOURCE     free-form string (defaults to "operator_reported")
# These get recorded in agent_meta.json verbatim.

# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

agent_name()          { echo "${AGENT_NAME:-manual}"; }
agent_default_model() { echo "${AGENT_MODEL:-unknown}"; }
agent_check()         { return 0; }

agent_run() {
    local workspace="$1" prompt="$2" log_dir="$3" venv_py="$4"
    local max_budget="$5" max_turns="$6" extra_flags="$7" model="$8"
    local agent_label="${AGENT_NAME:-manual}"

    cat >&2 <<EOF

==========================================================================
 MANUAL AGENT MODE — operator-driven run                      agent=$agent_label
==========================================================================
 Workspace : $workspace
 Prompt    : $prompt
 Python    : $venv_py
 Logs dir  : $log_dir

 Instructions for the operator:
   1. Open a separate terminal or your agent of choice (Devin, Cursor,
      Claude Code, ChatGPT, Aider, OpenHands, Cline, Roo, ...).
   2. Point the agent at the workspace above. Read the prompt from
      .prompt.txt and let the agent work inside the worktree.
   3. The agent may edit any production file. It must NOT edit any test
      file — test_patch.diff is applied automatically afterward and a
      modified test file will cause the run to be recorded as failed.
   4. Use $venv_py for running pytest if needed.

 Reply at the prompt:
   d        the agent finished — score this run
   s        skip this run (record untested, resolved=false)
   q        quit the whole benchmark

 Optional: export AGENT_COST_USD / AGENT_TOKENS_* before answering so the
 run records authoritative metrics. Otherwise defaults to 0 / unknown.
EOF

    local start end duration choice
    start=$(date +%s)
    while true; do
        read -r -p "manual> " choice </dev/tty
        case "$choice" in
            d|done|y|yes)
                break
                ;;
            s|skip)
                end=$(date +%s); duration=$((end-start))
                emit_agent_meta "$log_dir" "$agent_label" "$model" "$duration" 130 \
                    0 0 0 0 0 "skipped" "(skipped by operator)"
                return 130
                ;;
            q|quit|exit)
                return 2
                ;;
            *)
                echo "[manual] type 'd' (done), 's' (skip), or 'q' (quit)." >&2
                ;;
        esac
    done
    end=$(date +%s); duration=$((end-start))

    emit_agent_meta "$log_dir" "$agent_label" "$model" "$duration" 0 \
        "${AGENT_TOKENS_INPUT:-0}" \
        "${AGENT_TOKENS_OUTPUT:-0}" \
        "${AGENT_TOKENS_CACHE_READ:-0}" \
        "${AGENT_TOKENS_CACHE_CREATION:-0}" \
        "${AGENT_COST_USD:-0}" \
        "${AGENT_COST_SOURCE:-operator_reported}" \
        "(operator confirmed done after ${duration}s)"
    return 0
}
