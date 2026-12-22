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
