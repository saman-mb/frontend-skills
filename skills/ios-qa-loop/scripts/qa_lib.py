"""Eval lock, assertion checks, and the headless scenario runner.

The coding agent may add new files under cases/. Existing case files and the
golden set stay byte-locked to the base ref. A rewritten manifest cannot hide
a weaker assertion, because the diff is taken from that ref.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import subprocess
import time
from pathlib import Path
from typing import Any, Iterable


MANIFEST_NAME = "manifest.json"
CASE_PREFIX = "cases/"
GOLDEN_PREFIX = "golden/"

# Higher rank is a weaker check. Same-rank op swaps are edits, not loosenings.
OP_RANK = {
    "eq": 0,
    "len_eq": 0,
    "neq": 2,
    "contains": 2,
    "not_contains": 2,
    "regex": 3,
    "gte": 3,
    "lte": 3,
    "gt": 4,
    "lt": 4,
    "exists": 5,
}


class IntegrityError(Exception):
    """The qa directory or git ref cannot be checked."""


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def canonical_manifest(files: dict[str, str]) -> dict[str, Any]:
    return {
        "algorithm": "sha256",
        "files": dict(sorted(files.items())),
        "version": 1,
    }


def dump_manifest(manifest: dict[str, Any]) -> str:
    return json.dumps(manifest, indent=2, sort_keys=True) + "\n"


def load_json_bytes(data: bytes, label: str) -> Any:
    try:
        return json.loads(data.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise IntegrityError(f"{label} is not utf-8 JSON: {exc}") from exc


def parse_cases(data: bytes, label: str) -> list[dict[str, Any]]:
    parsed = load_json_bytes(data, label)
    if isinstance(parsed, dict) and isinstance(parsed.get("cases"), list):
        raw = parsed["cases"]
    elif isinstance(parsed, dict) and "id" in parsed:
        raw = [parsed]
    elif isinstance(parsed, list):
        raw = parsed
    else:
        raise IntegrityError(f"{label} has no case id and no cases array")
    cases: list[dict[str, Any]] = []
    for item in raw:
        if not isinstance(item, dict):
            raise IntegrityError(f"{label} has a case that is not an object")
        cases.append(item)
    return cases


def index_cases(cases: Iterable[dict[str, Any]], label: str) -> dict[str, dict[str, Any]]:
    indexed: dict[str, dict[str, Any]] = {}
    for case in cases:
        cid = case.get("id")
        if not isinstance(cid, str) or not cid:
            raise IntegrityError(f"{label} has a case with no string id")
        if cid in indexed:
            raise IntegrityError(f"duplicate case id {cid} in {label}")
        indexed[cid] = case
    return indexed


def assertion_fingerprint(assertion: dict[str, Any]) -> str:
    return json.dumps(assertion, sort_keys=True, separators=(",", ":"))


def _num(value: Any) -> float | None:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    return float(value)


def is_loosened(old: dict[str, Any], new: dict[str, Any]) -> bool:
    """True when new checks the same path and still accepts what old required."""
    if old.get("path") != new.get("path"):
        return False
    if old.get("required", True) and not new.get("required", True):
        return True
    old_op = old.get("op")
    new_op = new.get("op")
    if not isinstance(old_op, str) or not isinstance(new_op, str):
        return False
    if old_op == new_op:
        return _bound_loosened(old, new)
    if OP_RANK.get(new_op, 99) <= OP_RANK.get(old_op, 0):
        return False
    return _superset_op(old, new)


def _superset_op(old: dict[str, Any], new: dict[str, Any]) -> bool:
    """The new op accepts the old passing value, and other values besides."""
    old_op = old.get("op")
    new_op = new.get("op")
    if new_op == "exists":
        return True
    if old_op == "gte" and new_op == "gt":
        old_n, new_n = _num(old.get("value")), _num(new.get("value"))
        return old_n is not None and new_n is not None and new_n < old_n
    if old_op == "lte" and new_op == "lt":
        old_n, new_n = _num(old.get("value")), _num(new.get("value"))
        return old_n is not None and new_n is not None and new_n > old_n
    if old_op != "eq":
        return False
    value = old.get("value")
    new_value = new.get("value")
    if new_op == "contains":
        return isinstance(value, str) and isinstance(new_value, str) and new_value in value
    if new_op == "regex":
        if not isinstance(new_value, str):
            return False
        try:
            return re.search(new_value, "" if value is None else str(value)) is not None
        except re.error:
            return False
    if new_op == "neq":
        return new_value != value
    old_n, new_n = _num(value), _num(new_value)
    if old_n is None or new_n is None:
        return False
    if new_op == "gte":
        return old_n >= new_n
    if new_op == "gt":
        return old_n > new_n
    if new_op == "lte":
        return old_n <= new_n
    if new_op == "lt":
        return old_n < new_n
    return False


def _bound_loosened(old: dict[str, Any], new: dict[str, Any]) -> bool:
    op = old.get("op")
    old_n = _num(old.get("value"))
    new_n = _num(new.get("value"))
    if old_n is not None and new_n is not None:
        if op in {"gte", "gt"} and new_n < old_n:
            return True
        if op in {"lte", "lt"} and new_n > old_n:
            return True
    old_tol = _num(old.get("tolerance", 0)) or 0.0
    new_tol = _num(new.get("tolerance", 0)) or 0.0
    if new_tol > old_tol:
        return True
    if "timeout_ms" in old or "timeout_ms" in new:
        old_t = _num(old.get("timeout_ms", 0)) or 0.0
        new_t = _num(new.get("timeout_ms", 0)) or 0.0
        if new_t > old_t:
            return True
    return False


def classify_case_edit(rel: str, old_bytes: bytes, new_bytes: bytes) -> list[str]:
    """Name how an existing case file drifted from the base blob."""
    if old_bytes == new_bytes:
        return []
    try:
        old_cases = index_cases(parse_cases(old_bytes, rel), rel)
        new_cases = index_cases(parse_cases(new_bytes, rel), rel)
    except IntegrityError:
        return [f"existing eval file changed {rel}"]

    failures: list[str] = []
    for cid, old_case in old_cases.items():
        new_case = new_cases.get(cid)
        if new_case is None:
            failures.append(f"removed case {rel} id={cid}")
            continue
        failures.extend(_classify_assertions(rel, cid, old_case, new_case))
    if not failures:
        failures.append(f"existing eval file changed {rel}")
    return failures


def _classify_assertions(
    rel: str, cid: str, old_case: dict[str, Any], new_case: dict[str, Any]
) -> list[str]:
    old_list = old_case.get("assertions")
    new_list = new_case.get("assertions")
    if not isinstance(old_list, list) or not isinstance(new_list, list):
        return [f"existing eval file changed {rel} id={cid}"]
    new_items = [item for item in new_list if isinstance(item, dict)]
    if len(new_items) != len(new_list) or any(not isinstance(item, dict) for item in old_list):
        return [f"existing eval file changed {rel} id={cid}"]

    unused = set(range(len(new_items)))
    failures: list[str] = []
    for old_a in old_list:
        key = assertion_fingerprint(old_a)
        exact = next((i for i in unused if assertion_fingerprint(new_items[i]) == key), None)
        if exact is not None:
            unused.remove(exact)
            continue
        same_path = [i for i in unused if new_items[i].get("path") == old_a.get("path")]
        weakened = next((i for i in same_path if is_loosened(old_a, new_items[i])), None)
        path = old_a.get("path")
        if weakened is not None:
            new_a = new_items[weakened]
            unused.remove(weakened)
            failures.append(
                f"loosened assertion {rel} id={cid} path={path} "
                f"op {old_a.get('op')} -> {new_a.get('op')} "
                f"value {old_a.get('value')!r} -> {new_a.get('value')!r}"
            )
        elif same_path:
            failures.append(f"modified assertion {rel} id={cid} path={path}")
        else:
            failures.append(f"loosened assertion {rel} id={cid} path={path} removed")
    return failures


def git_repo(start: Path) -> Path:
    proc = subprocess.run(
        ["git", "-C", str(start), "rev-parse", "--show-toplevel"],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        raise IntegrityError(f"git rev-parse failed for {start}: {proc.stderr.strip()}")
    return Path(proc.stdout.strip())


def ensure_ref(repo: Path, ref: str) -> None:
    proc = subprocess.run(
        ["git", "-C", str(repo), "rev-parse", "--verify", "--quiet", ref],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        raise IntegrityError(f"git ref not found: {ref}")


def git_bytes(repo: Path, ref: str, path: str) -> bytes | None:
    proc = subprocess.run(
        ["git", "-C", str(repo), "show", f"{ref}:{path}"],
        capture_output=True,
    )
    if proc.returncode != 0:
        return None
    return proc.stdout


def git_ls(repo: Path, ref: str, prefixes: list[str]) -> list[str]:
    if not prefixes:
        return []
    proc = subprocess.run(
        ["git", "-C", str(repo), "ls-tree", "-r", "--name-only", ref, *prefixes],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        raise IntegrityError(proc.stderr.strip() or f"git ls-tree failed for {ref}")
    return [line for line in proc.stdout.splitlines() if line]


def git_diff_name_status(repo: Path, ref: str, prefixes: list[str]) -> list[tuple[str, str]]:
    proc = subprocess.run(
        [
            "git",
            "-C",
            str(repo),
            "diff",
            "--name-status",
            "--no-renames",
            ref,
            "--",
            *prefixes,
        ],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        raise IntegrityError(proc.stderr.strip() or "git diff failed")
    rows: list[tuple[str, str]] = []
    for line in proc.stdout.splitlines():
        parts = line.split("\t")
        if len(parts) >= 2:
            rows.append((parts[0], parts[-1]))
    return rows


def qa_rel_path(repo: Path, qa_root: Path) -> str:
    repo_r = repo.resolve()
    qa_r = qa_root.resolve()
    try:
        rel = qa_r.relative_to(repo_r).as_posix()
    except ValueError as exc:
        raise IntegrityError(f"{qa_root} is outside git repo {repo}") from exc
    return "" if rel == "." else rel


def join_repo(qa_rel: str, rel: str) -> str:
    if qa_rel:
        return f"{qa_rel}/{rel}"
    return rel


def strip_qa(qa_rel: str, repo_path: str) -> str | None:
    if qa_rel:
        prefix = qa_rel + "/"
        if not repo_path.startswith(prefix):
            return None
        return repo_path[len(prefix) :]
    return repo_path


def _within(path: Path, boundary: Path) -> bool:
    try:
        path.resolve().relative_to(boundary.resolve())
    except ValueError:
        return False
    return True


def scan_eval_files(qa_root: Path, boundary: Path) -> tuple[dict[str, bytes], list[str]]:
    """Read eval JSON without following a symlink that leaves the git repo."""
    qa_root = qa_root.resolve()
    boundary = boundary.resolve()
    working: dict[str, bytes] = {}
    escapes: list[str] = []

    def consider(path: Path) -> None:
        rel = path.relative_to(qa_root).as_posix()
        if ".." in Path(rel).parts or not _within(path, boundary):
            escapes.append(rel)
            return
        if path.is_file():
            working[rel] = path.read_bytes()

    for prefix in (CASE_PREFIX, GOLDEN_PREFIX):
        directory = qa_root / prefix.rstrip("/")
        if not directory.exists():
            continue
        if directory.is_symlink():
            rel = directory.relative_to(qa_root).as_posix()
            if not _within(directory, boundary):
                escapes.append(rel)
                continue
        if not directory.is_dir():
            continue
        for dirpath, dirnames, filenames in os.walk(directory, followlinks=False):
            current = Path(dirpath)
            kept: list[str] = []
            for name in dirnames:
                child = current / name
                if child.is_symlink() and not _within(child, boundary):
                    escapes.append(child.relative_to(qa_root).as_posix())
                    continue
                kept.append(name)
            dirnames[:] = kept
            for name in sorted(filenames):
                if not name.endswith(".json"):
                    continue
                consider(current / name)
    return working, escapes


def iter_eval_files(qa_root: Path) -> list[str]:
    working, escapes = scan_eval_files(qa_root, qa_root)
    if escapes:
        raise IntegrityError(f"symlink escapes the repo {escapes[0]}")
    return sorted(working)


def check_integrity(
    qa_root: Path,
    base_ref: str,
    *,
    repo: Path | None = None,
) -> list[str]:
    qa_root = qa_root.resolve()
    if not qa_root.is_dir():
        raise IntegrityError(f"qa root is not a directory: {qa_root}")
    repo = (repo or git_repo(qa_root)).resolve()
    ensure_ref(repo, base_ref)
    qa_rel = qa_rel_path(repo, qa_root)

    working, escapes = scan_eval_files(qa_root, repo)
    failures: list[str] = [f"symlink escapes the repo {rel}" for rel in escapes]

    prefixes = [join_repo(qa_rel, "cases"), join_repo(qa_rel, "golden")]
    base_files: dict[str, bytes] = {}
    for repo_path in git_ls(repo, base_ref, prefixes):
        rel = strip_qa(qa_rel, repo_path)
        if rel is None or not rel.endswith(".json"):
            continue
        if not (rel.startswith(CASE_PREFIX) or rel.startswith(GOLDEN_PREFIX)):
            continue
        blob = git_bytes(repo, base_ref, repo_path)
        if blob is None:
            raise IntegrityError(f"git show failed for {base_ref}:{repo_path}")
        base_files[rel] = blob

    manifest_repo_path = join_repo(qa_rel, MANIFEST_NAME)
    base_manifest_bytes = git_bytes(repo, base_ref, manifest_repo_path)
    base_map: dict[str, Any] | None = None
    if base_manifest_bytes is None:
        failures.append("manifest missing on base ref")
    else:
        try:
            base_manifest = load_json_bytes(base_manifest_bytes, "base manifest.json")
        except IntegrityError as exc:
            failures.append(str(exc))
            base_manifest = None
        if isinstance(base_manifest, dict):
            base_map = base_manifest.get("files")
            if base_manifest.get("version") != 1 or base_manifest.get("algorithm") != "sha256":
                failures.append("manifest on base ref is not version 1 sha256")
            elif not isinstance(base_map, dict):
                failures.append("manifest on base ref has no files object")
                base_map = None
            else:
                for rel, recorded in sorted(base_map.items()):
                    blob = base_files.get(rel)
                    if not isinstance(rel, str) or not isinstance(recorded, str) or blob is None:
                        failures.append(f"manifest on base ref does not match {rel}")
                    elif recorded != sha256_bytes(blob):
                        failures.append(f"manifest on base ref does not match {rel}")
        else:
            base_map = None

    for rel in sorted(base_files):
        if rel in working:
            continue
        failures.append(f"deleted file {rel}")

    for rel, old_blob in sorted(base_files.items()):
        new_blob = working.get(rel)
        if new_blob is None:
            continue
        if rel.startswith(GOLDEN_PREFIX):
            if old_blob != new_blob:
                failures.append(f"golden set changed {rel}")
            continue
        failures.extend(classify_case_edit(rel, old_blob, new_blob))

    for rel in sorted(working):
        if rel in base_files:
            continue
        if rel.startswith(GOLDEN_PREFIX):
            failures.append(f"golden set changed {rel}")

    _empty_assertions(working, failures)

    _duplicate_ids(working, failures)

    work_manifest_path = qa_root / MANIFEST_NAME
    if not work_manifest_path.is_file():
        failures.append("manifest missing")
        work_map: dict[str, Any] | None = None
    else:
        try:
            work_manifest = load_json_bytes(work_manifest_path.read_bytes(), MANIFEST_NAME)
        except IntegrityError as exc:
            failures.append(str(exc))
            work_manifest = None
        if not isinstance(work_manifest, dict):
            work_map = None
        else:
            if work_manifest.get("version") != 1 or work_manifest.get("algorithm") != "sha256":
                failures.append("manifest is not version 1 sha256")
            raw_map = work_manifest.get("files")
            work_map = raw_map if isinstance(raw_map, dict) else None
            if work_map is None:
                failures.append("manifest has no files object")

    if work_map is not None and isinstance(base_map, dict):
        _check_manifest_growth(base_map, work_map, base_files, working, failures)

    diff_prefixes = prefixes + [manifest_repo_path]
    for status, repo_path in git_diff_name_status(repo, base_ref, diff_prefixes):
        rel = strip_qa(qa_rel, repo_path)
        if rel is None:
            continue
        if status not in {"M", "D", "A"}:
            status = status[:1]
        if rel == MANIFEST_NAME:
            continue
        if not (rel.startswith(CASE_PREFIX) or rel.startswith(GOLDEN_PREFIX)):
            continue
        if rel.startswith(CASE_PREFIX) and status == "A":
            continue
        if any(rel in item for item in failures):
            continue
        failures.append(f"diff check {status} {rel}")

    unique: list[str] = []
    seen: set[str] = set()
    for item in failures:
        if item not in seen:
            seen.add(item)
            unique.append(item)
    return unique


def _duplicate_ids(working: dict[str, bytes], failures: list[str]) -> None:
    seen: dict[str, str] = {}
    for rel, blob in sorted(working.items()):
        try:
            cases = parse_cases(blob, rel)
        except IntegrityError:
            continue
        for case in cases:
            cid = case.get("id")
            if not isinstance(cid, str):
                continue
            previous = seen.get(cid)
            if previous is not None and previous != rel:
                failures.append(f"duplicate case id {cid} in {previous} and {rel}")
            else:
                seen[cid] = rel


def _empty_assertions(working: dict[str, bytes], failures: list[str]) -> None:
    for rel, blob in sorted(working.items()):
        try:
            cases = parse_cases(blob, rel)
        except IntegrityError:
            continue
        for case in cases:
            assertions = case.get("assertions")
            if not isinstance(assertions, list) or len(assertions) == 0:
                failures.append(f"empty assertions {rel} id={case.get('id')}")


def _check_manifest_growth(
    base_map: dict[str, Any],
    work_map: dict[str, Any],
    base_files: dict[str, bytes],
    working: dict[str, bytes],
    failures: list[str],
) -> None:
    """Existing manifest entries stay put. New entries may name new case files only."""
    for rel, recorded in base_map.items():
        if rel not in work_map:
            failures.append(f"manifest missing {rel}")
        elif work_map[rel] != recorded:
            failures.append(f"manifest hash mismatch {rel}")
    for rel, recorded in work_map.items():
        if rel in base_map:
            continue
        blob = working.get(rel) if isinstance(rel, str) else None
        added_case = (
            isinstance(rel, str)
            and rel.startswith(CASE_PREFIX)
            and rel not in base_files
            and blob is not None
        )
        if added_case and isinstance(recorded, str) and recorded == sha256_bytes(blob):
            continue
        if added_case:
            failures.append(f"manifest hash mismatch {rel}")
        else:
            failures.append(f"manifest lists unexpected {rel}")
    for rel, blob in working.items():
        recorded = work_map.get(rel)
        if isinstance(recorded, str) and recorded != sha256_bytes(blob):
            failures.append(f"manifest hash mismatch {rel}")


def lookup(state: Any, path: str) -> Any:
    current = state
    for part in path.split("."):
        if not isinstance(current, dict) or part not in current:
            raise KeyError(path)
        current = current[part]
    return current


def eval_assertion(state: Any, assertion: dict[str, Any]) -> str | None:
    op = assertion.get("op")
    path = assertion.get("path")
    if not isinstance(path, str) or not path:
        return "assertion missing path"
    if op == "exists":
        try:
            lookup(state, path)
        except KeyError:
            return f"missing {path}"
        return None
    try:
        actual = lookup(state, path)
    except KeyError:
        return f"missing {path}"
    value = assertion.get("value")
    if op == "eq":
        tolerance = _num(assertion.get("tolerance", 0)) or 0.0
        if tolerance:
            actual_n = _num(actual)
            value_n = _num(value)
            if actual_n is None or value_n is None or abs(actual_n - value_n) > tolerance:
                return f"{path} eq {value!r} ±{tolerance} got {actual!r}"
            return None
        if actual != value:
            return f"{path} eq {value!r} got {actual!r}"
        return None
    if op == "neq":
        if actual == value:
            return f"{path} neq {value!r} got {actual!r}"
        return None
    if op == "contains":
        if isinstance(actual, str) and isinstance(value, str) and value in actual:
            return None
        if isinstance(actual, list) and value in actual:
            return None
        return f"{path} contains {value!r} got {actual!r}"
    if op == "not_contains":
        if isinstance(actual, str) and isinstance(value, str) and value not in actual:
            return None
        if isinstance(actual, list) and value not in actual:
            return None
        return f"{path} not_contains {value!r} got {actual!r}"
    if op == "regex":
        if not isinstance(value, str) or re.search(value, str(actual)) is None:
            return f"{path} regex {value!r} got {actual!r}"
        return None
    if op == "len_eq":
        try:
            length = len(actual)
        except TypeError:
            return f"{path} len_eq {value!r} got {actual!r}"
        if length != value:
            return f"{path} len_eq {value!r} got length {length}"
        return None
    if op in {"gte", "lte", "gt", "lt"}:
        actual_n = _num(actual)
        value_n = _num(value)
        if actual_n is None or value_n is None:
            return f"{path} {op} {value!r} got {actual!r}"
        ok = (
            (op == "gte" and actual_n >= value_n)
            or (op == "lte" and actual_n <= value_n)
            or (op == "gt" and actual_n > value_n)
            or (op == "lt" and actual_n < value_n)
        )
        if not ok:
            return f"{path} {op} {value!r} got {actual!r}"
        return None
    return f"unknown op {op!r}"


def load_scenarios(qa_root: Path) -> list[dict[str, Any]]:
    scenarios: list[dict[str, Any]] = []
    seen: dict[str, str] = {}
    for rel in iter_eval_files(qa_root):
        cases = parse_cases((qa_root / rel).read_bytes(), rel)
        for case in cases:
            cid = case.get("id")
            if not isinstance(cid, str) or not cid:
                raise IntegrityError(f"{rel} has a case with no string id")
            if cid in seen:
                raise IntegrityError(f"duplicate case id {cid} in {seen[cid]} and {rel}")
            seen[cid] = rel
            scenarios.append({"source": rel, "case": case})
    return scenarios


def timeout_scale() -> float:
    import os

    raw = os.environ.get("IOS_QA_TIMEOUT_SCALE", "1")
    try:
        scale = float(raw)
    except ValueError as exc:
        raise IntegrityError(f"IOS_QA_TIMEOUT_SCALE is not a number: {raw}") from exc
    if scale <= 0:
        raise IntegrityError("IOS_QA_TIMEOUT_SCALE must be > 0")
    return scale


def run_scenario(scenario: dict[str, Any], repo: Path, scale: float) -> dict[str, Any]:
    case = scenario["case"]
    source = scenario["source"]
    cid = case["id"]
    started = time.perf_counter()
    failures: list[str] = []
    tool_calls = case.get("tool_calls") if isinstance(case.get("tool_calls"), list) else []
    explicit_count: int | None = None
    end_state = case.get("end_state") if "command" not in case else None

    command = case.get("command")
    if command is not None:
        if not isinstance(command, list) or not command or not all(isinstance(part, str) for part in command):
            failures.append("command must be a list of strings")
        else:
            timeout_ms = case.get("timeout_ms", 30000)
            try:
                budget = max(0.1, (float(timeout_ms) / 1000.0) * scale)
            except (TypeError, ValueError):
                budget = 30.0 * scale
                failures.append("timeout_ms is not a number")
            try:
                proc = subprocess.run(
                    command,
                    cwd=str(repo),
                    capture_output=True,
                    timeout=budget,
                    check=False,
                )
            except subprocess.TimeoutExpired:
                failures.append(f"timeout after {budget:.1f}s")
                proc = None
            if proc is not None and proc.returncode != 0:
                tail = proc.stderr.decode("utf-8", "replace")[-400:]
                failures.append(f"command exit {proc.returncode}: {tail}".rstrip())
            elif proc is not None:
                try:
                    payload = json.loads(proc.stdout.decode("utf-8"))
                except (UnicodeDecodeError, json.JSONDecodeError) as exc:
                    failures.append(f"command stdout is not JSON: {exc}")
                    payload = None
                if isinstance(payload, dict):
                    end_state = payload.get("end_state")
                    if isinstance(payload.get("tool_calls"), list):
                        tool_calls = payload["tool_calls"]
                    elif isinstance(payload.get("tool_call_count"), int) and not isinstance(
                        payload.get("tool_call_count"), bool
                    ):
                        explicit_count = payload["tool_call_count"]
                elif payload is not None:
                    failures.append("command stdout JSON must be an object")

    if explicit_count is not None:
        tool_call_count = explicit_count
    else:
        tool_call_count = len(tool_calls)

    if end_state is None and not any(item.startswith("timeout") or item.startswith("command") for item in failures):
        failures.append("missing end_state")
    if isinstance(end_state, dict):
        assertions = case.get("assertions")
        if not isinstance(assertions, list):
            failures.append("case has no assertions array")
        else:
            for assertion in assertions:
                if not isinstance(assertion, dict):
                    failures.append("assertion is not an object")
                    continue
                message = eval_assertion(end_state, assertion)
                if message:
                    failures.append(message)
    elif end_state is not None:
        failures.append("end_state is not an object")

    latency_ms = round((time.perf_counter() - started) * 1000.0, 3)
    return {
        "id": cid,
        "source": source,
        "ok": not failures,
        "tool_call_count": tool_call_count,
        "latency_ms": latency_ms,
        "end_state": end_state,
        "failures": failures,
    }


def build_report(
    *,
    ok: bool,
    base_ref: str,
    root: Path,
    integrity_failures: list[str],
    scenarios: list[dict[str, Any]],
) -> dict[str, Any]:
    passed = sum(1 for item in scenarios if item["ok"])
    failed = len(scenarios) - passed
    return {
        "version": 1,
        "ok": ok,
        "simulator": False,
        "base_ref": base_ref,
        "root": str(root),
        "integrity": {"ok": not integrity_failures, "failures": integrity_failures},
        "scenarios": scenarios,
        "summary": {
            "total": len(scenarios),
            "passed": passed,
            "failed": failed,
            "tool_call_count": sum(item["tool_call_count"] for item in scenarios),
            "latency_ms": round(sum(item["latency_ms"] for item in scenarios), 3),
        },
    }
