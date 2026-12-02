#!/bin/sh
# Optional real-device pass. The default gate does not call this script.
# See references/device-gap.md for jetsam, thermal, and timeout scale.
set -eu

scale="${IOS_QA_TIMEOUT_SCALE:-3}"
base="${IOS_QA_DEVICE_TIMEOUT:-60}"
require=0
dry=0

usage() {
  echo "usage: device_pass.sh [--require] [--dry-run] [--timeout SEC] [-- command]" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --require)
      require=1
      shift
      ;;
    --dry-run)
      dry=1
      shift
      ;;
    --timeout)
      [ $# -ge 2 ] || usage
      base="$2"
      shift 2
      ;;
    --)
      shift
      break
      ;;
    *)
      usage
      ;;
  esac
done

case "$scale" in
  ''|*[!0-9]*)
    echo "device pass: IOS_QA_TIMEOUT_SCALE must be a positive integer" >&2
    exit 2
    ;;
esac
case "$base" in
  ''|*[!0-9]*)
    echo "device pass: timeout must be a positive integer number of seconds" >&2
    exit 2
    ;;
esac
if [ "$scale" -lt 1 ] || [ "$base" -lt 1 ]; then
  echo "device pass: scale and timeout must be >= 1" >&2
  exit 2
fi

budget=$((scale * base))
export IOS_QA_TIMEOUT_SCALE="$scale"
export IOS_QA_DEVICE_BUDGET_SEC="$budget"

if [ "$dry" -eq 1 ]; then
  echo "device pass dry-run: scale ${scale} base ${base}s budget ${budget}s"
  exit 0
fi

skip() {
  echo "device pass skipped: $1"
  if [ "$require" -eq 1 ]; then
    exit 1
  fi
  exit 0
}

if ! command -v xcrun >/dev/null 2>&1; then
  skip "xcrun not available"
fi

if ! output=$(xcrun devicectl list devices 2>&1); then
  printf '%s\n' "$output"
  skip "xcrun devicectl list devices failed"
fi
printf '%s\n' "$output"

count=0
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in
    ''|*[Nn]o\ [Dd]evice*)
      continue
      ;;
    Name|Name\ *|Devices|Devices:*|Devices\ *)
      continue
      ;;
  esac
  stripped=$(printf '%s' "$line" | tr -d '[:space:]-')
  if [ -z "$stripped" ]; then
    continue
  fi
  count=$((count + 1))
done <<EOF
$output
EOF

if [ "$count" -eq 0 ]; then
  skip "no device listed"
fi

if [ $# -eq 0 ]; then
  exit 0
fi

"$@" &
pid=$!
elapsed=0
while kill -0 "$pid" 2>/dev/null; do
  if [ "$elapsed" -ge "$budget" ]; then
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    echo "device pass: timed out after ${budget}s (${base}s × ${scale})" >&2
    exit 1
  fi
  sleep 1
  elapsed=$((elapsed + 1))
done
wait "$pid"
