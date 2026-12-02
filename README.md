<p align="center">
  <img src="docs/hero.jpg" alt="A hand stays on the keyboard while a thread of light reaches a phone" width="100%">
</p>

<p align="center">
  <img src="docs/mark.jpg" alt="" width="88">
</p>

<h1 align="center">mobile-skills</h1>

<p align="center">
  Drive the iOS Simulator. Leave the Mac alone.
</p>

<p align="center">
  <a href="https://github.com/saman-mb/mobile-skills/actions/workflows/test.yml"><img alt="tests" src="https://github.com/saman-mb/mobile-skills/actions/workflows/test.yml/badge.svg"></a>
  <img alt="macOS 14 or newer" src="https://img.shields.io/badge/macOS-14%2B-111111?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="iOS Simulator via XCUI" src="https://img.shields.io/badge/iOS_Simulator-XCUI-0A84FF?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="version 0.1.0" src="https://img.shields.io/badge/version-0.1.0-6E56CF?style=for-the-badge">
  <img alt="the pointer stays with you" src="https://img.shields.io/badge/pointer-stays_with_you-30D158?style=for-the-badge">
  <a href="https://github.com/saman-mb/mobile-skills/stargazers"><img alt="GitHub stars" src="https://img.shields.io/github/stars/saman-mb/mobile-skills?style=for-the-badge&color=111111"></a>
</p>

<p align="center">
  <img alt="Grok, Claude, Codex, and Antigravity" src="https://img.shields.io/badge/Grok_%C2%B7_Claude_%C2%B7_Codex_%C2%B7_Antigravity-installs_in_one_command-111111?style=for-the-badge">
</p>

v1 is `ios-sim-driver`. An agent can screenshot a booted simulator, read the accessibility tree, tap, type Unicode, swipe, drag, press Home, and rotate. The person at the computer keeps the mouse and the keyboard. What changes is the phone screen.

Commands, coordinates, and the JSON lines live in [`skills/ios-sim-driver/references/protocol.md`](skills/ios-sim-driver/references/protocol.md).

## What it feels like

| On the phone | On the Mac |
| --- | --- |
| Taps, typing, swipes, Home, and rotation go into the simulator | The pointer never moves |
| The tree is the app's own accessibility tree | Device Hub is not clicked into focus |
| One booted device, or pass `--udid` | If Xcode pops forward, the previous app comes back |

## Install

```sh
./install.sh --grok      # ~/.grok/skills
./install.sh --agy       # ~/.gemini/config/skills
./install.sh --claude    # ~/.claude/skills
./install.sh --codex     # ~/.codex/skills
./install.sh --all
./install.sh --uninstall
```

Each flag symlinks `skills/ios-sim-driver`. Uninstall removes those symlinks only.

```sh
skills/ios-sim-driver/scripts/sim_driver.sh preflight
skills/ios-sim-driver/scripts/sim_driver.sh session up
skills/ios-sim-driver/scripts/sim_driver.sh tree
skills/ios-sim-driver/scripts/sim_driver.sh tap-id "Continue"
skills/ios-sim-driver/scripts/sim_driver.sh type "hello"
```

## Check

```sh
make test    # hermetic, no simulator
make live    # booted simulator: screenshot, tree, Home, swipe SpringBoard
```

`make live` presses Home, then swipes the SpringBoard. It does not type into or tap the app that was in front. It does not claim the Mac keyboard.

The test badge above is the `test` workflow on `main`. It runs `make test`.
