# Eval integrity

Existing eval files are read-only. The case directory is append-only. The golden set is a small hand-checked group, and the coding agent has no flag that makes an edit there pass the gate.

The checker is `scripts/check_eval_integrity.py`. It uses two locks, and both have to hold:

1. **Hash manifest.** `qa/manifest.json` records sha256 of the raw bytes of every file under `qa/cases/` and `qa/golden/` that existed on the base ref. A file already in the manifest must still hash to that digest. A new file under `qa/cases/` is absent from the manifest, and that is the append.
2. **Diff against the base ref.** `git diff --name-status --no-renames <base-ref>` plus `git show <base-ref>:<path>` supply the previous bytes. Rewriting the manifest to the new digest does not hide a deletion or a weaker assertion, because the previous bytes come from the ref, not from the manifest.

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
| Change a manifest digest, drop a line, or add a line | `manifest hash mismatch` or `manifest missing` |
| Disk bytes differ from the digest the manifest still records | `manifest hash mismatch` |

New files under `qa/cases/` pass. Their ids must be new across `cases/` and `golden/`.

`manifest.json` on the base ref must already describe that ref. A base ref whose manifest digest does not match the blob fails with `manifest on base ref does not match`.

## How a person updates the golden set

The coding agent does not run this procedure. The gate's own command line has no golden flag. CI stays red on a golden diff until a person opts in for that run.

1. Edit files under `qa/golden/` only. Leave `qa/cases/` byte-for-byte.
2. From this skill directory, with `<qa>` the app's qa directory and `<ref>` the branch you are protecting (usually `origin/main`):

```sh
python3 scripts/check_eval_integrity.py \
  --root <qa> \
  --base-ref <ref> \
  --allow-golden-update \
  --write-manifest
```

3. Read the diff. `--write-manifest` rewrites `qa/manifest.json` so golden digests match the new bytes and case digests stay on the base blobs. Case weakenings, removals, and deletions still exit 1.
4. Commit `qa/golden/` and `qa/manifest.json` together.
5. The release gate ignores `--allow-golden-update` because that flag does not exist on `run_gate.py`. The job fails while golden differs from the base ref.
6. After review, a person sets `IOS_QA_ALLOW_GOLDEN_UPDATE=1` for that gate run only, then unsets it. The workflow snippet in [release-gate.md](release-gate.md) leaves the variable commented out. Case files stay locked when the variable is set. Once the commit is the base ref, later runs pass with the variable unset.

The first time `qa/` appears, the base ref has no manifest, so the checker exits 1 with `manifest missing on base ref` after `--write-manifest`. Commit that file and run the checker again with no flags.
