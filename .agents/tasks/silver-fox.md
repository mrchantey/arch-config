## 2026-12-20 beet_fork beside beet (from rainbow-cat)

Beet now builds hakoniwa from `~/me/beet_fork`, our fork of the crates it has changed ahead of upstream (its `AGENTS.md`), so every clone of beet needs it beside it, and its nightly suite needs `aria2c` (header of `scripts/install-environments.sh`).

- [ ] `just pull-repo mrchantey/beet_fork`, clones it to `~/me/beet_fork`
- [ ] (ask first, sudo) `just install-environments`, adds `aria2`

Verify: `just --justfile ~/me/beet_fork/justfile --working-directory ~/me/beet_fork upstream` lists `hakoniwa`, and `command -v aria2c` answers.
