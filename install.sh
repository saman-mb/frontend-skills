#!/bin/sh
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname "$0")" && pwd)

link_skill() {
  name="$1"
  rel="$2"
  dest="$HOME/$rel"
  mkdir -p "$(dirname "$dest")"
  ln -sfn "$ROOT/skills/$name" "$dest"
}

unlink_skill() {
  dest="$HOME/$1"
  if [ -L "$dest" ]; then
    rm "$dest"
  fi
}

link_into() {
  prefix="$1"
  link_skill ios-sim-driver "$prefix/ios-sim-driver"
  link_skill ios-qa-loop "$prefix/ios-qa-loop"
}

unlink_from() {
  prefix="$1"
  unlink_skill "$prefix/ios-sim-driver"
  unlink_skill "$prefix/ios-qa-loop"
}

grok=".grok/skills"
agy=".gemini/config/skills"
claude=".claude/skills"
codex=".codex/skills"
cursor=".cursor/skills"
pi=".pi/agent/skills"
agents=".agents/skills"

case "${1:-}" in
  --grok)
    link_into "$grok"
    link_into "$agents"
    ;;
  --agy)
    link_into "$agy"
    ;;
  --claude)
    link_into "$claude"
    ;;
  --codex)
    link_into "$codex"
    link_into "$agents"
    ;;
  --cursor)
    link_into "$cursor"
    link_into "$agents"
    ;;
  --pi)
    link_into "$pi"
    link_into "$agents"
    ;;
  --all)
    link_into "$grok"
    link_into "$agy"
    link_into "$claude"
    link_into "$codex"
    link_into "$cursor"
    link_into "$pi"
    link_into "$agents"
    ;;
  --uninstall)
    unlink_from "$grok"
    unlink_from "$agy"
    unlink_from "$claude"
    unlink_from "$codex"
    unlink_from "$cursor"
    unlink_from "$pi"
    unlink_from "$agents"
    ;;
  *)
    echo "usage: install.sh --grok|--agy|--claude|--cursor|--codex|--pi|--all|--uninstall" >&2
    exit 2
    ;;
esac
