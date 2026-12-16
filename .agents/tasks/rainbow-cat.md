## 2026-12-16 hourly cargo sweep (from silver-fox)

The `disk-cleanup` skill moved into the stowed user skills and gained `sweep`, which an hourly timer runs to delete cargo build units nothing has used for a day, see the header of `stow/agents/.agents/skills/disk-cleanup/disk-cleanup.sh`. The skill itself is live after the pull, through the `~/.agents/skills` link.

- [ ] `~/.agents/skills/disk-cleanup/disk-cleanup.sh sweep --dry-run`, lists what the first timed run will delete, per profile
- [ ] `just install-disk-sweep-timer`, writes and enables `disk-sweep.timer`

Verify: `systemctl --user list-timers disk-sweep.timer` shows the next run, and after it `journalctl --user -u disk-sweep.service` ends with a `Freed` line.
