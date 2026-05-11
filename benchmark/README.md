# devin-claude benchmark harness

Compare three harness configurations on the same task, on as many machines as
you like, with auto-scoring. **Agent-agnostic** — run with Claude Code, Devin,
Cursor, ChatGPT, Aider, OpenHands, or any other AI coding agent (see
[`PROTOCOL.md`](./PROTOCOL.md)).

## What it measures

Three configurations are tested on the same SWE-Bench Lite instance(s):

| Config | Scaffolding | What's dropped into the workspace |
|:-:|---|---|
| **A** | None (control) | nothing — `claude --bare` skips hooks + CLAUDE.md auto-discovery |
| **B** | Infrastructure only | `.mcp.json` (serena) + a 5-line `CLAUDE.md` |
| **C** | Full devin-claude | `.claude/{settings.json, commands/*, skills/planning-with-files/*}` + full `CLAUDE.md` + `AGENTS.md` + `.mcp.json` |

The hypothesis under test (from `docs/ARCHITECTURE.md`):

> Devin / LangGraph approach: heavy scaffolding, explicit planner, state graph.
> Claude Code approach: minimal scaffolding, trust the model.
> *Which one wins given a sufficiently strong base model (Opus 4.7)?*

`A` is the Claude Code position. `C` is the Devin position. `B` is the middle
ground — infrastructure only, no decision scaffolding. Comparing A vs B vs C
isolates the contribution of each scaffolding layer.

## Auto-scoring

Each run records:
- `fail_to_pass_passed` — does the hidden regression test pass after the agent's fix?
- `pass_to_pass_sample_passed` — do a few pre-existing tests still pass?
- `resolved` = both of the above (this is the SWE-Bench definition of success)
- `duration_seconds`, `turns_assistant`, `agent_diff_lines`
- `tokens_{input,output,cache_read,cache_creation}` and `cost_usd_estimate`
  (uses authoritative cost when the agent reports it, otherwise Opus 4.7 pricing per-token)
- `agent`, `model`, `cost_source` (for reproducibility & auditability)

`score.py` aggregates `logs/*/summary.json` into `reports/report.{csv,md,json}`.
Reports from multiple machines are mergeable: `cat machineA/report.csv machineB/report.csv | sort -u > combined.csv`.

## Quick start

Prerequisites: `git`, `curl`, `bash`, Node ≥ 18. Linux/macOS supported;
Windows via WSL. Each agent has its own requirements (see
[`PROTOCOL.md`](./PROTOCOL.md)).

### Option 1 — fully automated with Claude Code (default)

```bash
git clone https://github.com/thanhtinpro/devin-claude
cd devin-claude
./start.sh                            # install the four cores (uv, bun, serena, claude-mem)
cd benchmark
./setup.sh                            # clone target repos, build per-instance venvs, sanity-check
export ANTHROPIC_API_KEY=sk-...
./run.sh all sympy__sympy-20212 1     # 1 run × 3 configs = 3 runs (~6–15 minutes)
python3 score.py                      # writes reports/report.{csv,md,json}
```

### Option 2 — any other agent (Devin / Cursor / ChatGPT / Aider / OpenHands / ...)

Use the operator-driven `manual` adapter — no API key needed by the harness.

```bash
cd devin-claude/benchmark
./setup.sh

export AGENT=manual
export AGENT_NAME=devin               # any label: "cursor-opus", "chatgpt-o3", "aider-sonnet", ...
./run.sh all sympy__sympy-20212 1
```

The harness prepares one workspace at a time, prints its path and the prompt,
then pauses at a `manual>` prompt. Run your agent against that workspace in
another terminal/session, then type `d` (done) to score and move to the next
config. See [`PROTOCOL.md`](./PROTOCOL.md) for the full workflow.

### Option 3 — agent ran elsewhere; you only have a diff file

```bash
export AGENT=patch
export AGENT_NAME=devin-cloud
export PATCHES_DIR=~/devin-patches    # contains <CFG>-<INST>-<IDX>.diff files
./run.sh all sympy__sympy-20212 1
```

Useful for Devin cloud runs, ChatGPT one-shots, or any setup where the agent
is not on the same machine as the harness.

To get statistically useful signal, run more iterations:

```bash
./run.sh all sympy__sympy-20212 5     # 5 runs × 3 configs = 15 runs per instance
```

To run on multiple instances:

