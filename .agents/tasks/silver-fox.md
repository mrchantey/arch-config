## 2026-12-17 esp32 dev board serial access (from rainbow-cat)

A udev rule opens the USB-UART bridges on ESP32 dev boards' UART port to the seat's user, so `espflash` reaches `/dev/ttyUSB0` without the `uucp` group, see `files/README.md` under `esp/`. `just install-rust` installs it on a fresh machine.

- [ ] (ask first, sudo) `sudo install -Dm644 files/esp/70-esp-uart.rules /etc/udev/rules.d/70-esp-uart.rules && sudo udevadm control --reload && sudo udevadm trigger`, installs and applies the rule

Verify: `cmp files/esp/70-esp-uart.rules /etc/udev/rules.d/70-esp-uart.rules` is silent, and with a CH340 or CP210x board plugged in `getfacl /dev/ttyUSB0` lists `user:pete:rw-`.
