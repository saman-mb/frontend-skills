# Offender recipes

Per-stack detail for the audit output. Sizes are from a real 2026-12 cleanup on
this machine; treat them as order-of-magnitude, not constants.

## Contents

- [Docker Desktop](#docker-desktop)
- [ClickHouse / Langfuse](#clickhouse--langfuse)
- [LM Studio / Bionic](#lm-studio--bionic)
- [oMLX](#omlx)
- [MTPLX](#mtplx)
- [Build output](#build-output)
- [Measurement traps](#measurement-traps)

## Docker Desktop

The container directory is almost always a single sparse VM image:

```
~/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw
```

`docker system df` reports what is inside; `du` on the `.raw` reports what the
volume actually costs. They diverge after a large delete — the sparse file keeps
its apparent size but releases blocks.

Check the breakdown before touching images, because volumes can hide most of it:

```sh
docker system df
docker system df -v            # per-volume sizes, no exec needed
```

Real case: 213 GB in Containers, of which **207 GB was one Docker volume** and
only 13 GB was images. Reclaiming images would have been theatre.

## ClickHouse / Langfuse

ClickHouse's own diagnostic `system.*` tables ship with **no TTL** in some
builds. They are not application data — Langfuse never reads them — and
`trace_log` alone reached **168 GB / 7.9 billion rows** in roughly two weeks.

Triage:

```sh
docker exec <ch> clickhouse-client -q \
  "SELECT table, formatReadableSize(sum(bytes_on_disk)) FROM system.parts
   WHERE active AND database='system' GROUP BY table ORDER BY 2 DESC LIMIT 8"
```

If a `*_log` table dominates, truncate it. `TRUNCATE` is refused above
`max_table_size_to_drop` (50 GB default), so pass the setting:

```sh
docker exec <ch> clickhouse-client -q \
  "TRUNCATE TABLE system.trace_log SETTINGS max_table_size_to_drop=0"
```

Then stop it regrowing with a `config.d` override mounted read-only and a
restart. Disable the pure-noise logs, keep the useful ones with a short TTL:

```xml
<clickhouse>
    <trace_log remove="1"/>
    <text_log remove="1"/>
    <opentelemetry_span_log remove="1"/>
    <processors_profile_log remove="1"/>
</clickhouse>
```

**Merge trap:** ClickHouse replaces a whole config element, it does not deep-merge
it. `<<query_log><ttl>3</ttl></query_log>>` in `config.d` wipes `database` and
`table` from the default block, which drops the table on next start. To add a TTL
to a log you want to keep, copy the entire default block from `config.xml` and
insert `<ttl>event_date + INTERVAL 3 DAY DELETE</ttl>` inside it.

`remove="1"` stops collection but leaves the existing empty table on disk; that
is harmless.

## LM Studio / Bionic

LM Studio (now also shipped as Bionic) keeps an oMLX prompt/KV cache here:

```
~/.lmstudio/.internal/prompt-cache/omlx/v1/**/*.safetensors
```

It grows to **half of free disk** when its budget is `auto`. A 441 GB directory
of 4,000+ safetensors blobs is normal under that policy.

Budget key: `omlxPromptCacheMaxSizeGiB` (`auto`, `off`, or a number of GiB).
Applies on next model load.

**The decoy:** there are two settings files and only one is live.

- `~/.lmstudio/settings.json` — what the app reads and writes (check mtime: it
  moves when you touch the UI).
- `~/.lmstudio/apps/bionic/settings.json` — present, plausible, and ignored by
  the running app.

Editing the second one produces a setting that reads `20` forever while the cache
grows past it. Proof of the live file: after the edit and a real UI change, only
the live file's mtime moves.

Procedure:

```sh
osascript -e 'quit app "Bionic"'
cp ~/.lmstudio/settings.json ~/.lmstudio/settings.json.bak-$(date +%Y%m%d-%H%M%S)
# set omlxPromptCacheMaxSizeGiB to 20
osascript -e 'open -a Bionic'
sleep 10 && grep -o '"omlxPromptCacheMaxSizeGiB": [^,}]*' ~/.lmstudio/settings.json
```

The final `grep` is the test. If the app rewrote `auto`, the edit did not survive
and the cap is not in force.

Deleting the cache directory is always safe; the app recreates it.

## oMLX

`/Applications/oMLX.app` is separate from LM Studio. Its cache defaults to
`~/.omlx/cache` (often empty, budget `cache.ssd_cache_max_size` in
`~/.omlx/settings.json`) and its models live in `~/.omlx/models`. Do not confuse
its cache with the LM Studio prompt cache above — the `omlx` directory name
inside `~/.lmstudio` refers to the engine, not the app.

Covered in depth by the `omlx-admin` skill; use that for anything beyond cache
size.

## MTPLX

`~/.mtplx` holds verified packs plus an SSD session bank capped by
`ssd_session_cache_max_size` in `~/.mtplx/config.toml` (default strings like
`16G`, `100G`). Packs are downloaded artifacts, not source — removing one costs a
re-download, so treat as user data. Details in the `mtplx-admin` skill.

## Build output

Regenerable, and usually the largest safe win in `~/dev`:

| Directory | Produced by | Cost to rebuild |
| --- | --- | --- |
| `target/` | cargo | one `cargo build` |
| `build/` (Flutter) | flutter | one `flutter build` |
| `ios/build/` | xcodebuild | one build |
| `node_modules/` | npm/pnpm | one install |
| `.venv/` | uv/venv | one sync |
| `DerivedData/` | Xcode | one build |

A real dev folder (48 GB) broke down as 8.1 GB + 5.1 GB + 4.3 GB of Rust
`target`, 4.2 GB of Flutter `build`, 6.2 GB inside a git worktree, and 12 GB of
benchmark run artifacts. Only the last needed a judgement call.

Check for a live build first — `xcodebuild` may be pointed at a shared
`-derivedDataPath` outside the tree you are clearing.

## Measurement traps

- **`du` vs Space Lens.** Allocated vs logical. Clones and hardlinks make the
  logical figure larger than reality. Believe `du -sh`.
- **Sparse VM images** keep their apparent size after a delete; only allocated
  blocks drop.
- **A directory can disappear between measurements.** If a path you sized
  seconds ago is gone, stop and check before assuming your own command did it:
  `ls` the parent, check `~/.Trash`, check `git worktree list` in sibling repos,
  check the remote (`gh repo view`). If the remote exists, recovery is a clone
  plus whatever was uncommitted.
