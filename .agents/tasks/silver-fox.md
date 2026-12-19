## 2026-12-20 oomtest group for planned OOM kills (from rainbow-cat)

A test that proves a memory ceiling kills now runs its unit in `oomtest.slice` as `oomtest-<id>`, and omarchy-crash-watch skips those kills so a passing test raises no "Out of memory" toast, see the header of `stow/systemd/.config/systemd/user/oomtest.slice`.

- [ ] `stow --no-folding -d stow -vt ~ systemd && systemctl --user daemon-reload`, links the slice and the crash watcher's drop-in
- [ ] `systemctl --user restart omarchy-crash-watch`, picks up the filtering `journalctl` on its PATH

Verify: `systemctl --user status omarchy-crash-watch` lists `scripts/crash-watch/journalctl` and a `jq` in its CGroup, and `systemd-run --user --scope --slice=oomtest.slice --unit=oomtest-check -p MemoryMax=64M -- sh -c 'head -c 512M /dev/zero | tail >/dev/null'` exits 137 with no toast.

## 2026-12-20 runner names on the bar's Zed labels (from rainbow-cat)

A Zed project inside a runner now reads `2 r1 beet` on the bar, from the active file's path that Zed's `window_title_format` adds to the window title, see `stow/omarchy/.config/omarchy/plugins/pete.workspaces/README.md`. The Zed setting is live on pull, the bar plugin is not.

- [ ] `omarchy restart shell`, loads the new `Labels.js`

Verify: with a file from `/runners/rN/repos/<repo>` active in Zed, its workspace button reads `rN <repo>`; a project outside `/runners` reads as before.
