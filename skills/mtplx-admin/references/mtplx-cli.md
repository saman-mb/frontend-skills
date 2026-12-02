# MTPLX CLI reference

Binary `~/.mtplx/bin/mtplx`; cache `~/.mtplx/models`; support dir
`~/Library/Application Support/MTPLX`; docs <https://mtplx.com/docs/>.

Apple Silicon only. Runs a **curated pack set** — each pack ships the
multi-token-prediction draft head it needs, under a runtime contract
(`mtplx_runtime.json` + MTP sidecar). Arbitrary HF repos are not guaranteed and
usually rejected.

## Packs

| Command | Purpose |
|---|---|
| `mtplx models [--json] [--check] [--update [REPO…]]` | list packs; `--check` compares revisions; `--update` pulls deltas in place |
| `mtplx pull [MODEL] [--revision R] [--download-backend auto\|python\|aria2] [--json] [--progress-json]` | download (default: verified speed model) |
| `mtplx inspect [MODEL…] [--require-mtp] [--json]` | compatibility check |
| `mtplx model architectures` | support matrix |
| `mtplx model publish-check` | HF staging readiness |
| `mtplx remove MODEL [--yes] [--json]` | delete a pack |
| `mtplx gc [--apply]` | reclaim orphaned SessionBank SSD cache |

`models --json` per pack:

```json
{ "cache_dir": "…/.mtplx/models",
  "models":[{ "repo_id":"Youssofal/Qwen3.8-27B-MTPLX-Optimized-Quality",
    "path":"…/Youssofal--Qwen3.8-27B-MTPLX-Optimized-Quality",
    "size_gb":4.909, "is_primary":true, "has_runtime_contract":false,
    "recommended_profile":null,
    "validation":{"contract_present":false,"missing_files":["tokenizer.json"]},
    "delete_command":"mtplx remove …" }] }
```

`validation.missing_files` non-empty = incomplete/unusable. `has_runtime_contract:
false` = not a pack MTPLX can serve.

`inspect` returns `architecture`, `tier` (`compatible` /
`incompatible-architecture`), `recognized`, `can_run`, `mtp_layers`,
`mtp_tensors_present`, `runtime_contract`, and a `message`. `--require-mtp`
fails when the draft head is missing.

## Server

| Command | Purpose |
|---|---|
| `mtplx serve --model REPO [--port N] [--profile P] […flags] [--yes]` | foreground server |
| `mtplx quickstart […]` | serve with defaults |
| `mtplx stop [--port N]` | stop the daemon on a port |
| `mtplx settings [get\|set k=v…] [--json]` | live daemon settings |
| `mtplx status [--json]` | install/model/integration health |
| `mtplx hardware` | Apple-Silicon / MLX eligibility |
| `mtplx doctor --deep` | deep diagnostics |
| `mtplx debug bundle` | redacted support bundle |
| `mtplx tune [AR,D1-D8]` | fastest draft depth |
| `mtplx trace …` | session timelines, TPS curves, autopsies |
| `mtplx connect …` | client settings for Open WebUI / Claude Code / OpenCode / Swival |
| `mtplx start pi` · `start opencode` | launch a client |

### Serve flags

| Flag | Values / meaning |
|---|---|
| `--model`, `--cache-dir`, `--model-search-dir` | pack selection |
| `--profile` | `stable`, `performance-cold`, `sustained`, `turbo`, `exact`, `max-diagnostic` |
| `--depth N`, `--mtp/--no-mtp`, `--generation-mode` | `mtp`, `ar`, `auto` |
| `--scheduler-mode` | `serial`, `cooperative`, `ar_batch`, `mtp_batch`, `mtp_cohort_experimental`, `hyper` |
| `--batching-preset` | `solo`, `latency`, `agent`, `throughput` |
| `--max-active-requests`, `--decode-batch-max`, `--batch-wait-ms` | concurrency |
| `--prefill-chunk-tokens` | prefill chunking |
| `--paged-kv-quantization` | `off`, `q8`, `q4` |
| `--ssd-session-cache` | `off`, `on`, `write-only`; `--ssd-session-cache-dir`, `--…-max-size` |
| `--ngram-prewarm` | `auto`, `all`, `off`, `<GiB>` |
| `--adaptive-policy` | `none`, `streak`, `expected_value`, `cost` (+ EV tuning flags) |
| `--host`, `--port`, `--api-key`, `--api-key-file`, `--no-auth`, `--trust-network` | network/auth |
| `--rate-limit`, `--stream-interval` | serving |

`--host 127.0.0.1` is the safety default; without it the server binds all
interfaces, and without an API key anyone who can reach the port can use it.

### Endpoints

- OpenAI: `/v1/models`, `/v1/chat/completions`, `/v1/completions`
- Anthropic: `/v1/messages`
- No admin/management REST endpoints — use the CLI.

## Profiles / pack suffixes

- Suffixes: **Optimized Quality** (higher precision, slower), **Optimized
  Speed** (leaner), **Bare Speed** (smallest, lower quality).
- Profiles tune scheduler/MTP depth: `turbo` for speed, `sustained` for long
  sessions, `exact` for verification, `max-diagnostic` for traces.

## Troubleshooting

- Server not answering → `mtplx status`, then `mtplx serve --model <repo>`.
- Incomplete pack → `mtplx pull <repo>` resumes; check `models`.
- `--download-backend aria2` fails when `aria2c` is absent.
- Gated repos need `HF_TOKEN` exported before `pull`.
- Wrong model for the machine → `mtplx hardware`, `mtplx doctor --deep`.
