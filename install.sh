#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
SKILL="$ROOT/skills/ios-sim-driver"

link() {
  dest="$HOME/$1"
  mkdir -p "$(dirname "$dest")"
  ln -sfn "$SKILL" "$dest"
}

unlink() {
  dest="$HOME/$1"
  if [ -L "$dest" ]; then
    rm "$dest"
  fi
}

grok=".grok/skills/ios-sim-driver"
agy=".gemini/config/skills/ios-sim-driver"
claude=".claude/skills/ios-sim-driver"
codex=".codex/skills/ios-sim-driver"

case "${1:-}" in
  --grok) link "$grok" ;;
  --agy) link "$agy" ;;
  --claude) link "$claude" ;;
  --codex) link "$codex" ;;
  --all)
    link "$grok"
    link "$agy"
    link "$claude"
    link "$codex"
    ;;
  --uninstall)
    unlink "$grok"
    unlink "$agy"
    unlink "$claude"
    unlink "$codex"
    ;;
  *)
    echo "usage: install.sh --grok|--agy|--claude|--codex|--all|--uninstall" >&2
    exit 2
    ;;
esac
