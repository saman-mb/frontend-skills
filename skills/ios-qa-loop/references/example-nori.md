# Worked example: Nori

This page is the only place the skill names Nori. The scripts, the gate, and the manifest format do not branch on it. Nori is Saman's on-device calorie tracker: a Rust core does the numbers, SwiftUI draws the screen.

Use the same loop you would use for any other app.

1. Drive the SwiftUI screen with ios-sim-driver. Read `tree` through `scripts/compact_tree.py`.
2. When a meal log is wrong, fix the Rust core or the SwiftUI binding.
3. Add a new file under `qa/cases/`. Leave `qa/golden/` and `qa/manifest.json` alone.
4. Let the release gate run the Rust tests. The Simulator stays closed for that job.

Illustrative layout in the Nori repo:

```
qa/manifest.json
qa/golden/today-starts-at-zero.json
qa/cases/log-meal-adds-calories.json
```

A golden case a person already checked, embedded so the gate can run it without the phone:

```json
{
  "id": "today-starts-at-zero",
  "title": "A fresh day reports zero calories",
  "assertions": [
    {"path": "today.calories", "op": "eq", "value": 0},
    {"path": "today.meals", "op": "len_eq", "value": 0}
  ],
  "end_state": {"today": {"calories": 0, "meals": []}},
  "tool_calls": [{"tool": "tree"}, {"tool": "tap-id", "id": "Today"}]
}
```

A later pass appends a new file. The command is a runner the Nori repo owns. It calls the Rust core and prints the gate's JSON. The gate counts `tool_calls` and checks `end_state`. The Simulator stays closed.

```json
{
  "id": "log-meal-adds-calories",
  "title": "Logging a meal adds its calories to today",
  "assertions": [
    {"path": "today.calories", "op": "eq", "value": 520}
  ],
  "timeout_ms": 30000,
  "command": ["python3", "qa/runners/log_meal_adds_calories.py"]
}
```

`qa/runners/log_meal_adds_calories.py` is Nori's runner, not a file in this skill. It prints one JSON object on stdout:

```json
{"end_state": {"today": {"calories": 520}}, "tool_calls": [{"tool": "tap-id", "id": "Save"}]}
```

On a phone, Nori's on-device work is subject to the jetsam and thermal limits in [device-gap.md](device-gap.md). Scale `IOS_QA_TIMEOUT_SCALE` with `scripts/device_pass.sh` when you launch the SwiftUI app through `xcrun devicectl`. The default gate keeps scale 1 and does not launch the app.
