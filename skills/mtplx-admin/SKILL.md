---
name: mtplx-admin
description: "Full admin for MTPLX, the Apple-Silicon MTP inference engine (CLI + OpenAI/Anthropic server on 127.0.0.1:8000). Use when asked to list cached MTPLX packs, pull or remove a pack, check pack completeness or MTP compatibility, start/stop the server, change live daemon settings, tune draft depth, inspect status/hardware/doctor, read traces, or point a client at MTPLX. MTPLX only runs its own verified packs — check compatibility before promising a model. Not for LM Studio, llama.cpp or oMLX."
---

# MTPLX admin

MTPLX is Mac-only and runs a **curated pack set** (its own cache + verified pack
format with an MTP sidecar). There is **no admin REST API**: administration is
the `mtplx` CLI; the HTTP server only serves inference (OpenAI + Anthropic).
Do not invent REST endpoints.

## Surface

| Item | Value |
|---|---|
| Binary | `~/.mtplx/bin/mtplx` |
| Cache | `~/.mtplx/models` (one dir per pack) |
| Support dir | `~/Library/Application Support/MTPLX` |
| Server | `http://127.0.0.1:8000` (OpenAI `/v1`, Anthropic `/v1/messages`) |
| Auth | `--api-key` / `--api-key-file`; `--no-auth` only on loopback |
| Docs | <https://mtplx.com/docs/> |

Helper: `bash scripts/mtplx-admin.sh <command>`.

## Capability map

| Task | Command |
|---|---|
| Port / health | `mtplx-admin.sh port` · `health` |
| Cached packs + completeness | `mtplx models [--json]` |
| Check for pack updates | `mtplx models --check` / `--update [REPO…]` |
| Download a pack | `mtplx pull <repo> [--revision R] [--download-backend aria2]` |
| Compatibility / MTP check | `mtplx inspect <repo> [--require-mtp] [--json]` |
| Architecture support matrix | `mtplx model architectures` |
| Remove a pack | `mtplx remove <repo> --yes` |
| Start server | `mtplx serve --model <repo> [--profile P] [--port N]` |
| Stop server | `mtplx stop [--port N]` |
| Live settings | `mtplx settings [get\|set k=v…]` |
| Status / hardware / doctor | `mtplx status [--json]` · `hardware` · `doctor --deep` |
| Performance tuning | `mtplx tune [AR,D1-D8]` |
| Session traces | `mtplx trace …` |
| Client config | `mtplx connect …` |
| Reclaim SSD cache | `mtplx gc [--apply]` |

## Core workflows

```bash
# is it running, and what's cached
bash scripts/mtplx-admin.sh port
bash scripts/mtplx-admin.sh models

# compatibility before a pull
mtplx inspect Youssofal/Qwen3.8-27B-MTPLX-Optimized-Quality --require-mtp

# download + serve (foreground)
mtplx pull <repo> --wait
mtplx serve --model <repo> --profile turbo --port 8000

# live settings / stop
mtplx settings get --json
mtplx settings set depth=2 reasoning=off
mtplx stop
```

Inference is OpenAI-shaped at `:8000/v1`:

```bash
curl -s localhost:8000/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model":"<pack>","messages":[{"role":"user","content":"hi"}],"max_tokens":64}'
```

## Server tuning

`mtplx serve` flags worth knowing: `--profile {stable,performance-cold,
sustained,turbo,exact,max-diagnostic}`, `--depth N`, `--mtp/--no-mtp`,
`--generation-mode {mtp,ar,auto}`, `--scheduler-mode {serial,cooperative,
ar_batch,mtp_batch,hyper}`, `--batching-preset {solo,latency,agent,throughput}`,
`--max-active-requests`, `--prefill-chunk-tokens`, `--paged-kv-quantization
{off,q8,q4}`, `--ssd-session-cache {off,on,write-only}`,
`--ngram-prewarm {auto|all|off|GiB}`, `--adaptive-policy`.
`--host 127.0.0.1` is the safety default, not a performance knob.

## Guardrails

- **Only verified packs run.** A plain HF repo is rejected by `inspect` — check
  `can_run` before telling the user it works.
- **A pack is not usable until complete.** `models` shows `INCOMPLETE` + missing
  files; serving one fails at load.
- **Confirm before big pulls.** Packs run 1–170 GB; this Mac's link makes large
  ones multi-hour.
- **`remove` is permanent.** Never remove a pack the user did not name.
- **Port 8000 collides with oMLX.** Check `port` first; `stop` only the daemon
  you started.
- MTPLX cannot run decision models — those live on llama.cpp.

## Reference

- `references/mtplx-cli.md` — full command reference, pack format, profiles,
  server flags, endpoints, troubleshooting.
- `scripts/mtplx-admin.sh` — port/health/models/pull/inspect/serve/stop wrapper.
