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

## 2026-12-24 WirePlumber's state leaves the repo, and playback volumes are forgotten (from silver-fox)

`stream-properties` is no longer tracked, so `~/.local/state/wireplumber` becomes a real directory again and the git filter goes. Playback streams now always start at full volume, so dictation's ducking can no longer leave an app stuck quiet, see the header of `stow/pipewire/.config/wireplumber/wireplumber.conf.d/forget-playback-volumes.conf`. If the pull conflicts on `stream-properties`, keep the deletion with `git rm`.

- [ ] `just stow-symlinks`, links `forget-playback-volumes.conf`
- [ ] `systemctl --user stop wireplumber`, audio drops until it starts again below
- [ ] `d=~/.local/state/wireplumber; if [ -L "$d" ]; then src=$(readlink -m "$d"); rm "$d"; if [ -d "$src" ]; then mv "$src" "$d"; else mkdir -p "$d"; fi; fi`, moves the state out of the repo, keeping mic gains and default devices
- [ ] `rm -f ~/.local/state/wireplumber/{stream-properties,.gitignore}`, clears the saved per-app volumes
- [ ] `systemctl --user start wireplumber`
- [ ] `git config --local --remove-section filter.wireplumber-state 2>/dev/null || true`

Verify: `readlink ~/.local/state/wireplumber` prints nothing, `git status` in `~/me/arch-config` lists nothing under `wireplumber`, `wpctl status` shows the KEF sink and the BRIO source, and after a dictation over playing audio `grep Output/Audio ~/.local/state/wireplumber/stream-properties` finds nothing.
