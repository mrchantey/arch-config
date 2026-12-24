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

## 2026-12-24 the factory's dispatcher starts work on this machine (from rainbow-cat)

A timer now resumes this machine's headless agent sessions after a reboot, has the nightly runner take a red night nobody diagnosed, and starts the ledger's next ready plan in a free runner, while the account's week is used slower than it passes (the factory's README, "The dispatcher"). It claims by a push, so both machines run one.

- [ ] (ask first, agents start here unattended from then on) `just install-factory-dispatcher`

Verify: `systemctl --user list-timers factory-dispatcher.timer` names its next run, at another minute of the quarter hour than rainbow-cat's, and `journalctl --user -u factory-dispatcher -n 20` holds a tick's lines after it.

## 2026-12-24 beet's skills live in beet (from rainbow-cat)

`beet-audit-free-fns`, `beet-create-cli` and `beet-rendering` moved from `stow/agents` into beet's `.agents/skills`, which every repository building on beet reads in place, and `pull-repos` now clones each of those repositories.

- [ ] `just stow-symlinks`, removes the three dangling links
- [ ] `just pull-repos`, clones whichever of `beet_adapters`, `beet_discord` and `book-scan` is missing

Verify: `find ~/.agents/skills -maxdepth 1 -xtype l` prints nothing, and `ls ~/me/beet/.agents/skills/beet-rendering/SKILL.md` succeeds.
