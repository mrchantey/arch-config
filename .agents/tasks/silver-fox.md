## 2026-12-20 beet_fork beside beet (from rainbow-cat)

Beet now builds hakoniwa from `~/me/beet_fork`, our fork of the crates it has changed ahead of upstream (its `AGENTS.md`), so every clone of beet needs it beside it, and its nightly suite needs `aria2c` (header of `scripts/install-environments.sh`).

- [ ] `just pull-repo mrchantey/beet_fork`, clones it to `~/me/beet_fork`
- [ ] (ask first, sudo) `just install-environments`, adds `aria2`

Verify: `just --justfile ~/me/beet_fork/justfile --working-directory ~/me/beet_fork upstream` lists `hakoniwa`, and `command -v aria2c` answers.

## 2026-12-20 the coding agents start in agents.slice (from rainbow-cat)

`claude`, `codex`, `gh`, `wrangler`, `cf` and `skills` are now links to `scripts/mise-tool.sh` (its header), which starts `claude` and `codex` from a terminal in `agents.slice` beneath the memory cap. `omarchy-mise-install` no longer writes a wrapper, so the old ones would be lost to the next `just install-mise-tools`.

- [ ] `bash scripts/mise-tool.sh --link`, replaces the six wrappers in `~/.local/bin` with links

Verify: `readlink ~/.local/bin/codex` names `scripts/mise-tool.sh`, `claude --version` answers, and a `codex` started from a terminal shows `agents.slice` in `cat /proc/$(pgrep -nx codex)/cgroup`.

## 2026-12-21 review drafts named apart (from rainbow-cat)

The factory now names a review reply's draft `<n>-draft.md`, which its `.gitignore` ignores, and submits it by renaming it `<n>-reply.md`, so its inbox reads only submitted replies (the factory's `.agents/skills/plan-execute/review.md`, from factory-dashboard phase 1). A draft open here under the old name would no longer be ignored once the factory's pull lands, so it is renamed and its `.agents/reply.md` links follow it.

- [ ] `git -C ~/me/factory pull --ff-only`, fetches the new `.gitignore` and skills
- [ ] `cd ~/me/factory && git check-ignore -q plans/a/b/reviews/c/1-draft.md && git ls-files --others -- 'plans/*/*/reviews/*/*-reply.md' | while read -r reply; do draft=${reply%-reply.md}-draft.md; [[ -e $draft ]] && { echo "left $reply"; continue; }; mv -n -- "$reply" "$draft"; for link in /runners/*/repos/*/.agents/reply.md ~/me/*/.agents/reply.md; do [[ -L $link && $(readlink "$link") == "$PWD/$reply" ]] && ln -sfn -- "$PWD/$draft" "$link"; done; echo "renamed $draft"; done`, renames each open draft and moves its links, doing nothing until the pull has brought the new ignore rule
- [ ] (ask first) tell each plan's session on this machine waiting on a review that its draft is now `<n>-draft.md`, submitted with `mv` and no `git add -f`

Verify: `git -C ~/me/factory ls-files --others -- 'plans/*/*/reviews/*/*-reply.md'` prints nothing, and `git -C ~/me/factory status --short plans` shows no draft.

## 2026-12-21 agents outlive a logout (from rainbow-cat)

The user's systemd manager now lingers, starting at boot and outliving a logout and a compositor crash, so `agents.slice` and the factory's headless agent sessions keep running with nobody logged in (the `install-linger` recipe's comment). Polkit lets a user set their own linger, so no sudo.

- [ ] `just install-linger`

Verify: `loginctl show-user "$USER" -p Linger` answers `Linger=yes`.

## 2026-12-22 the factory server holds no display (from rainbow-cat)

`factory-server.service` now unsets `DISPLAY` and `WAYLAND_DISPLAY` (the `factory-server` recipe's comment), so beet serves the factory on its headless runner whether the service started at boot or after a login. With the desktop's display it ran beet's windowless winit loop, where a change took 30 to 70 s to reach a page against under a second headless (the factory's `plans/running/factory-dashboard/record.md`, phase 1.1).

- [ ] `just factory-server silver-fox`, rewrites the unit and restarts the service where it exists, or installs it where it does not yet

Verify: `tr '\0' '\n' </proc/$(systemctl --user show -p MainPID --value factory-server)/environ | grep -c DISPLAY` prints 0, and `http://localhost:7337/` answers.

## 2026-12-23 the night's beet released, sessions and machine health on timers (from rainbow-cat)

Silver-fox's nightly now releases a green night's beet as a binary on the tag's GitHub release, which every machine downloads hourly and at boot, never compiling (`beet-release.timer`, docs/timers.md). Each machine ingests and pushes its own and its runners' sessions and its machine-health samples at one each night (`egress.timer`, `backup.sh egress`), and samples its pressure from boot (`machine-health-sample.service`, header of `scripts/machine-health-sample.sh`), replacing phase 3.12's transient `self-care-sample`. The nightly runner tests every repository downstream of beet (the factory's README, "The nightly test").

- [ ] `~/.agents/skills/runner-provision/provision.sh /runners/nightly beet_fork beet_egress beet_atproto beet_linux beetmash`, clones the night's new repositories beside the three it holds
- [ ] `gh auth status`, the night uploads its release with it; (ask first) `gh auth login` if it is signed out
- [ ] `systemctl --user stop self-care-sample 2>/dev/null || true`, stops phase 3.12's transient sampler if it runs here, its samples left in `~/.cache/self-care`
- [ ] `just install-machine-health-sampler`
- [ ] `just install-egress-timer`
- [ ] `just install-beet-release-timer`

Verify: `systemctl --user is-active machine-health-sample` answers `active` and after a minute `~/.local/state/machine-health/silver-fox/$(date +%F).tsv` holds a `machine` row, `systemctl --user list-timers egress.timer beet-release.timer` lists both, and `/runners/nightly/repos` holds the eight repositories the README names.

## after the first released night: a beet from the night, and both machines in one index (from rainbow-cat)

Not before the factory's `nightly/` holds a report whose `**Tag.**` line says its beet is released, and rainbow-cat has completed its own section of this date; until then leave this section for a later sync. It proves what rainbow-cat could not alone: a second machine installing the night's binary, and a sample from each machine in one index.

- [ ] `systemctl --user start beet-release`, installs the night's binary
- [ ] (ask first, billed by the GB retrieved) `cd ~/me/beet_egress && beet-egress pull records`, the segments of every machine without their blobs

Verify: `cat ~/.local/state/beet-release/installed` names the newest released tag, `~/.cargo/bin/beet` is a file rather than a link, `beet --help` answers, `systemctl --user is-active factory-server` answers `active`, and in `~/me/beet_egress` after a `beet-egress ingest pete --live`, `sqlite3 data.db 'SELECT DISTINCT host FROM machine_health_samples'` lists both `rainbow-cat` and `silver-fox`.
