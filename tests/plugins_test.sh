#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
python3 "$ROOT/tests/check_plugins.py"

link_ok() {
  link="$ROOT/$1"
  if [ ! -L "$link" ]; then
    echo "plugins: $1 is not a symlink" >&2
    exit 1
  fi
  if [ "$(readlink "$link")" != "../skills" ]; then
    echo "plugins: $1 should point at ../skills" >&2
    exit 1
  fi
  test -f "$link/ios-sim-driver/SKILL.md"
}

link_ok ".agents/skills"
link_ok ".grok/skills"

width=$(sips -g pixelWidth "$ROOT/docs/mark.jpg" | awk '/pixelWidth/ { print $2 }')
height=$(sips -g pixelHeight "$ROOT/docs/mark.jpg" | awk '/pixelHeight/ { print $2 }')
if [ "$width" != "$height" ] || [ "$width" -lt 128 ]; then
  echo "plugins: docs/mark.jpg must be a square of at least 128px" >&2
  exit 1
fi

echo "plugins_test ok"
