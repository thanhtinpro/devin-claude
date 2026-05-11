#!/usr/bin/env python3
"""
score.py — aggregate benchmark/logs/*/summary.json into a CSV + markdown report.

Usage:
    python3 score.py [--logs-dir logs] [--out-dir reports]

Produces:
    reports/report.csv      one row per run
    reports/report.md       markdown summary with per-config aggregates
    reports/report.json     machine-readable aggregate

Designed so multiple machines can each upload their reports/ and a simple
concatenation (cat report.csv | sort -u > combined.csv) gives a fair
multi-machine comparison.

Stdlib-only; no extra deps.
"""
from __future__ import annotations
import argparse
import csv
import json
import pathlib
import statistics
import sys
from typing import Any


def load_runs(logs_dir: pathlib.Path) -> list[dict[str, Any]]:
    runs: list[dict[str, Any]] = []
    for p in sorted(logs_dir.glob("*/summary.json")):
        try:
            runs.append(json.loads(p.read_text()))
        except Exception as e:
            print(f"warn: could not parse {p}: {e}", file=sys.stderr)
    return runs


def csv_columns() -> list[str]:
    return [
        "config",
        "config_description",
        "instance",
        "run_index",
        "agent",
        "model",
        "duration_seconds",
        "agent_exit_code",
        "test_patch_apply_failed",
        "fail_to_pass_passed",
        "pass_to_pass_sample_passed",
        "resolved",
        "agent_diff_lines",
        "turns_assistant",
        "cost_usd_estimate",
        "cost_source",
        "tokens_input",
        "tokens_output",
        "tokens_cache_read",
        "tokens_cache_creation",
    ]


def row_for_csv(r: dict[str, Any]) -> dict[str, Any]:
    tokens = r.get("tokens", {}) or {}
    out = {k: r.get(k) for k in csv_columns()}
    out["tokens_input"]          = tokens.get("input")
    out["tokens_output"]         = tokens.get("output")
    out["tokens_cache_read"]     = tokens.get("cache_read")
    out["tokens_cache_creation"] = tokens.get("cache_creation")
    return out


