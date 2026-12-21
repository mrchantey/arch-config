## 2026-12-21 one udev file for every ESP32 board, and espflash (from silver-fox)

`files/esp/70-esp-uart.rules` now holds every rule an ESP32 board needs: the ESP32-S3's USB-JTAG, the USB-UART bridges, and a firmware's own serial port on a chip's native USB (ie an M5Stack board running UiFlow2). probe-rs's own rules are no longer installed, since udev drops them on Arch, and `just install-rust` installs `espflash`. See `files/README.md`, "esp/", and the rules file's header.

- [ ] `cargo binstall --no-confirm espflash`, installs espflash where it is missing
- [ ] (ask first) `sudo install -Dm644 files/esp/70-esp-uart.rules /etc/udev/rules.d/70-esp-uart.rules`, installs the rules
- [ ] (ask first) `sudo rm -f /etc/udev/rules.d/69-probe-rs.rules /etc/udev/rules.d/70-esp32s3-jtag.rules`, removes probe-rs's dropped rules and the hand-installed JTAG rule ours replaces
- [ ] (ask first) `sudo udevadm control --reload && sudo udevadm trigger`, applies them to plugged boards

Verify: with a board on its USB port, `probe-rs list` shows `ESP JTAG -- 303a:1001` without `(inaccessible)`, and `espflash --version` answers.
