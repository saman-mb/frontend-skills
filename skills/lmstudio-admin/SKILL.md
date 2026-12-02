---
name: lmstudio-admin
description: "Full admin for LM Studio's local server (this Mac: 127.0.0.1:1235). Use when asked to list, download, load or unload LM Studio models, check download progress, pick the best build for this machine, inspect loaded instances and context, or run inference against LM Studio (OpenAI /v1/chat/completions, /v1/responses, Anthropic /v1/messages, native /api/v1/chat with MCP). Also covers server lifecycle via the lms CLI. Not for llama.cpp, MTPLX or oMLX."
---

# LM Studio admin

LM Studio is a GUI app that ships **two runtimes**: llama.cpp for GGUF and MLX
for safetensors. Its server has a small native REST API plus OpenAI, Anthropic
and Jev compatibility. Anything the API does not expose (load settings like GPU
offload, server start/stop, MCP config) is **GUI/CLI-only** — do not pretend
otherwise.

## Surface

| Item | Value |
|---|---|
| Base | `http://127.0.0.1:1235` (default 1234; `LMSTUDIO_PORT`/GUI setting) |
| Native API | `/api/v1/*` |
| OpenAI | `/v1/models`, `/v1/chat/completions`, `/v1/completions`, `/v1/embeddings`, `/v1/responses` |
| Anthropic | `/v1/messages` |
| Jev | `/v1/systemone` |
| Auth | optional `Authorization: Bearer $LM_API_TOKEN` |
| Models | `~/.lmstudio/models` (managed by the app) |
| CLI | `~/.lmstudio/bin/lms` (server lifecycle, `ls`, `get`, `load`) |

Helper: `bash scripts/lmstudio-admin.sh <command>`; resolver:
`python3 scripts/resolve.py <name>`.

## Capability map

| Task | Call |
|---|---|
| List models, formats, loaded instances | `GET /api/v1/models` |
| Download | `POST /api/v1/models/download` `{model, quantization?}` |
| Download progress | `GET /api/v1/models/download/status/{job_id}` |
| Load | `POST /api/v1/models/load` `{model, context_length, flash_attention, …}` |
| Unload | `POST /api/v1/models/unload` `{instance_id}` |
| Chat (stateful, MCP) | `POST /api/v1/chat` |
| OpenAI chat / embeddings / responses | `POST /v1/chat/completions` · `/v1/embeddings` · `/v1/responses` |
| Anthropic messages | `POST /v1/messages` |
| Loaded model view | `GET /v1/models` |

**Not exposed by REST:** server start/stop, TTL, MCP server config, GPU offload
percentage, idle eviction, model deletion. Use the GUI or `lms`.

## Core workflows

```bash
# discover the port (1235 here)
bash scripts/lmstudio-admin.sh port

# list models with format + loaded instances
bash scripts/lmstudio-admin.sh models

# best build for this Mac, then download it
bash scripts/lmstudio-admin.sh resolve GLM-5.3-Flash
bash scripts/lmstudio-admin.sh start mlx-community/GLM-5.3-Flash-4bit
bash scripts/lmstudio-admin.sh status

# load / unload
curl -s localhost:1235/api/v1/models/load -H 'Content-Type: application/json' \
  -d '{"model":"qwen/qwen3.8-27b","context_length":16384,"flash_attention":true,
       "echo_load_config":true}'
curl -s localhost:1235/api/v1/models/unload -H 'Content-Type: application/json' \
  -d '{"instance_id":"qwen/qwen3.8-27b"}'

# inference
curl -s localhost:1235/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model":"<key>","messages":[{"role":"user","content":"hi"}],"max_tokens":64}'
```

The native `/api/v1/chat` additionally supports stateful chats, streaming
`model_load`/`prompt_processing` events, per-request `context_length`, and MCP
servers configured in LM Studio (see `mcp.json`).

## Conventions

- Model IDs differ per endpoint: `/api/v1/*` uses the **key** from
  `GET /api/v1/models`; `/v1/*` uses the same string as `model`.
- `format` is `gguf` or `mlx`. MLX models run on the MLX engine and **do not
  support parallel predictions**; GGUF does.
- Downloads accept catalog ids (`openai/gpt-oss-20b`) or a full HF URL;
  `quantization` only applies to HF URLs.
- There is **no job-list endpoint** — track `job_id` yourself.
- `loaded_instances[].config` shows the effective context, parallel slots,
  flash attention, expert count.

## Guardrails

- **Do not "test" the endpoint with a real model** — a download request actually
  downloads. Probe with the port and `models`.
- Confirm repo + size before pulls (50–130 GB is common).
- Prefer `mlx-community` 4-bit / `lmstudio-community` / `unsloth` Q4; avoid
  uncensored, REAP-pruned, and 1–3-bit quants unless asked.
- Unloading is destructive to in-flight requests; check `loaded_instances` first.
- `lms ps` is unreliable on this build; use the REST list.

## Reference

- `references/lmstudio-rest-api.md` — full v1 + compatibility endpoint catalog.
- `scripts/lmstudio-admin.sh` — port discovery, list, download, load/unload.
- Docs: <https://lmstudio.ai/docs/developer/rest>
