#!/usr/bin/env python3
"""Headless release gate. Runs fixed scenarios and exits non-zero on failure.

The Simulator stays closed. Integrity runs first. A weakened or deleted eval
skips scenario commands so a rewritten case cannot bless itself.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import qa_lib


def write_report(report: dict, path: str) -> None:
    payload = json.dumps(report, indent=2, sort_keys=True) + "\n"
    if path == "-":
        sys.stdout.write(payload)
        return
    target = Path(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    temporary = target.with_suffix(target.suffix + ".tmp")
    temporary.write_text(payload, encoding="utf-8")
    temporary.replace(target)


def run(root: Path, base_ref: str, report_path: str, repo: Path | None = None) -> int:
    # Human switch for a reviewed golden edit. There is no CLI flag.
    allow_golden = os.environ.get("IOS_QA_ALLOW_GOLDEN_UPDATE") == "1"
    if allow_golden:
        print("ios-qa-gate: golden update override is on; case files stay locked", file=sys.stderr)
    try:
        failures = qa_lib.check_integrity(root, base_ref, repo=repo, allow_golden=allow_golden)
        scenarios: list[dict] = []
        if not failures:
            scale = qa_lib.timeout_scale()
            repo_path = (repo or qa_lib.git_repo(root)).resolve()
            for scenario in qa_lib.load_scenarios(root):
                scenarios.append(qa_lib.run_scenario(scenario, repo_path, scale))
    except qa_lib.IntegrityError as exc:
        print(f"ios-qa-gate: {exc}", file=sys.stderr)
        return 2

    scenario_failed = any(not item["ok"] for item in scenarios)
    ok = not failures and not scenario_failed
    report = qa_lib.build_report(
        ok=ok,
        base_ref=base_ref,
        root=root.resolve(),
        integrity_failures=failures,
        scenarios=scenarios,
    )
    report["golden_update"] = allow_golden
    write_report(report, report_path)
    total = report["summary"]["total"]
    passed = report["summary"]["passed"]
    line = f"ios-qa-gate: {'ok' if ok else 'fail'} {passed}/{total}"
    if failures:
        line += f" integrity={len(failures)}"
    print(line, file=sys.stderr if report_path == "-" else sys.stdout)
    return 0 if ok else 1


def run_example(report_path: str) -> int:
    source = Path(__file__).resolve().parent.parent / "assets" / "example-qa"
    if not source.is_dir():
        print(f"ios-qa-gate: missing example at {source}", file=sys.stderr)
        return 2
    temporary = Path(tempfile.mkdtemp(prefix="ios-qa-example-"))
    try:
        shutil.copytree(source, temporary, dirs_exist_ok=True)
        _commit(temporary)
        return run(temporary, "HEAD", report_path, repo=temporary)
    except qa_lib.IntegrityError as exc:
        print(f"ios-qa-gate: {exc}", file=sys.stderr)
        return 2
    finally:
        shutil.rmtree(temporary, ignore_errors=True)


def _commit(repo: Path) -> None:
    commands = [
        ["git", "init", "-q", "-b", "main"],
        ["git", "config", "user.email", "ios-qa-loop@example.com"],
        ["git", "config", "user.name", "ios-qa-loop"],
        ["git", "add", "."],
        ["git", "-c", "commit.gpgsign=false", "commit", "-q", "-m", "example qa"],
    ]
    for command in commands:
        proc = subprocess.run(command, cwd=repo, capture_output=True, text=True)
        if proc.returncode != 0:
            raise qa_lib.IntegrityError(proc.stderr.strip() or "git commit failed for example")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run the iOS QA release gate.")
    parser.add_argument("--root", type=Path, help="App qa directory")
    parser.add_argument("--base-ref", help="Git ref the eval set is locked to")
    parser.add_argument("--report", default="ios-qa-report.json", help="JSON report path, or - for stdout")
    parser.add_argument("--repo", type=Path, help="Git working tree, if it is not the qa root's repo")
    parser.add_argument(
        "--example",
        action="store_true",
        help="Run the bundled generic example in a temporary git repo",
    )
    args = parser.parse_args(argv)
    if args.example:
        return run_example(args.report)
    if args.root is None or not args.base_ref:
        parser.error("--root and --base-ref are required")
    return run(args.root, args.base_ref, args.report, repo=args.repo)


if __name__ == "__main__":
    sys.exit(main())
