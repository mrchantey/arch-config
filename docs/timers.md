# Timers

A machine is often off when its timers fall due, and a timer marked `Persistent=true` runs what it missed as soon as the machine boots. That is the moment the operator turned it on for something, so a timer catching up at boot does only cheap work: a download, an ingest, a sample. Heavy work, a compile above all, is done once by the machine that runs every night, silver-fox's nightly, and published for the others to download.

When the cheap path is missing, ie a night's release failed, the timer never falls back to the heavy work. It notifies the operator once, and a button on the notification starts the work in a unit of its own (`scripts/beet-release.sh`).

| Timer | When | Work |
| --- | --- | --- |
| `beet-release.timer` | hourly | downloads the latest released nightly beet (`scripts/beet-release.sh`) |
| `factory-dispatcher.timer` | every 15 minutes, never catching up | resumes and starts the factory's agents, held after a boot until the first night or the button of its one notification (the factory's `.agents/scripts/dispatcher.py`) |
| `egress.timer` | 01:00 | ingests and pushes this machine's sessions and samples with the saved build, never rebuilding it (`backup.sh egress`) |
| `backup.timer` | 10 minutes after boot and hourly, `--if-due` | the backup (docs/backups.md), whose saved beet and beet-egress builds are rebuilt when a week old, the one timer still compiling |
| `disk-sweep.timer` | 15 minutes after boot and hourly | sweeps stale build units (the `disk-cleanup` skill) |
