---
name: llama-server-admin
description: "Full admin for llama.cpp's HTTP server, both router mode and single-model mode (this Mac: llama.app on 127.0.0.1:9931). Use when asked to list cached or loaded llama.cpp models, download a GGUF from Hugging Face, load/unload/delete a model, follow load or download progress, read server props/slots/metrics, control slots or LoRA adapters, inspect tools/MCP, or run inference (/v1/chat/completions, /completion, /embeddings, /rerank, /infill). Not for LM Studio, MTPLX or oMLX."
---

# llama.cpp server admin

`llama-server` has two shapes:

- **Router mode** (no `-m`/`-hf`; what llama.app runs): owns a model cache and
  serves `/models*` management endpoints.
- **Single-model mode** (`-m` or `-hf`): no router endpoints; only inference,
  `/props`, `/slots`, `/metrics`, `/health`.

Manage the router; use the same port for inference. Server *configuration* is
launch flags/env — there is no settings API (except `POST /props` when started
with `--props`).

## Surface

| Item | Value |
|---|---|
| Base | `http://127.0.0.1:9931` (`LLAMA_PORT` / `--port`; default 8080) |
| Auth | `Authorization: Bearer $LLAMA_API_KEY` when started with `--api-key` |
| Cache | llama.cpp cache dir (`~/.cache/llama.cpp` or app-managed) |
| Model IDs | `owner/repo:QUANT` (router) — not paths, not LM Studio keys |
| CLI | `llama-server` flags; llama.app menu bar |

Helper: `bash scripts/llama-admin.sh <command>`.

## Capability map

### Router mode

| Task | Call |
|---|---|
| Health | `GET /health` |
| List models + status/modalities | `GET /models` (`?reload=1` to rescan) |
| Download | `POST /models` `{model, sidecars?}` |
| Load / unload / pause download | `POST /models/load` · `/models/unload` `{model}` |
| Delete cached model | `DELETE /models?model=<id>` |
| Events | `GET /models/sse` |

### Single-model mode

| Task | Call |
|---|---|
| Props / modalities / template | `GET /props` |
| Change props | `POST /props` (needs `--props`) |
| Slots state | `GET /slots` |
| Save/restore/erase slot KV | `POST /slots/{id}?action=save\|restore\|erase` |
| Metrics | `GET /metrics` (`--metrics`) |
| LoRA adapters | `GET/POST /lora-adapters` |
| Tools (built-in + MCP) | `GET /tools` |
| Tokenize / detokenize | `POST /tokenize` · `/detokenize` |
| Apply chat template | `POST /apply-template` |
| Completion / chat | `POST /completion` · `/v1/chat/completions` |
| Infill | `POST /infill` |
| Embeddings / rerank | `POST /v1/embeddings` · `/v1/rerank` |
| TTS | `POST /v1/audio/speech` |

## Core workflows

```bash
# router
curl -s localhost:9931/health
curl -s localhost:9931/models
curl -s -X POST localhost:9931/models/load   -d '{"model":"ggml-org/Kev-9B-GGUF:Q8_0"}'
curl -s -X POST localhost:9931/models/unload -d '{"model":"ggml-org/Kev-9B-GGUF:Q8_0"}'
curl -s -X POST localhost:9931/models -d '{"model":"unsloth/GLM-5.3-Flash-GGUF:Q4_K_M","sidecars":["mmproj"]}'
curl -N localhost:9931/models/sse

# inference
curl -s localhost:9931/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model":"<id>","messages":[{"role":"user","content":"hi"}],"max_tokens":64}'

# introspection
curl -s localhost:9931/props
curl -s localhost:9931/slots
curl -s localhost:9931/metrics
```

## Conventions

- Router IDs are `owner/repo:QUANT`. Bare paths and short names are rejected.
- `status.value`: `loaded | unloaded | loading | sleeping | downloading |
  incomplete`. `architecture.output_modalities` containing `decisions` marks a
  decision model.
- `sidecars`: `mmproj`, `mtp`, `dflash`, `eagle3`, `dspark`. Posting an existing
  model resumes missing sidecars; `DELETE /models&sidecar=<kind>` drops them.
- Gated repos need `HF_TOKEN` in the **server** environment — the router fetches,
  not the client.
- `--models-max`, `--models-dir`, `--models-preset`, `--models-autoload`,
  `--sleep-idle-seconds`, `--cache-ram` control router behaviour.
- Speculative decoding is a launch flag: `--spec-type draft-mtp` (or
  `draft-dflash`, `draft-simple`, ngram variants) plus `--spec-draft-n-max`.
- MCP: `--mcp-servers-config mcp.json` (stdio only, Cursor-compatible) exposes
  tools as `<server>_<tool>` in `GET /tools`; unrelated to `--ui-mcp-proxy`.

## Guardrails

- **`/models` does not exist in single-model mode.** If it 404s, you are on a
  direct `-m` server; manage it with flags, not the router API.
- **Delete is permanent.** `DELETE /models` drops cached files; never delete a
  model the user did not name.
- **`DELETE` also cancels downloads** and removes partial files.
- Confirm repo, quant and size before a pull.
- `--api-key` on a non-loopback host is mandatory; tools/MCP require it unless
  `--allow-unauthenticated-tools`.
- mmap can misreport load progress; use `--load-mode none` when it matters.

## Reference

- `references/llama-router-api.md` — router endpoints, payloads, SSE events.
- `references/llama-server-api.md` — single-model endpoints and flags.
- Upstream: <https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md>
