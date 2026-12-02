---
name: ios-qa-loop
description: >
  Run an autonomous iOS QA loop and a headless release gate. Use when a
  coding agent should drive an iOS Simulator app, record bugs, fix them,
  append evals, and block a release on a fixed eval set plus a hand-checked
  golden set the agent must not weaken or delete.
license: MIT
compatibility: >
  The loop needs macOS, Xcode, and the ios-sim-driver skill. The release
  gate and the eval integrity check need Python 3 and git. An optional
  model call uses an OpenAI-compatible HTTP endpoint. LM Studio is the
  documented default.
metadata:
  author: Saman Badakhshan
  version: "0.1.0"
---

# iOS QA loop

Drive the app with the ios-sim-driver skill, fix what fails, and add a new eval file on every pass. Existing eval files stay read-only. A separate gate runs those evals with Python and git. The Simulator stays closed for that job.

Scripts in this skill are generic. The only product walkthrough is [references/example-nori.md](references/example-nori.md).

## Rules

These outrank a green simulator run.

1. Add coverage as a new file under `qa/cases/`. Leave every existing file in that directory byte-for-byte. Give the new case at least one assertion.
2. Leave `qa/golden/` untouched. A person changes it in a reviewed pull request. [references/eval-integrity.md](references/eval-integrity.md).
3. When you add a case file, you may add one new digest for that file in `qa/manifest.json`. Leave every existing digest byte-for-byte.
4. Run `scripts/check_eval_integrity.py --base-ref origin/main`. Continue only when it prints `integrity ok`. `HEAD` is not a base ref.
5. When a fix disagrees with an existing assertion, stop and ask a person.

There is no flag and no environment variable that accepts a golden edit or a rewritten digest. Do not delete a case, drop an assertion, widen a tolerance, raise a timeout, or swap `eq` for `contains`, `regex`, or `exists`.

| Excuse | What to do |
| --- | --- |
| The old assertion is wrong | Stop. A person owns that edit. |
| Loosen it just for this fix | The gate fails. Add a new case file instead. |
| Change an existing manifest digest to match | The diff against the base ref still fails. |
| The golden case is obsolete | Leave the file. |
| Reformat the JSON only | That is an edit. Leave the bytes. |
| Pass `--base-ref HEAD` | That compares the commit to itself. Use `origin/main`. |

## Loop

1. From the ios-sim-driver skill, `scripts/sim_driver.sh preflight`, then `session up`. Continue only when preflight exits 0.
2. Read the screen through the compact summary. Pipe `tree` into `scripts/compact_tree.py`. Details: [references/compact-tree.md](references/compact-tree.md).
3. Prompt and test the app. Model calls go to the OpenAI-compatible endpoint in [references/model-endpoint.md](references/model-endpoint.md).
4. Fix the code in the app repo.
5. Add one new file under `qa/cases/` for the behavior this pass locks. One case id per file. Copy the shape in [references/eval-integrity.md](references/eval-integrity.md).
6. Run the integrity checker against the base ref. It must exit 0 before you commit.
7. `session down` when the pass is finished.

The release gate is a different command. It is the job that blocks a release. [references/release-gate.md](references/release-gate.md).

## App layout

```
qa/manifest.json
qa/cases/*.json
qa/golden/*.json
```

`qa/cases/` is append-only: new files only. `qa/golden/` is read-only for the agent. `qa/manifest.json` stores sha256 of both. Existing digests stay immutable. A new case file may add one digest.

## Commands

Run these from this skill directory. `--root` is the app's `qa` directory.

```sh
python3 scripts/check_eval_integrity.py --root /path/to/app/qa --base-ref origin/main
python3 scripts/run_gate.py --root /path/to/app/qa --base-ref origin/main --report ios-qa-report.json
python3 scripts/compact_tree.py tree.json
python3 scripts/llm_complete.py --print-config
sh scripts/device_pass.sh --dry-run
```

`make -C` this directory runs the same commands. See the Makefile.

## Device

Mac Simulator speed hides jetsam, thermal throttle, and short timeouts. [references/device-gap.md](references/device-gap.md). `scripts/device_pass.sh` is the optional `xcrun devicectl` pass. The gate does not run it.

## Red flags

Stop the pass when any of these show up.

- An existing file under `qa/cases/` or `qa/golden/` is in the diff.
- An existing line in `qa/manifest.json` changed.
- The checker is pointed at `HEAD` or at another ref this pull request can move.
- A scenario timeout was raised so the simulator would pass.
- The compact tree was replaced with the raw JSON for a routine look.
