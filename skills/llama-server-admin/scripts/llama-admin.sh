#!/usr/bin/env bash
# llama-admin.sh — admin for a llama.cpp server (router or single-model; llama-server / llama.app).
#
#   llama-admin.sh port                     # find the server
#   llama-admin.sh health                   # is it alive
#   llama-admin.sh models [--reload]        # cached models (status, decision flag, size)
#   llama-admin.sh ps                       # loaded models only
#   llama-admin.sh start <repo[:QUANT]> [--wait]
#   llama-admin.sh watch                    # follow /models/sse
#   llama-admin.sh load <model-id>
#   llama-admin.sh unload <model-id>
#   llama-admin.sh delete <model-id>
#   llama-admin.sh info <model-id>
#
# Env: LLAMA_PORT (override), LLAMA_BASE_URL (honoured for discovery), LLAMA_API_KEY.
set -uo pipefail
set -e

log() { printf '%s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# --- server discovery -------------------------------------------------------
detect_port() {
  [ -n "${LLAMA_PORT:-}" ] && { printf '%s' "$LLAMA_PORT"; return 0; }
  if [ -n "${LLAMA_BASE_URL:-}" ]; then
    local p="${LLAMA_BASE_URL#*://}"; p="${p%%/*}"; p="${p##*:}"
    if curl -fsS -m2 "http://127.0.0.1:$p/health" >/dev/null 2>&1; then printf '%s' "$p"; return 0; fi
  fi
  # llama.app 9931, pi/llama.cpp convention 8080, then anything listening that answers /models
  local p
  for p in 9931 8080; do
    curl -fsS -m2 "http://127.0.0.1:$p/health" 2>/dev/null | grep -q 'status' && { printf '%s' "$p"; return 0; }
  done
  for p in $(lsof -nP -iTCP -sTCP:LISTEN 2>/dev/null | awk 'NR>1{n=$9; sub(/.*:/,"",n); print n}' | sort -un); do
    curl -fsS -m1 "http://127.0.0.1:$p/models" 2>/dev/null | grep -q '"data"' && { printf '%s' "$p"; return 0; }
  done
  return 1
}
PORT=""
base() {
  [ -n "$PORT" ] || PORT="$(detect_port)" || die "no llama.cpp router found. Start llama.app, or run llama-server with --models-dir. (Override with LLAMA_PORT.)"
  printf 'http://127.0.0.1:%s' "$PORT"
}
hdr() { [ -n "${LLAMA_API_KEY:-}" ] && printf 'Authorization: Bearer %s' "$LLAMA_API_KEY" || printf 'X-No-Auth: 1'; }
api() { # METHOD PATH [BODY]
  local m="$1" p="$2" body="${3:-}"
  local -a a=(-sS -m60 -X "$m" "$(base)$p" -H 'Content-Type: application/json')
  [ -n "${LLAMA_API_KEY:-}" ] && a+=(-H "Authorization: Bearer $LLAMA_API_KEY")
  [ -n "$body" ] && a+=(-d "$body")
  curl "${a[@]}"
}

# --- formatting -------------------------------------------------------------
fmt_models() { # reads GET /models JSON on stdin
  python3 -c '
import json, sys, os
raw = sys.stdin.read()
try:
    body = json.loads(raw)
except Exception:
    print(raw[:400] or "(empty response)"); raise SystemExit
rows = body.get("data") or body.get("models") or []
if not rows:
    print("no models yet (empty cache or preset)"); raise SystemExit
def human(n):
    for u in ("B","KiB","MiB","GiB","TiB"):
        if n < 1024: return "%.1f %s" % (n, u)
        n /= 1024
    return "%.1f PiB" % n
loaded_only = os.environ.get("ONLY_LOADED") == "1"
for m in rows:
    st = (m.get("status") or {})
    val = st.get("value") or ("loaded" if st else "?")
    if loaded_only and val not in ("loaded", "loading"):
        continue
    arch = m.get("architecture") or {}
    out = arch.get("output_modalities") or []
    inp = arch.get("input_modalities") or []
    tag = " [DECISION]" if "decisions" in out else ""
    vis = " +vision" if "image" in inp else ""
    size = m.get("size") or m.get("size_bytes") or (m.get("meta") or {}).get("size") or 0
    print("%-9s %-52s %10s%s%s" % (val, m.get("id", "?"), human(size) if size else "", tag, vis))
    if val == "loaded":
        args = " ".join(st.get("args") or [])
        if args: print("          args: %s" % args)
'
}

# --- commands ---------------------------------------------------------------
cmd_port()   { detect_port || die "llama.cpp router not running / not found."; echo; }
cmd_health() { api GET /health; echo; }
cmd_props()  { api GET /props; echo; }
cmd_slots()  { api GET /slots; echo; }
cmd_metrics(){ api GET /metrics; echo; }
cmd_tools()  { api GET /tools; echo; }
cmd_models() {
  local reload=""
  [ "${1:-}" = "--reload" ] && reload="?reload=1"
  api GET "/models$reload" | fmt_models; }
cmd_ps()     { ONLY_LOADED=1 api GET /models | fmt_models; }
cmd_info()   {
  local id="${1:-}"; [ -n "$id" ] || die "usage: info <model-id>"
  api GET /models | python3 -c '
import json,sys
want=sys.argv[1]
for m in (json.load(sys.stdin).get("data") or []):
    if m.get("id")==want or m.get("path","").endswith(want):
        print(json.dumps(m, indent=2)); raise SystemExit
print(f"model not found: {want}"); raise SystemExit(1)' "$id"; }

cmd_start() {
  local model="${1:-}"; [ -n "$model" ] || die "usage: start <owner/repo[:QUANT]> [--wait]"
  shift || true
  local wait=0
  while [ $# -gt 0 ]; do case "$1" in
    -w|--wait) wait=1 ;;
    *) die "unknown option: $1" ;;
  esac; shift; done
  log "requesting download: $model"
  local resp; resp="$(api POST /models "$(printf '{"model":"%s"}' "$model")")"
  printf '%s\n' "$resp"
  printf '%s' "$resp" | grep -q '"error"' && die "download rejected"
  [ "$wait" = 1 ] && cmd_watch "$model" || log "track progress with: $(basename "$0") watch"
}

cmd_watch() {
  local want="${1:-}"
  log "following /models/sse (ctrl-c to stop)…"
  # shellcheck disable=SC2086
  curl -sS -N "$(base)/models/sse" ${LLAMA_API_KEY:+-H "Authorization: Bearer $LLAMA_API_KEY"} | python3 -u -c '
import json,sys
want=sys.argv[1] if len(sys.argv)>1 else ""
def human(n):
    for u in ("B","KiB","MiB","GiB"):
        if n < 1024: return f"{n:.0f} {u}"
        n /= 1024
    return f"{n:.1f} TiB"
for line in sys.stdin:
    line=line.strip()
    if not line.startswith("data:"): continue
    try: ev=json.loads(line[5:].strip())
    except Exception: continue
    model=ev.get("model","")
    if want and want not in model: continue
    kind=ev.get("event"); data=ev.get("data") or {}
    if kind=="download_progress":
        for url,prog in data.items():
            done,total=prog.get("done",0),prog.get("total",0)
            pct=f"{done*100/total:.1f}%" if total else "?"
            print(f"  download {pct:>7}  {human(done)}/{human(total)}  {url.rsplit(\"/\",1)[-1]}")
    elif kind=="model_status":
        st=data.get("status"); pr=data.get("progress") or {}
        extra=f" {pr.get(\"current\",\"\")} {pr.get(\"value\",\"\")}" if pr else ""
        print(f"  status: {st}{extra}  {model}")
    else:
        print(f"  {kind}: {json.dumps(data)[:120]}  {model}")
' "$want"
}

cmd_load()   { local id="${1:-}"; [ -n "$id" ] || die "usage: load <model-id>"; api POST /models/load "$(printf '{"model":"%s"}' "$id")"; echo; }
cmd_unload() { local id="${1:-}"; [ -n "$id" ] || die "usage: unload <model-id>"; api POST /models/unload "$(printf '{"model":"%s"}' "$id")"; echo; }
cmd_delete() {
  local id="${1:-}"; [ -n "$id" ] || die "usage: delete <model-id>"
  printf 'delete %s from the llama.cpp cache? [y/N] ' "$id" >&2; read -r a
  case "$a" in y|Y) ;; *) die "cancelled";; esac
  api DELETE "/models?model=$(python3 -c 'import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1]))' "$id")"; echo; }

case "${1:-}" in
  port)    shift; cmd_port "$@" ;;
  health)  shift; cmd_health "$@" ;;
  props)   shift; cmd_props "$@" ;;
  slots)   shift; cmd_slots "$@" ;;
  metrics) shift; cmd_metrics "$@" ;;
  tools)   shift; cmd_tools "$@" ;;
  models|ls) shift; cmd_models "$@" ;;
  ps)      shift; cmd_ps "$@" ;;
  info)    shift; cmd_info "$@" ;;
  start|download|get) shift; cmd_start "$@" ;;
  watch)   shift; cmd_watch "$@" ;;
  load)    shift; cmd_load "$@" ;;
  unload)  shift; cmd_unload "$@" ;;
  delete|rm) shift; cmd_delete "$@" ;;
  -h|--help|"") sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//' ;;
  *) die "unknown command: $1 (port | health | props | slots | metrics | tools | models | ps | start | watch | load | unload | delete | info)" ;;
esac
