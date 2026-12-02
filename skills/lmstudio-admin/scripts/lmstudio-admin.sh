#!/usr/bin/env bash
# lmstudio-admin.sh — full, API-driven LM Studio model manager.
#
#   lmstudio-admin.sh port
#   lmstudio-admin.sh models               # list downloaded models
#   lmstudio-admin.sh resolve <name>       # best build for this Mac (no download)
#   lmstudio-admin.sh start <name> [--quant Q4_K_M] [--wait]
#                        (accepts a loose name OR a repo; auto-picks the best build)
#   lmstudio-admin.sh status                # all tracked jobs
#   lmstudio-admin.sh status <job_id>       # one job
#   lmstudio-admin.sh watch <job_id>        # live progress
#   lmstudio-admin.sh forget [<job_id>|completed]
#   lmstudio-admin.sh load <model_key>
#   lmstudio-admin.sh unload <instance_id>
#
# Env: LMSTUDIO_PORT, LM_API_TOKEN (if auth enabled).
set -uo pipefail
set -e

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/lmstudio-download"
JOBS="$STATE_DIR/jobs.tsv"
mkdir -p "$STATE_DIR"; [ -f "$JOBS" ] || : > "$JOBS"
SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

log() { printf '%s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# --- port discovery ---------------------------------------------------------
detect_port() {
  [ -n "${LMSTUDIO_PORT:-}" ] && { printf '%s' "$LMSTUDIO_PORT"; return 0; }
  local p
  for p in $(lsof -nP -iTCP -sTCP:LISTEN 2>/dev/null | awk 'NR>1{n=$9; sub(/.*:/,"",n); print n}' | sort -un); do
    curl -fsS -m1 "http://127.0.0.1:$p/api/v1/models" 2>/dev/null | grep -q '"models"' && { printf '%s' "$p"; return 0; }
  done
  for p in 1234 1235 1236; do
    curl -fsS -m1 "http://127.0.0.1:$p/api/v1/models" 2>/dev/null | grep -q '"models"' && { printf '%s' "$p"; return 0; }
  done
  return 1
}
PORT=""
base() { [ -n "$PORT" ] || PORT="$(detect_port)" || die "LM Studio server not found. Start it (Developer → Start Server) or set LMSTUDIO_PORT."; printf 'http://127.0.0.1:%s' "$PORT"; }

api() { # METHOD PATH [BODY]
  local m="$1" p="$2" body="${3:-}"
  local -a a=(-sS -m60 -X "$m" "$(base)$p")
  [ -n "${LM_API_TOKEN:-}" ] && a+=(-H "Authorization: Bearer $LM_API_TOKEN")
  [ -n "$body" ] && a+=(-H 'Content-Type: application/json' -d "$body")
  curl "${a[@]}"
}

# Choose the best build for this machine (MLX 4-bit first) unless the given repo
# is already a concrete, loadable build.
resolve() { command python3 "$SKILL_DIR/scripts/resolve.py" "$1"; }

human() { awk -v b="$1" 'BEGIN{u="B";s=b; if(s>=1024){s/=1024;u="KiB"}; if(s>=1024){s/=1024;u="MiB"}; if(s>=1024){s/=1024;u="GiB"}; printf "%.1f %s",s,u}'; }

fmt_status() {
  printf '%s' "$1" | jq -r '
    (.status // "?") as $st
    | (.downloaded_bytes // 0) as $d
    | (.total_size_bytes // 0) as $t
    | (.bytes_per_second // 0) as $r
    | (if $t>0 then ((($d*100/$t)|floor)|tostring)+"%" else "-" end) as $pct
    | (if $r>0 then (((($r/1048576)*10)|floor)/10|tostring)+" MiB/s" else "-" end) as $sp
    | "\($st)  \($pct)  \($sp)  \((($d/1048576)|floor))MiB/\((($t/1048576)|floor))MiB"
  ' 2>/dev/null || printf '%s' "$1"
}

# --- commands ---------------------------------------------------------------
cmd_port() { detect_port || die "LM Studio server not running / not found"; echo; }
cmd_resolve() { local q="${1:-}"; [ -n "$q" ] || die "usage: resolve <query>"; resolve "$q"; }

cmd_models() { curl -fsS -m10 -H "${LM_API_TOKEN:+Authorization: Bearer $LM_API_TOKEN}" "$(base)/api/v1/models" | jq -r '.models[] | "\(.key)  [\(.quantization.name // "?"), \(.format // "?")]  \((.size_bytes/1073741824*10|floor)/10)GB"' 2>/dev/null \
  || api GET /api/v1/models; }

cmd_start() {
  local model="${1:-}"; [ -n "$model" ] || die "usage: start <model|hf-url> [--quant Q4_K_M] [--wait]"
  shift || true
  local resolved; resolved="$(resolve "$model")" || die "could not resolve '$model'"
  [ "$resolved" != "$model" ] && log "resolved: $model -> $resolved"
  model="$resolved"
  # LM Studio accepts a bare id only for its own catalog; arbitrary HF repos need
  # a full Hugging Face link.
  case "$model" in
    http*) : ;;
    */*)   model="https://huggingface.co/$model" ;;
  esac
  local quant="" wait=0
  while [ $# -gt 0 ]; do case "$1" in
    -q|--quant) quant="${2:-}"; shift ;;
    -w|--wait)  wait=1 ;;
    *) die "unknown option: $1" ;;
  esac; shift; done
  local body
  if [ -n "$quant" ]; then body="$(printf '{"model":"%s","quantization":"%s"}' "$model" "$quant")"
  else body="$(printf '{"model":"%s"}' "$model")"; fi
  local resp; resp="$(api POST /api/v1/models/download "$body")" || die "download request failed"
  printf '%s\n' "$resp"
  printf '%s' "$resp" | jq -e '.error' >/dev/null 2>&1 && die "download rejected"
  local job status; job="$(printf '%s' "$resp" | jq -r '.job_id // empty')"; status="$(printf '%s' "$resp" | jq -r '.status // empty')"
  if [ -z "$job" ]; then log "status: $status (nothing to track)"; return 0; fi
  printf '%s\t%s\t%s\n' "$job" "$model" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$JOBS"
  log "tracked job: $job"
  [ "$wait" = 1 ] && cmd_watch "$job" || true
}

cmd_status() {
  local job="${1:-}"
  if [ -n "$job" ]; then api GET "/api/v1/models/download/status/$job"; echo; return; fi
  printf '%-20s %-42s %s\n' "JOB" "MODEL" "STATUS"
  local n=0
  while IFS=$'\t' read -r j m t; do
    [ -n "$j" ] || continue
    local s; s="$(api GET "/api/v1/models/download/status/$j" 2>/dev/null || echo '{}')"
    printf '%-20s %-42s %s\n' "$j" "${m:0:42}" "$(fmt_status "$s")"
    n=$((n+1))
  done < "$JOBS"
  if [ "$n" = 0 ]; then printf 'no tracked downloads\n'; fi
}

cmd_watch() {
  local job="${1:-}"; [ -n "$job" ] || die "usage: watch <job_id>"
  local s
  while :; do
    s="$(api GET "/api/v1/models/download/status/$job")" || die "status request failed"
    printf '%s' "$s" | jq -e '.error' >/dev/null 2>&1 && { echo; die "$(printf '%s' "$s" | jq -r '.error.message')"; }
    printf '\r%s   ' "$(fmt_status "$s")"
    case "$(printf '%s' "$s" | jq -r '.status // empty')" in
      completed|failed) echo; return 0 ;;
    esac
    sleep 2
  done
}

cmd_forget() {
  local what="${1:-completed}"
  if [ "$what" = "completed" ] || [ "$what" = "all" ]; then
    local tmp; tmp="$(mktemp)"
    while IFS=$'\t' read -r j m t; do
      [ -n "$j" ] || continue
      local st; st="$(api GET "/api/v1/models/download/status/$j" 2>/dev/null | jq -r '.status // empty')"
      if [ "$what" = "all" ] || [ "$st" = "completed" ] || [ "$st" = "failed" ] || [ "$st" = "already_downloaded" ]; then
        log "forget $j ($st)"
      else
        printf '%s\t%s\t%s\n' "$j" "$m" "$t" >> "$tmp"
      fi
    done < "$JOBS"
    mv "$tmp" "$JOBS"
  else
    grep -v "^$what	" "$JOBS" > "$JOBS.tmp" && mv "$JOBS.tmp" "$JOBS" || : > "$JOBS"
    log "forgot $what"
  fi
}

cmd_load()   { local m="${1:-}"; [ -n "$m" ] || die "usage: load <model_key>"; api POST /api/v1/models/load "$(printf '{"model":"%s"}' "$m")"; echo; }
cmd_unload() { local i="${1:-}"; [ -n "$i" ] || die "usage: unload <instance_id>"; api POST /api/v1/models/unload "$(printf '{"instance_id":"%s"}' "$i")"; echo; }

case "${1:-}" in
  port)    shift; cmd_port "$@" ;;
  models|ls) shift; cmd_models "$@" ;;
  resolve) shift; cmd_resolve "$@" ;;
  start|download|get) shift; cmd_start "$@" ;;
  status)  shift; cmd_status "$@" ;;
  watch)   shift; cmd_watch "$@" ;;
  forget)  shift; cmd_forget "$@" ;;
  load)    shift; cmd_load "$@" ;;
  unload)  shift; cmd_unload "$@" ;;
  -h|--help|"") sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//' ;;
  *) die "unknown command: $1 (port | models | start | status | watch | forget | load | unload)" ;;
esac
