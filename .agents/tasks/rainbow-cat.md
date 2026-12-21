## 2026-12-21 Espressif native USB serial and espflash (from silver-fox)

`files/esp/70-esp-uart.rules` now also opens a firmware's own serial port on a chip's native USB (Espressif's vendor id `303a`, ie an M5Stack board running UiFlow2) to the seat's user, and `just install-rust` installs `espflash`, see `files/README.md`, "esp/".

- [ ] `cargo binstall --no-confirm espflash`, installs espflash where it is missing
- [ ] (ask first) `sudo install -Dm644 files/esp/70-esp-uart.rules /etc/udev/rules.d/70-esp-uart.rules && sudo udevadm control --reload && sudo udevadm trigger`, installs the rule and applies it to plugged boards

Verify: `espflash --version` answers, and `grep -c 303a /etc/udev/rules.d/70-esp-uart.rules` answers 2.
