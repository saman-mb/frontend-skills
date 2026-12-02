#!/bin/sh
# oMLX admin helper. Usage: omlx-admin.sh <command> [args]
set -eu

SETTINGS="$HOME/.omlx/settings.json"
read_setting() {
  python3 - "$SETTINGS" "$1" <<'PY'
import json,sys
try: d=json.load(open(sys.argv[1]))
except Exception: sys.exit(0)
v=d
for k in sys.argv[2].split('.'):
    if not isinstance(v,dict): sys.exit(0)
    v=v.get(k)
print(v if v is not None else "")
PY
}

PORT=$(read_setting server.port); PORT=${PORT:-8000}
BASE="http://127.0.0.1:$PORT"
SKIP=$(read_setting auth.skip_api_key_verification)
KEY=""
[ "$SKIP" = "True" ] || KEY=$(read_setting auth.api_key)

req() { # method path [json]
  m=$1; p=$2; body=${3:-}
  if [ -n "$KEY" ]; then
    set -- -H "Authorization: Bearer $KEY"
  else
    set --
  fi
  if [ -n "$body" ]; then
    curl -sS -X "$m" "$BASE$p" "$@" -H 'Content-Type: application/json' -d "$body"
  else
    curl -sS -X "$m" "$BASE$p" "$@"
  fi
}

pretty() { python3 -c 'import json,sys;print(json.dumps(json.load(sys.stdin),indent=2))'; }

case "${1:-}" in
  port)    echo "$PORT" ;;
  status)  req GET /health; echo; req GET /admin/api/server-info; echo ;;
  models)  req GET /admin/api/models | pretty ;;
  load)    req POST "/admin/api/models/$2/load"; echo ;;
  unload)  req POST "/admin/api/models/$2/unload"; echo ;;
  settings) req GET "/admin/api/models/$2/settings" | pretty ;;
  set)
    id=$2; shift 2; body="{}"
    for kv in "$@"; do
      k=${kv%%=*}; v=${kv#*=}
      body=$(python3 -c 'import json,sys;d=json.loads(sys.argv[1]);v=sys.argv[3]
try: v=json.loads(v)
except Exception: pass
d[sys.argv[2]]=v;print(json.dumps(d))' "$body" "$k" "$v")
    done
    req PUT "/admin/api/models/$id/settings" "$body"; echo ;;
  download) req POST /admin/api/hf/download "{\"repo_id\":\"$2\"}"; echo ;;
  tasks)   req GET /admin/api/hf/tasks | pretty ;;
  cancel)  req POST "/admin/api/hf/cancel/$2"; echo ;;
  logs)    req GET "/admin/api/logs?lines=${2:-200}" | pretty ;;
  stats)   req GET "/admin/api/stats?scope=${2:-session}" | pretty ;;
  usage)   req GET "/admin/api/usage?range=${2:-today}" | pretty ;;
  reload)  req POST /admin/api/reload; echo ;;
  restart) req POST /admin/api/server/restart; echo ;;
  *) echo "usage: $0 port|status|models|load <id>|unload <id>|settings <id>|set <id> k=v...|download <repo>|tasks|cancel <id>|logs [n]|stats [scope]|usage [range]|reload|restart" >&2; exit 2 ;;
esac
