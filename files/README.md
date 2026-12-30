# files/

Config that is tracked here but **copied** into place rather than stowed, because the owning app rewrites the file in a way that destroys a symlink, or because it lives outside `~`.

## omarchy/shell.json

The Omarchy shell config. Quattro replaced waybar (bar), walker + elephant (launcher), mako (notifications), swayosd (OSD) and hypridle + hyprlock (idle and lock) with one long-running Quickshell process, `omarchy-shell`, and this file configures all of it: bar layout, widget settings, idle and lock timings (`idle.screensaver`, `idle.lock`, in seconds). It hot-reloads on save. There is no display-off setting: `omarchy-system-lock` turns the display off itself.

The dock is `off`, not `hidden`, which still slides it out when the pointer reaches the screen edge. The app grid (`SUPER + ALT + SPACE`) works without it.

It cannot be stowed because `omarchy-shell-config` writes it with `mktemp` + `mv`, which replaces a symlink with a regular file. Anything that edits the bar goes through that path (`omarchy bar move ...`, the bar settings panel, enabling or disabling a plugin), so a stowed copy would silently detach from this repo on the first tweak.

Workflow: edit here and `just stow-files`, or tweak in the GUI and `just pull-files` to capture it.

## claude-desktop/preferences.json

The Claude Desktop preferences every machine shares, empty while all of them are at the app's defaults. The app keeps them in one file with account ids and session state and rewrites it as it runs, so `just sync-claude-desktop` carries single keys in both directions; the header of `scripts/claude-desktop-settings.py` says which, and which never. Everything else about the app is in `stow/claude/README.md`.

## codex/config.toml

The Codex settings every machine shares. The CLI and the ChatGPT desktop app write their own state into `~/.codex/config.toml` beside them, so `just sync-codex` carries single keys in both directions; the header of `scripts/codex-settings.py` says which. Everything else about Codex's setup is in `stow/agents/README.md`.

## systemd/logind.conf.d/

Drop-ins for `/etc/systemd/logind.conf.d/`, installed by `just install-logind` with root. `30-lid-external-power.conf` stops a closed lid on mains power from suspending the laptop; its header has the reasoning, and the diagnosis is in `docs/devices/silver-fox.md`.

## av/

The v4l2loopback module's boot load (`modules-load.d`), its options (`modprobe.d`, no devices at load) and a udev rule opening its control device to the seat's user, installed by `just install-av-dev` with root. Together they let beet's audio rig add and remove a virtual camera of its own with no root; the script's header has the reasoning.

## esp/

The udev rules opening an ESP32 board's USB to the seat's user and to `wheel`, installed by `just install-rust`: the ESP32-S3's native USB-JTAG (`303a:1001`), the USB-UART bridges on a dev board's UART port (CH340, CH343, CH9102, CP210x) and a firmware's own serial port on a chip's native USB (Espressif's vendor id `303a`, ie M5Stack's UiFlow2). Without them `probe-rs` cannot open the JTAG and `espflash` cannot open `/dev/ttyUSB0` or `/dev/ttyACM0`, which belong to `uucp`. The file's header says why probe-rs's own rules are not used.
