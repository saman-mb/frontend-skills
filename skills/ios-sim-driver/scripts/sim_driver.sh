#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
DRIVER="$ROOT/driver"
CACHE="${HOME:?}/.cache/mobile-skills"
BIN="$CACHE/sim-driver"
mkdir -p "$CACHE"
rebuild=0
if [ ! -x "$BIN" ]; then
  rebuild=1
elif [ -n "$(find "$DRIVER/Sources" -type f -newer "$BIN" -print -quit)" ]; then
  rebuild=1
fi
if [ "$rebuild" = 1 ]; then
  (cd "$DRIVER" && swift build -c release)
  cp "$DRIVER/.build/release/sim-driver" "$BIN"
  chmod +x "$BIN"
fi
exec "$BIN" "$@"
