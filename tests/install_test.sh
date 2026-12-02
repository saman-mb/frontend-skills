#!/bin/sh
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

skill_link() {
  if [ ! -L "$TMP/$1" ]; then
    echo "missing symlink $1" >&2
    exit 1
  fi
  target=$(readlink "$TMP/$1")
  if [ "$target" != "$ROOT/skills/$2" ]; then
    echo "bad target $1 -> $target" >&2
    exit 1
  fi
}

expect_linked() {
  skill_link "$1/ios-sim-driver" ios-sim-driver
  skill_link "$1/ios-qa-loop" ios-qa-loop
}

absent() {
  if [ -e "$TMP/$1" ] || [ -L "$TMP/$1" ]; then
    echo "still present $1" >&2
    exit 1
  fi
}

expect_absent() {
  absent "$1/ios-sim-driver"
  absent "$1/ios-qa-loop"
}

run() {
  HOME="$TMP" "$ROOT/install.sh" "$@"
}

if run >/dev/null 2>&1; then
  echo "missing flag should fail" >&2
  exit 1
fi

run --grok
expect_linked .grok/skills
expect_linked .agents/skills
expect_absent .gemini/config/skills
run --uninstall
expect_absent .grok/skills
expect_absent .agents/skills

run --agy
expect_linked .gemini/config/skills
expect_absent .agents/skills
run --uninstall

run --claude
expect_linked .claude/skills
expect_absent .agents/skills
run --uninstall

run --codex
expect_linked .codex/skills
expect_linked .agents/skills
expect_absent .cursor/skills
run --uninstall

run --cursor
expect_linked .cursor/skills
expect_linked .agents/skills
expect_absent .codex/skills
run --uninstall

run --pi
expect_linked .pi/agent/skills
expect_linked .agents/skills
run --uninstall
expect_absent .pi/agent/skills

run --all
expect_linked .grok/skills
expect_linked .gemini/config/skills
expect_linked .claude/skills
expect_linked .codex/skills
expect_linked .cursor/skills
expect_linked .pi/agent/skills
expect_linked .agents/skills
run --uninstall
expect_absent .grok/skills
expect_absent .gemini/config/skills
expect_absent .claude/skills
expect_absent .codex/skills
expect_absent .cursor/skills
expect_absent .pi/agent/skills
expect_absent .agents/skills

mkdir -p "$TMP/.claude/skills/ios-sim-driver"
mkdir -p "$TMP/.claude/skills/ios-qa-loop"
run --uninstall
test -d "$TMP/.claude/skills/ios-sim-driver"
test -d "$TMP/.claude/skills/ios-qa-loop"

echo "install_test ok"
