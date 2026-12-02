---
name: disk-reclaim
description: "Find and reclaim disk space on a Mac that is running out. Use whenever asked why a folder or volume is huge, what is eating disk space, how to free up space, or when Space Lens / About This Mac shows a suspicious number (Containers, Application Support, Developer, ~/dev). Covers Docker Desktop images and the VM image, ClickHouse/Langfuse volume sprawl, LM Studio / Bionic / oMLX / MTPLX prompt and model caches, Xcode and cargo/flutter build output, and APFS measurement traps. Use it before recommending a delete, and use it to make a settings change stick."
---

# Disk reclaim

Most "huge folder" reports on a dev Mac are one of five things: a VM disk image,
a service writing unbounded logs, a cache with a budget set to *auto*, build
output, or a measurement artifact. The job is to identify which one before
touching anything, because the cost of a wrong delete is unbounded and the cost
of being slow is zero.

Work in this order: **measure → classify → act → verify persistence**.

## 1. Measure at the right altitude

Users quote numbers from Finder or Space Lens. Those are *logical* sizes and
they over-report on APFS, which shares blocks between clones and hardlinks.

```sh
du -sh  ~/dev            # allocated blocks — the number that matters
du -shA ~/dev            # apparent/logical size — what Space Lens shows
```

A 61 GB Space Lens reading on a 48 GB `du` is normal. Say so rather than
chasing a phantom 13 GB.

Then run the audit, which ranks the usual offenders in one pass:

```sh
sh scripts/disk-audit.sh
```

It is read-only. It never deletes, moves, or writes anything.

## 2. Classify before deleting

Every candidate falls into one of three buckets. State the bucket out loud in
the report — that is what lets the user say "kill it" without fear.

| Bucket | Examples | Rule |
| --- | --- | --- |
| **Regenerable** | `target/`, `build/`, `node_modules/`, prompt caches, ClickHouse `system.*` logs, Docker dangling volumes | Delete freely once confirmed idle. Cost is a rebuild. |
| **User data** | bundled model assets, run artifacts, documents, DB volumes with real rows | Never delete without an explicit ask naming the path. Offer, do not act. |
| **Configuration** | settings JSON, compose files, retention config | Change, back up first, then verify it survived a restart. |

Two traps that have cost real hours:

- **A cache can exceed its own cap.** A 441 GB cache under a 20 GB budget meant
  the budget was written to a file no process reads. Reported size over cap is a
  signal to hunt for *which file is authoritative*, not to delete again.
- **Run artifacts look like build output.** A benchmark harness that copies
  model weights per run is user data (keep the recent ones), even though the
  directory name says `artifacts`. Check what is inside before ranking it
  alongside `target/`.

## 3. Act in ranked order

Present a table ordered by reclaim-per-risk: biggest safe win first. Then do the
deletions in one pass, checking first that nothing is mid-build:

```sh
pgrep -fl "cargo|rustc|xcodebuild|flutter|swiftc"
```

Confirm that an in-flight build does not write into a directory you are about to
remove — check its `-derivedDataPath` or target dir, and leave that one alone.

For Rust trees, prefer `cargo clean` when the toolchain is right there; `rm -rf
target` is equivalent and faster when it is not.

## 4. Verify persistence — this is the part that gets skipped

Deleting space is easy. Stopping the regrowth is where fixes silently fail,
because desktop apps rewrite their settings file from in-memory state on quit or
on any UI change.

The discipline:

1. Find the file the **running process** actually reads. Do not assume. Compare
   mtime against the app's last interaction, and use the giveaway test: if you
   edited file A at 09:00 and the cache regrew from 09:09, file A was not
   authoritative.
2. Quit the app gracefully (`osascript -e 'quit app "Name"'`).
3. Back up and edit.
4. Relaunch and **re-read the value**. Surviving the round-trip is the only proof.

Put the same rigour into service config: a ClickHouse retention change in a
`config.d` file only takes effect after the container restarts, and a partial
XML override of a `<query_log>` block silently drops the table definition
because ClickHouse replaces the whole element rather than merging it. Copy the
default block and add the setting.

## 5. Report

Short table, sizes from `du` not Finder, one line on what each thing was, the
reclaimed total, and the remaining free space. Flag anything you left alone and
why. If a deletion would cost the user real work, say what the rebuild is.

## Offender recipes

`references/offenders.md` has the specific paths, thresholds, and fix commands
for each stack on this machine: Docker Desktop and ClickHouse/Langfuse, LM
Studio / Bionic / oMLX / MTPLX caches, Xcode and Rust/Flutter build output, and
Time Machine local snapshots. Read it when the audit points at a stack, rather
than improvising a fix.
