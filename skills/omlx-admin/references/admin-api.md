# oMLX admin API reference

Base `http://127.0.0.1:8000`; admin prefix `/admin`. Auth:
`Authorization: Bearer <auth.api_key>` unless `auth.skip_api_key_verification`
is true in `~/.omlx/settings.json`.

Model IDs are directory names under `~/.omlx/models` (URL-encode `/` and
spaces). `GET /admin/api/models` returns the canonical IDs.

## Models

| Method | Path | Body / query | Notes |
|---|---|---|---|
| GET | `/admin/api/models` | — | list + per-model settings/status |
| POST | `/admin/api/models/{id}/load` | — | loads into memory; 400 if already loading |
| POST | `/admin/api/models/{id}/unload` | — | 400 when not loaded |
| POST | `/admin/api/models/{id}/requests/{rid}/abort` | — | stops one request, keeps model |
| POST | `/admin/api/reload` | — | rescan dirs, re-read settings, preload pinned |
| GET | `/admin/api/models/{id}/generation_config` | — | recommended sampling + max ctx from config.json |
| GET | `/admin/api/models/{id}/moe-offload-fit` | `?mtp_enabled=&qwen4_ple_ssd_offload=` | max expert residency that fits |
| GET | `/admin/api/models/{id}/lora-adapters` | — | adapters + why they don't fit |
| POST | `/admin/api/models/{id}/import-mtplx` | — | import an MTPLX sidecar MTP head |

Load response: `{"status":"ok","model_id":…,"message":…}`. Unload is
idempotent-ish: 404 unknown, 400 not loaded, 409 still loading.

## Model settings

| Method | Path | Body |
|---|---|---|
| PUT | `/admin/api/models/{id}/settings` | partial dict of any key below |
| POST | `/admin/api/models/{id}/settings/reset` | `{}` — factory values |
| POST | `/admin/api/models/{id}/settings/recipe` | `{"recipe":"…"}` |
| GET | `/admin/api/models/{id}/settings/optimal` | — |
| POST | `/admin/api/models/{id}/settings/optimal` | `{"benchmark_id":"…"}` |
| GET | `/admin/api/profile-fields` | — |
| GET/POST/PUT/DELETE | `/admin/api/models/{id}/profiles[/{name}]` | `{"name":…,"settings":{…}}` |
| POST | `/admin/api/models/{id}/profiles/{name}/apply` | — |

Common keys (full set is whatever `GET /admin/api/models` returns under
`settings`):

```
mtp_enabled, mtp_fixed_depth, vlm_mtp_enabled, dflash_enabled,
max_context_window, max_tokens, temperature, top_p, top_k,
turboquant_kv_enabled, turboquant_kv_scheme, turboquant_kv_bits,
moe_expert_offload_enabled, moe_expert_offload_resident_fraction,
specprefill_enabled, a8_prefill_enabled, is_pinned, is_favorite, is_hidden,
trust_remote_code, reasoning_effort, thinking_budget_enabled,
guided_grammar_enabled, lora_adapter
```

Example:

```json
{ "mtp_enabled": true, "mtp_fixed_depth": 2,
  "max_context_window": 32768, "is_pinned": true }
```

`mtp_enabled` and `turboquant_kv_enabled` are mutually exclusive.

## Downloads

| Method | Path | Body / query |
|---|---|---|
| POST | `/admin/api/hf/download` | `{"repo_id":"owner/repo","hf_token":"","files":["…"]?}` |
| GET | `/admin/api/hf/tasks` | — |
| POST | `/admin/api/hf/cancel/{task_id}` | — |
| POST | `/admin/api/hf/retry/{task_id}` | `{"hf_token":""}` |
| DELETE | `/admin/api/hf/task/{task_id}` | — |
| GET | `/admin/api/hf/search` | `?q=&sort=trending&limit=100&mlx_only=true&min_params=&max_params=&min_size=&max_size=` |
| GET | `/admin/api/hf/recommended` | `?mlx_only=true&model_format=` |

