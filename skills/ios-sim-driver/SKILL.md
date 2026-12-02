---
name: ios-sim-driver
description: >
  Drive a booted iOS Simulator and the app on its screen. Screenshot, read the
  accessibility tree, tap by id or normalized point, type Unicode, press keys,
  swipe, drag, go Home, and rotate. Use when an agent should open, inspect, or
  operate any iOS Simulator app (SwiftUI, UIKit, React Native, Flutter, Expo),
  including Nori or DietCompanion, or the user says tap, type, swipe,
  screenshot, or look at the simulator. The Mac pointer and keyboard stay with
  the human. This does not click the Mac or move the cursor.
---

# iOS Simulator driver

Touches and typing go into the phone. The Mac pointer and keyboard stay with the human. If Device Hub or Xcode comes forward, the driver puts the previous app back. It does not grab the mouse.

Read [references/protocol.md](references/protocol.md) before the first command. That file is the only list of verbs, JSON fields, and coordinate rules.

The script is `scripts/sim_driver.sh` next to this file. Run it from the skill directory.

```sh
scripts/sim_driver.sh preflight
scripts/sim_driver.sh session up
scripts/sim_driver.sh tree
scripts/sim_driver.sh tap-id "Continue"
scripts/sim_driver.sh type "hello" --id "message-field"
scripts/sim_driver.sh screenshot /tmp/screen.png
scripts/sim_driver.sh session down
```

## Loop

1. `preflight`. Continue only when it exits 0. The `gesture:` line is `xcui`.
2. `session up` before `tree`, `tap`, `tap-id`, `type`, `key`, `drag`, `swipe`, or `button`.
3. `tree` to see what is on screen. Prefer `tap-id` over a raw point.
4. `type` is how text is entered. Pass the text through unchanged.
5. `screenshot` when you need pixels. `simctl` takes it. Device Hub's accessibility tree is not the element source.

`session down` when the task is finished. A later command starts the session again if it has gone idle.

## Leave apps alone

Do not launch, tap, or type into Nori, DietCompanion, or any other app unless the user asked to drive that app. Home and a SpringBoard swipe are the only gestures this skill runs on its own during a live check, and only when the user asked for that check.

Do not move the cursor, post mouse or keyboard events to the Mac, or activate Device Hub.
