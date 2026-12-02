<p align="center">
  <img src="docs/hero.jpg" alt="A hand stays on the keyboard while light reaches a browser and a phone" width="100%">
</p>

<p align="center">
  <img src="docs/mark.jpg" alt="" width="88">
</p>

<h1 align="center">samans-useful-skills-library</h1>

<p align="center">
  Agent skills worth keeping. Interfaces, local LLM runtimes, and the tools around them.
</p>

<p align="center">
  <a href="https://github.com/saman-mb/samans-useful-skills-library/actions/workflows/test.yml"><img alt="tests" src="https://github.com/saman-mb/samans-useful-skills-library/actions/workflows/test.yml/badge.svg"></a>
  <img alt="interfaces and local LLM runtimes are in scope" src="https://img.shields.io/badge/in_scope-interfaces_%C2%B7_local_LLM_runtimes-6E56CF?style=for-the-badge">
  <img alt="five skills shipped" src="https://img.shields.io/badge/shipped-6_skills-30D158?style=for-the-badge">
  <a href="https://github.com/saman-mb/samans-useful-skills-library/stargazers"><img alt="GitHub stars" src="https://img.shields.io/github/stars/saman-mb/samans-useful-skills-library?style=for-the-badge&color=111111"></a>
</p>

<p align="center">
  <img alt="SwiftUI, UIKit, React Native, Flutter, Expo" src="https://img.shields.io/badge/mobile-SwiftUI_%C2%B7_UIKit_%C2%B7_RN_%C2%B7_Flutter_%C2%B7_Expo-0A84FF?style=for-the-badge">
  <img alt="LM Studio, llama.cpp, MTPLX, oMLX" src="https://img.shields.io/badge/local_LLM-LM_Studio_%C2%B7_llama.cpp_%C2%B7_MTPLX_%C2%B7_oMLX-1F2937?style=for-the-badge">
</p>

<p align="center">
  <img alt="Grok, Claude, Cursor, Codex, Antigravity, and Pi" src="https://img.shields.io/badge/Grok_%C2%B7_Claude_%C2%B7_Cursor_%C2%B7_Codex_%C2%B7_Antigravity_%C2%B7_Pi-one_install-111111?style=for-the-badge">
</p>

A skill earns its place when an agent can install it and get real work done with
it. Most skills here drive a local API or a device; none of them are prompt
tricks.

The test badge is the `test` workflow on `main`. It runs `make test`.

## Scope

| Surface | In scope | Here now |
| --- | --- | --- |
| Mobile UI | SwiftUI, UIKit, React Native, Flutter, Expo | [`ios-sim-driver`](skills/ios-sim-driver), [`ios-qa-loop`](skills/ios-qa-loop) |
| Local LLM runtimes | LM Studio, llama.cpp, MTPLX, oMLX | four admin skills below |
| Machine health | Disk, caches, disk images, log sprawl | [`disk-reclaim`](skills/disk-reclaim) |
| Other tools | Anything with a stable CLI or HTTP API | When it is worth the maintenance |

A skill is added when it covers a real surface an agent can act on. It stays
only while that surface is maintained.

## Local LLM runtime admin

Four skills give an agent full administrative control of the model hosts on a
Mac. Each ships a `SKILL.md`, an endpoint/flag reference, and a helper script.

| Skill | Host | Surface |
| --- | --- | --- |
| [`lmstudio-admin`](skills/lmstudio-admin) | LM Studio (`:1235`) | models, downloads, load/unload, chat, MCP |
| [`llama-server-admin`](skills/llama-server-admin) | llama.cpp / llama.app (`:9931`) | router models, SSE, props/slots/metrics/tools |
| [`mtplx-admin`](skills/mtplx-admin) | MTPLX (`:8000`) | packs, serve/stop, settings, tune, traces |
| [`omlx-admin`](skills/omlx-admin) | oMLX (`:8000`) | full `/admin/api/*`: models, settings, downloads, logs, stats, MCP |

## Machine health

