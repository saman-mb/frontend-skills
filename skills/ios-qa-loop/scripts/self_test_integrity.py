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


def run_compact(payload: object, *args: str, env: dict[str, str] | None = None, path: Path | None = None) -> subprocess.CompletedProcess[str]:
    command = [sys.executable, str(COMPACT), *args]
    if path is not None:
        command.append(str(path))
        proc = subprocess.run(command, capture_output=True, text=True, env=env)
    else:
        proc = subprocess.run(command, input=json.dumps(payload), capture_output=True, text=True, env=env)
    if proc.returncode != 0:
        fail(f"compact_tree {' '.join(args)} failed\n{proc.stderr}")
    return proc


def check_compact() -> None:
    button = {
        "type": "Button",
        "label": "Continue",
        "identifier": "continue",
        "nx": 0.2,
        "ny": 0.7,
        "nw": 0.6,
        "nh": 0.1,
        "hittable": True,
        "enabled": True,
    }
    lower = {
        "type": "Button",
        "label": "Back",
        "identifier": "back",
        "nx": 0.1,
        "ny": 0.1,
        "nw": 0.2,
        "nh": 0.1,
        "hittable": True,
        "enabled": True,
    }
    payload = {
        "screen": {"w": 393, "h": 852},
        "elements": [
            button,
            lower,
            {
                "type": "StaticText",
                "label": "",
                "identifier": "caption",
                "nx": 0,
                "ny": 0,
                "nw": 1,
                "nh": 0.05,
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
    proc = run_compact(payload)
    if "Continue" not in proc.stdout or "id=continue" not in proc.stdout:
        fail(f"compact output missing the button\n{proc.stdout}")
    if "caption" in proc.stdout or "xxxx" in proc.stdout:
        fail(f"static text counted as interactive\n{proc.stdout}")
    if "showing 2 of 2 interactive" not in proc.stdout:
        fail(f"interactive count drifted\n{proc.stdout}")
    if proc.stdout.index("id=back") > proc.stdout.index("id=continue"):
        fail("rows are not ordered by center")
    again = run_compact(payload)
    if proc.stdout != again.stdout:
        fail("compact output is not deterministic")

    raw = json.dumps(payload) + "\n"
    raw_proc = subprocess.run([sys.executable, str(COMPACT), "--raw"], input=raw, capture_output=True, text=True)
    if raw_proc.returncode != 0 or raw_proc.stdout != raw:
        fail("compact --raw did not echo the input")

    parsed = json.loads(run_compact(payload, "--json").stdout)
    shown_ids = [row["id"] for row in parsed["elements"]]
    if shown_ids != ["back", "continue"] or parsed["total"] != 2:
        fail(f"compact --json drifted: {parsed}")

    framed = {
        "screen": {"w": 100, "h": 200},
        "elements": [
            {
                "type": "Button",
                "label": "Go",
                "identifier": "go",
                "frame": {"x": 10, "y": 20, "w": 30, "h": 40},
                "hittable": True,
                "enabled": True,
            }
        ],
    }
    if "center=0.25,0.20" not in run_compact(framed).stdout:
        fail(f"frame fallback missed the center\n{run_compact(framed).stdout}")

    capped = os.environ.copy()
    capped["IOS_QA_MAX_ELEMENTS"] = "1"
    capped_out = run_compact(payload, env=capped).stdout
    if "showing 1 of 2 interactive" not in capped_out or "… 1 more" not in capped_out:
        fail(f"cap failed\n{capped_out}")

    tree = Path(tempfile.mkdtemp(prefix="ios-qa-tree-")) / "tree.json"
    tree.write_text(json.dumps(payload), encoding="utf-8")
    try:
        filed = subprocess.run([sys.executable, str(COMPACT), str(tree)], capture_output=True, text=True)
    finally:
        shutil.rmtree(tree.parent, ignore_errors=True)
    if filed.returncode != 0 or "id=continue" not in filed.stdout:
        fail(f"file argument failed\n{filed.stderr}\n{filed.stdout}")


def check_no_override() -> None:
    banned = ("ALLOW_GOLDEN", "allow-golden-update", "allow_golden", "write-manifest", "write_manifest")
    for path in SCRIPT.glob("*"):
        if path.name == "self_test_integrity.py" or not path.is_file():
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        for word in banned:
            if word in text:
                fail(f"{path.name} still has {word}")


def check_device_listing() -> None:
    empty = Path(tempfile.mkdtemp(prefix="ios-qa-xcrun-"))
    try:
        stub = empty / "xcrun"
        stub.write_text("#!/bin/sh\nprintf '%s\\n' 'Name Hostname Identifier State' '---- -------- ---------- -----'\n", encoding="utf-8")
        stub.chmod(0o755)
        env = os.environ.copy()
        env["PATH"] = str(empty) + os.pathsep + env.get("PATH", "")
        missing = subprocess.run([str(DEVICE), "--require"], capture_output=True, text=True, env=env)
        if missing.returncode == 0 or "no device listed" not in missing.stdout + missing.stderr:
            fail(f"--require accepted an empty device list\n{missing.stdout}\n{missing.stderr}")
        stub.write_text("#!/bin/sh\nprintf '%s\\n' 'iPhone host ABCDE-123 connected iPhone'\n", encoding="utf-8")
        listed = subprocess.run([str(DEVICE), "--require"], capture_output=True, text=True, env=env)
        if listed.returncode != 0:
            fail(f"--require rejected a listed device\n{listed.stdout}\n{listed.stderr}")
    finally:
        shutil.rmtree(empty, ignore_errors=True)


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
    check_no_override()
    check_compact()
    check_llm_config()
    check_device_scale()
    check_device_listing()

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
        write_json(
            qa / "cases" / "blank.json",
            {"id": "blank", "title": "No assertions", "assertions": [], "end_state": {}, "tool_calls": []},
        )
        expect_fail(run_check(repo, qa), "empty assertions", "empty assertions cases/blank.json id=blank")

        restore(repo)
        outside = repo.parent / f"outside-{repo.name}.json"
        outside.write_text('{"id":"linked","assertions":[{"path":"n","op":"eq","value":1}]}\n', encoding="utf-8")
        try:
            (qa / "cases" / "linked.json").symlink_to(outside)
            expect_fail(run_check(repo, qa), "symlink", "symlink escapes the repo cases/linked.json")
        finally:
            outside.unlink(missing_ok=True)

        restore(repo)
        golden = json.loads((qa / "golden" / "hand.json").read_text(encoding="utf-8"))
        golden["assertions"] = []
        golden["end_state"] = {}
        write_json(qa / "golden" / "hand.json", golden)
        manifest = json.loads((qa / "manifest.json").read_text(encoding="utf-8"))
        manifest["files"]["golden/hand.json"] = qa_lib.sha256_bytes((qa / "golden" / "hand.json").read_bytes())
        write_json(qa / "manifest.json", manifest)
        env = os.environ.copy()
        env["IOS_QA_ALLOW_GOLDEN_UPDATE"] = "1"
        overridden = subprocess.run(
            [sys.executable, str(GATE), "--root", str(qa), "--base-ref", "HEAD", "--report", str(repo / "report.json")],
            cwd=repo,
            capture_output=True,
            text=True,
            env=env,
        )
        if overridden.returncode == 0:
            fail("golden override env var turned the gate green")
        expect_fail(run_check(repo, qa), "emptied golden", "golden set changed")
        rejected = run_check(repo, qa, "--allow-golden-update", "--write-manifest")
        if rejected.returncode != 2:
            fail(f"override flags still accepted\n{rejected.stderr}")

        base = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repo, text=True).strip()
        restore(repo)
        new_case = {
            "id": "new-one",
            "title": "Merged later",
            "assertions": [{"path": "n", "op": "eq", "value": 4}],
            "end_state": {"n": 4},
            "tool_calls": [{"tool": "tree"}],
        }
        write_json(qa / "cases" / "new-one.json", new_case)
        expect_ok(run_check(repo, qa), "pull request adds a case")
        git(repo, "add", "qa")
        git(repo, "-c", "commit.gpgsign=false", "commit", "-q", "-m", "merge case without a digest")
        expect_ok(run_check(repo, qa), "next gate after merge without a digest")
        merged = subprocess.run(
            [sys.executable, str(GATE), "--root", str(qa), "--base-ref", "HEAD", "--report", str(repo / "merged.json")],
            cwd=repo,
            capture_output=True,
            text=True,
        )
        expect_ok(merged, "gate after merge without a digest")
        keep_case = load_keep(qa)
        keep_case["assertions"][0] = {"path": "count", "op": "exists"}
        write_json(qa / "cases" / "keep.json", keep_case)
        expect_fail(run_check(repo, qa), "weaken after merge", "loosened assertion")

        git(repo, "reset", "--hard", base)
        write_json(qa / "cases" / "new-one.json", new_case)
        manifest = json.loads((qa / "manifest.json").read_text(encoding="utf-8"))
        manifest["files"]["cases/new-one.json"] = qa_lib.sha256_bytes((qa / "cases" / "new-one.json").read_bytes())
        write_json(qa / "manifest.json", manifest)
        expect_ok(run_check(repo, qa), "pull request adds a case and a digest")
        git(repo, "add", "qa")
        git(repo, "-c", "commit.gpgsign=false", "commit", "-q", "-m", "merge case with a digest")
        expect_ok(run_check(repo, qa), "next gate after merge with a digest")
        keep_case = load_keep(qa)
        keep_case["assertions"][1]["value"] = 1
        write_json(qa / "cases" / "keep.json", keep_case)
        expect_fail(run_check(repo, qa), "weaken after digested merge", "loosened assertion")
        git(repo, "reset", "--hard", base)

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

    finally:
        shutil.rmtree(repo, ignore_errors=True)

    check_example_gate()
    print("self_test_integrity ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
