# Benchmark Protocol

This benchmark is **agent-agnostic**. Any AI coding agent — Claude Code, Devin,
Cursor, ChatGPT, Aider, OpenHands, Cline, Roo, ... — can produce a fair,
comparable score by following the protocol below.

The goal is to compare three scaffolding configurations (A / B / C) on the
same instance with the same agent. The harness handles workspace setup,
test execution, and scoring; the agent only has to fix the bug.

---

## What the harness guarantees

For every run, the harness:

1. Creates a clean git worktree at `benchmark/.runs/<CFG>-<INST>-<IDX>/` from
   the instance's `base_commit`.
2. Drops the config-specific files into that worktree:
   - **A**: nothing (raw control)
   - **B**: minimal `CLAUDE.md` + `.mcp.json` (serena MCP) only
   - **C**: full `devin-claude` harness (`.claude/`, `CLAUDE.md`, `AGENTS.md`, `.mcp.json`)
3. Writes the problem statement to `.prompt.txt` in the worktree.
4. Provides a per-instance Python venv at
   `benchmark/.targets/<INST>-venv/bin/python` with all dependencies installed.
5. After the agent finishes:
   - Captures `git diff HEAD` as `agent.diff`.
   - Applies `instances/<INST>/test_patch.diff` to the worktree.
   - Runs the instance's `FAIL_TO_PASS` and `PASS_TO_PASS_SAMPLE` tests.
   - Emits `summary.json` for `score.py` to aggregate.

---

## What the agent must do

1. Read `<worktree>/.prompt.txt`.
2. Investigate and **fix the production bug** described in the prompt.
3. Run the failing test(s) shown in the prompt to confirm the fix.
4. **Do not modify any test file.** `test_patch.diff` is applied after the
   agent finishes — if the agent has already touched a test file, the patch
   will conflict and the run will be recorded as `test_patch_apply_failed=true`
   and `resolved=false`.
5. Stay within reasonable per-run budgets:
   - Soft target: ≤ $1.50 USD / 60 turns / 10 minutes wall time.
   - The harness encodes these as `--max-budget-usd 1.5 --max-turns 60` for
     adapters that support them (currently `claude-code`).

The agent **does not** see `golden_patch.diff` — it is for harness validation
only, never injected into the worktree or prompt.

---

## Choosing an agent adapter

```bash
AGENT=claude-code ./run.sh all <inst_id> <num_runs>   # default
AGENT=manual      ./run.sh all <inst_id> <num_runs>
AGENT=patch       ./run.sh all <inst_id> <num_runs>
```

| Adapter      | When to use                                                                  | Auth needed                |
| :----------- | :--------------------------------------------------------------------------- | :------------------------- |
| `claude-code` | Fully automated runs with the `claude` CLI                                   | `ANTHROPIC_API_KEY`        |
| `manual`     | Devin / Cursor / ChatGPT / Aider / OpenHands / ... (anything that's not Claude Code) | none — operator-driven     |
| `patch`      | Agent ran elsewhere; you have only a unified diff file                       | none — runs locally        |

---

## Running with `AGENT=manual` (Devin / Cursor / ChatGPT / Aider / ...)

```bash
export AGENT=manual
export AGENT_NAME=devin            # or "cursor-opus", "chatgpt-o4", ...

cd benchmark
./setup.sh
./run.sh all sympy__sympy-20212 1
```

The harness will prepare config A's workspace and pause with:

```
==========================================================================
 MANUAL AGENT MODE — operator-driven run                      agent=devin
==========================================================================
 Workspace : /.../.runs/A-sympy__sympy-20212-1
 Prompt    : /.../.runs/A-sympy__sympy-20212-1/.prompt.txt
 Python    : /.../.targets/sympy__sympy-20212-venv/bin/python
 ...
manual>
```

Now, in a **separate terminal** (or in Devin's session, or in your Cursor
window, ...):

1. Point your agent at the workspace above.
2. Let it read `.prompt.txt` and work.
3. When it claims to be finished, come back to the `manual>` prompt and type
   `d` (done). The harness then scores the run and moves on to config B,
   then C.
4. Type `s` to skip a config (recorded as `resolved=false`, `untested`).
5. Type `q` to abort the whole benchmark.

**Optional metric annotations** — set these env vars **before** answering
`d` so the harness records authoritative cost/token data instead of zeros:

```bash
export AGENT_COST_USD=2.34
export AGENT_COST_SOURCE=devin_dashboard
export AGENT_TOKENS_INPUT=45000
export AGENT_TOKENS_OUTPUT=8000
```

If you don't have these numbers, that's fine — leave them and the row will
record `cost_usd_estimate=0` / `cost_source=operator_reported`.

---

## Running with `AGENT=patch` (agent ran elsewhere)

If you ran your agent in a separate environment (Devin cloud, ChatGPT,
remote Cursor, ...) and now have only a `git diff`:

```bash
# Save the diff per (config, instance, run_idx) and let the harness resolve it.
mkdir -p ~/devin-patches
cat > ~/devin-patches/A-sympy__sympy-20212-1.diff <<'EOF'
diff --git a/sympy/core/numbers.py b/sympy/core/numbers.py
...
EOF

export AGENT=patch
export AGENT_NAME=devin-cloud
export PATCHES_DIR=~/devin-patches

cd benchmark
./run.sh all sympy__sympy-20212 1
```

The harness reads `$PATCHES_DIR/<CFG>-<INST>-<IDX>.diff` for each run.
Missing files are recorded as `resolved=false` with `cost_source=missing_patch_file`.

Or, for a one-off run:

```bash
AGENT=patch PATCH_FILE=/path/to/fix.diff ./run.sh A sympy__sympy-20212 1
```

---

## Multi-machine fairness

To compare configurations across machines you control:

1. Pick a fixed `BENCHMARK_MODEL` and `BENCHMARK_MAX_BUDGET_USD` for the
   whole study. Use the same values on every machine.
2. Run `./run.sh all <inst_id> N` (N≥5) on every machine.
3. Collect each machine's `benchmark/reports/report.csv`.
4. Merge:
   ```bash
   head -n1 m1/report.csv > combined.csv
   tail -n+2 -q m*/report.csv >> combined.csv
   ```
5. Pivot on `(config, agent, model)`. Look at `resolved` (binary),
   `cost_usd_estimate` (continuous), and `duration_seconds`. With N≥5 the
   per-config means are stable enough to compare.

---

## Adding a new agent adapter

Drop a new file at `benchmark/agents/<name>.sh` that exports four functions:

```bash
agent_name()          { echo "<name>"; }
agent_default_model() { echo "<your-model>"; }
agent_check()         { ...; }   # rc=0 means the agent is usable here
agent_run() {
    # $1 workspace_dir  $2 prompt_file  $3 log_dir  $4 venv_python
    # $5 max_budget     $6 max_turns    $7 extra_flags  $8 model
    # Must write $3/agent_meta.json before returning. Use emit_agent_meta.
    ...
}
```

`emit_agent_meta` (in `agents/_lib.sh`) is the recommended way to produce
the standardized `agent_meta.json` so `run.sh` can merge results uniformly.

See `agents/claude-code.sh`, `agents/manual.sh`, and `agents/patch.sh` for
concrete examples.
