## 2026-12-22 the factory server holds no display (from rainbow-cat)

`factory-server.service` now unsets `DISPLAY` and `WAYLAND_DISPLAY` (the `factory-server` recipe's comment), so beet serves the factory on its headless runner whether the service started at boot or after a login. With the desktop's display it ran beet's windowless winit loop, where a change took 30 to 70 s to reach a page against under a second headless (the factory's `plans/running/factory-dashboard/record.md`, phase 1.1).

The unit is rewritten here, but the service fails until a beet newer than 2026-12-18's is installed, which the section below brings, so only the Verify remains.

Verify: `tr '\0' '\n' </proc/$(systemctl --user show -p MainPID --value factory-server)/environ | grep -c DISPLAY` prints 0, and `http://localhost:7337/` answers.

## after the first released night: a beet from the night, and both machines in one index (from rainbow-cat)

Not before the factory's `nightly/` holds a report whose `**Tag.**` line says its beet is released, and rainbow-cat has completed its own section of this date; until then leave this section for a later sync. It proves what rainbow-cat could not alone: a second machine installing the night's binary, and a sample from each machine in one index.

- [ ] `systemctl --user start beet-release`, installs the night's binary
- [ ] (ask first, billed by the GB retrieved) `cd ~/me/beet_egress && beet-egress pull records`, the segments of every machine without their blobs

Verify: `cat ~/.local/state/beet-release/installed` names the newest released tag, `~/.cargo/bin/beet` is a file rather than a link, `beet --help` answers, `systemctl --user is-active factory-server` answers `active`, and in `~/me/beet_egress` after a `beet-egress ingest pete --live`, `sqlite3 data.db 'SELECT DISTINCT host FROM machine_health_samples'` lists both `rainbow-cat` and `silver-fox`.

## 2026-12-23 Claude Desktop's settings and look are shared (from rainbow-cat)

Claude Desktop now draws Gruvbox Light Soft and Everforest, following the theme toggle, and its preferences sync through `files/claude-desktop/`. See `stow/claude/README.md`.

The mod is linked and the preferences synced here, so only the Verify remains.

Verify: a new Code session in Claude Desktop is Gruvbox Light Soft in light mode and Everforest in dark mode.

## 2026-12-24 beet's skills live in beet (from rainbow-cat)

`beet-audit-free-fns`, `beet-create-cli` and `beet-rendering` moved from `stow/agents` into beet's `.agents/skills`, which every repository building on beet reads in place, and `pull-repos` now clones each of those repositories.

- [ ] `just stow-symlinks`, removes the three dangling links
- [ ] `just pull-repos`, clones whichever of `beet_adapters`, `beet_discord` and `book-scan` is missing

Verify: `find ~/.agents/skills -maxdepth 1 -xtype l` prints nothing, and `ls ~/me/beet/.agents/skills/beet-rendering/SKILL.md` succeeds.

## 2026-12-30 development crashes raise no toast (from rainbow-cat)

The crash watcher now drops core dumps from development work as well as planned OOM kills (header of `scripts/crash-watch/journalctl`), and its drop-in is renamed from `oomtest.conf` to `filter.conf`.

- [ ] `stow --no-folding -d stow -vt ~ -R systemd`, links `filter.conf` and removes the dangling `oomtest.conf`
- [ ] `systemctl --user daemon-reload && systemctl --user restart omarchy-crash-watch.service`, picks up the filter

Verify: `systemctl --user cat omarchy-crash-watch.service` names `filter.conf` and no `oomtest.conf`, and `scripts/tests/crash-watch.sh` passes.

## 2026-12-30 Codex desktop (from rainbow-cat)

The ChatGPT desktop app, which holds Codex, is now installed by `just install-omarchy-apps`, with its own flags file (`docs/chromium-flags.md`).

- [ ] `just stow-symlinks`, links `codex-flags.conf`
- [ ] (ask first) `just install-omarchy-apps`, sudo, installs `openai-codex-desktop`
- [ ] `omarchy-webapp-remove ChatGPT`, drops Omarchy's web shortcut of the same name if it is still there

Verify: ChatGPT opens from the launcher and is still signed in after quitting and reopening, and `xdg-mime query default application/vnd.openxmlformats-officedocument.wordprocessingml.document` prints `libreoffice-writer.desktop`.

## 2026-12-30 Codex settings are synced, not stowed (from rainbow-cat)

`~/.codex/config.toml` is now each machine's own file, sharing single settings through `files/codex/` (`stow/agents/README.md`). The pull leaves its old link dangling.

- [ ] `[ ! -L ~/.codex/config.toml ] || rm ~/.codex/config.toml`, drops the old link
- [ ] `rm -f stow/agents/.codex/config.toml`, removes any copy Codex wrote through the link since the pull
- [ ] `just sync-codex`, writes this machine's own file from the shared settings

Verify: `test -f ~/.codex/config.toml && test ! -L ~/.codex/config.toml`, and a second `just sync-codex` prints `nothing to sync`.

## 2026-12-30 dictation skips the voice check (from rainbow-cat)

Under load the check froze voxtype after the key was released, see the comment on `[vad]` in `stow/voxtype/.config/voxtype/config.toml`.

- [ ] `just restart-voxtype`, the daemon reads its config only at start

Verify: `grep -A1 '^\[vad\]' $XDG_RUNTIME_DIR/voxtype/config.toml` shows `enabled = false`, and a dictated phrase is typed.
