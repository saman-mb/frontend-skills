#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
DRIVER="$ROOT/skills/ios-sim-driver/scripts/sim_driver.sh"
LIVE="${HOME:?}/.cache/mobile-skills/live"
mkdir -p "$LIVE"

cleanup() {
  "$DRIVER" session down || true
}
trap cleanup EXIT

"$DRIVER" preflight
"$DRIVER" screenshot "$LIVE/before.png"
test -s "$LIVE/before.png"
"$DRIVER" session up
tree_json=$("$DRIVER" tree)
printf '%s\n' "$tree_json" | python3 -c 'import json,sys; t=json.load(sys.stdin); assert len(t["elements"]) >= 1'
"$DRIVER" button home
home_json=$("$DRIVER" tree --bundle com.apple.springboard)
printf '%s\n' "$home_json" | python3 -c 'import json,sys; t=json.load(sys.stdin); assert len(t["elements"]) >= 1'
"$DRIVER" swipe up
"$DRIVER" screenshot "$LIVE/after.png"
test -s "$LIVE/after.png"
if cmp -s "$LIVE/before.png" "$LIVE/after.png"; then
  echo "sim_driver: before.png and after.png are identical" >&2
  exit 1
fi
echo "live ok"
