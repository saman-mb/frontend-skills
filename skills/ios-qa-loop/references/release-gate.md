# Release gate

The gate is a standalone job. It blocks on the fixed scenarios in `qa/cases/` and `qa/golden/`. It runs with Python 3 and git. The Simulator stays closed, and this script does not boot one.

Integrity runs first. If any locked eval was weakened or deleted, the gate writes the report and exits 1 without running scenario commands.

## Run

From this skill directory, in the app repo:

```sh
make gate QA_ROOT=/path/to/app/qa BASE_REF=origin/main REPORT=ios-qa-report.json
```

The same job without make:

```sh
python3 scripts/run_gate.py \
  --root /path/to/app/qa \
  --base-ref origin/main \
  --report ios-qa-report.json
```

`--report -` prints the JSON to stdout and the one-line summary to stderr.

Exit 0 when integrity holds and every scenario's assertions match its end state. Exit 1 when integrity or a scenario fails. Exit 2 when the qa directory, the git ref, or the command line is unusable.

`IOS_QA_TIMEOUT_SCALE` multiplies each scenario `timeout_ms` (default 30000 when the case omits it). Default scale is 1. The device pass exports a larger scale. See [device-gap.md](device-gap.md).

`IOS_QA_ALLOW_GOLDEN_UPDATE=1` is the human switch from [eval-integrity.md](eval-integrity.md). Leave it unset. Case files stay locked when it is set.

## What a scenario runs

Each case is either:

- **Embedded.** `end_state` is in the file. The gate checks `assertions` against it and counts `tool_calls`.
- **Command.** `command` is a list of strings, run with the app repo as the working directory and without a shell. Stdout is a JSON object. `end_state` is required. `tool_calls` (a list) or `tool_call_count` (an integer) is the count. The command is trusted the same way a CI step is trusted.

`path` on an assertion is a dot path into `end_state`. `op` is one of `eq`, `neq`, `contains`, `not_contains`, `regex`, `len_eq`, `gte`, `lte`, `gt`, `lt`, `exists`. `eq` honors `tolerance` as an absolute number.

## Report

`ios-qa-report.json`:

```json
{
  "version": 1,
  "ok": true,
  "simulator": false,
  "golden_update": false,
  "base_ref": "origin/main",
  "integrity": {"ok": true, "failures": []},
  "scenarios": [
    {
      "id": "today-starts-at-zero",
      "source": "cases/today-starts-at-zero.json",
      "ok": true,
      "tool_call_count": 2,
      "latency_ms": 1.2,
      "end_state": {"today": {"calories": 0}},
      "failures": []
    }
  ],
  "summary": {
    "total": 1,
    "passed": 1,
    "failed": 0,
    "tool_call_count": 2,
    "latency_ms": 1.2
  }
}
```

`simulator` is false on every report this gate writes. `tool_call_count` and `latency_ms` are per scenario and summed in `summary`. `latency_ms` is wall time for that scenario, including a command when the case has one.

The bundled generic example (no app, no device):

```sh
make example REPORT=/tmp/ios-qa-report.json
```

## GitHub Actions

Put this in the app repository. `fetch-depth: 0` so `origin/main` exists for the diff. Point the script at a checkout of this skill.

```yaml
jobs:
  ios-qa-gate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      - name: Release gate
        # Human golden update only. Leave this unset.
        # env:
        #   IOS_QA_ALLOW_GOLDEN_UPDATE: "1"
        run: |
          git fetch origin main
          python3 path/to/ios-qa-loop/scripts/run_gate.py \
            --root qa \
            --base-ref origin/main \
            --report ios-qa-report.json
      - uses: actions/upload-artifact@v4
        if: always()
        with:
          name: ios-qa-report
          path: ios-qa-report.json
```
