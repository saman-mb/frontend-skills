# Eval integrity

Existing eval files are read-only. The case directory is append-only. The golden set is a small hand-checked group, and the coding agent has no flag that makes an edit there pass the gate.

The checker is `scripts/check_eval_integrity.py`. It uses two locks, and both have to hold:

1. **Hash manifest.** `qa/manifest.json` records sha256 of raw file bytes. Every digest already on the base ref stays immutable. A new file under `qa/cases/` may add one new digest, and that digest must be the hash of the new file. The base manifest is checked only against the paths it lists, so a case file that landed without a digest does not wedge the next run.
2. **Diff against the base ref.** `git diff --name-status --no-renames <base-ref>` plus `git show <base-ref>:<path>` supply the previous bytes. Rewriting a digest does not hide a deletion or a weaker assertion, because the previous bytes come from the ref, not from the manifest.

A rename is a delete of the old path. The checker uses `--no-renames` so the old path shows up as deleted.

## Layout

```
qa/manifest.json
qa/cases/<id>.json
qa/golden/<id>.json
```

Put one case in each new file. The id is the `id` field. A file may instead hold a `cases` array; removing any id from that array fails the check.

```json
{
  "id": "today-starts-at-zero",
  "title": "A fresh day reports zero",
  "assertions": [
    {"path": "today.calories", "op": "eq", "value": 0}
  ],
  "end_state": {"today": {"calories": 0}},
  "tool_calls": [{"tool": "tree"}, {"tool": "tap-id", "id": "Today"}]
}
```

`end_state` is what the headless gate checks. `command` replaces it when the scenario should run a program. See [release-gate.md](release-gate.md). `tool_calls` is the list the gate counts.

## What fails

| Change | Result |
| --- | --- |
| Delete a file under `cases/` or `golden/` | `deleted file` |
| Remove a case id from a file | `removed case` |
| Drop an assertion | `loosened assertion` … `removed` |
| Swap `eq` or `len_eq` for `neq`, `contains`, `regex`, `gte`/`lte`, `gt`/`lt`, or `exists` | `loosened assertion` |
| Lower a `gte`/`gt` bound, or raise an `lte`/`lt` bound | `loosened assertion` |
| Raise `tolerance` or `timeout_ms` on an assertion | `loosened assertion` |
| Set `required` to false | `loosened assertion` |
| Change an expected value, reformat, or edit a title | `modified assertion` or `existing eval file changed` |
| Edit, add, or delete anything under `golden/` | `golden set changed` |
| Change or drop an existing manifest digest | `manifest hash mismatch` or `manifest missing` |
| Add a manifest line for anything other than a new case file | `manifest lists unexpected` |
| A case with no assertions | `empty assertions` |
| A symlink under `cases/` or `golden/` whose target is outside the git repo | `symlink escapes the repo` |

New files under `qa/cases/` pass, with or without a new manifest line for that file. Their ids must be new across `cases/` and `golden/`. Each case needs at least one assertion. After that commit is the base ref, the next gate passes. Weakening a case that was already on the base ref still fails.

A digest on the base ref must match the blob it names. A mismatch fails with `manifest on base ref does not match`. Paths the base manifest does not list are not required to be listed.

The checker does not follow a symlink out of the repository. `command` cases run with the privileges of the gate. In CI that is the privilege of the job. See [release-gate.md](release-gate.md).

## How a person updates the golden set

There is no flag and no environment variable for this. The checker and the gate both refuse a golden diff against the base ref, including when `qa/manifest.json` is regenerated to match the new bytes. The coding agent cannot make that diff pass.

A person updates the golden set in a pull request:

1. Edit `qa/golden/` and the matching digests in `qa/manifest.json`. Leave existing case digests alone.
2. Open the pull request against `main`. The gate on that branch stays red, because `origin/main` still has the previous golden bytes. That red check is the signal, not a switch to flip.
3. A reviewer reads the golden diff and the manifest diff. Suggested CODEOWNERS entries, which the repository owner turns on (this skill does not change repository settings):

```
qa/golden/**    @saman-mb
qa/manifest.json @saman-mb
```

4. Branch protection on `main` is the same owner's decision. After the reviewed commit is on the base ref, the next gate passes with no extra flag.

To recompute digests while preparing that pull request, a person can run this one-liner in the app repo. It is not a skill script. The gate never runs it and never treats its output as an override.

```sh
python3 -c 'import hashlib,json; from pathlib import Path; root=Path("qa"); files={p.relative_to(root).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(root.rglob("*.json")) if p.name!="manifest.json"}; Path("qa/manifest.json").write_text(json.dumps({"algorithm":"sha256","files":dict(sorted(files.items())),"version":1},indent=2)+"\n")'
```

Read the diff before committing. The one-liner hashes whatever is on disk, including a weakened case. The gate still compares those bytes to the base ref.
