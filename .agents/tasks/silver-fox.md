## 2026-12-20 beet_fork beside beet (from rainbow-cat)

Beet now builds hakoniwa from `~/me/beet_fork`, our fork of the crates it has changed ahead of upstream (its `AGENTS.md`), so every clone of beet needs it beside it, and its nightly suite needs `aria2c` (header of `scripts/install-environments.sh`).

- [ ] `just pull-repo mrchantey/beet_fork`, clones it to `~/me/beet_fork`
- [ ] (ask first, sudo) `just install-environments`, adds `aria2`

Verify: `just --justfile ~/me/beet_fork/justfile --working-directory ~/me/beet_fork upstream` lists `hakoniwa`, and `command -v aria2c` answers.

## 2026-12-20 the coding agents start in agents.slice (from rainbow-cat)

`claude`, `codex`, `gh`, `wrangler`, `cf` and `skills` are now links to `scripts/mise-tool.sh` (its header), which starts `claude` and `codex` from a terminal in `agents.slice` beneath the memory cap. `omarchy-mise-install` no longer writes a wrapper, so the old ones would be lost to the next `just install-mise-tools`.

- [ ] `bash scripts/mise-tool.sh --link`, replaces the six wrappers in `~/.local/bin` with links

Verify: `readlink ~/.local/bin/codex` names `scripts/mise-tool.sh`, `claude --version` answers, and a `codex` started from a terminal shows `agents.slice` in `cat /proc/$(pgrep -nx codex)/cgroup`.

## 2026-12-21 a week of pressure sampled (from rainbow-cat)

The factory's phase 3.12 samples each runner's cost and the machine's pressure for a week on both machines, rainbow-cat's since 2026-12-20 (the factory's `plans/*/software-factory/reports/self-care.md`, item 153, and the header of its `scripts/self-care/sample.sh`). The sampler is transient until phase 3.13 makes it a standing service, so a logout or reboot ends it; rerun the start step after one.

- [ ] `git -C ~/me/factory pull --ff-only`, fetches the sampler
- [ ] `mkdir -p ~/.cache/self-care && (systemctl --user is-active -q self-care-sample || systemd-run --user --unit=self-care-sample --slice=agents.slice --setenv=SELF_CARE=$HOME/.cache/self-care "$(printf '%s' ~/me/factory/plans/*/software-factory/scripts/self-care/sample.sh)")`, starts the sampler beneath `agents.slice`

Verify: `systemctl --user is-active self-care-sample` answers `active`, and after a minute `~/.cache/self-care/samples.tsv` holds a `machine` row.