Task object: `task_id, repo_id, status (pending|downloading|paused|completed|failed),
progress (0-1), total_size, downloaded_size, speed_bps, eta_seconds, error, files`.

**No `revision` field** — the endpoint always pulls the default branch. Use the
`hf` CLI when a pinned commit matters.

## Global settings & server

| Method | Path | Notes |
|---|---|---|
| GET | `/admin/api/global-settings` | full settings tree |
| GET | `/admin/api/global-settings/defaults` | factory defaults |
| POST | `/admin/api/global-settings` | partial update; returns applied list |
| GET | `/admin/api/server-info` | host, port, aliases |
| POST | `/admin/api/server/restart` | restart after bind changes |

Global keys: `server.{host,port,log_level,cors_origins,server_aliases,
max_concurrent_requests,auto_start_on_launch}`, `model.{model_dirs,model_dir,
model_fallback}`, `memory.{memory_guard_tier,custom_ceiling_gb,soft_threshold,
hard_threshold}`, `scheduler.{max_concurrent_requests,chunked_prefill,…}`,
`cache.{enabled,ssd_cache_dir,ssd_cache_max_size,hot_cache_max_size,…}`,
`auth.{api_key,skip_api_key_verification,allow_unauthenticated_inference,sub_keys}`,
`mcp.{config_path,expose_tools}`, `huggingface.endpoint`, `sampling.*`.

`memory_guard_tier`: `safe | balanced | aggressive | custom`. Binding/port and
MCP path changes need a restart; the rest apply live.

## Observability

| Method | Path | Query |
|---|---|---|
| GET | `/admin/api/logs` | `?lines=100..10000&file=` |
| GET | `/admin/api/stats` | `?model=&scope=session\|alltime` |
| POST | `/admin/api/stats/clear` · `/clear-alltime` | — |
| GET | `/admin/api/usage` | `?range=today\|yesterday\|7d\|30d\|90d\|month&model=&include_details=` |
| GET | `/admin/api/activity` | — |
| POST | `/admin/api/ssd-cache/clear` · `/hot-cache/clear` | — |
| POST | `/admin/api/cache/probe` | — |
| GET | `/admin/api/grammar/parsers` | — |

## MCP

| Method | Path |
|---|---|
| GET | `/v1/mcp/tools` |
| GET | `/v1/mcp/servers` |
| POST | `/v1/mcp/execute` — `{"tool":…,"arguments":{…}}` |

Servers are configured with `--mcp-config <json>` / `OMLX_MCP_CONFIG` or
`mcp.config_path`; `mcp.expose_tools` toggles the routes.

## Inference

OpenAI: `/v1/models`, `/v1/chat/completions`, `/v1/completions`,
`/v1/responses`, `/v1/embeddings`, `/v1/rerank`, `/v1/tokenize`,
`/v1/detokenize`.
Anthropic: `/v1/messages`, `/v1/messages/count_tokens`.
Jev: `/v1/systemone`, `/v1/decisions`.
Audio: `/v1/audio/{speech,transcriptions,voices,process}`, `/v1/realtime`.
Other: `/v1/models/status`, `/v1/web`.

Chat body follows OpenAI (`model`, `messages`, `max_tokens`, `temperature`,
`top_p`, `stream`, tools). The model ID must be a loaded or loadable model dir.

## CLI

```
omlx start|stop|restart      managed background server
omlx serve [--model-dir …] [--host] [--port] [--memory-guard TIER]
           [--memory-guard-gb N] [--max-concurrent-requests N]
           [--mcp-config FILE] [--api-key KEY] [--headless]
omlx diagnose menubar        menubar diagnostics
omlx cluster …               multi-node
```

`omlx serve` persists flags into settings (they apply to future runs), so a
scratch-port test mutates `server.port`.
