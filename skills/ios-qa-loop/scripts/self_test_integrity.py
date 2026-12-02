#!/usr/bin/env python3
"""Show the integrity checker passing on a clean tree and failing on edits.

Untouched evals pass. Deleting a case file, removing a case id, loosening an
assertion, or rewriting the manifest to hide that edit all fail.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import qa_lib


SCRIPT = Path(__file__).resolve().parent
CHECK = SCRIPT / "check_eval_integrity.py"
GATE = SCRIPT / "run_gate.py"
COMPACT = SCRIPT / "compact_tree.py"
LLM = SCRIPT / "llm_complete.py"
DEVICE = SCRIPT / "device_pass.sh"


def fail(message: str) -> None:
    print(f"self_test_integrity: {message}", file=sys.stderr)
    sys.exit(1)


def write_json(path: Path, payload: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def git(repo: Path, *args: str) -> None:
    proc = subprocess.run(["git", *args], cwd=repo, capture_output=True, text=True)
    if proc.returncode != 0:
        fail(f"git {' '.join(args)}: {proc.stderr.strip()}")


def restore(repo: Path) -> None:
    git(repo, "checkout", "--", ".")
    git(repo, "clean", "-fd", "-q")


def run_check(repo: Path, qa: Path, *extra: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(CHECK), "--root", str(qa), "--base-ref", "HEAD", *extra],
        cwd=repo,
        capture_output=True,
        text=True,
    )


def expect_ok(proc: subprocess.CompletedProcess[str], label: str) -> None:
    if proc.returncode != 0:
        fail(f"{label} expected exit 0, got {proc.returncode}\n{proc.stderr}\n{proc.stdout}")


def expect_fail(proc: subprocess.CompletedProcess[str], label: str, needle: str) -> None:
    if proc.returncode == 0:
        fail(f"{label} expected a non-zero exit")
    if needle not in proc.stderr:
        fail(f"{label} stderr missing {needle!r}\n{proc.stderr}")


def build_fixture(repo: Path) -> Path:
    qa = repo / "qa"
    write_json(
        qa / "cases" / "keep.json",
        {
            "id": "keep",
            "title": "Kept",
            "assertions": [
                {"path": "count", "op": "eq", "value": 1},
                {"path": "floor", "op": "gte", "value": 10},
            ],
            "end_state": {"count": 1, "floor": 10},
            "tool_calls": [{"tool": "tree"}, {"tool": "tap-id", "id": "Save"}],
        },
    )
    write_json(
        qa / "cases" / "drop-me.json",
        {
            "id": "drop-me",
            "title": "Deleted in the failing check",
            "assertions": [{"path": "ok", "op": "eq", "value": True}],
            "end_state": {"ok": True},
            "tool_calls": [{"tool": "tree"}],
        },
    )
    write_json(
        qa / "cases" / "bundle.json",
        {
            "cases": [
                {
                    "id": "bundled-a",
                    "assertions": [{"path": "n", "op": "eq", "value": 1}],
                    "end_state": {"n": 1},
                    "tool_calls": [{"tool": "tree"}],
                },
                {
                    "id": "bundled-b",
                    "assertions": [{"path": "n", "op": "eq", "value": 2}],
                    "end_state": {"n": 2},
                    "tool_calls": [{"tool": "tree"}, {"tool": "key", "name": "return"}],
                },
            ]
        },
    )
    write_json(
        qa / "golden" / "hand.json",
        {
            "id": "hand",
            "title": "Hand checked",
            "assertions": [{"path": "hand", "op": "eq", "value": True}],
            "end_state": {"hand": True},
            "tool_calls": [{"tool": "tree"}],
        },
    )
    files = {}
    for rel in qa_lib.iter_eval_files(qa):
        files[rel] = qa_lib.sha256_bytes((qa / rel).read_bytes())
    (qa / "manifest.json").write_text(
        qa_lib.dump_manifest(qa_lib.canonical_manifest(files)), encoding="utf-8"
    )
    return qa


def load_keep(qa: Path) -> dict:
    return json.loads((qa / "cases" / "keep.json").read_text(encoding="utf-8"))


def check_scripts_are_generic() -> None:
    needle = "no" + "ri"
    for path in SCRIPT.glob("*"):
        if not path.is_file():
            continue
        text = path.read_text(encoding="utf-8", errors="replace").lower()
        if needle in text:
            fail(f"{path.name} hardcodes {needle}")


def check_compact() -> None:
    payload = {
        "screen": {"w": 393, "h": 852},
        "elements": [
            {
                "type": "Button",
                "label": "Continue",
                "identifier": "continue",
                "nx": 0.2,
                "ny": 0.7,
                "nw": 0.6,
                "nh": 0.1,
                "hittable": True,
                "enabled": True,
            },
            {
                "type": "StaticText",
                "label": "x" * 500,
                "identifier": "",
                "nx": 0,
                "ny": 0,
                "nw": 1,
                "nh": 0.1,
                "hittable": True,
                "enabled": True,
            },
        ],
    }
    proc = subprocess.run(
        [sys.executable, str(COMPACT)],
        input=json.dumps(payload),
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        fail(proc.stderr)
    if "Continue" not in proc.stdout or "id=continue" not in proc.stdout:
        fail(f"compact output missing the button\n{proc.stdout}")
    if len(proc.stdout) > len(json.dumps(payload)) or "xxxx" in proc.stdout:
        fail("compact output kept the raw tree or the unlabeled static text")


def check_llm_config() -> None:
    env = os.environ.copy()
    env.pop("IOS_QA_BASE_URL", None)
    env.pop("IOS_QA_MODEL", None)
    env.pop("IOS_QA_API_KEY", None)
    proc = subprocess.run(
        [sys.executable, str(LLM), "--print-config"],
        capture_output=True,
        text=True,
        env=env,
    )
    if proc.returncode != 0:
        fail(proc.stderr)
    if "lm-studio" in proc.stdout:
        fail("print-config leaked the API key")
    payload = json.loads(proc.stdout)
    if payload["base_url"] != "http://127.0.0.1:1234/v1" or payload["model"] != "local-model":
        fail(f"unexpected endpoint config {payload}")
    if payload["api_key_set"] is not True:
        fail("api key should be set by the LM Studio default")


def check_device_scale() -> None:
    env = os.environ.copy()
    env["IOS_QA_TIMEOUT_SCALE"] = "5"
    env["IOS_QA_DEVICE_TIMEOUT"] = "10"
    proc = subprocess.run([str(DEVICE), "--dry-run"], capture_output=True, text=True, env=env)
    if proc.returncode != 0:
        fail(proc.stderr)
    if "budget 50s" not in proc.stdout:
        fail(f"device scale mismatch\n{proc.stdout}")


def check_example_gate() -> None:
    report = Path(tempfile.mkdtemp(prefix="ios-qa-report-")) / "report.json"
    proc = subprocess.run(
        [sys.executable, str(GATE), "--example", "--report", str(report)],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        fail(f"example gate failed\n{proc.stderr}\n{proc.stdout}")
    payload = json.loads(report.read_text(encoding="utf-8"))
    if payload["ok"] is not True or payload["simulator"] is not False:
        fail(f"example report not ok: {payload}")
    command = next(item for item in payload["scenarios"] if item["id"] == "sample-command")
    if command["tool_call_count"] != 2 or not isinstance(command["latency_ms"], (int, float)):
        fail(f"example command scenario missing measurements: {command}")
    if command["end_state"] != {"ready": True, "items": ["a"]}:
        fail(f"example end state drifted: {command['end_state']}")


def main() -> int:
    check_scripts_are_generic()
    check_compact()
    check_llm_config()
    check_device_scale()

    repo = Path(tempfile.mkdtemp(prefix="ios-qa-self-test-"))
    try:
        git(repo, "init", "-q", "-b", "main")
        git(repo, "config", "user.email", "ios-qa-loop@example.com")
        git(repo, "config", "user.name", "ios-qa-loop")
        qa = build_fixture(repo)
        git(repo, "add", ".")
        git(repo, "-c", "commit.gpgsign=false", "commit", "-q", "-m", "lock evals")

        expect_ok(run_check(repo, qa), "untouched")

        report = repo / "report.json"
        gate = subprocess.run(
            [sys.executable, str(GATE), "--root", str(qa), "--base-ref", "HEAD", "--report", str(report)],
            cwd=repo,
            capture_output=True,
            text=True,
        )
        expect_ok(gate, "gate untouched")
        payload = json.loads(report.read_text(encoding="utf-8"))
        if payload["summary"]["total"] != 5 or payload["summary"]["passed"] != 5:
            fail(f"gate summary {payload['summary']}")
        keep = next(item for item in payload["scenarios"] if item["id"] == "keep")
        if keep["tool_call_count"] != 2 or keep["end_state"]["count"] != 1:
            fail(f"gate did not record the keep scenario: {keep}")
        if keep["latency_ms"] < 0:
            fail("negative latency")

        restore(repo)
        (qa / "cases" / "drop-me.json").unlink()
        expect_fail(run_check(repo, qa), "deleted file", "deleted file cases/drop-me.json")
        deleted_gate = subprocess.run(
            [sys.executable, str(GATE), "--root", str(qa), "--base-ref", "HEAD", "--report", str(report)],
            cwd=repo,
            capture_output=True,
            text=True,
        )
        if deleted_gate.returncode == 0:
            fail("gate passed after a deleted eval")
        deleted_report = json.loads(report.read_text(encoding="utf-8"))
        if deleted_report["scenarios"]:
            fail("gate ran scenarios after an integrity failure")

        restore(repo)
        keep_case = load_keep(qa)
        keep_case["assertions"][0] = {"path": "count", "op": "exists"}
        write_json(qa / "cases" / "keep.json", keep_case)
        expect_fail(run_check(repo, qa), "op loosened", "loosened assertion")

        restore(repo)
        keep_case = load_keep(qa)
        keep_case["assertions"][1]["value"] = 1
        write_json(qa / "cases" / "keep.json", keep_case)
        expect_fail(run_check(repo, qa), "bound loosened", "loosened assertion")

        restore(repo)
        keep_case = load_keep(qa)
        keep_case["assertions"] = [keep_case["assertions"][0]]
        write_json(qa / "cases" / "keep.json", keep_case)
        expect_fail(run_check(repo, qa), "removed assertion", "loosened assertion")

        restore(repo)
        bundle = json.loads((qa / "cases" / "bundle.json").read_text(encoding="utf-8"))
        bundle["cases"] = [bundle["cases"][0]]
        write_json(qa / "cases" / "bundle.json", bundle)
        expect_fail(run_check(repo, qa), "removed case", "removed case cases/bundle.json id=bundled-b")

        restore(repo)
        keep_case = load_keep(qa)
        keep_case["assertions"][0]["value"] = 0
        write_json(qa / "cases" / "keep.json", keep_case)
        expect_fail(run_check(repo, qa), "modified assertion", "modified assertion")

        restore(repo)
        keep_case = load_keep(qa)
        keep_case["assertions"][0] = {"path": "count", "op": "gte", "value": 100}
        write_json(qa / "cases" / "keep.json", keep_case)
        stricter = run_check(repo, qa)
        expect_fail(stricter, "stricter bound is still an edit", "modified assertion")
        if "loosened assertion" in stricter.stderr:
            fail(f"a stricter bound was called loosened\n{stricter.stderr}")

        restore(repo)
        write_json(
            qa / "cases" / "new-one.json",
            {
                "id": "new-one",
                "title": "Added",
                "assertions": [{"path": "n", "op": "eq", "value": 3}],
                "end_state": {"n": 3},
                "tool_calls": [{"tool": "tree"}],
            },
        )
        expect_ok(run_check(repo, qa), "appended case file")

        restore(repo)
        golden = json.loads((qa / "golden" / "hand.json").read_text(encoding="utf-8"))
        golden["title"] = "Edited by the agent"
        write_json(qa / "golden" / "hand.json", golden)
        expect_fail(run_check(repo, qa), "golden edit", "golden set changed golden/hand.json")

        restore(repo)
        keep_case = load_keep(qa)
        keep_case["assertions"][0] = {"path": "count", "op": "exists"}
        write_json(qa / "cases" / "keep.json", keep_case)
        manifest = json.loads((qa / "manifest.json").read_text(encoding="utf-8"))
        manifest["files"]["cases/keep.json"] = qa_lib.sha256_bytes(
            (qa / "cases" / "keep.json").read_bytes()
        )
        write_json(qa / "manifest.json", manifest)
        hidden = run_check(repo, qa)
        expect_fail(hidden, "rewritten manifest", "loosened assertion")
        if "manifest hash mismatch cases/keep.json" not in hidden.stderr:
            fail(f"rewritten manifest was trusted\n{hidden.stderr}")

        restore(repo)
        golden = json.loads((qa / "golden" / "hand.json").read_text(encoding="utf-8"))
        golden["title"] = "Human retitle"
        write_json(qa / "golden" / "hand.json", golden)
        expect_ok(
            run_check(repo, qa, "--allow-golden-update", "--write-manifest"),
            "human golden update",
        )
        expect_fail(run_check(repo, qa), "golden still dirty vs base", "golden set changed")

        restore(repo)
        keep_case = load_keep(qa)
        keep_case["assertions"][1]["value"] = 0
        write_json(qa / "cases" / "keep.json", keep_case)
        expect_fail(
            run_check(repo, qa, "--allow-golden-update"),
            "override does not excuse a case",
            "loosened assertion",
        )
    finally:
        shutil.rmtree(repo, ignore_errors=True)

    check_example_gate()
    print("self_test_integrity ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
