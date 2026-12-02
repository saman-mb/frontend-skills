# Simulator to device

The loop drives the iOS Simulator. The gate never does. A pass on the Simulator is evidence about a Mac-speed process with the Mac's memory. A phone is a different machine. Budget a separate device pass when the build is meant for a handset.

`scripts/device_pass.sh` is that pass. It is optional. The release gate does not call it. With no `xcrun`, when `xcrun devicectl list devices` fails, or when that listing names no device, the script prints `device pass skipped` and exits 0. `--require` turns each of those skips into exit 1. A successful exit code with only a header is still no device.

## Memory pressure and jetsam

The Simulator uses the Mac's RAM. A phone jetsams the process when it crosses the device memory limit: the system kills it, often with no Swift exception and no failed assertion. A large image cache, a log that keeps every frame, or a model left mapped can survive for a whole Simulator session and die on the phone the first time another app needs memory.

The headless gate cannot see a jetsam event. After a device run, look at the device crash log for a jetsam reason and a memory footprint. `xcrun devicectl` can list the device and launch the app; it does not turn a Simulator pass into a memory-limit pass.

## Thermal and CPU speed

Simulator code runs on the desktop CPU. It does not sit in a pocket, and it does not thermally throttle. A phone's CPU is slower when it is cold, slower again on battery, and slower again after a few minutes of steady work. Animation completion, debounced search, camera startup, and on-device inference all move. A race that loses on the phone wins on the Mac because the Mac finishes the slow side first.

Treat a Simulator timing result as a lower bound. If the interaction depends on finishing inside a fixed number of milliseconds, measure it on the device before calling the build done.

## Timeouts

A timeout that passes at Mac speed fails on a phone when the same number is too small for the slower CPU. Raising the timeout inside an existing eval is a loosened assertion, and the integrity checker fails the gate for it. Put a device-sized budget on a new case, or scale the existing budget at run time.

`IOS_QA_TIMEOUT_SCALE` multiplies scenario `timeout_ms` in the gate and the watchdog in `device_pass.sh`. Scale 1 is the Simulator. The device script defaults the scale to 3 when the variable is unset.

| Where it runs | Scale | Why |
| --- | --- | --- |
| Simulator on the Mac | 1 | Desktop CPU, no thermal cap |
| Device on power, still cool | 2 | Phone CPU, including cold start |
| Device on battery | 3 | Default for `device_pass.sh` |
| Device warm or already throttling | 5 | Thermal limit. Fix the product timeout in a new case if 5x is still too tight |

`device_pass.sh` computes `budget = scale × IOS_QA_DEVICE_TIMEOUT` (default base 60 seconds) and exports `IOS_QA_TIMEOUT_SCALE` and `IOS_QA_DEVICE_BUDGET_SEC`. The watchdog polls once a second and kills the child at the budget. `--dry-run` prints the numbers and does not look for a device.

```sh
sh scripts/device_pass.sh --dry-run
IOS_QA_TIMEOUT_SCALE=2 sh scripts/device_pass.sh --timeout 45 -- \
  xcrun devicectl device process launch --device <udid> <bundle-id>
```

List hardware before a launch:

```sh
xcrun devicectl list devices
```

The `<udid>` and `<bundle-id>` come from that list and from the app you were asked to test. This skill does not pick a bundle id.
