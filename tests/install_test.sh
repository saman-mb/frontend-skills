#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

SKILLS=$(for d in "$ROOT"/skills/*/; do [ -f "$d/SKILL.md" ] && basename "$d"; done)

skill_links() {
  rel="$1"
  for name in $SKILLS; do
    dest="$TMP/$rel/$name"
    if [ ! -L "$dest" ]; then
      echo "missing symlink $rel/$name" >&2
      exit 1
    fi
    target=$(readlink "$dest")
    if [ "$target" != "$ROOT/skills/$name" ]; then
      echo "bad target $rel/$name -> $target" >&2
      exit 1
    fi
  done
}

absent_dir() {
  rel="$1"
  for name in $SKILLS; do
    if [ -e "$TMP/$rel/$name" ] || [ -L "$TMP/$rel/$name" ]; then
      echo "still present $rel/$name" >&2
      exit 1
    fi
  done
}

run() {
  HOME="$TMP" "$ROOT/install.sh" "$@"
}

if run >/dev/null 2>&1; then
  echo "missing flag should fail" >&2
  exit 1
fi

run --grok
skill_links .grok/skills
skill_links .agents/skills
absent_dir .gemini/config/skills
run --uninstall
absent_dir .grok/skills
absent_dir .agents/skills

run --agy
skill_links .gemini/config/skills
absent_dir .agents/skills
run --uninstall

run --claude
skill_links .claude/skills
absent_dir .agents/skills
run --uninstall

run --codex
skill_links .codex/skills
skill_links .agents/skills
absent_dir .cursor/skills
run --uninstall

run --cursor
skill_links .cursor/skills
skill_links .agents/skills
absent_dir .codex/skills
run --uninstall

run --pi
skill_links .pi/agent/skills
skill_links .agents/skills
run --uninstall
absent_dir .pi/agent/skills

run --opencode
skill_links .config/opencode/skills
run --uninstall
absent_dir .config/opencode/skills

run --all
skill_links .grok/skills
skill_links .gemini/config/skills
skill_links .pi/agent/skills
skill_links .config/opencode/skills
absent_dir .claude/skills
absent_dir .codex/skills
absent_dir .cursor/skills
absent_dir .agents/skills
run --uninstall

run --legacy
skill_links .grok/skills
skill_links .gemini/config/skills
skill_links .claude/skills
skill_links .codex/skills
skill_links .cursor/skills
skill_links .pi/agent/skills
skill_links .config/opencode/skills
skill_links .agents/skills
run --uninstall
absent_dir .grok/skills
absent_dir .gemini/config/skills
absent_dir .claude/skills
absent_dir .codex/skills
absent_dir .cursor/skills
absent_dir .pi/agent/skills
absent_dir .config/opencode/skills
absent_dir .agents/skills

echo "install_test ok"
