# LM Studio REST API reference

Base `http://127.0.0.1:1235` on this Mac (default 1234). Auth (optional):
`Authorization: Bearer $LM_API_TOKEN`.
Docs: <https://lmstudio.ai/docs/developer/rest>

## Native v1 (recommended)

| Method | Path | Body / query |
|---|---|---|
| GET | `/api/v1/models` | — |
| POST | `/api/v1/models/load` | `model`, `context_length`, `eval_batch_size`, `flash_attention`, `num_experts`, `offload_kv_cache_to_gpu`, `echo_load_config` |
| POST | `/api/v1/models/unload` | `instance_id` (required) |
| POST | `/api/v1/models/download` | `model` (catalog id or HF URL), `quantization` (HF URL only) |
| GET | `/api/v1/models/download/status/{job_id}` | — |
| POST | `/api/v1/chat` | OpenAI-style + `model`, `context_length`, `stream`, MCP |

### List response

`{"models":[{type, publisher, key, display_name, architecture, quantization:{name,
bits_per_weight}, size_bytes, params_string, loaded_instances:[{id, config:{context_length,
eval_batch_size, parallel, flash_attention, num_experts, offload_kv_cache_to_gpu}}],
max_context_length, format:"gguf"|"mlx", capabilities:{vision, trained_for_tool_use,
reasoning:{allowed_options, default}}, variants?, selected_variant?}]}`

### Load response

`{type, instance_id, load_time_seconds, status:"loaded", load_config?}`.
`load_config` (only with `echo_load_config`) reflects the **effective** values,
including ones you did not send.

### Unload

Missing `instance_id` → `{"error":{"code":"missing_required_parameter",
"param":"instance_id"}}`. Unload by instance, not by model key.

### Download status

`{job_id, status: downloading|paused|completed|failed|already_downloaded,
total_size_bytes, downloaded_bytes, bytes_per_second?, estimated_completion?,
started_at, completed_at?}`. No list-jobs endpoint.

### Chat

Same message/tool shape as OpenAI chat, plus native streaming events:
`model_load`, `prompt_processing`, `message.delta`, `chat.end`. `context_length`
can be set per request; MCP servers configured in LM Studio are available to the
model. Stateful chats keep history server-side.

## OpenAI-compatible

| Method | Path | Notes |
|---|---|---|
| GET | `/v1/models` | OpenAI-shaped list |
| POST | `/v1/chat/completions` | custom tools, no MCP |
| POST | `/v1/completions` | legacy |
| POST | `/v1/embeddings` | embedding models |
| POST | `/v1/responses` | MCP + custom tools + assistant messages |
| POST | `/v1/chat/completions/input_tokens` | token counting (llama.cpp engine) |
| POST | `/v1/responses/input_tokens` | token counting |

`/v1/responses` supports remote MCPs and the MCPs configured in LM Studio;
`/v1/chat/completions` does not.

## Anthropic-compatible

| Method | Path |
|---|---|
| POST | `/v1/messages` |

Streaming + custom tools; no MCP, no stateful chats.

## Jev (TypeSafe) compatibility

| Method | Path |
|---|---|
| POST | `/v1/systemone` | decisions / classifiers |

## v0 (legacy, pre-0.4.0)

Still served for old clients; prefer v1. Endpoints include
`/api/v0/models`, `/api/v0/chat/completions`, `/api/v0/completions`,
`/api/v0/embeddings`. Do not build new tooling on it.

## MCP via API

MCP servers live in LM Studio's `mcp.json` (Program tab → Install → Edit
mcp.json; Cursor-style `command`/`args`/`env` or `url`/`headers`). They are
exposed to `/api/v1/chat` and `/v1/responses`; `/v1/chat/completions` and
`/v1/messages` do not see them. API-side, per-request MCP servers are accepted by
`/api/v1/chat` in recent builds.

## `lms` CLI (lifecycle, not REST)

```
lms server start|stop|status
lms ls                    # list downloaded models
lms ps                    # loaded models (unreliable on this build)
lms get <model>[@quant]   # download
lms load <model> [-c ctx] [--gpu <ratio>] [--identifier <id>]
lms unload <id>|--all
lms log stream
lms daemon up|down
```

Server start/stop, GPU offload ratio, TTL, and MCP config have **no REST
endpoint**; use `lms` or the GUI.

## Errors

```json
{"error":{"type":"invalid_request","code":"missing_required_parameter","param":"model"}}
{"error":{"type":"model_not_found"}}
{"error":{"type":"job_not_found"}}
```

## Engine split

- `format: gguf` → llama.cpp engine: parallel slots, flash attention, GPU
  offload, KV cache offload, expert count.
- `format: mlx` → MLX engine: no parallel predictions; load config is mostly
  GUI-managed.
