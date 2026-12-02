# llama.cpp router API

Router mode = `llama-server` started **without** `-m`/`--hf`/`--model` (llama.app
does this; port 9931 here). Router endpoints manage a model cache and proxy
inference to child servers.

Auth: `Authorization: Bearer $LLAMA_API_KEY` when started with `--api-key`.

## Management

| Method | Path | Body / query |
|---|---|---|
| GET | `/health` | — → `{"status":"ok"}` |
| GET | `/models` | `?reload=1` rescans the source |
| POST | `/models/load` | `{"model":"owner/repo:QUANT"}` → `{"success":true}` |
| POST | `/models/unload` | `{"model":…}` — also pauses a download |
| POST | `/models` | `{"model":…, "sidecars":["mmproj","mtp"]}` starts download |
| DELETE | `/models` | `?model=…` deletes cached model (+ `&sidecar=kind` for a sidecar) |
| GET | `/models/sse` | event stream |

### Model object

```json
{ "id": "ggml-org/Kev-9B-GGUF:Q8_0",
  "path": "/…/Kev-9B-Q8_0.gguf",
  "status": { "value": "loaded", "args": ["llama-server","-ctx","4096"] },
  "architecture": { "input_modalities": ["text"], "output_modalities": ["text"] },
  "sidecars": ["mmproj"], "incomplete_sidecars": [] }
```

`status.value`: `loaded | unloaded | loading | sleeping | downloading |
incomplete`. Failed loads add `failed: true, exit_code`.
`output_modalities` containing `decisions` = native decision model (visible
before first load).
`sidecars`: `mmproj`, `mtp`, `dflash`, `eagle3`, `dspark`.

`?reload=1`: running models that changed/vanished are unloaded; unloaded ones
are re-read from the source. Recomputes modalities from GGUF/projector metadata
without loading.

### Download

`POST /models` returns `{"success":true}` immediately, then streams progress on
`/models/sse`:

```js
{"model":"…","event":"download_progress","data":{"https://…":{"done":1,"total":2}}}
{"model":"…","event":"model_status","data":{"status":"loading","progress":{"stages":["text_model"],"current":"text_model","value":0.5}}}
{"model":"…","event":"model_status","data":{"status":"loaded"}}
{"model":"…","event":"model_remove"}
{"model":"*","event":"models_reload"}
```

Multiple files download in parallel, so `download_progress.data` is a map keyed
by URL. A stopped download emits `download_failed` with `{"stopped": true}`.
After completion call `GET /models` (or `?reload=1`).

Gated repos: `HF_TOKEN` must be in the **server** environment.

### Router flags

| Flag | Effect |
|---|---|
| `--models-dir PATH` | scan dirs for GGUFs |
| `--models-preset PATH` | INI presets (llama.app) |
| `--models-max N` | max resident models (default 4) |
| `--models-memory-margin N` | MiB kept free per device; LRU-unloads |
| `--models-autoload / --no-models-autoload` | load on demand |
| `--sleep-idle-seconds N` | sleep after idle |
| `-cram, --cache-ram N` | KV cache budget |

## Inference (proxied)

OpenAI endpoints are served by the router for the selected model:
`/v1/models`, `/v1/chat/completions`, `/v1/completions`, `/v1/embeddings`,
`/v1/responses`, plus non-OpenAI `/completion`, `/tokenize`, `/embedding`,
`/infill`, `/rerank`, `/props`, `/slots`, `/metrics`.

## Decision models

pi/research harnesses call them through `/v1/systemone`; chat models on the same
router are exposed as classifiers via `llama-cpp-classify`. Router reports
`decisions` in `output_modalities`.
