#!/usr/bin/env bash
# mtplx-admin.sh — model and server admin for MTPLX (Apple Silicon).
#
#   mtplx-admin.sh port                     # is the server up, and where
#   mtplx-admin.sh health                   # probe the OpenAI endpoint
#   mtplx-admin.sh models                   # cached packs + completeness
#   mtplx-admin.sh pull <repo> [--wait]
#   mtplx-admin.sh inspect <repo>
#   mtplx-admin.sh status
#   mtplx-admin.sh serve <repo> [--port N] [--profile P]
#   mtplx-admin.sh stop [PORT]
#   mtplx-admin.sh remove <repo>
#   mtplx-admin.sh settings [get|set k=v...]
#   mtplx-admin.sh hardware
#   mtplx-admin.sh architectures
#   mtplx-admin.sh cache
#
# Env: MTPLX_BIN (override CLI path), MTPLX_PORT (override server port), MTPLX_CACHE_DIR.
set -uo pipefail
set -e

log() { printf '%s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

MTPLX="${MTPLX_BIN:-$HOME/.mtplx/bin/mtplx}"
[ -x "$MTPLX" ] || MTPLX="$(command -v mtplx || true)"
[ -n "$MTPLX" ] && [ -x "$MTPLX" ] || die "mtplx CLI not found. Install MTPLX.app (it writes ~/.mtplx/bin/mtplx)."

# --- server discovery -------------------------------------------------------
detect_port() {
  [ -n "${MTPLX_PORT:-}" ] && { printf '%s' "$MTPLX_PORT"; return 0; }
  local p
  for p in 8000 8080; do
    curl -fsS -m2 "http://127.0.0.1:$p/v1/models" >/dev/null 2>&1 && { printf '%s' "$p"; return 0; }
  done
  return 1
}
base() { local p; p="$(detect_port)" || die "MTPLX server is not answering. Start it: $(basename "$0") serve <repo>  (or use the app's menu bar)."; printf 'http://127.0.0.1:%s' "$p"; }

# --- commands ---------------------------------------------------------------
cmd_port()   { detect_port || die "MTPLX server not running."; echo; }
cmd_health() { curl -fsS -m5 "$(base)/v1/models" | python3 -c 'import json,sys; d=json.load(sys.stdin); print("ok —", len(d.get("data",[])), "model(s) advertised")'; }

cmd_models() {
  local args=("$@")
  "$MTPLX" models --json "${args[@]+"${args[@]}"}" | python3 -c '
import json, sys
d = json.load(sys.stdin)
rows = d.get("models") or []
print("cache: %s" % d.get("cache_dir", "?"))
if not rows:
    print("no packs cached yet — download one with: pull <owner/repo>")
    raise SystemExit
for m in rows:
    val = m.get("validation") or {}
    missing = val.get("missing_files") or []
    state = "complete" if not missing else "INCOMPLETE (%d file(s) missing)" % len(missing)
    flags = []
    if m.get("is_primary"): flags.append("primary")
    if m.get("recommended_profile"): flags.append("profile=" + str(m["recommended_profile"]))
    if not m.get("has_runtime_contract"): flags.append("no runtime contract")
    size = m.get("size_gb")
    print("  %-58s %8s  %s%s" % (m.get("repo_id","?"), ("%.1f GB" % size) if size else "?", state,
                                 ("  [" + ", ".join(flags) + "]") if flags else ""))
    if missing and len(missing) <= 4:
        print("        missing: %s" % ", ".join(missing))
'
}

cmd_pull() {
  local repo="${1:-}"; [ -n "$repo" ] || die "usage: pull <owner/repo> [--wait]"
  shift || true
  local -a extra=()
  local wait=0
  while [ $# -gt 0 ]; do case "$1" in
    -w|--wait) wait=1 ;;
    --backend) extra+=(--download-backend "${2:-}"); shift ;;
    --revision) extra+=(--revision "${2:-}"); shift ;;
    *) die "unknown option: $1" ;;
  esac; shift; done
  log "pulling $repo (cache: ${MTPLX_CACHE_DIR:-$HOME/.mtplx/models})"
  if [ "$wait" = 1 ]; then
    "$MTPLX" pull "$repo" --progress-json "${extra[@]+"${extra[@]}"}"
  else
    "$MTPLX" pull "$repo" "${extra[@]+"${extra[@]}"}"
  fi
}

cmd_inspect() {
  local repo="${1:-}"; [ -n "$repo" ] || die "usage: inspect <owner/repo> [--require-mtp]"
  shift || true
  "$MTPLX" inspect "$repo" "$@"
}

cmd_status() { "$MTPLX" status "$@"; }

cmd_serve() {
  local repo="${1:-}"; [ -n "$repo" ] || die "usage: serve <owner/repo> [--port N] [--profile P]"
  shift || true
  local -a args=(--model "$repo")
  while [ $# -gt 0 ]; do case "$1" in
    --port) args+=(--port "$2"); shift ;;
    --profile) args+=(--profile "$2"); shift ;;
    --depth) args+=(--depth "$2"); shift ;;
    *) die "unknown option: $1" ;;
  esac; shift; done
  log "starting MTPLX server (foreground; ctrl-c to stop): $MTPLX serve ${args[*]}"
  exec "$MTPLX" serve "${args[@]}" --yes
}

cmd_stop() { "$MTPLX" stop "${1:+--port "$1"}" 2>/dev/null || "$MTPLX" stop; }
cmd_cache() {
  local dir="${MTPLX_CACHE_DIR:-$HOME/.mtplx/models}"
  printf '%s\n' "$dir"
  [ -d "$dir" ] && du -sh "$dir" 2>/dev/null | awk '{print "  total:", $1}'
  [ -d "$dir" ] && ls -1 "$dir" 2>/dev/null | sed 's/^/  - /'
}
cmd_remove() {
  local repo="${1:-}"; [ -n "$repo" ] || die "usage: remove <owner/repo>"
  printf 'delete cached pack %s? [y/N] ' "$repo" >&2; read -r a
  case "$a" in y|Y) ;; *) die "cancelled";; esac
  "$MTPLX" remove "$repo" --yes
}

case "${1:-}" in
  port)    shift; cmd_port "$@" ;;
  health)  shift; cmd_health "$@" ;;
  models|ls) shift; cmd_models "$@" ;;
  pull|download|get) shift; cmd_pull "$@" ;;
  inspect) shift; cmd_inspect "$@" ;;
  status)  shift; cmd_status "$@" ;;
  settings) shift; "$MTPLX" settings "$@" ;;
  hardware) shift; "$MTPLX" hardware "$@" ;;
  architectures|arch) shift; "$MTPLX" model architectures "$@" ;;
  serve)   shift; cmd_serve "$@" ;;
  stop)    shift; cmd_stop "$@" ;;
  cache)   shift; cmd_cache "$@" ;;
  remove|rm|delete) shift; cmd_remove "$@" ;;
  -h|--help|"") sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//' ;;
  *) die "unknown command: $1 (port | health | models | pull | inspect | status | serve | stop | cache | remove)" ;;
esac
