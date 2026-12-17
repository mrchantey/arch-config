## 2026-12-17 nautilus package removed (from silver-fox)

Omarchy 4 replaced Nautilus with Folio, so `SUPER + F` now opens `{ omarchy = "files" }` and the `stow/nautilus` package (the "Copy Paths" script) is deleted, Folio has its own copy path action. The pull leaves its two symlinks dangling.

- [ ] `find ~/.config/nautilus ~/.local/share/nautilus -xtype l -delete 2>/dev/null; true`, removes the dangling `scripts-accels` and `Copy Paths` links
- [ ] `pacman -Q nautilus || rm -rf ~/.config/nautilus ~/.local/share/nautilus`, clears Nautilus's leftover state once the app is gone

Verify: `SUPER + F` opens Folio, and `find ~ -maxdepth 4 -xtype l -path '*nautilus*'` prints nothing.
