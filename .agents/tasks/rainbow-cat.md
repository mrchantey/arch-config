## 2026-12-16 normalize WirePlumber Git state (from silver-fox)

Git now canonicalizes the tracked WirePlumber stream properties, see the `setup-git-filters` and `stow-device` comments in `justfile`.

- [ ] `just setup-git-filters`, installs the repository-local clean filter configuration

Verify: `git check-attr filter -- stow/hypr-rainbow-cat/.local/state/wireplumber/stream-properties` reports `filter: wireplumber-state`.
