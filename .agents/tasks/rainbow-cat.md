## 2026-12-27 phase 3.12's week ends (from rainbow-cat)

Not before 2026-12-27 19:56, the end of the factory's phase 3.12 week of pressure, sampled since 2026-12-20 19:56 by its transient `self-care-sample` into `/runners/r4/cache/self-care/samples.tsv` (the factory's `plans/*/software-factory/reports/machine-health.md`). Until then leave this section for a later sync. The standing `machine-health-sample` carries the same columns on from the section above.

- [ ] `systemctl --user stop self-care-sample 2>/dev/null || true`, its file left where phase 3.12 reads it

Verify: `systemctl --user is-active self-care-sample` answers `inactive` and `machine-health-sample` answers `active`.

## 2026-12-23 Claude Desktop, and xone from git (from silver-fox)

Installed, signed in and rebooted into 7.3.10, `xone` built from git, and `plan.sh continue` moves a Desktop session into its runner's slice. What is left to check:

- [ ] quit and reopen Claude Desktop, expect it still signed in and no `isEncryptionAvailable=false` in `~/.config/Claude/logs/main.log`

Verify: the check above. Cowork is untested on silver-fox and not needed.

## 2026-12-23 the dock is off (from silver-fox)

The Omarchy dock no longer slides out at the bottom of the screen or shows on an empty workspace, `dock.visibility` in `files/omarchy/shell.json`.

- [ ] `just stow-files`, copies `shell.json`, which hot-reloads

Verify: `omarchy dock visibility` answers `off`, and the pointer at the bottom edge brings nothing up.

## 2026-12-24 double-clicking the bar no longer makes it transparent (from silver-fox)

A shim in `~/.local/bin/omarchy-bar` ignores the bar's double click, see its header.

- [ ] `just stow-symlinks`, links the shim, no restart needed

Verify: double-clicking empty space in the middle of the bar leaves it opaque, and `omarchy-bar background` answers `opaque`.