```bash
./run.sh all all 3                    # all instances × all configs × 3 runs
```

## Cost guardrails (claude-code adapter)

Each `claude-code` run is hard-capped by Claude Code itself (passed on the CLI):

- `--max-budget-usd 1.5` (default; override with `BENCHMARK_MAX_BUDGET_USD`)
- `--max-turns 60` (default; override with `BENCHMARK_MAX_TURNS`)

A worst-case 3-config × 1-instance × 1-run benchmark is bounded by **\$4.50**.
In practice runs cost well below the cap; `score.py` prints actual usage.

For other agents these caps are advisory only — the operator is responsible
for staying within budget.

## Switching the model

```bash
BENCHMARK_MODEL=sonnet ./run.sh all sympy__sympy-20212 5
```

Useful for cheap dry-runs (Sonnet 4.5 is ~5x cheaper than Opus 4.7).

## Running on multiple machines

The point of running on multiple machines is to remove single-machine noise
(network jitter, transient model load, lucky random sampling). Recommended
protocol:

1. Each machine runs the *same* command:
   ```bash
   ./run.sh all sympy__sympy-20212 5
   python3 score.py
   ```
2. Upload `reports/report.csv` from each machine to a shared location.
3. Concatenate and re-aggregate:
   ```bash
   # On the aggregator machine:
   head -n 1 reports/report.csv > combined.csv
   tail -n +2 -q machine_*/report.csv >> combined.csv
   ```
4. Inspect the combined CSV in your tool of choice. Pivot on `config`.

## Adding instances

Each instance is a directory under `instances/` containing four files. To add
e.g. `psf__requests-863`:

```bash
mkdir -p instances/psf__requests-863
# Use SWE-Bench Lite metadata (princeton-nlp/SWE-bench_Lite on HuggingFace):
cat > instances/psf__requests-863/metadata.json <<'EOF'
{
  "instance_id": "psf__requests-863",
  "repo": "psf/requests",
  "base_commit": "a0df2cbb10419037d11d04352b3175405ab52941",
  "version": "0.14",
  "python_version": "3.8",
  "FAIL_TO_PASS": ["tests/test_requests.py::RequestsTestSuite::test_nonurlencoded_postdata"],
  "PASS_TO_PASS_SAMPLE": [
    "tests/test_requests.py::RequestsTestSuite::test_BASICAUTH_HTTP_200_OK_GET"
  ],
  "install_command": "pip install pytest && pip install -e .",
  "test_command": "python -m pytest {test_id} -x --tb=short",
  "source": "princeton-nlp/SWE-bench_Lite"
}
EOF
# Then drop the problem.txt, test_patch.diff, and golden_patch.diff into the same dir.
```

`./setup.sh` will pick it up automatically.

## Limitations

- `n=1` is barely a signal. Aim for `n>=5` per (config, instance) for any
  conclusion. Aim for multiple instances if you want to generalize.
- We approximate cost with **published Opus 4.7 pricing**. Actual billing may
  differ slightly. Use `cost_usd_estimate` as a relative not absolute measure.
- `claude-mem`'s benefit (cross-session memory) does **not** show up in a
  single-shot benchmark — its hooks have nothing to inject. To see its effect,
  test multi-task sequential workflows instead. This harness intentionally
  does not.
- Devin numbers in `score.py` are quoted from public reports
  (`Devin 2.0 SWE-Bench Verified ≈ 51%`, `Claude Code + Opus 4.5 ≈ 81%`).
  They are not produced by this harness. Treat them as rough reference only.

## File layout

```
benchmark/
├── README.md             this file
├── setup.sh              one-time setup
├── run.sh                runner: ./run.sh <A|B|C|all> <instance|all> [num_runs]
├── score.py              aggregator: produces reports/report.{csv,md,json}
├── configs/
│   ├── A.sh              raw — claude --bare, nothing dropped in workspace
│   ├── B.sh              lite — minimal CLAUDE.md + serena MCP
│   └── C.sh              full — vendor the harness from the repo root
├── instances/
│   └── <instance_id>/
│       ├── metadata.json
│       ├── problem.txt
│       ├── test_patch.diff
│       └── golden_patch.diff   (reference only; NOT shown to the agent)
├── .targets/             gitignored — cloned repos + venvs created by setup.sh
├── .runs/                gitignored — per-run worktrees
├── logs/                 gitignored — per-run logs + summary.json
└── reports/              gitignored — score.py output
```
