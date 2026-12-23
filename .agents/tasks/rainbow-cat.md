## 2026-12-27 phase 3.12's week ends (from rainbow-cat)

Not before 2026-12-27 19:56, the end of the factory's phase 3.12 week of pressure, sampled since 2026-12-20 19:56 by its transient `self-care-sample` into `/runners/r4/cache/self-care/samples.tsv` (the factory's `plans/*/software-factory/reports/machine-health.md`). Until then leave this section for a later sync. The standing `machine-health-sample` carries the same columns on from the section above.

- [ ] `systemctl --user stop self-care-sample 2>/dev/null || true`, its file left where phase 3.12 reads it

Verify: `systemctl --user is-active self-care-sample` answers `inactive` and `machine-health-sample` answers `active`.

## 2026-12-23 Claude Desktop, and xone from git (from silver-fox)

Installed, signed in and rebooted into 7.3.10, `xone` built from git, and `plan.sh continue` moves a Desktop session into its runner's slice. What is left to check:

- [ ] quit and reopen Claude Desktop, expect it still signed in and no `isEncryptionAvailable=false` in `~/.config/Claude/logs/main.log`
- [ ] `beet-egress ingest pete --live` in `~/me/beet_egress` takes a Desktop session's transcript, once its types hold the fields newer Claude Code versions write

Verify: the two above. Cowork is untested on silver-fox and not needed.
