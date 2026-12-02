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
cursor=".cursor/skills/ios-sim-driver"
pi=".pi/agent/skills/ios-sim-driver"
agents=".agents/skills/ios-sim-driver"

case "${1:-}" in
  --grok)
    link "$grok"
    link "$agents"
    ;;
  --agy)
    link "$agy"
    ;;
  --claude)
    link "$claude"
    ;;
  --codex)
    link "$codex"
    link "$agents"
    ;;
  --cursor)
    link "$cursor"
    link "$agents"
    ;;
  --pi)
    link "$pi"
    link "$agents"
    ;;
  --all)
    link "$grok"
    link "$agy"
    link "$claude"
    link "$codex"
    link "$cursor"
    link "$pi"
    link "$agents"
    ;;
  --uninstall)
    unlink "$grok"
    unlink "$agy"
    unlink "$claude"
    unlink "$codex"
    unlink "$cursor"
    unlink "$pi"
    unlink "$agents"
    ;;
  *)
    echo "usage: install.sh --grok|--agy|--claude|--cursor|--codex|--pi|--all|--uninstall" >&2
    exit 2
    ;;
esac