def write_csv(runs: list[dict[str, Any]], out_path: pathlib.Path) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with out_path.open("w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=csv_columns())
        w.writeheader()
        for r in runs:
            w.writerow(row_for_csv(r))


def pct(n: int, total: int) -> str:
    if total == 0:
        return "n/a"
    return f"{100.0 * n / total:5.1f}%"


def aggregate(runs: list[dict[str, Any]]) -> dict[str, Any]:
    by_config: dict[str, list[dict[str, Any]]] = {}
    for r in runs:
        by_config.setdefault(r["config"], []).append(r)

    summary: dict[str, Any] = {"per_config": {}}
    for cfg, rs in by_config.items():
        n = len(rs)
        resolved = sum(1 for r in rs if r.get("resolved"))
        ftp_pass = sum(1 for r in rs if r.get("fail_to_pass_passed"))
        ptp_pass = sum(1 for r in rs if r.get("pass_to_pass_sample_passed"))
        durations = [r["duration_seconds"] for r in rs if "duration_seconds" in r]
        costs     = [r["cost_usd_estimate"] for r in rs if "cost_usd_estimate" in r]
        turns     = [r["turns_assistant"] for r in rs if "turns_assistant" in r]
        summary["per_config"][cfg] = {
            "n_runs": n,
            "resolved": resolved,
            "resolved_rate": resolved / n if n else 0.0,
            "fail_to_pass_pass_rate": ftp_pass / n if n else 0.0,
            "pass_to_pass_sample_rate": ptp_pass / n if n else 0.0,
            "mean_duration_seconds": statistics.mean(durations) if durations else 0.0,
            "mean_cost_usd": statistics.mean(costs) if costs else 0.0,
            "mean_turns": statistics.mean(turns) if turns else 0.0,
            "config_description": rs[0].get("config_description", ""),
        }
    summary["total_runs"]        = len(runs)
    summary["total_resolved"]    = sum(1 for r in runs if r.get("resolved"))
    summary["total_cost_usd"]    = sum(r.get("cost_usd_estimate", 0.0) for r in runs)
    summary["instances_covered"] = sorted({r["instance"] for r in runs})
    summary["models_used"]       = sorted({r["model"] for r in runs if "model" in r})
    summary["agents_used"]       = sorted({r.get("agent", "unknown") for r in runs})
    return summary


def write_markdown(runs: list[dict[str, Any]], agg: dict[str, Any], out_path: pathlib.Path) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    lines: list[str] = []
    lines.append("# devin-claude benchmark report")
    lines.append("")
    lines.append(f"- Total runs: **{agg['total_runs']}**")
    lines.append(f"- Total resolved (FAIL_TO_PASS + PASS_TO_PASS_SAMPLE both pass): **{agg['total_resolved']}**")
    lines.append(f"- Total estimated cost: **${agg['total_cost_usd']:.4f} USD**")
    lines.append(f"- Instances: `{', '.join(agg['instances_covered'])}`")
    lines.append(f"- Agents: `{', '.join(agg['agents_used'])}`")
    lines.append(f"- Models: `{', '.join(agg['models_used'])}`")
    lines.append("")

    lines.append("## Per-config aggregates")
    lines.append("")
    lines.append("| Config | Description | n | Resolved | FAIL_TO_PASS pass | PASS_TO_PASS pass | Mean cost | Mean dur | Mean turns |")
    lines.append("|:-:|---|--:|:-:|:-:|:-:|--:|--:|--:|")
    for cfg in sorted(agg["per_config"].keys()):
        c = agg["per_config"][cfg]
        lines.append(
            f"| **{cfg}** | {c['config_description']} | "
            f"{c['n_runs']} | "
            f"{c['resolved']}/{c['n_runs']} ({c['resolved_rate']*100:.1f}%) | "
            f"{pct(int(round(c['fail_to_pass_pass_rate']*c['n_runs'])), c['n_runs'])} | "
            f"{pct(int(round(c['pass_to_pass_sample_rate']*c['n_runs'])), c['n_runs'])} | "
            f"${c['mean_cost_usd']:.4f} | "
            f"{c['mean_duration_seconds']:.0f}s | "
            f"{c['mean_turns']:.1f} |"
        )

    lines.append("")
    lines.append("## Per-run rows")
    lines.append("")
    lines.append("| Config | Instance | Run | Resolved | FtP | PtP | Diff lines | Cost | Dur (s) | Turns |")
    lines.append("|:-:|:--|--:|:-:|:-:|:-:|--:|--:|--:|--:|")
    for r in sorted(runs, key=lambda x: (x["instance"], x["config"], x["run_index"])):
        tick = "OK" if r.get("resolved") else "X"
        ftp  = "OK" if r.get("fail_to_pass_passed") else "X"
        ptp  = "OK" if r.get("pass_to_pass_sample_passed") else "X"
        lines.append(
            f"| {r['config']} | `{r['instance']}` | {r['run_index']} | {tick} | {ftp} | {ptp} | "
            f"{r.get('agent_diff_lines','')} | ${r.get('cost_usd_estimate',0):.4f} | "
            f"{r.get('duration_seconds','')} | {r.get('turns_assistant','')} |"
        )

    lines.append("")
    lines.append("## Comparison hints")
    lines.append("")
    lines.append("- **A vs B** answers: does *infrastructure-only* scaffolding (CLAUDE.md + serena) help over raw Claude Code?")
    lines.append("- **B vs C** answers: does *decision scaffolding* (planning-with-files SKILL + slash commands + permissive settings) add value on top of infrastructure?")
    lines.append("- **A vs C** is the cumulative effect of the full `devin-claude` harness.")
    lines.append("- Reference: published Devin 2.0 SWE-Bench Verified pass rate is ≈ 51%; Claude Code + Opus 4.5 ≈ 81%. Compare against these only at large `n`.")
    lines.append("")
    lines.append("Larger `n` is better. The harness ships an `n=1` smoke test; aim for `n>=5` per (config, instance) for any conclusion.")

    out_path.write_text("\n".join(lines) + "\n")


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[1])
    ap.add_argument("--logs-dir", default="logs", help="directory of per-run logs (default: logs)")
    ap.add_argument("--out-dir",  default="reports", help="output directory (default: reports)")
    args = ap.parse_args(argv)

    here    = pathlib.Path(__file__).resolve().parent
    logs    = (here / args.logs_dir).resolve()
    out_dir = (here / args.out_dir).resolve()

    runs = load_runs(logs)
    if not runs:
        print(f"no runs found under {logs}/*/summary.json", file=sys.stderr)
        return 1

    agg = aggregate(runs)
    out_dir.mkdir(parents=True, exist_ok=True)
    write_csv(runs, out_dir / "report.csv")
    write_markdown(runs, agg, out_dir / "report.md")
    (out_dir / "report.json").write_text(json.dumps({"runs": runs, "aggregate": agg}, indent=2))

    print(f"wrote {out_dir / 'report.csv'}")
    print(f"wrote {out_dir / 'report.md'}")
    print(f"wrote {out_dir / 'report.json'}")
    print()
    print((out_dir / "report.md").read_text())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
