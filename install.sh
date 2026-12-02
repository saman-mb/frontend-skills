#!/bin/sh
# Install every skill in this repo into one or more agent harnesses.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
SKILLS_DIR="$ROOT/skills"

link_dir() {
  rel="$1"
  mkdir -p "$HOME/$rel"
  for dir in "$SKILLS_DIR"/*/; do
    dir=${dir%/}
    [ -f "$dir/SKILL.md" ] || continue
    name=$(basename "$dir")
    ln -sfn "$dir" "$HOME/$rel/$name"
  done
}

unlink_dir() {
  rel="$1"
  for dir in "$SKILLS_DIR"/*/; do
    dir=${dir%/}
    [ -f "$dir/SKILL.md" ] || continue
    name=$(basename "$dir")
    dest="$HOME/$rel/$name"
    if [ -L "$dest" ]; then rm "$dest"; fi
  done
}

grok=".grok/skills"
agy=".gemini/config/skills"
claude=".claude/skills"
codex=".codex/skills"
cursor=".cursor/skills"
pi=".pi/agent/skills"
opencode=".config/opencode/skills"
agents=".agents/skills"

case "${1:-}" in
  --grok)   link_dir "$grok"; link_dir "$agents" ;;
  --agy)    link_dir "$agy" ;;
  --claude) link_dir "$claude" ;;
  --codex)  link_dir "$codex"; link_dir "$agents" ;;
  --cursor) link_dir "$cursor"; link_dir "$agents" ;;
  --pi)     link_dir "$pi"; link_dir "$agents" ;;
  --opencode) link_dir "$opencode" ;;
  --all)
    # Only the harnesses actually installed here. Cursor, Claude Code and Codex
    # are not on this machine; use --legacy to populate those config trees too.
    link_dir "$grok"
    link_dir "$agy"
    link_dir "$pi"
    link_dir "$opencode"
    ;;
  --legacy)
    link_dir "$grok"
    link_dir "$agy"
    link_dir "$claude"
    link_dir "$codex"
    link_dir "$cursor"
    link_dir "$pi"
    link_dir "$opencode"
    link_dir "$agents"
    ;;
  --uninstall)
    unlink_dir "$grok"
    unlink_dir "$agy"
    unlink_dir "$claude"
    unlink_dir "$codex"
    unlink_dir "$cursor"
    unlink_dir "$pi"
    unlink_dir "$opencode"
    unlink_dir "$agents"
    ;;
  *)
    echo "usage: install.sh --grok|--agy|--claude|--cursor|--codex|--pi|--opencode|--all|--legacy|--uninstall" >&2
    exit 2
    ;;
esac
