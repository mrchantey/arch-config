## 2026-12-20 beet_fork beside beet (from rainbow-cat)

Beet now builds hakoniwa from `~/me/beet_fork`, our fork of the crates it has changed ahead of upstream (its `AGENTS.md`), so every clone of beet needs it beside it, and its nightly suite needs `aria2c` (header of `scripts/install-environments.sh`).

- [ ] (ask first, sudo) `just install-environments`, adds `aria2`

Verify: `just --justfile ~/me/beet_fork/justfile --working-directory ~/me/beet_fork upstream` lists `hakoniwa`, and `command -v aria2c` answers.

## 2026-12-22 the factory server holds no display (from rainbow-cat)

`factory-server.service` now unsets `DISPLAY` and `WAYLAND_DISPLAY` (the `factory-server` recipe's comment), so beet serves the factory on its headless runner whether the service started at boot or after a login. With the desktop's display it ran beet's windowless winit loop, where a change took 30 to 70 s to reach a page against under a second headless (the factory's `plans/running/factory-dashboard/record.md`, phase 1.1).

- [ ] `just factory-server silver-fox`, rewrites the unit and restarts the service where it exists, or installs it where it does not yet

Verify: `tr '\0' '\n' </proc/$(systemctl --user show -p MainPID --value factory-server)/environ | grep -c DISPLAY` prints 0, and `http://localhost:7337/` answers.

## after the first released night: a beet from the night, and both machines in one index (from rainbow-cat)

Not before the factory's `nightly/` holds a report whose `**Tag.**` line says its beet is released, and rainbow-cat has completed its own section of this date; until then leave this section for a later sync. It proves what rainbow-cat could not alone: a second machine installing the night's binary, and a sample from each machine in one index.

- [ ] `systemctl --user start beet-release`, installs the night's binary
- [ ] (ask first, billed by the GB retrieved) `cd ~/me/beet_egress && beet-egress pull records`, the segments of every machine without their blobs

Verify: `cat ~/.local/state/beet-release/installed` names the newest released tag, `~/.cargo/bin/beet` is a file rather than a link, `beet --help` answers, `systemctl --user is-active factory-server` answers `active`, and in `~/me/beet_egress` after a `beet-egress ingest pete --live`, `sqlite3 data.db 'SELECT DISTINCT host FROM machine_health_samples'` lists both `rainbow-cat` and `silver-fox`.