| Skill | Surface | Ships |
| --- | --- | --- |
| [`disk-reclaim`](skills/disk-reclaim) | disk audits, cache budgets, VM images, ClickHouse log sprawl, build output | read-only `disk-audit.sh` + per-stack fix recipes |

`disk-reclaim` is the one that answers "why is this folder huge". It measures
with `du` instead of trusting Finder, classifies each candidate as regenerable or
user data before anything is deleted, and treats "make the setting stick" as its
own step — a cache budget written to a file no process reads looks fixed and
isn't.

## Shipped: ios-sim-driver

An agent can screenshot a booted iOS Simulator, read the accessibility tree, tap, type Unicode, swipe, drag, press Home, and rotate. The person at the computer keeps the mouse and the keyboard. What changes is the phone screen.

<p>
  <img alt="macOS 14 or newer" src="https://img.shields.io/badge/macOS-14%2B-111111?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="iOS Simulator via XCUI" src="https://img.shields.io/badge/iOS_Simulator-XCUI-0A84FF?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="version 0.1.0" src="https://img.shields.io/badge/version-0.1.0-6E56CF?style=for-the-badge">
  <img alt="the pointer stays with you" src="https://img.shields.io/badge/pointer-stays_with_you-30D158?style=for-the-badge">
</p>

Commands, coordinates, and the JSON lines live in [`skills/ios-sim-driver/references/protocol.md`](skills/ios-sim-driver/references/protocol.md).

| On the phone | On the Mac |
| --- | --- |
| Taps, typing, swipes, Home, and rotation go into the simulator | The pointer stays where the person left it |
| The tree is the app's own accessibility tree | Device Hub stays out of the way |
| One booted device, or pass `--udid` | If Xcode comes forward, the previous app comes back |

### Install

`install.sh` symlinks **every skill** in `skills/` into one harness home. `HOME` is honored. Uninstall removes those symlinks and leaves a real directory alone.

```sh
./install.sh --grok      # ~/.grok/skills and ~/.agents/skills
./install.sh --agy       # ~/.gemini/config/skills
./install.sh --claude    # ~/.claude/skills
./install.sh --cursor    # ~/.cursor/skills and ~/.agents/skills
./install.sh --codex     # ~/.codex/skills and ~/.agents/skills
./install.sh --pi        # ~/.pi/agent/skills and ~/.agents/skills
./install.sh --all
./install.sh --uninstall
```

A checkout already exposes the skills at `.agents/skills` and `.grok/skills`. Plugin manifests live next to it:

| Harness | Manifest |
| --- | --- |
| Codex, Cursor, Copilot, VS Code, Kiro | `plugin.json` |
| Cursor and Grok Build | `.cursor-plugin/marketplace.json` |
| Codex | `.codex-plugin/plugin.json` and `.agents/plugins/marketplace.json` |
| Antigravity | `.antigravity-plugin/plugin.json` |
| Claude and Grok Terminal | `.claude-plugin/` |

```sh
agy plugin install .
codex plugin marketplace add saman-mb/samans-useful-skills-library
```

Cursor and Grok Build import this GitHub repo from Customize. Grok Terminal also reads the Claude marketplace with no extra manifest. Pi has no plugin file of its own; it reads `.agents/skills` in the checkout and `~/.pi/agent/skills` after `--pi`.

```sh
skills/ios-sim-driver/scripts/sim_driver.sh preflight
skills/ios-sim-driver/scripts/sim_driver.sh session up
skills/ios-sim-driver/scripts/sim_driver.sh tree
skills/ios-sim-driver/scripts/sim_driver.sh tap-id "Continue"
skills/ios-sim-driver/scripts/sim_driver.sh type "hello"
```

### Check

```sh
make test    # hermetic, no simulator
make live    # booted simulator: screenshot, tree, Home, swipe SpringBoard
```

`make live` presses Home, then swipes the SpringBoard. It leaves the app that was in front alone, and it leaves the Mac keyboard alone.
## Shipped: ios-sim-driver

