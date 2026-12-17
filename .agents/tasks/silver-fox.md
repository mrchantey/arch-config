## 2026-12-17 esp32 dev board serial access (from rainbow-cat)

A udev rule opens the USB-UART bridges on ESP32 dev boards' UART port to the seat's user, so `espflash` reaches `/dev/ttyUSB0` without the `uucp` group, see `files/README.md` under `esp/`. `just install-rust` installs it on a fresh machine.

- [ ] (ask first, sudo) `sudo install -Dm644 files/esp/70-esp-uart.rules /etc/udev/rules.d/70-esp-uart.rules && sudo udevadm control --reload && sudo udevadm trigger`, installs and applies the rule

Verify: `cmp files/esp/70-esp-uart.rules /etc/udev/rules.d/70-esp-uart.rules` is silent, and with a CH340 or CP210x board plugged in `getfacl /dev/ttyUSB0` lists `user:pete:rw-`.

## 2026-12-17 runners on the root drive (from rainbow-cat)

Agents run in runners, `/runners/r1` to `r4` here, each a btrfs subvolume of the root drive mounted at boot, mapped in `scripts/silver-fox/runners.conf` and made by `scripts/runners.sh` (its header has the layout). The backup and the disk sweep now read runners too, live on pull.

- [ ] `just install-factory`, links the factory's new `runner-provision` skill into `~/.agents`
- [ ] (ask first, sudo) `just runners silver-fox`, makes the four subvolumes, adds a marked block to `/etc/fstab` (backed up beside it as `fstab.runners-bak`) and mounts them; the crypttab block stays empty since no drive is given to runners here

Verify: `findmnt -l -o TARGET,SOURCE | grep /runners/` lists r1 to r4 on `/dev/mapper/root[/@runners/rN]`, `stat -c %U /runners/r1` is `pete`, and a second `just runners silver-fox` prints no `+` line but `systemctl daemon-reload`. If it stops at "cannot read the root's encryption", the root's mapping is not named `root` here: record its name in `docs/devices/silver-fox.md` and teach `root_crypt` in the script to find it.
