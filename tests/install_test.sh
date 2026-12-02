#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
HOME="$TMP" "$ROOT/install.sh" --grok
test -L "$TMP/.grok/skills/ios-sim-driver"
HOME="$TMP" "$ROOT/install.sh" --uninstall
test ! -e "$TMP/.grok/skills/ios-sim-driver"
echo "install_test ok"
