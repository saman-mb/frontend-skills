#!/bin/sh
# Read-only disk audit for a dev Mac. Prints ranked candidates; deletes nothing.
set -u

hr() { printf '\n== %s\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }
dirsize() { [ -e "$1" ] && du -sh "$1" 2>/dev/null | cut -f1; }

hr "volume"
df -h /System/Volumes/Data 2>/dev/null | tail -1 | awk '{print "used "$3"  free "$4"  ("$5" used)"}'

hr "home top level (allocated)"
du -shx "$HOME"/*/ 2>/dev/null | sort -rh | head -10

hr "Library heavyweights"
du -shx "$HOME"/Library/Containers/* 2>/dev/null | sort -rh | head -8
du -shx "$HOME"/Library/Application\ Support/* 2>/dev/null | sort -rh | head -8

hr "docker"
if have docker && docker info >/dev/null 2>&1; then
  docker system df 2>/dev/null
  printf '\n-- largest volumes --\n'
  docker system df -v 2>/dev/null | sed -n '/VOLUME NAME/,$p' | head -15
  raw=$(ls -1 "$HOME"/Library/Containers/com.docker.docker/Data/vms/*/data/Docker.raw 2>/dev/null | head -1)
  [ -n "$raw" ] && printf '\nDocker.raw allocated: %s\n' "$(dirsize "$raw")"
else
  echo "docker not running or not installed"
fi

hr "clickhouse system logs (>1G is abnormal)"
if have docker && docker ps --format '{{.Names}}' 2>/dev/null | grep -q clickhouse; then
  c=$(docker ps --format '{{.Names}}' | grep clickhouse | head -1)
  docker exec "$c" clickhouse-client -q \
    "SELECT table, formatReadableSize(sum(bytes_on_disk)) FROM system.parts WHERE active AND database='system' GROUP BY table ORDER BY sum(bytes_on_disk) DESC LIMIT 6 FORMAT TSV" 2>/dev/null \
    || echo "(query failed; check CLICKHOUSE_USER/PASSWORD)"
else
  echo "no clickhouse container running"
fi

hr "local LLM caches"
for p in \
  "$HOME/.lmstudio/.internal/prompt-cache" \
  "$HOME/.lmstudio/apps/bionic/settings.json" \
  "$HOME/.lmstudio/settings.json" \
  "$HOME/.lmstudio/models" \
  "$HOME/.omlx/cache" \
  "$HOME/.omlx/models" \
  "$HOME/.mtplx" \
  "$HOME/.cache/huggingface"
do
  [ -e "$p" ] && printf '%-58s %s\n' "$(dirsize "$p")" "${p#$HOME/}"
done
# The live prompt-cache budget vs what is actually on disk.
for f in "$HOME/.lmstudio/settings.json" "$HOME/.lmstudio/apps/bionic/settings.json"; do
  [ -f "$f" ] && grep -o '"omlxPromptCacheMaxSizeGiB": [^,}]*' "$f" 2>/dev/null \
    | sed "s|^|budget in ${f#$HOME/}: |"
done

hr "dev build output (regenerable)"
if [ -d "$HOME/dev" ]; then
  find "$HOME/dev" -maxdepth 4 -type d \
    \( -name target -o -name build -o -name node_modules -o -name .venv -o -name DerivedData \) \
    -prune 2>/dev/null | while IFS= read -r d; do
      printf '%-7s %s\n' "$(dirsize "$d")" "${d#$HOME/}"
    done | sort -rh | head -15
fi

hr "trash and snapshots"
printf '%-7s Trash\n' "$(dirsize "$HOME/.Trash" | sed 's/^$/0B/')"
tmutil listlocalsnapshots / 2>/dev/null | sed -n 's/^com\.apple\.TimeMachine\.\(.*\)/snapshot  \1/p' | tail -5

hr "notes"
cat <<'EOF'
- Finder / Space Lens sizes are logical; du is allocated. APFS clones inflate the former.
- Verify anything you delete is not a live build target before removing it.
- After changing a cache budget or log retention, restart the process and re-read the value.
EOF
