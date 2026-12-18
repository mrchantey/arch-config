---
name: disk-cleanup
description: >
  Free disk space on this machine: sweep stale cargo build units, survey what is using the disk, prune cargo intermediates and refetchable caches, and surface the bigger decisions. Use when the disk is full or nearly full, when a build or write fails with "No space left on device", when asked to "clean up the disk", "free up space" or "what's using all my space", and before a large download or build on a tight disk. Safe to run from any repo or worktree mid-task.
---

# Disk Cleanup

`disk-cleanup.sh`, beside this file, does the safe work. This skill runs it and handles everything it deliberately leaves alone. The header of `disk-cleanup.sh` explains why cargo targets dominate, how `sweep` and `prune` keep them usable, and what the hourly sweep timer covers. Don't restate it here.

```sh
~/.agents/skills/disk-cleanup/disk-cleanup.sh sweep [--hours N] [--dry-run] [PATH..]
~/.agents/skills/disk-cleanup/disk-cleanup.sh prune [--dry-run] [PATH..]
~/.agents/skills/disk-cleanup/disk-cleanup.sh survey
```

## Mid-task: a build ran out of space

You are an agent in some repo and a build failed with "No space left on device". Free space without hurting the other trees' agents, then carry on.

1. `sweep --hours 6`. It only deletes units no build anywhere has used in that window, and skips any profile a build holds. Shorten to `--hours 1` if that is not enough.
2. Still short: `prune "$PWD"` clears your own tree's intermediates. Your next build is a full one, mostly sccache hits.
3. Still short: stop, report `df -h /` and the largest profiles from `survey`, and ask. Never prune another tree or delete anything outside a cargo profile to unblock yourself.

## Full cleanup, when asked

1. If the disk is at or near 100%, run `sweep` first. Builds and agents fail until there is headroom.
2. `survey` for the picture: free space, the largest dirs under `~` three levels deep, every cargo profile dir with its size, and the pacman cache and journal. It takes a minute or two, most of it `du`.
3. `sweep --dry-run`, then `sweep`. Only if that is not enough, `prune --dry-run` then `prune`, which also clears the user caches. Profiles printed as `skip (cargo running)` have a build or rust-analyzer holding their lock; rerun later rather than killing it, an agent is likely mid-build.
4. Relay the two sudo lines prune prints for the user to run. Agents have no passwordless sudo.
5. Work through the survey against the tiers below, then report the `df` delta and the open decisions.

## Tiers

### The script handles it

- `sweep`: cargo build units nothing has used for a day (6h once its drive is 85% full), in every profile under `~/me`, including git worktrees and scratch crates in `.agents/tmp`, and under each runner's `/runners/*/cache`.
- `prune`: every cargo intermediate, then mise versions no config requests, the uv cache's unused entries, the npm cache, yay's AUR clones.

### Delete without asking

- A cargo target dir whose path is not under `~/me` or a runner's `cache/`, ie a stray `CARGO_TARGET_DIR` from an abandoned setup: check nothing in `~/.cargo/config.toml`, `~/.bashrc` or a repo's `.cargo/config.toml` points at it, then delete it whole.
- A second sccache dir that is not `$SCCACHE_DIR`.
- A cargo `target/` inside a retired or archived checkout, but only its cargo profile dirs, never the checkout's notes or state.

### Ask first

- Anything else under a `target/`: beet's dev TLS certs and local stores (`target/tls`, `target/stores`) and the odd download (`beet_egress/target/takeout-*.tgz`). Tofu work dirs (`target/infra`) are regenerable, their state lives in S3, but deleting one mid-deploy breaks that deploy.
- `~/me/beet_egress/dumps` and `store`. `store` is the append-only source of truth and is never deleted. `dumps` are originals awaiting ingest, they shrink through beet_egress's `ingest --consume`, never `rm`.
- Dated dumps under `~/me/arch-config/target/reconcile` and `~/.local/state/reconcile`: evidence from a past migration, the user decides when it's done with.
- `~/.local/share/Trash`, rustup toolchains (`rustup toolchain list`; keep stable, the default nightly and any pinned by a repo's `rust-toolchain.toml`), `~/.cache/tofu-plugins` (`.terraform` dirs symlink into it), `~/.cache/ms-playwright`, Steam, containers, model weights such as `~/.local/share/kokoro-fastapi`.
- Whole repos or worktrees, even stale ones: they may hold unpushed work.

## Reading the numbers

- `du` overstates real usage: see the script header. Report what `df` says was freed.
- `/home` has no snapper snapshots, so deletions there free space at once. `/` keeps at most 5, so space freed under `/usr` can lag until they rotate.
- If the disk keeps filling, check the timer runs: `systemctl --user list-timers disk-sweep.timer` and `journalctl --user -u disk-sweep.service`. Install it with `just install-disk-sweep-timer` in `~/me/arch-config`.
