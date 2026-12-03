---
name: omlx-admin
description: "Full admin for oMLX, the Apple-Silicon MLX server (default 127.0.0.1:8000). Use when asked to list/load/unload oMLX models, start or stop the oMLX server, download a Hugging Face model into oMLX, check download progress, read or change per-model settings (mtp_enabled, context, memory guard, turboquant), global server settings, logs, stats, usage, cache, profiles, or to run inference against oMLX (/v1/chat/completions, /v1/messages). Also use for GLM-5.3-Flash / glm5_next troubleshooting in oMLX. Not for LM Studio, llama.cpp or MTPLX."
---

# oMLX admin

oMLX is the only host here with a native `glm5_next` (GLM-5.3-Flash) path and
Lightning MTP. It exposes a rich admin REST API under `/admin` plus
OpenAI-, Anthropic- and Jev-compatible inference.

## Surface

| Item | Value |
|---|---|
| Base | `http://127.0.0.1:8000` (port = `server.port` in `~/.omlx/settings.json`) |
| Admin prefix | `/admin/api/*` |
| Auth | `Authorization: Bearer <auth.api_key>` from `~/.omlx/settings.json`; omitted when `auth.skip_api_key_verification` is true |
| Models | `~/.omlx/models/<dir>` — model ID is the **directory name**, URL-encoded |
| CLI | `~/.omlx/bin/omlx start\|stop\|restart\|serve\|launch\|diagnose\|cluster` |
| Logs | `~/.omlx/logs/` |

Helper: `bash scripts/omlx-admin.sh <command>` (discovers port + key).

## Capability map

| Task | Call |
|---|---|
| List models + per-model settings | `GET /admin/api/models` |
| Load / unload | `POST /admin/api/models/{id}/load` · `/unload` |
| Abort one request | `POST /admin/api/models/{id}/requests/{rid}/abort` |
| Change model settings | `PUT /admin/api/models/{id}/settings` |
| Reset / recipes / optimal | `POST …/settings/reset` · `/recipe` · `GET/POST …/settings/optimal` |
| Profiles | `GET/POST /admin/api/models/{id}/profiles`, `…/{name}/apply` |
| Download HF repo | `POST /admin/api/hf/download` |
| Download tasks | `GET /admin/api/hf/tasks`, `…/cancel/{id}`, `…/retry/{id}` |
| Search / recommend | `GET /admin/api/hf/search?q=` · `/hf/recommended` |
| Global settings | `GET/POST /admin/api/global-settings`, `/defaults` |
| Server info / restart | `GET /admin/api/server-info` · `POST /admin/api/server/restart` |
| Logs | `GET /admin/api/logs?lines=200` |
| Stats / usage | `GET /admin/api/stats?scope=session\|alltime` · `/usage?range=7d` |
| Cache | `POST /admin/api/ssd-cache/clear` · `/hot-cache/clear` |
| Rescan models | `POST /admin/api/reload` |
| MoE offload fit | `GET /admin/api/models/{id}/moe-offload-fit` |
| LoRA adapters | `GET /admin/api/models/{id}/lora-adapters` |

Inference: `POST /v1/chat/completions`, `/v1/completions`, `/v1/messages`,
`/v1/responses`, `/v1/embeddings`, `/v1/rerank`, `/v1/tokenize`,
`/v1/detokenize`, `/v1/models`, `/v1/models/status`, `/v1/systemone`,
`/v1/decisions`, `/v1/audio/*`, `/v1/mcp/*`.

## Core workflows

```bash
# health + models
curl -s localhost:8000/health
curl -s -H "Authorization: Bearer $KEY" localhost:8000/admin/api/models

# download (whole repo, or a file subset), then poll
curl -s -X POST localhost:8000/admin/api/hf/download \
  -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
  -d '{"repo_id":"mlx-community/GLM-5.3-Flash-4bit"}'
curl -s -H "Authorization: Bearer $KEY" localhost:8000/admin/api/hf/tasks

# load / unload
curl -s -X POST localhost:8000/admin/api/models/GLM-5.3-Flash-oQ4e-mtp/load \
  -H "Authorization: Bearer $KEY"

# per-model settings (partial update; keys are the model_settings keys)
curl -s -X PUT localhost:8000/admin/api/models/GLM-5.3-Flash-oQ4e-mtp/settings \
  -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
  -d '{"mtp_enabled":true,"mtp_fixed_depth":2,"max_context_window":32768}'

# global settings / logs / stats
curl -s -H "Authorization: Bearer $KEY" localhost:8000/admin/api/global-settings
curl -s -H "Authorization: Bearer $KEY" 'localhost:8000/admin/api/logs?lines=200'
curl -s -H "Authorization: Bearer $KEY" 'localhost:8000/admin/api/stats?scope=session'
```

Inference is OpenAI-shaped, so any client works:

```bash
curl -s localhost:8000/v1/chat/completions \
  -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
  -d '{"model":"<id>","messages":[{"role":"user","content":"hi"}],"max_tokens":64}'
```

## Visualize tok/s

- **Built-in dashboard:** open `http://127.0.0.1:8000/` → **Status → Serving Stats**.
  Shows avg generation/prefill tok/s, tokens served, cache efficiency; filter by
  model and toggle session/all-time. Polls live.
- **Per-request sparkline:** `omlx-tps run "prompt" --model <id>` streams one
  request and draws live tok/s, then prints the exact rate, tokens and TTFT.
- **Live monitor (any client):** `omlx-tps watch [--model <id>]` polls the
  server's counters every second and draws a rolling sparkline — run it in a
  split pane while chatting or while pi/gateway traffic is flowing.
- oMLX has **no Prometheus `/metrics`**, so `toptop --ai` will not show its
  tok/s; use the dashboard or `omlx-tps`.

`omlx-tps` lives at `scripts/omlx-tps.py` (symlink it into `~/.local/bin`).

## Settings that matter

Per-model (`PUT …/settings`): `mtp_enabled`, `mtp_fixed_depth`,
`max_context_window`, `max_tokens`, `temperature`, `top_p`, `top_k`,
`turboquant_kv_enabled`, `turboquant_kv_bits`, `moe_expert_offload_enabled`,
`is_pinned`, `is_favorite`, `dflash_enabled`, `specprefill_enabled`.

Global (`POST …/global-settings`): `server.host/port`, `model.model_dirs`,
`memory.memory_guard_tier` + `custom_ceiling_gb`, `scheduler.*`, `cache.*`,
`auth.*`, `mcp.config_path` / `mcp.expose_tools`.

## Guardrails

- **Never delete a model the user did not name.** There is no delete endpoint —
  delete from disk only on explicit request.
- **TurboQuant KV and Lightning MTP conflict.** oMLX refuses both; disable
  TurboQuant before enabling MTP.
- **Memory guard is real**: `balanced` ceilings around 191.7 GB; a 180 GB model
  plus KV needs `custom` (~230 GB) and `sudo sysctl iogpu.wired_limit_mb=245760`.
- **Port 8000 collides with MTPLX.** Check `/health` and who owns the port first.
- `POST /api/reload` re-discovers models; it may unload pinned models if files
  changed under it.
- Admin calls need the key even when inference is open (`skip_api_key_verification`
  only affects auth-less mode).

## Reference

- `references/admin-api.md` — full endpoint catalog, payloads, settings keys.
- `scripts/omlx-admin.sh` — port/key discovery + subcommands.
- Server docs: <https://omlx.ai/docs>
