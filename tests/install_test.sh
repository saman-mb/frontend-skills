#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

skill_link() {
  if [ ! -L "$TMP/$1" ]; then
    echo "missing symlink $1" >&2
    exit 1
  fi
  target=$(readlink "$TMP/$1")
  if [ "$target" != "$ROOT/skills/ios-sim-driver" ]; then
    echo "bad target $1 -> $target" >&2
    exit 1
  fi
}

absent() {
  if [ -e "$TMP/$1" ] || [ -L "$TMP/$1" ]; then
    echo "still present $1" >&2
    exit 1
  fi
}

run() {
  HOME="$TMP" "$ROOT/install.sh" "$@"
}

if run >/dev/null 2>&1; then
  echo "missing flag should fail" >&2
  exit 1
fi

run --grok
skill_link .grok/skills/ios-sim-driver
skill_link .agents/skills/ios-sim-driver
absent .gemini/config/skills/ios-sim-driver
run --uninstall
absent .grok/skills/ios-sim-driver
absent .agents/skills/ios-sim-driver

run --agy
skill_link .gemini/config/skills/ios-sim-driver
absent .agents/skills/ios-sim-driver
run --uninstall

run --claude
skill_link .claude/skills/ios-sim-driver
absent .agents/skills/ios-sim-driver
run --uninstall

run --codex
skill_link .codex/skills/ios-sim-driver
skill_link .agents/skills/ios-sim-driver
absent .cursor/skills/ios-sim-driver
run --uninstall

run --cursor
skill_link .cursor/skills/ios-sim-driver
skill_link .agents/skills/ios-sim-driver
absent .codex/skills/ios-sim-driver
run --uninstall

run --pi
skill_link .pi/agent/skills/ios-sim-driver
skill_link .agents/skills/ios-sim-driver
run --uninstall
absent .pi/agent/skills/ios-sim-driver

run --all
skill_link .grok/skills/ios-sim-driver
skill_link .gemini/config/skills/ios-sim-driver
skill_link .claude/skills/ios-sim-driver
skill_link .codex/skills/ios-sim-driver
skill_link .cursor/skills/ios-sim-driver
skill_link .pi/agent/skills/ios-sim-driver
skill_link .agents/skills/ios-sim-driver
run --uninstall
absent .grok/skills/ios-sim-driver
absent .gemini/config/skills/ios-sim-driver
absent .claude/skills/ios-sim-driver
absent .codex/skills/ios-sim-driver
absent .cursor/skills/ios-sim-driver
absent .pi/agent/skills/ios-sim-driver
absent .agents/skills/ios-sim-driver

mkdir -p "$TMP/.claude/skills/ios-sim-driver"
run --uninstall
test -d "$TMP/.claude/skills/ios-sim-driver"

echo "install_test ok"
