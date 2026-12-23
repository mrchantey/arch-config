## 2026-12-21 one udev file for every ESP32 board, and espflash (from silver-fox)

`files/esp/70-esp-uart.rules` now holds every rule an ESP32 board needs: the ESP32-S3's USB-JTAG, the USB-UART bridges, and a firmware's own serial port on a chip's native USB (ie an M5Stack board running UiFlow2). probe-rs's own rules are no longer installed, since udev drops them on Arch, and `just install-rust` installs `espflash`. See `files/README.md`, "esp/", and the rules file's header.

- [ ] `cargo binstall --no-confirm espflash`, installs espflash where it is missing
- [ ] (ask first) `sudo install -Dm644 files/esp/70-esp-uart.rules /etc/udev/rules.d/70-esp-uart.rules`, installs the rules
- [ ] (ask first) `sudo rm -f /etc/udev/rules.d/69-probe-rs.rules /etc/udev/rules.d/70-esp32s3-jtag.rules`, removes probe-rs's dropped rules and the hand-installed JTAG rule ours replaces
- [ ] (ask first) `sudo udevadm control --reload && sudo udevadm trigger`, applies them to plugged boards

Verify: with a board on its USB port, `probe-rs list` shows `ESP JTAG -- 303a:1001` without `(inaccessible)`, and `espflash --version` answers.

## 2026-12-27 phase 3.12's week ends (from rainbow-cat)

Not before 2026-12-27 19:56, the end of the factory's phase 3.12 week of pressure, sampled since 2026-12-20 19:56 by its transient `self-care-sample` into `/runners/r4/cache/self-care/samples.tsv` (the factory's `plans/*/software-factory/reports/machine-health.md`). Until then leave this section for a later sync. The standing `machine-health-sample` carries the same columns on from the section above.

- [ ] `systemctl --user stop self-care-sample 2>/dev/null || true`, its file left where phase 3.12 reads it

Verify: `systemctl --user is-active self-care-sample` answers `inactive` and `machine-health-sample` answers `active`.

## 2026-12-23 Claude Desktop, and xone from git (from silver-fox)

Installed, signed in and rebooted into 7.3.10, `xone` built from git, and `plan.sh continue` moves a Desktop session into its runner's slice. What is left to check:

- [ ] quit and reopen Claude Desktop, expect it still signed in and no `isEncryptionAvailable=false` in `~/.config/Claude/logs/main.log`
- [ ] `beet-egress ingest pete --live` in `~/me/beet_egress` takes a Desktop session's transcript, once its types hold the fields newer Claude Code versions write

Verify: the two above. Cowork is untested on silver-fox and not needed.
