## 2026-11-26 WirePlumber state tracked per device (from silver-fox)

WirePlumber's saved per-app volumes now live in the device package, so an app silently turned down shows up in git. silver-fox found Chrome saved at about -28 dB. See the comment on `stow-device` in `justfile`.

- [ ] `just stow-device rainbow-cat`, stops WirePlumber, moves `~/.local/state/wireplumber` into `stow/hypr-rainbow-cat/.local/state/wireplumber`, folds it back as a directory symlink and restarts WirePlumber (audio drops for a moment)
- [ ] (ask first) review `stream-properties` for apps saved well below 1.0 and offer to reset them; reset one by setting its stream to 100% in a mixer while it plays, never by editing the file while WirePlumber runs
- [ ] commit `stow/hypr-rainbow-cat/.local/state/wireplumber/stream-properties`, the package's `.gitignore` keeps the rest untracked

Verify: `readlink ~/.local/state/wireplumber` points into `stow/hypr-rainbow-cat`; after changing an app's volume in a mixer, `git status` shows `stream-properties` modified.

## 2026-12-03 skills CLI (from silver-fox)

Fresh installs now get the `skills` CLI through `just install-mise-tools`, see [dev tooling](../../docs/dev-tooling.md). This does not install any individual skills.

- [ ] `omarchy-mise-install npm:skills skills`, adds the wrapper without rerunning the other runtime setup.

Verify: `DISABLE_TELEMETRY=1 skills --version` installs the CLI on first use and prints its version.

## 2026-12-09 shared Codex settings (from silver-fox)

Codex's config and default command rules now live in the [agents stow package](../../stow/agents/README.md). If the automatic relink during `git-sync` stops on either of these files, run this one-time migration before retrying it.

- [ ] `if [ -f ~/.codex/config.toml ] && [ ! -L ~/.codex/config.toml ]; then mv --backup=numbered -T -- ~/.codex/config.toml ~/.codex/config.toml.pre-stow; fi`, backs up the local config if it is a regular file.
- [ ] `if [ -f ~/.codex/rules/default.rules ] && [ ! -L ~/.codex/rules/default.rules ]; then mv --backup=numbered -T -- ~/.codex/rules/default.rules ~/.codex/rules/default.rules.pre-stow; fi`, backs up the local rules if they are a regular file.
- [ ] `just stow-symlinks`, links the shared settings.

Verify: `readlink -f ~/.codex/config.toml ~/.codex/rules/default.rules` resolves both files into `stow/agents/.codex`, and `codex features list` loads the config.
