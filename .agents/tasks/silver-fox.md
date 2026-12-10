## 2026-12-11 Rust build queue and compiler cache (from rainbow-cat)

The shared Cargo config now uses local incremental dev/test builds and Rust’s default x86-64 Linux linker. See `docs/dev-tooling.md` for the queue and cache ownership.

- [ ] `just install-cargo-queue`, links the cross-worktree queue onto PATH.
- [ ] With no active Rust builds, `sccache --stop-server` if a daemon is running, then `just install-sccache`, upgrades the wrapper. Cargo starts the new daemon on demand.

Verify: `cargo-queue --help` prints queue usage and `sccache --version` reports 0.21.0 or newer.
