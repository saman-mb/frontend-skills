# llama.cpp single-model server API

Started with `-m`, `-hf` or `--model`. Router endpoints (`/models*`) do **not**
exist here; use launch flags to change configuration.

Auth: `Authorization: Bearer $LLAMA_API_KEY` when `--api-key` is set.

## Introspection

| Method | Path | Notes |
|---|---|---|
| GET | `/health` | `{"status":"ok"}` |
| GET | `/props` | model path, modalities, chat template, build info, `voices`, default params |
| POST | `/props` | change global props — only with `--props` |
| GET | `/slots` | per-slot state: id, prompt, tokens, `is_processing`, timings |
| POST | `/slots/{id}?action=save\|restore\|erase` | KV checkpoint; needs `--slot-save-path` |
| GET | `/metrics` | Prometheus; needs `--metrics` |
| GET | `/lora-adapters` | loaded adapters + scales |
| POST | `/lora-adapters` | set scales (apply/unapply) |
| GET | `/tools` | built-in + MCP tools (`--tools`, `--mcp-servers-config`) |

`GET /props` fields include: `model_path`, `chat_template`, `modalities`,
`n_ctx`, `total_slots`, `is_sleeping`, `build_info`, `default_generation_settings`,
`voices` (TTS), `media_path`.

## Inference

| Method | Path | Notes |
|---|---|---|
| POST | `/completion` | non-OpenAI; `prompt`, `n_predict`, `temperature`, `stream`, `grammar` |
| POST | `/v1/chat/completions` | OpenAI chat; tools, JSON schema, vision |
| POST | `/v1/completions` | OpenAI legacy |
| POST | `/v1/responses` | OpenAI Responses |
| POST | `/v1/embeddings` | OpenAI embeddings |
| POST | `/embedding` | non-OpenAI embeddings |
| POST | `/v1/rerank`, `/rerank`, `/v1/reranking` | reranking (`--rerank`) |
| POST | `/infill` | code infill (FIM) |
| POST | `/tokenize` | `{"content":…}` |
| POST | `/detokenize` | `{"tokens":[…]}` |
| POST | `/apply-template` | render a chat template |
| POST | `/v1/audio/speech` | TTS (`--tts-*`, model-dependent) |
| POST | `/v1/chat/completions/control` | steer a running generation |
| POST | `/v1/chat/completions/input_tokens` · `/v1/responses/input_tokens` | token counting |

Chat body: standard OpenAI (`model`, `messages`, `max_tokens`, `temperature`,
`top_p`, `stream`, `tools`, `response_format`, `reasoning_effort`).
`model` may be omitted on single-model servers; use the alias from `/props`.

## Configuration (flags, not API)

Performance / memory: `-c/--ctx-size`, `-np/--parallel`, `-b/--batch-size`,
`-ub/--ubatch-size`, `-ngl/--gpu-layers`, `-fa/--flash-attn`, `-ctk/-ctv`
(KV types), `-cram/--cache-ram`, `--cache-reuse`, `--context-shift`.
MoE/offload: `-cmoe/--cpu-moe`, `-ncmoe/--n-cpu-moe`, `--moe-cache-mib`,
`--models-memory-margin` (router).
Speculative decoding: `--spec-type none,draft-simple,draft-mtp,draft-dflash,…`,
`--spec-draft-model`, `--spec-draft-n-max`, `--spec-draft-n-min`,
`--spec-draft-hf`.
Chat behaviour: `--jinja/--no-jinja`, `--chat-template`, `--chat-template-file`,
`--reasoning-format`, `-rea/--reasoning`, `--reasoning-budget`,
`--prefill-assistant`.
Agent/tools: `--tools`, `--agent`, `--mcp-servers-config`, `--mcp-servers-json`,
`--ui-mcp-proxy`, `--allow-unauthenticated-tools`.
Server: `--host`, `--port`, `--api-key`, `--api-key-file`, `--metrics`,
`--props`, `--slots`, `--timeout`, `--cors-origins`.

Every flag has an `LLAMA_ARG_*` env equivalent; the flag wins.

## MCP

stdio transport only. Cursor-compatible file:

```json
{"mcpServers":{"fs":{"command":"/path/server","args":[],"env":{},"cwd":"/tmp","timeout_ms":30000}}}
```

Tools appear as `<server>_<tool>` in `GET /tools` and in the chat UI. Servers are
spawned once to list tools, then per call. Child processes inherit the server's
privileges — declare only trusted commands. `--ui-mcp-proxy` is unrelated (CORS
proxy for the web UI).