An agent can screenshot a booted iOS Simulator, read the accessibility tree, tap, type Unicode, swipe, drag, press Home, and rotate. The person at the computer keeps the mouse and the keyboard. What changes is the phone screen.

<p>
  <img alt="macOS 14 or newer" src="https://img.shields.io/badge/macOS-14%2B-111111?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="iOS Simulator via XCUI" src="https://img.shields.io/badge/iOS_Simulator-XCUI-0A84FF?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="version 0.1.0" src="https://img.shields.io/badge/version-0.1.0-6E56CF?style=for-the-badge">
  <img alt="the pointer stays with you" src="https://img.shields.io/badge/pointer-stays_with_you-30D158?style=for-the-badge">
</p>

Commands, coordinates, and the JSON lines live in [`skills/ios-sim-driver/references/protocol.md`](skills/ios-sim-driver/references/protocol.md).

| On the phone | On the Mac |
| --- | --- |
| Taps, typing, swipes, Home, and rotation go into the simulator | The pointer stays where the person left it |
| The tree is the app's own accessibility tree | Device Hub stays out of the way |
| One booted device, or pass `--udid` | If Xcode comes forward, the previous app comes back |

### Install

`install.sh` symlinks **every skill** in `skills/` into one harness home. `HOME` is honored. Uninstall removes those symlinks and leaves a real directory alone.

```sh
./install.sh --grok      # ~/.grok/skills and ~/.agents/skills
./install.sh --agy       # ~/.gemini/config/skills
./install.sh --claude    # ~/.claude/skills
./install.sh --cursor    # ~/.cursor/skills and ~/.agents/skills
./install.sh --codex     # ~/.codex/skills and ~/.agents/skills
./install.sh --pi        # ~/.pi/agent/skills and ~/.agents/skills
./install.sh --all
./install.sh --uninstall
```

A checkout already exposes the skill at `.agents/skills` and `.grok/skills`. Plugin manifests live next to it:

| Harness | Manifest |
| --- | --- |
| Codex, Cursor, Copilot, VS Code, Kiro | `plugin.json` |
| Cursor and Grok Build | `.cursor-plugin/marketplace.json` |
| Codex | `.codex-plugin/plugin.json` and `.agents/plugins/marketplace.json` |
| Antigravity | `.antigravity-plugin/plugin.json` |
| Claude and Grok Terminal | `.claude-plugin/` |

```sh
agy plugin install .
codex plugin marketplace add saman-mb/samans-useful-skills-library
```

Cursor and Grok Build import this GitHub repo from Customize. Grok Terminal also reads the Claude marketplace with no extra manifest. Pi has no plugin file of its own; it reads `.agents/skills` in the checkout and `~/.pi/agent/skills` after `--pi`.

```sh
skills/ios-sim-driver/scripts/sim_driver.sh preflight
skills/ios-sim-driver/scripts/sim_driver.sh session up
skills/ios-sim-driver/scripts/sim_driver.sh tree
skills/ios-sim-driver/scripts/sim_driver.sh tap-id "Continue"
skills/ios-sim-driver/scripts/sim_driver.sh type "hello"
```

## Shipped: ios-qa-loop

An agent drives a Simulator app with `ios-sim-driver`, fixes what it finds, and appends an eval file on each pass. Existing eval files and a hand-checked golden set stay locked to the base ref. The release gate runs those scenarios with Python and git and leaves the Simulator closed.

```sh
python3 skills/ios-qa-loop/scripts/check_eval_integrity.py --root qa --base-ref origin/main
python3 skills/ios-qa-loop/scripts/run_gate.py --root qa --base-ref origin/main --report ios-qa-report.json
make -C skills/ios-qa-loop self-test
```

The loop, the hash manifest, the device gap, and the model endpoint are in [`skills/ios-qa-loop`](skills/ios-qa-loop).

## Check

```sh
make test    # hermetic, no simulator, includes the ios-qa-loop self-test
make live    # booted simulator: screenshot, tree, Home, swipe SpringBoard
```

`make live` presses Home, then swipes the SpringBoard. It leaves the app that was in front alone, and it leaves the Mac keyboard alone.
