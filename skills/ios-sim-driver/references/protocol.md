# ios-sim-driver protocol

This file is the only copy of the commands, the JSON fields, and the coordinate rules.

The driver injects input into the booted simulator. It does not move the Mac pointer, does not warp the cursor, and does not type into the Mac window that has keyboard focus. Device Hub's accessibility tree is host chrome. Elements come from the XCUI session inside the simulator.

A HID home-button packet was accepted by the simulator and did not change iPhone 18 Pro. Gestures do not use that path. `preflight` prints `gesture: xcui`.

## Focus

Bundle ids that count as taking the Mac from the user:

- `com.apple.dt.Devices` (Device Hub)
- `com.apple.iphonesimulator` (Simulator)
- `com.apple.dt.Xcode`

The driver remembers the newest frontmost app that is not one of those. If one of them becomes frontmost, it activates that remembered app. If the user is already in some other app, it leaves that app in front. While the runner is compiling it does this at most three times, with a pause between them, so it does not fight the keyboard.

## Coordinates

Device space. Origin is the top left of the screen. `y` increases downward. Each axis is a number in `0...1` inclusive. A value outside that range is an error. The driver does not clamp it.

## Commands

Optional `--udid` on every command. Omitted means the single booted simulator. Zero booted simulators is an error. Two or more is an error that names each one and requires `--udid`.

| Command | Role |
| --- | --- |
| `preflight` | Prints `xcode:`, `booted: <udid> <name>`, `gesture: xcui`, `session: up\|down`. Does not launch an app or send input. Exit 0 only when Xcode is available and one device is selected. |
| `session up\|down\|status` | Starts or stops the in-guest runner. |
| `devices` | One line per simulator: `udid`, name, `Booted` or `Shutdown`, tab-separated. |
| `launch <bundle>` | `simctl launch`. |
| `terminate <bundle>` | `simctl terminate`. |
| `screenshot <path>` | `simctl io screenshot`. Does not need a window. |
| `tree [--bundle <id>]` | Pretty JSON, described below. |
| `tap <nx> <ny>` | Tap a normalized point. |
| `tap-id <query>` | Tap one element. Exact accessibility identifier wins over label. Otherwise the label, case-sensitive. Zero matches or more than one match exits non-zero and prints every candidate (`type`, `label`, `identifier`, `frame`). It does not tap the first hit. |
| `type <text> [--id <query>]` | Types `text` unchanged, including Unicode. Empty text is an error. `--id` focuses that element first. |
| `key <return\|delete\|esc\|tab\|home\|lock>` | `home` is the Home action. `lock` is an error in the simulator. |
| `drag <nx0> <ny0> <nx1> <ny1>` | Press and drag in device space. |
| `swipe <up\|down\|left\|right>` | A short drag across the middle of the screen. |
| `button <home\|lock\|volume-up\|volume-down\|rotate>` | `home` presses Home. `rotate` toggles portrait and landscape. `lock`, `volume-up`, and `volume-down` are errors in the simulator. |

`sim_driver:` plus the reason goes to stderr. JSON goes to stdout only.

`tree` prints:

```json
{ "screen": { "w": 0, "h": 0 }, "elements": [] }
```

`screen` is points. Each element has `identifier`, `label`, `type`, `frame` (`x`, `y`, `w`, `h` in points), `nx`, `ny`, `nw`, `nh`, `hittable`, `enabled`. `hittable` is true when the element is enabled and its frame intersects the screen. The printed tree keeps at most 400 elements that have a label or an identifier. `tap-id` still searches the whole guest tree.

## Guest JSON

The shell talks to the runner with files in `/tmp/mobile-skills-session`. The simulator shares the host `/tmp`. There is no socket. The Mac's loopback address is not the transport.

| File | Meaning |
| --- | --- |
| `request.json` | One JSON object, written by renaming `request.json.tmp` in that directory. |
| `response.json` | One JSON object, written the same way. |
| `ready` | Present once the runner can accept a request. |
| `front` | Bundle id the runner should activate, so the blank host app does not stay in front on the phone. |

Request fields: `op`, and when needed `bundle`, `id`, `text`, `nx`, `ny`, `nx0`, `ny0`, `nx1`, `ny1`, `direction`, `name`.

`op` is one of `tree`, `tap`, `type`, `drag`, `swipe`, `button`, `key`, `ping`, `stop`.

`tap` carries either `id` or `nx` and `ny`. `type` carries `text` and maybe `id`.

Response fields: `ok`, and when needed `error`, `screen`, `elements`. `{"ok":false,"error":"..."}` becomes a non-zero exit. The shell removes the `ok` wrapper before printing a tree.

The runner stays up for 15 minutes after the last request, then exits. The next command starts it again. A dead session is started at most twice. The second failure names `session.log`.

`button home` uses the XCUI Home action. If SpringBoard is still not in front afterward, that one action does a drag from the bottom edge (`ny` about `0.99`) to the middle of the screen. That drag is only the Home fallback. Other taps stay where they were asked.

Session state is `~/.cache/mobile-skills/session.json` (`udid`, xcodebuild `pid`). The cache follows `HOME`.
