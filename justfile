set dotenv-load := true

default:
	just --list

restart-voxtype:
	systemctl --user restart voxtype.service

# re-pick GPU vs CPU for the kokoro tts server by current power state (see scripts/tts-server.sh)
restart-tts:
	systemctl --user restart kokoro-tts.service

# device-agnostic base; run this once per install (or a device recipe below)
# install-mise-tools comes BEFORE init-user on purpose: it is what installs uv (via the
# omarchy python dev-env), and init-user reaches setup-tts, which builds the kokoro venv
# with uv. Reverse the two and a fresh install dies there with `uv: command not found`.
#
# Wrapped in scripts/sudo-keepalive.sh so the sudo password is asked for once, at
# the start, and the hour that follows never re-prompts. Nesting is harmless: the
# device recipes below wrap this too, and the inner `sudo -v` is a no-op while the
# outer one's timestamp is still being refreshed.
init:
	bash scripts/sudo-keepalive.sh just \
	init-sudo				\
	install-mise-tools	\
	init-user					\
	install-rust			\
	install-cargo-queue	\
	install-disk-sweep-timer	\
	install-machine-health-sampler	\
	install-egress-timer	\
	install-beet-release-timer	\
	install-transcribe	\
	install-transcribe-file	\
	install-tts				\
	install-cursor-theme
	chmod +x scripts/*/startup.sh

# Put the build queue every checkout and runner shares on PATH without replacing Cargo.
install-cargo-queue:
	chmod +x scripts/cargo-queue.sh
	mkdir -p ~/.local/bin
	ln -sfnT "{{ justfile_directory() }}/scripts/cargo-queue.sh" ~/.local/bin/cargo-queue

# Limit each runner's memory on this machine, and all of them together, and the processes of each
# agent's session, and have `cargo-queue` run each build in a unit of its own, killed once it stalls. Each machine opts in by itself: this is in no `init`. Where it is
# not installed `agents.slice` keeps its own limits.
#
# limit each runner's memory here
install-runner-limits:
	mkdir -p ~/.config/systemd/user
	stow --no-folding -d stow -vt ~ runner-limits
	systemctl --user daemon-reload

# undo install-runner-limits, while they run
uninstall-runner-limits:
	stow --no-folding -D -d stow -vt ~ runner-limits
	systemctl --user daemon-reload

# Memory kept for this account while the machine is short of it, which the reservations of
# install-runner-limits hold within: a reservation counts only where every level above it holds one
# too. `set-property` applies to the running units and persists, restarting nothing. Per machine,
# as install-runner-limits is.
#
# reserve memory for the desktop and the runners, 8G unless named
reserve-memory amount="8G":
	for unit in user.slice "user-$(id -u).slice" "user@$(id -u).service"; do sudo systemctl set-property "$unit" MemoryLow={{ amount }} || exit 1; done
	systemctl show user.slice "user-$(id -u).slice" "user@$(id -u).service" -p Id -p MemoryLow

# undo reserve-memory, while they run
unreserve-memory: (reserve-memory "0")

# What each runner costs and how full the machine is, a row a minute into
# `~/.local/state/machine-health/<host>/<date>.tsv`, which beet_egress ingests (header of
# scripts/machine-health-sample.sh). A service of this account, from boot by `install-linger`.
#
# sample each runner's cost and the machine's pressure a minute
install-machine-health-sampler:
	stow --no-folding -d stow -vt ~ systemd
	systemctl --user daemon-reload
	systemctl --user enable --now machine-health-sample.service
	systemctl --user is-active --quiet machine-health-sample.service
	@echo "PASS install-machine-health-sampler"

# This machine's sessions and samples ingested through beet_egress and pushed each night at one,
# ahead of the factory's nightly (`backup.sh egress`, docs/backups.md).
#
# ingest and push this machine's sessions nightly
install-egress-timer:
	stow --no-folding -d stow -vt ~ systemd
	systemctl --user daemon-reload
	systemctl --user enable --now egress.timer
	@echo "PASS install-egress-timer"

# The beet this machine runs, from the latest green night's `nightly-<date>` tag each morning,
# copied into cargo's bin where `install-cli` linked a checkout's target (header of
# scripts/beet-release.sh). `systemctl --user start beet-release` installs it now.
#
# install beet from its latest nightly tag each morning
install-beet-release-timer:
	stow --no-folding -d stow -vt ~ systemd
	systemctl --user daemon-reload
	systemctl --user enable --now beet-release.timer
	@echo "PASS install-beet-release-timer"

# The factory's dispatcher, which starts its next work here in a free runner while the account's week
# is used slower than it passes. `~/me/factory/.agents/scripts/dispatcher.py show` says what the next
# would do, `systemctl --user disable --now factory-dispatcher.timer` turns it off. In no machine's
# install: whether local runners are started unattended is under review.
#
# start the factory's work on this machine every fifteen minutes
install-factory-dispatcher:
	stow --no-folding -d stow -vt ~ systemd
	systemctl --user daemon-reload
	systemctl --user enable --now factory-dispatcher.timer
	@echo "PASS install-factory-dispatcher"

# symlink the audio capture+transcribe helper onto PATH (~/.local/bin is on PATH).
# usage from any terminal: `transcribe [name]` -> name.wav + name.txt (default: out)
install-transcribe:
	chmod +x scripts/transcribe.sh
	mkdir -p ~/.local/bin
	ln -sf ~/me/arch-config/scripts/transcribe.sh ~/.local/bin/transcribe
	@echo "PASS install-transcribe"

# symlink the file transcriber and the GPU handoff helper onto PATH (see
# docs/transcription.md). The venv and model behind transcribe-file come from setup-transcribe-file.
# `gpu-exclusive <cmd>` runs cmd with voxtype and kokoro stopped, restarting them after.
# usage: `transcribe-file lecture.mp4` -> lecture.md + lecture.srt + lecture.segments.json
install-transcribe-file:
	chmod +x scripts/transcribe-file.sh scripts/gpu-exclusive.sh
	mkdir -p ~/.local/bin
	ln -sf ~/me/arch-config/scripts/transcribe-file.sh ~/.local/bin/transcribe-file
	ln -sf ~/me/arch-config/scripts/gpu-exclusive.sh ~/.local/bin/gpu-exclusive
	@echo "PASS install-transcribe-file"

# symlink the Kokoro text-to-speech helper onto PATH (~/.local/bin is on PATH).
# usage from any terminal: `tts gday mate` | `echo hi | tts` | `tts stop`
install-tts:
	chmod +x scripts/tts.sh
	mkdir -p ~/.local/bin
	ln -sf ~/me/arch-config/scripts/tts.sh ~/.local/bin/tts
	@echo "PASS install-tts"

# build the Never-Lost Rainbow cursor theme from the Windows .ani set in
# neverlost/ and install it to ~/.local/share/icons (see neverlost/readme.md).
# Hyprland and XWayland pick it up from stow/hypr/.config/hypr/envs.lua on
# reload; gsettings is the channel GTK apps read. Safe to re-run.
# Also puts the on/off toggle on PATH: `cursor-toggle` from any terminal.
install-cursor-theme:
	python3 scripts/install-cursor-theme.py
	chmod +x scripts/cursor-toggle.sh
	mkdir -p ~/.local/bin
	ln -sf ~/me/arch-config/scripts/cursor-toggle.sh ~/.local/bin/cursor-toggle
	# turn it on through the toggle, so install and toggle share one apply path
	scripts/cursor-toggle.sh on
	@echo "PASS install-cursor-theme"

# rainbow-cat (desktop): base + device hypr overrides + gaming/GPU stack
init-rainbow-cat:
	bash scripts/sudo-keepalive.sh just \
	init												\
	stow-device rainbow-cat	\
	install-extras					\
	install-rainbow-cat			\
	runners rainbow-cat	\
	factory-server rainbow-cat

# Stop a closed lid from suspending the machine while it is on mains power.
# Laptop-only and a no-op on rainbow-cat, so it lives here rather than in a
# device script: the bug is generic to any laptop, not to the Precision.
# files/systemd/logind.conf.d/30-lid-external-power.conf has the whole story.
install-logind:
	bash scripts/install-logind.sh

# audio and video dev, beet_av's build and its audio rig (packages and why: the script)
install-av-dev:
	bash scripts/install-av-dev.sh

# beet_infra's isolation engines and their tests: podman, socat, subordinate ids, the user's systemd (why: the script)
install-environments:
	bash scripts/install-environments.sh

# Mount this device's runners at /runners/rN from scripts/<device>/runners.conf (how: the script's header)
runners device:
	bash scripts/runners.sh apply {{device}}

# DESTRUCTIVE: wipe one drive named in scripts/<device>/runners.conf and give it to runners, asks for its serial; a drive already formatted for runners is left alone
runners-format device drive:
	bash scripts/runners.sh format {{device}} {{drive}}

# rainbow-cat system-level tweaks that need root (e.g. Lightspeed receiver drag fix)
install-rainbow-cat:
	bash scripts/rainbow-cat/install.sh

# silver-fox (Dell Precision 7560): base + device hypr overrides + gaming/GPU stack
init-silver-fox:
	bash scripts/sudo-keepalive.sh just \
	init											\
	stow-device silver-fox	\
	setup-sleep-panel			\
	install-extras				\
	install-silver-fox		\
	runners silver-fox	\
	factory-server silver-fox

# silver-fox system-level tweaks that need root (e.g. keyboard backlight timeout)
install-silver-fox:
	bash scripts/silver-fox/install.sh

# silver-fox: turn the laptop panel back on before suspend while docking has it off,
# since resuming with the desk monitor as the only output leaves both screens blank
# (see scripts/silver-fox/sleep-panel.sh). Same lifecycle as omarchy-sleep-lock.service.
setup-sleep-panel:
	mkdir -p ~/.config/systemd/user
	printf '[Unit]\nDescription=Re-enable the laptop panel before suspend\nAfter=dbus.socket wayland-session-waitenv.service\nRequires=dbus.socket\nPartOf=graphical-session.target\nConditionEnvironment=HYPRLAND_INSTANCE_SIGNATURE\n\n[Service]\nType=simple\nExecStart=%%h/me/arch-config/scripts/silver-fox/sleep-panel.sh\nRestart=always\nRestartSec=2\n\n[Install]\nWantedBy=graphical-session.target\n' > ~/.config/systemd/user/sleep-panel.service
	systemctl --user daemon-reload || true
	systemctl --user enable --now sleep-panel.service || true
	echo "PASS setup-sleep-panel"

# Every root-requiring step of `init-silver-fox`, in the same order, and nothing
# else -- the sudo-free half (stow, mise, theme, tts, cursor, repos) is skipped
# because it will already have completed. Use plain `just init-silver-fox` on a
# machine that has never been set up.
#
# The whole run goes through scripts/sudo-keepalive.sh, so the password is asked
# for ONCE, at the very start, and never again. A bare `sudo -v` here is not
# enough: sudo forgets after five minutes, and this takes about an hour, so it
# used to stop dead at `install-rust` with `sudo: timed out reading password`
# once the user had walked away. Read that script before changing this line.
#
# Ordering that matters: setup-voxtype needs the binary install-user-apps brings
# in, and install-extras ends in setup-voxtype-gpu, so it has to follow both.
#
# Safe to re-run on a fully-configured machine: pacman and yay take --needed, the
# package removals are `|| true`, rustup/cargo-binstall no-op when current, and
# scripts/silver-fox/install.sh guards on the sysfs nodes it writes.
#
# Finish a silver-fox install that ran without a sudo password: one command, one prompt
init-silver-fox-sudo:
	bash scripts/sudo-keepalive.sh just \
	install-apps-init	\
	install-logind		\
	install-user-apps	\
	setup-voxtype		\
	install-rust		\
	install-extras		\
	install-silver-fox	\
	runners silver-fox
	@echo "PASS init-silver-fox-sudo"

# apply the default (dark) theme. Firewatch is pinned for both themes via the
# per-theme user backgrounds dir set up in stow-files-init, so omarchy-theme-bg-next
# auto-selects it here.
# The old `systemctl --user mask waybar.service` guard is gone with quattro: the
# bar is now part of the single long-lived Omarchy shell (Quickshell), which is
# re-themed in place rather than killed and relaunched, so bars cannot stack.
setup-theme:
	omarchy theme set "Everforest"
	# set Firewatch explicitly: `theme set` runs bg-next, which CYCLES past the
	# current wallpaper if Everforest is already active (idempotent re-runs). The
	# runtime toggle always switches themes so it lands on Firewatch via sort
	# order, but here we pin it directly.
	omarchy theme bg set ~/.config/omarchy/backgrounds/everforest/firewatch.png

# Tell omarchy-launch-editor (and so $EDITOR, SUDO_EDITOR, SUPER+N, and every
# editor bind in hypr/bindings.lua) to open Zed. Without this file it falls back
# to nvim, and `--inline` nvim under `uwsm app` has no terminal, so the binds
# silently do nothing. Written by hand rather than via `omarchy default editor
# zed` because that writes `zeditor` (the pacman package's binary name) and our
# Zed comes from zed.dev's installer as plain `zed` (see install-user-apps).
setup-editor:
	mkdir -p ~/.local/state/omarchy/defaults
	printf 'zed\n' > ~/.local/state/omarchy/defaults/editor

# Gate omarchy's state directory to this user, because the clipboard manager
# keeps a VERBATIM history of everything ever copied and creates it 0644. On
# this machine that file held an AWS admin access key and its secret half, a
# second dead AWS pair, and a live `sk-proj-` OpenAI key -- every one of them
# pasted once and then kept forever, world-readable.
#
# The DIRECTORY is what gets fixed rather than the file: omarchy owns the file
# and recreates it, so a `chmod` on it is undone by the next clipboard write,
# while 0700 on the directory holds whatever mode the file is given. Also
# covers `clipboard-images/`, which cannot be grepped and so cannot be audited.
#
# This does not scrub what is already in there. `omarchy-clipboard-clear`, or
# deleting the file, is the operator's call -- it is their history.
secure-clipboard-history:
	mkdir -p ~/.local/state/omarchy
	chmod 700 ~/.local/state/omarchy
	test ! -f ~/.local/state/omarchy/clipboard-history.json || \
	chmod 600 ~/.local/state/omarchy/clipboard-history.json
	@echo "PASS secure-clipboard-history"

# generate this device's SSH key for a git host and print
# the public half to paste into that host's account settings. Run once per
# device per host; the private key never leaves the machine. Idempotent.
setup-ssh-key host:
	bash scripts/setup-ssh-key.sh {{host}}

# put this person's age identity at ~/.config/beet/age/keys.txt: restored from a
# passphrase-encrypted backup (every machine after the first), else generated.
# It is per PERSON not per device, opens every beet secrets document it is
# listed in, and is never stowed.
# Idempotent. See scripts/setup-age-identity.sh.
setup-age-identity backup="":
	bash scripts/setup-age-identity.sh {{backup}}
	just setup-thunderbird

# Account snapshots are point-in-time; setup never overwrites an existing account profile.
# Uses age directly so fresh installs do not need Beet or Rust built yet.
setup-thunderbird *args:
	python3 scripts/thunderbird.py prepare
	stow --no-folding -d stow -vt ~ thunderbird
	python3 scripts/thunderbird.py setup {{args}}

capture-thunderbird *args:
	python3 scripts/thunderbird.py capture {{args}}

# Carry Claude Desktop's own preferences between the app and files/claude-desktop/, whichever
# side changed (header of scripts/claude-desktop-settings.py). Claude Code's settings and the
# app's look are stowed by the `claude` package instead.
#
# sync Claude Desktop's preferences with the repo
sync-claude-desktop:
	python3 scripts/claude-desktop-settings.py

# Carry Codex's shared settings between ~/.codex/config.toml and files/codex/, whichever side
# changed (header of scripts/codex-settings.py).
#
# sync Codex settings with the repo
sync-codex:
	uv run --script scripts/codex-settings.py

# stow the per-device overrides (hypr device modules, plus anything else the
# hypr-<device> package holds); idempotent. The rm clears regular files Omarchy
# may have written in their place. Hyprland autoreloads the moment they vanish,
# before stow relinks them, and require_optional silently skips the missing
# modules, leaving the session on default monitors and input. The closing reload
# re-reads them once linked.
stow-device device:
	rm -f 														\
	~/.config/hypr/monitors.lua 					\
	~/.config/hypr/input-device.lua 			\
	~/.config/hypr/layout-device.lua 			\
	~/.config/hypr/envs-device.lua
	cd stow && stow -vt ~ hypr-{{device}}
	[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || hyprctl reload
	@echo "PASS stow-device {{device}}"

init-sudo:
	just install-apps-init
	just install-logind
	just install-av-dev
	just install-environments

# Run commands that must not be done as sudo
init-user:
	just stow-files-init
	just stow-symlinks-init
	just sync-claude-desktop
	just sync-codex
	just setup-thunderbird
	just setup-theme
	just setup-editor
	just secure-clipboard-history
	just install-user-apps-init
	just pull-repos
	just install-factory
	just install-linger
	just pull-assets

# The user's systemd manager starts at boot and outlives a logout and a compositor crash, so
# `agents.slice` and every agent session in it (the factory's `session.sh`) keep running
# with nobody logged in. Without it the manager, and every agent with it, ends with the
# desktop session. Polkit lets a user set their own linger, so no sudo.
install-linger:
	loginctl enable-linger
	loginctl show-user "$USER" -p Linger | grep -qx Linger=yes
	@echo "PASS install-linger"

# omarchy's preinstalled apps, launchers and agent wrappers go first, so nothing below
# installs on top of them. The lists, and why, live in the script.
install-apps-init:
	bash scripts/remove-preinstalls.sh
	@echo "INIT install-apps"
	just install-apps

# libnotify, gtk4-layer-shell, wl-clipboard, wtype dependencies of voxtype
# libnotify and wl-clipboard also power scripts/word-count.sh (Super+Shift+W)
# espeak-ng (phonemizer), jq (json) for kokoro tts (see setup-tts)
# ffmpeg is the gain stage in scripts/tts.sh -- only a transitive dep of omarchy base
# python, uv, pip and pipx are deliberately NOT here: they come from install-mise-tools
# the omarchy way. pip and pipx were never used by anything in this repo anyway.
# chromium ships chromedriver, which beet's webdriver drives (google-chrome does not)
# age is the identity and file cipher behind beet's secrets, the no-beet escape hatch
install-apps:
	just install-omarchy-apps
	sudo pacman -S --noconfirm --needed 	\
	age															\
	aws-cli-v2														\
	caligula															\
	chromium														\
	element-desktop												\
	espeak-ng															\
	ffmpeg																\
	gtk4-layer-shell											\
	helix																	\
	jq																		\
	libnotify															\
	opentofu															\
	podman																\
	rsync																	\
	stow																	\
	thunderbird														\
	udiskie																\
	wl-clipboard													\
	wtype																	\
	zip
	curl -f https://zed.dev/install.sh | sh
	@echo "PASS install-apps"

# Keep LibreOffice independently of the preinstall cleanup. Arch bundles dig in bind.
# Mullvad's package includes the GUI, daemon and CLI; account and connection settings stay local.
# Claude Desktop is Anthropic's Linux beta, repackaged from its .deb by Omarchy, which leaves Cowork's
# VM stack optional: qemu-system-x86, edk2-ovmf and virtiofsd, which the package's Debian-path links resolve to.
# openai-codex-desktop is OpenAI's ChatGPT desktop app, which holds Codex, as Omarchy repackages it. OpenAI's own
# repository ships the same app as chatgpt-bin, which conflicts with it.
install-omarchy-apps:
	omarchy pkg add bind firefox libreoffice-fresh mullvad-vpn qbittorrent \
		claude-desktop qemu-system-x86 edk2-ovmf virtiofsd openai-codex-desktop
	sudo systemctl enable --now mullvad-daemon.service

# Install ADB and the udev rules for USB access without sudo.
install-adb:
	omarchy pkg add android-tools android-udev

# Rust is the one runtime omarchy does NOT put behind mise -- its Menu > Install >
# Development > Rust runs the rustup.rs installer and guards on ~/.rustup. We use the
# pacman `rustup` instead (same toolchain manager, but tracked by pacman and already
# on PATH via /usr/lib/rustup/bin), so we are aligned with omarchy in substance.
install-rust:
	# pacman for cargo-binstall so we dont build from source
	sudo pacman -S --noconfirm --needed \
	rustup cargo-binstall
	# bevy dependencies https://github.com/bevyengine/bevy/blob/latest/docs/linux_dependencies.md#arch--manjaro
	sudo pacman -S --noconfirm --needed \
	clang mold libx11 pkgconf alsa-lib pipewire-alsa
	# init stable
	rustup default stable
	# init nightly
	rustup default nightly
	# cargo install cargo-binstall
	rustup target add wasm32-unknown-unknown
	# a bare-metal target with prebuilt core, beet's `check-embedded` compiles its
	# embedded feature set for it without the esp toolchain
	rustup target add thumbv7em-none-eabihf
	# the 64 bit Arm boards and boxes beet cross builds a runtime for, linked by cargo-zigbuild
	rustup target add aarch64-unknown-linux-gnu
	just install-sccache
	# cargo-zigbuild links against the zig that install-mise-tools puts on PATH
	cargo binstall --no-confirm \
	cargo-edit 									\
	cargo-expand 								\
	cargo-generate							\
	cargo-lambda 								\
	cargo-watch 								\
	cargo-zigbuild							\
	worker-build								\
	wasm-opt
	cargo binstall --no-confirm \
	wasm-bindgen-cli 						\
	--version=0.2.129
	# beet_esp's Xtensa toolchain: espup installs the `esp` rustup toolchain and
	# writes ~/export-esp.sh, probe-rs flashes and runs its on-device tests,
	# espflash writes and reads a board's flash by address (a secrets partition,
	# a backup of the firmware a board shipped with).
	# Pinned because espup defaults to the newest non-prerelease build (1.97.0.0),
	# below bevy 0.20's `rust-version = "1.97.1"`; 1.99.0.0 reorders `global_asm!`
	# blocks, landing esp-hal 1.1's `.rwtext` literals in flash (an l32r link error)
	cargo binstall --no-confirm \
	espup 											\
	espflash 										\
	probe-rs-tools
	espup install --targets esp32s3 --toolchain-version 1.98.1.0
	# probe-rs reaches the ESP32-S3's USB-JTAG without root, and espflash a
	# board's serial port, through our udev rules (the file's header says why
	# probe-rs's own are not installed)
	sudo install -Dm644 files/esp/70-esp-uart.rules /etc/udev/rules.d/70-esp-uart.rules
	sudo udevadm control --reload
	sudo udevadm trigger
	@echo "PASS install-rust"

# Use the upstream binary rather than bootstrapping a cache by compiling it.
install-sccache:
	cargo binstall --no-confirm --strategies crate-meta-data 'sccache@>=0.21.0'

install-user-apps-init:
	@echo "INIT install-user-apps"
	just install-user-apps
	just setup-voxtype
	just setup-tts
	just setup-transcribe-file

# base (CPU): download the shared whisper model, which `transcribe` and setup-voxtype-gpu
# use, this device's dictation model and the VAD model, then install the user systemd service. config.toml is managed via stow (built-in hotkey disabled there)
setup-voxtype:
	bash scripts/voxtype-render-config.sh
	voxtype setup --download --no-post-install --model "$(voxtype -c ~/.config/voxtype/config.toml config get whisper.model)" || true
	voxtype setup --download --no-post-install --model "$(voxtype -c "$XDG_RUNTIME_DIR/voxtype/config.toml" config get whisper.model)" || true
	voxtype setup vad		|| true
	voxtype setup systemd	|| true
	just setup-voxtype-service
	@echo "PASS setup-voxtype"

# run the daemon on a config rendered at each start (see scripts/voxtype-render-config.sh):
# per-device overrides plus gpu_isolation on battery, applied to a runtime copy the daemon
# reads via -c, so the stowed config.toml stays one shared file. machine-agnostic: the
# script self-detects, so this drop-in is identical on every device.
setup-voxtype-service:
	chmod +x scripts/voxtype-render-config.sh
	mkdir -p ~/.config/systemd/user/voxtype.service.d
	printf '[Service]\nExecStartPre=%%h/me/arch-config/scripts/voxtype-render-config.sh\nExecStart=\nExecStart=/usr/bin/voxtype -c %%t/voxtype/config.toml daemon\n' > ~/.config/systemd/user/voxtype.service.d/render-config.conf
	systemctl --user daemon-reload || true
	systemctl --user restart voxtype.service || true
	@echo "PASS setup-voxtype-service"

# device: enable GPU (Vulkan) acceleration, otherwise large models run on CPU.
# hybrid-graphics laptops (silver-fox: Intel iGPU + NVIDIA dGPU) enumerate the slow
# iGPU as Vulkan device 0, so whisper picks it and takes ~30s/clip; pin whisper to
# the NVIDIA dGPU via a systemd drop-in. GGML_VK_VISIBLE_DEVICES restricts ggml to
# only that device, which the persistent daemon honors (verified), so the long-lived
# daemon uses the dGPU directly — no gpu_isolation needed (see voxtype config.toml).
setup-voxtype-gpu:
	#!/usr/bin/env bash
	set -uo pipefail
	sudo voxtype setup gpu --enable || true
	# find the ggml Vulkan index of the NVIDIA dGPU (0 on single-GPU machines like
	# rainbow-cat, 1 behind the iGPU on silver-fox). a 1s tone forces model init; grep -m1
	# SIGPIPEs transcribe right after the device list prints, before slow inference.
	# detect with gpu_isolation stripped: isolation hides the worker's ggml log, and
	# a partial config is rejected, so we strip just that line from the real config.
	wav="$(mktemp --suffix=.wav)"; cfg="$(mktemp --suffix=.toml)"
	ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i sine=frequency=220:duration=1 -ar 16000 -ac 1 "$wav" -y >/dev/null 2>&1 || true
	grep -v 'gpu_isolation' ~/.config/voxtype/config.toml > "$cfg"
	idx="$(timeout 30 voxtype -c "$cfg" transcribe "$wav" 2>&1 | grep -m1 -oP 'ggml_vulkan: \K[0-9]+(?= = NVIDIA)')"
	rm -f "$wav" "$cfg"
	idx="${idx:-0}"
	echo "voxtype: pinning whisper to NVIDIA ggml Vulkan device ${idx}"
	mkdir -p ~/.config/systemd/user/voxtype.service.d
	printf '[Service]\nEnvironment="GGML_VK_VISIBLE_DEVICES=%s"\n' "$idx" > ~/.config/systemd/user/voxtype.service.d/gpu.conf
	systemctl --user daemon-reload || true
	# the daemon caches its backend/device at startup; restart so the dGPU takes effect
	# now (otherwise a fresh install keeps running on the iGPU until the next login)
	systemctl --user restart voxtype.service || true
	echo "PASS setup-voxtype-gpu"

# kokoro tts (highlight-to-speak, the reverse of voxtype dictation). ONE venv with the CUDA
# torch wheel — that same wheel runs CPU inference fine, so tts-server.sh just flips USE_GPU
# by power state (GPU on AC, CPU on battery so the dGPU can suspend), exactly like voxtype.
# cloned to ~/.local/share since it's a build artifact, not dotfiles. enabled as a user
# service that starts on login. SHIFT+PAUSE / SHIFT+INSERT toggle playback (bindings.conf).
setup-tts:
	#!/usr/bin/env bash
	set -uo pipefail
	chmod +x scripts/tts.sh scripts/tts-server.sh
	dir="$HOME/.local/share/kokoro-fastapi"
	[ -d "$dir/.git" ] || git clone --depth 1 https://github.com/remsky/Kokoro-FastAPI.git "$dir"
	cd "$dir"
	export USE_ONNX=false PYTHONPATH="$PWD:$PWD/api"
	uv venv
	uv pip install -e ".[gpu]"
	uv run --no-sync python docker/scripts/download_model.py --output api/src/models/v1_0
	mkdir -p ~/.config/systemd/user
	printf '[Unit]\nDescription=Kokoro TTS (FastAPI)\nAfter=graphical-session.target\n\n[Service]\nExecStart=%%h/me/arch-config/scripts/tts-server.sh\nRestart=on-failure\nRestartSec=2\n\n[Install]\nWantedBy=default.target\n' > ~/.config/systemd/user/kokoro-tts.service
	systemctl --user daemon-reload || true
	systemctl --user enable --now kokoro-tts.service || true
	echo "PASS setup-tts"

# faster-whisper for transcribing files (transcribe-file). Separate from voxtype, which is
# whisper.cpp tuned for push-to-talk clips: faster-whisper adds VAD chunking and timestamps,
# which is what makes long recordings come out clean. ONE uv venv in ~/.local/share (a build
# artifact, like kokoro) holding the CUDA 12 runtime wheels, so the system CUDA install is
# irrelevant; CTranslate2 falls back to CPU on a machine without NVIDIA. Pre-downloads
# HF_HUB_DISABLE_XET: hf_xet downloads stalled indefinitely on silver-fox; plain HTTP is fine.
# builds ~/.local/share/whisper-venv and pre-downloads large-v3-turbo, the biggest model that fits on 4 GB
setup-transcribe-file:
	#!/usr/bin/env bash
	set -euo pipefail
	venv="$HOME/.local/share/whisper-venv"
	[ -x "$venv/bin/python" ] || uv venv --quiet "$venv" -p 3.12
	uv pip install --quiet -p "$venv/bin/python" faster-whisper nvidia-cublas-cu12 nvidia-cudnn-cu12
	HF_HUB_DISABLE_XET=1 "$venv/bin/python" -c 'from faster_whisper.utils import download_model; print(download_model("large-v3-turbo"))' 2>&1 | grep -v HF_TOKEN
	echo "PASS setup-transcribe-file"

# gaming / GPU stack, wanted on both rainbow-cat and silver-fox
# xone tracks git: its last release, 0.5.8, does not build against omarchy's 7.3.10 kernel
install-extras:
	sudo pacman -S --noconfirm --needed cuda steam
	yay -S --noconfirm --needed xone-dkms-git xone-dongle-firmware
	just install-nvidia-deps
	# NOTE: silver-fox Optimus power management (dGPU off on battery) is a separate step.
	just setup-voxtype-gpu
	@echo "PASS install-extras"

# install NVIDIA driver and related 32-bit / Vulkan / OpenCL / performance tooling for gaming
install-nvidia-deps:
	sudo pacman -S --noconfirm --needed \
	nvtop \
	nvidia-open-dkms \
	nvidia-utils \
	lib32-nvidia-utils \
	nvidia-settings \
	vulkan-icd-loader \
	lib32-vulkan-icd-loader \
	gamemode \
	lib32-gamemode
	@echo "PASS install-nvidia-deps"

# apps from aur, usually more up-to-date than stable
install-user-apps:
	yay -S --noconfirm --needed		\
	ghostty												\
	google-chrome									\
	visual-studio-code-bin				\
	voxtype-bin
	@echo "PASS install-user-apps"

# Dev runtimes and global CLIs, all via mise -- the omarchy quattro model (see docs/dev-tooling.md).
# Omarchy writes its own agent fleet in install/user/mise.sh, but remove-preinstalls
# deletes every wrapper not written below, so the two we keep (claude, gh) are installed
# here on purpose. Idempotent; `omarchy update` (or the `mup` alias) upgrades everything.
install-mise-tools:
	mkdir -p ~/.local/bin
	# Vite+ used to own node/npm/npx and shadowed mise's node from every terminal that
	# read .bashrc, while GUI apps and ssh got mise's. Removed so there is one node.
	# The other two are the orphans left behind by the old npm --prefix ~/.local installs.
	rm -rf ~/.vite-plus ~/.local/wrangler-install ~/.local/lib/node_modules/playwright
	rm -f ~/.cargo/bin/wrangler
	# runtimes omarchy offers under Menu > Install > Development but does not preinstall.
	# `omarchy-install-dev-env` is the same entry point that menu uses; node is listed
	# explicitly because the npm-backed wrappers below need a node to run under.
	omarchy-install-dev-env node
	omarchy-install-dev-env deno
	omarchy-install-dev-env zig
	# python installs a mise interpreter AND astral's uv. The mise interpreter is the
	# point: Arch's /usr/bin/python rolls minor versions and takes every venv built
	# against it with it, which is the actual reason python hurts on this distro.
	# Nothing here uses the system python, so shadowing it costs us nothing.
	# UV_NO_MODIFY_PATH stops astral's installer appending a `. ~/.local/bin/env` line to
	# our STOWED .bashrc, i.e. editing a tracked file on every run. That line only
	# prepends ~/.local/bin, which .bashrc already does for itself.
	UV_NO_MODIFY_PATH=1 omarchy-install-dev-env python
	# Self-updating ~/.local/bin links, each a tool by name: each run does `mise use -g`
	# then `mise x`, so the tool upgrades itself, and the coding agents run in agents.slice.
	# The list, and why it is ours rather than omarchy's, is in scripts/mise-tool.sh.
	# `cf` must be spelled `npm:cf` -- mise's bare `cf` in the registry is Cloud Foundry,
	# not Cloudflare. `codex` resolves to aqua:openai/codex, the CLI's standalone release
	# binary; the desktop app is a separate package, see `install-omarchy-apps`.
	bash scripts/mise-tool.sh --link
	# ACP adapter for the Zed agent panel. Zed can install this itself, but only for a
	# "type": "registry" agent, and we run it as "type": "custom" in a scope of agents.slice
	# (stow/zed settings), which means we own the install.
	# NOT omarchy-mise-install: its wrapper used to leak a "mise ... tools:" line onto
	# stdout on every run, and here stdout is Zed's JSON-RPC channel. Upstream now passes
	# --quiet, so scripts/claude-agent-acp.sh (the same wrapper with that line sent to
	# stderr) is belt-and-braces; it explains itself in full.
	chmod +x scripts/claude-agent-acp.sh
	ln -sf ~/me/arch-config/scripts/claude-agent-acp.sh ~/.local/bin/claude-agent-acp
	@echo "PASS install-mise-tools"

# required to run after fresh install or omarchy update
# this may break hyprland, if so run Menu > System > Rel
stow-symlinks-init:
	# Only the shared template is stowed, never delete Thunderbird's profile/state.
	python3 scripts/thunderbird.py prepare
	# qBittorrent atomically replaces its config, so stow must fold the whole directory.
	# Preserve an existing real directory rather than deleting its RSS and other state.
	if [ -d ~/.config/qBittorrent ] && [ ! -L ~/.config/qBittorrent ]; then \
		test ! -e ~/.config/qBittorrent.pre-stow && test ! -L ~/.config/qBittorrent.pre-stow && \
		mv -T ~/.config/qBittorrent ~/.config/qBittorrent.pre-stow; \
	fi
	rm -rf 													\
	~/.config/alacritty							\
	~/.config/autostart							\
	~/.bashrc												\
	~/.cargo												\
	~/.config/chrome-flags.conf			\
	~/.config/electron-flags.conf		\
	~/.config/claude-desktop-flags.conf	\
	~/.config/codex-flags.conf			\
	~/.config/ghostty								\
	~/.config/mimeapps.list 				\
	~/.config/obs-studio						\
	~/.config/opencode							\
	~/.config/starship.toml 				\
	~/.config/voxtype								\
	~/.config/omarchy/branding			\
	~/.config/uwsm/default					\
	~/.config/zed											\
	~/.XCompose
	# fine-grained removal for dirs whose other contents we must preserve
	# (hypr ships other files; ~/.claude holds sessions/credentials/etc.;
	# ~/.config/gtk-3.0 is where GTK apps write settings.ini and their own state).
	# A fresh omarchy install ships gtk-3.0/bookmarks as a REAL file, and one
	# conflict aborts the WHOLE `stow` invocation -- so leaving it in place silently
	# unstows every package listed below, after the rm -rf above has already deleted
	# the old ones (.bashrc included). It has to be cleared here.
	# NOTE: hyprland.lua is intentionally NOT removed here -- stow-symlinks
	# relinks it atomically; deleting it makes a live Hyprland regenerate an
	# "autogenerated" stub (the on-screen warning banner) and breaks the stow.
	# quattro drops stock *.lua files next to ours on upgrade, so clear those too.
	rm -f													\
	~/.config/hypr/.luarc.json			\
	~/.config/hypr/bindings.lua			\
	~/.config/hypr/input.lua				\
	~/.config/hypr/looknfeel.lua		\
	~/.config/hypr/windows.lua			\
	~/.config/hypr/autostart.lua		\
	~/.config/hypr/hyprsunset.conf	\
	~/.config/hypr/xdph.conf				\
	~/.config/fcitx5/conf/keyboard.conf	\
	~/.config/git/config						\
	~/.config/git/ignore						\
	~/.ssh/config										\
	~/.config/omarchy/hooks/post-update.d/uv-self-update	\
	~/.config/gtk-3.0/bookmarks			\
	~/.local/share/applications/Bluesky.desktop	\
	~/.local/share/icons/hicolor/256x256/apps/bluesky.png	\
	~/.claude/settings.json
	@echo "INIT stow-symlinks"
	just stow-symlinks

stow-symlinks:
	# Keep ~/.thunderbird real so generated profiles and passwords never land in git.
	python3 scripts/thunderbird.py prepare
	# hyprland.lua is special: a LIVE Hyprland regenerates a default *stub* the
	# instant this file goes missing, and stow refuses to overwrite that regular
	# file -- which aborts the ENTIRE hypr package (and cascades init to failure).
	# Pre-create the symlink atomically (same relative target stow would use) so
	# the file is never absent and stow treats it as already-stowed. Without this,
	# `just init-*` fails when run from inside a running Hyprland session.
	mkdir -p ~/.config/hypr
	ln -sfn ../../me/arch-config/stow/hypr/.config/hypr/hyprland.lua ~/.config/hypr/hyprland.lua
	# ensure fcitx5's conf/ exists so stow links keyboard.conf into it rather than
	# folding (symlinking) the whole dir and hiding fcitx5's app-managed state
	mkdir -p ~/.config/fcitx5/conf
	# keep generated desktop entries and icon caches outside the repo
	mkdir -p ~/.local/share/applications ~/.local/share/icons/hicolor/256x256/apps
	# same folding hazard as ~/.ssh below: keep ~/.config/git a real dir so only
	# config+ignore are stowed, leaving room for git/gh to write their own state
	mkdir -p ~/.config/git

	# and again: post-update.d already holds omarchy's own hooks, so it must stay a real
	# dir and take only our uv-self-update link rather than being folded wholesale
	mkdir -p ~/.config/omarchy/hooks/post-update.d
	# likewise plugins/: the omarchy package links each of our shell plugins into it
	# (pete.workspaces, the bar's synced-workspaces widget), so it stays a real dir
	# that `omarchy plugin clone` can keep writing its own clones into
	mkdir -p ~/.config/omarchy/plugins
	# and ~/.local/bin, where installers write: the omarchy package adds its omarchy-bar shim
	mkdir -p ~/.local/bin
	# ~/.ssh must already exist as a REAL dir, else stow folds the whole thing
	# into a symlink pointing at this repo -- and the next ssh-keygen would
	# write a PRIVATE KEY into version control. Only config is ever stowed.
	mkdir -p ~/.ssh
	chmod 700 ~/.ssh
	# ~/.config/beet is the SAME hazard, and worse. Folded, the next
	# `beet vault/keygen` writes the age identity -- the one key that opens
	# every sealed document in every repo -- into version control, and
	# `admin.env` would follow it. Only secrets.toml is ever stowed, and that
	# one is safe to commit because it is age-sealed.
	mkdir -p ~/.config/beet
	chmod 700 ~/.config/beet
	# Keep Codex credentials, sessions, and local rules outside the repo.
	test ! -L ~/.codex && test ! -L ~/.codex/rules && mkdir -p ~/.codex/rules

	# ~/.agents/skills is a REAL dir of links, one per skill, from each owner of
	# skills: this repo's `agents` package (stowed below, link by link since the
	# dir exists), omarchy's (dropped here, its installer pre-creates the dir) and
	# the factory's (`install-factory`). It was once a link folding the whole dir
	# into this repo, so unfold that, carrying over synced/ (Claude's claude.ai
	# skill sync) and dropping the omarchy links the fold left in the package.
	# A skill made straight in ~/.agents/skills is now in no repo: make it in one.
	mkdir -p ~/.agents
	if [ -L ~/.agents/skills ]; then \
		rm ~/.agents/skills && mkdir ~/.agents/skills; \
		if [ -d stow/agents/.agents/skills/synced ]; then mv stow/agents/.agents/skills/synced ~/.agents/skills/; fi; \
		find stow/agents/.agents/skills -maxdepth 1 -type l -delete; \
	fi
	mkdir -p ~/.agents/skills
	# a skill renamed, moved or deleted here leaves its old link dangling
	find ~/.agents/skills -maxdepth 1 -xtype l -lname '*/arch-config/stow/agents/*' -delete
	for skill in "${OMARCHY_PATH:-/usr/share/omarchy}"/default/agents/skills/*/; do skill="${skill%/}"; ln -sfn "$skill" ~/.agents/skills/"${skill##*/}"; done
	# Claude Code reads only ~/.claude/skills, so that is one link to the shared
	# dir. omarchy pre-creates it as a real dir too: clear it, carrying over synced/.
	if [ -d ~/.claude/skills ] && [ ! -L ~/.claude/skills ]; then \
		if [ -d ~/.claude/skills/synced ]; then rm -rf ~/.agents/skills/synced && mv ~/.claude/skills/synced ~/.agents/skills/; fi; \
		rm -rf ~/.claude/skills; \
	fi
	mkdir -p ~/.claude
	ln -sfn ../.agents/skills ~/.claude/skills
	# NOTE: the walker + elephant + waybar packages are gone with quattro. walker
	# (launcher) and elephant (its providers) were replaced by the Quickshell menu,
	# and waybar by the Quickshell bar -- all three packages are uninstalled, so
	# their configs had nothing left to configure. Bar/idle prefs moved to
	# files/omarchy/shell.json (see `stow-files`, it is copied not stowed).
	cd stow && stow -vt ~ \
	agents								\
	alacritty 						\
	autostart							\
	bashrc 								\
	beet									\
	cargo 								\
	chrome							\
	claude								\
	electron							\
	fcitx5								\
	ghostty								\
	git									\
	gtk									\
	hypr 									\
	mimeapps 							\
	obs										\
	omarchy 							\
	opencode							\
	pipewire							\
	qbittorrent						\
	ssh									\
	starship 							\
	thunderbird						\
	uwsm 									\
	voxtype								\
	xcompose								\
	zed
	# agents.slice, the oomtest group, and the session's and crash watcher's drop-ins. Unfolded,
	# since systemd ignores a drop-in directory that is itself a symlink.
	stow --no-folding -d stow -vt ~ systemd
	systemctl --user daemon-reload || true
	# Profile directory names are device-local; link the shared startup prefs into the default.
	python3 scripts/thunderbird.py link
	# mimeapps stows our web-app launchers and the Chrome override (see
	# scripts/launch-here.sh); refresh the desktop database after linking them.
	update-desktop-database ~/.local/share/applications
	@echo "PASS stow-symlinks"

# perform cp for assets which cannot be stowed
stow-files-init:
	# Solarized Light is a community theme: the light counterpart to Everforest
	# that the dark/light toggle (Super+Shift+T) and setup-theme depend on.
	test -d ~/.config/omarchy/themes/solarized-light || \
	git clone https://github.com/dfrico/omarchy-solarized-light-theme.git ~/.config/omarchy/themes/solarized-light
	# Pin the Firewatch wallpaper for both the dark and light theme. It lives in
	# the per-theme USER backgrounds dir (~/.config/omarchy/backgrounds/<theme>/),
	# which omarchy-theme-bg-next sorts BEFORE a theme's own backgrounds -- so it
	# is auto-selected on every switch to either theme (see setup-theme).
	mkdir -p ~/.config/omarchy/backgrounds/everforest ~/.config/omarchy/backgrounds/solarized-light
	curl -fsSL -o ~/.config/omarchy/backgrounds/everforest/firewatch.png \
	https://arch-config--shared--assets.s3.us-west-2.amazonaws.com/pictures/firewatch.png
	cp ~/.config/omarchy/backgrounds/everforest/firewatch.png \
	~/.config/omarchy/backgrounds/solarized-light/firewatch.png
	@echo "INIT stow-files"
	just stow-files

# Omarchy shell (Quickshell) config: bar layout, widgets, idle/lock timings.
# Replaces the old waybar/config.jsonc + hypr/hypridle.conf pair.
# COPIED, not stowed: omarchy-shell-config writes this file with mktemp + mv,
# which replaces a symlink with a regular file. Every bar tweak goes through
# that path (`omarchy bar move ...`, the bar settings panel, enabling a plugin),
# so a stowed copy would silently detach from this repo on the first change.
stow-files:
	mkdir -p ~/.config/omarchy
	cp files/omarchy/shell.json ~/.config/omarchy/shell.json
	# chromium-flags.conf is omarchy's own copy, so append the AGC flag (see
	# stow/chrome/.config/chrome-flags.conf) the way omarchy's migrations do
	grep -qxF -- '--disable-features=WebRtcAllowInputVolumeAdjustment' ~/.config/chromium-flags.conf 2>/dev/null || \
	echo '--disable-features=WebRtcAllowInputVolumeAdjustment' >> ~/.config/chromium-flags.conf
	@echo "PASS stow-files"

# the reverse of stow-files: capture GUI-made changes back into the repo
pull-files:
	cp ~/.config/omarchy/shell.json files/omarchy/shell.json
	@echo "PASS pull-files"

# Every entry below was checked against the GitHub API on 2026-09-10 and resolves
# to itself -- no renames, no redirects. Keep it that way: `git clone` follows
# GitHub's rename redirect silently, so a stale name works right up until someone
# re-creates the old one, and then a fresh machine clones a stranger's repo. Four
# entries were wrong at that check:
#   mrchantey/notes      -> gone entirely, dropped
#   mrchantey/beet-draft -> renamed to mrchantey/personal
#   basecamp/omarchy     -> moved to omacom/omarchy
#   badlogic/pi-mono     -> moved to earendil-works/pi
# Re-verify with: gh api repos/<owner>/<name> -q .full_name
#
# Every repository building on beet is here beside it, each taking beet by path,
# `../beet`, and reading its instructions and skills in place. beet_fork holds
# crates beet itself takes by path, so cargo refuses to load beet without it.
write_repositories := "
mrchantey/beet
mrchantey/beet_fork
mrchantey/beet_adapters
mrchantey/beet_atproto
mrchantey/beet_discord
mrchantey/beet_egress
mrchantey/beet_esp
mrchantey/beet_eval
mrchantey/beet_linux
mrchantey/beet_yoto
mrchantey/beetmash
mrchantey/book-scan
mrchantey/arch-config
mrchantey/factory
mrchantey/personal
bevyengine/bevy
"
# when unlikely to edit, pulled with --depth=1
read_repositories := "
alexjg/samod
omacom/omarchy
openclaw/openclaw
earendil-works/pi
"

pull-repos:
	mkdir -p ~/me
	for repo in {{ replace(write_repositories, "\n", " ") }}; do \
		just pull-repo $repo; \
	done
	for repo in {{ replace(read_repositories, "\n", " ") }}; do \
		just pull-repo $repo --depth=1; \
	done
	mkdir -p ~/me/scratch
	touch ~/me/scratch/scratch.md
	@echo "PASS pull-repos"

# The factory repo (~/me/factory, private, cloned by pull-repos) holds the
# plan skills and the global agent instructions, and links them into
# ~/.agents, ~/.claude and ~/.codex itself. See stow/agents/README.md.
install-factory:
	just --justfile ~/me/factory/justfile install
	@echo "PASS install-factory"

# The factory's pages, one server per device: `beet serve --watch` over ~/me/factory as a
# service of this account, always on. Its entry, `~/me/factory/main.bsx`, fixes the port
# and says what it serves, and `scripts/<device>/factory.env` the address it listens on.
# It runs the `beet` in cargo's bin, the latest green night's (`install-beet-release-timer`),
# which restarts it on each new one. It holds no display, whatever the
# session imported into the user manager, so it serves alike from boot and after a login and
# beet runs it on its headless runner. Rerun after editing the recipe: it restarts the
# service only when its unit changed.
#
# serve the factory's pages on this device, always on
factory-server device:
	#!/usr/bin/env bash
	set -euo pipefail
	env="{{ justfile_directory() }}/scripts/{{ device }}/factory.env"
	[[ -f $env ]] || { echo "factory-server: $env is missing" >&2; exit 1; }
	beet=$(command -v beet) || { echo "factory-server: no beet on PATH, run systemctl --user start beet-release" >&2; exit 1; }
	unit=~/.config/systemd/user/factory-server.service
	wanted=$(printf '[Unit]\nDescription=Factory pages, beet serve over ~/me/factory\n\n[Service]\nWorkingDirectory=%%h/me/factory\nEnvironmentFile=%s\nUnsetEnvironment=DISPLAY WAYLAND_DISPLAY\nExecStart=%s serve --server=http --watch\nRestart=on-failure\nRestartSec=10\n\n[Install]\nWantedBy=default.target' "$env" "$beet")
	if [[ ! -f $unit || $(<"$unit") != "$wanted" ]]; then
		mkdir -p "$(dirname "$unit")" && echo "$wanted" >"$unit"
		systemctl --user daemon-reload
		systemctl --user restart factory-server.service
		echo "+ factory-server.service written and restarted"
	fi
	systemctl --user enable --now --quiet factory-server.service
	echo "PASS factory-server"

# pull a repository, discarding errors
pull-repo repo *args:
	mkdir -p ~/me
	cd ~/me && git clone https://github.com/{{ repo }} {{args}} || true

# The shared assets and backup buckets, declared in main.bsx and driven by the
# stock beet binary built from ~/me/beet (pull-repos clones it):
#   just assets plan | deploy | push | destroy
# cargo runs from beet's checkout so it reads beet's .cargo/config.toml
# (RUST_MIN_STACK for the deep type graph); BEET_WORKSPACE_ROOT points beet back here
# so `assets/` and the tofu work dir (target/infra/arch-config) resolve against
# this repo rather than beet's.
#
# this repo's buckets through beet: just assets plan | deploy | push | destroy
[positional-arguments]
assets *args:
	cd ~/me/beet && BEET_WORKSPACE_ROOT={{ justfile_directory() }} \
	cargo run -p beet-cli --features infra,extra -- --entry={{ justfile_directory() }}/main.bsx "$@"

# assets/ is a manifest of symlinks, one per noun, each pointing at where that noun
# lives on the machine (assets/pictures -> ~/Pictures/assets: wallpapers, headshots,
# the omarchy-logo template). It mirrors the bucket under the same prefixes, shared
# across machines and tracked in no repo (docs/assets.md).
#
# Hydrate assets/ from the bucket (remote -> local, additive). Deliberately not
# beet: init-user runs this on a fresh machine before any Rust toolchain or AWS
# credentials exist, and the bucket's public read (GetObject + ListBucket) is
# what lets an unsigned sync work. Each link target is created first, since the
# aws cli cannot write through a dangling symlink.
#
# hydrate assets/ from the bucket (remote -> local, additive, no credentials)
pull-assets:
	mkdir -p ~/Pictures/assets
	aws s3 sync s3://arch-config--shared--assets assets --region us-west-2 --no-sign-request
	@echo "PASS - pull-assets"

# beet refuses to push an empty or unhydrated link, which is what makes the
# delete below safe.
#
# the reverse: mirror assets/ up to the bucket (local -> remote, mirrors deletes)
push-assets:
	just assets push
	@echo "PASS - push-assets"

# Push what git can, ingest Claude Code sessions and mirror everything git cannot hold
# to this device's prefix of the private backup bucket (docs/backups.md).
#   just backup --dry-run   # stage and report, push and upload nothing
#   just backup --first     # the first backup on a machine with nothing to restore
#
# back up this device: git pushes, Claude Code sessions, and durable work under ~/me
backup *args:
	scripts/backup.sh {{ args }}

# Free disk space, mostly cargo intermediates (header of the disk-cleanup skill's script).
#   just disk-cleanup survey            # report what is using the disk
#   just disk-cleanup sweep --dry-run   # list what sweep would delete, per profile
#   just disk-cleanup prune --dry-run   # list what prune would clear, with sizes
#
# free disk space: cargo intermediates and refetchable caches
disk-cleanup *args:
	stow/agents/.agents/skills/disk-cleanup/disk-cleanup.sh {{ args }}

# An hourly sweep of the cargo build units nothing has used for a day, so checkout and runner
# targets stop growing until the disk fills (header of the disk-cleanup skill's
# script). Niced and idle-IO, and it skips a profile a build is holding.
#
# sweep stale cargo build units hourly
install-disk-sweep-timer:
	mkdir -p ~/.config/systemd/user
	printf '[Unit]\nDescription=Sweep stale cargo build units (disk-cleanup skill)\n\n[Service]\nType=oneshot\nNice=19\nIOSchedulingClass=idle\nExecStart={{ justfile_directory() }}/stow/agents/.agents/skills/disk-cleanup/disk-cleanup.sh sweep\n' > ~/.config/systemd/user/disk-sweep.service
	printf '[Unit]\nDescription=Sweep stale cargo build units hourly\n\n[Timer]\nOnStartupSec=15min\nOnCalendar=hourly\nRandomizedDelaySec=5min\n\n[Install]\nWantedBy=timers.target\n' > ~/.config/systemd/user/disk-sweep.timer
	systemctl --user daemon-reload
	systemctl --user enable --now disk-sweep.timer
	@echo "PASS install-disk-sweep-timer"

# Lays a device's backup over ~, filling in what is missing and never overwriting.
# On a fresh machine, after `just init` has cloned, `just restore <device> --replace`
# swaps each backed up checkout in whole, keeping the fresh clone as <path>.pre-restore.
#
# restore a device's backup into ~
restore device=`hostname` *args:
	scripts/backup.sh restore {{ device }} {{ args }}

# An hourly check that backs up once a day, whenever the machine happens to be on:
# `--if-due` makes it a no-op until 23h after the last run (3h after a failed one),
# so an off night costs nothing and the first hour of the morning catches up. Niced
# and idle-IO so a build or an upload never competes with the desktop. Opt-in, so
# `just init` leaves it out.
#
# back up daily, whenever the machine is on
install-backup-timer:
	mkdir -p ~/.config/systemd/user
	printf '[Unit]\nDescription=Back up this device (scripts/backup.sh)\n\n[Service]\nType=oneshot\nNice=19\nIOSchedulingClass=idle\nExecStart=%%h/me/arch-config/scripts/backup.sh --if-due\n' > ~/.config/systemd/user/backup.service
	printf '[Unit]\nDescription=Back up this device when a backup is due\n\n[Timer]\nOnStartupSec=10min\nOnCalendar=hourly\nRandomizedDelaySec=10min\n\n[Install]\nWantedBy=timers.target\n' > ~/.config/systemd/user/backup.timer
	systemctl --user daemon-reload
	systemctl --user enable --now backup.timer
	@echo "PASS install-backup-timer"

# stop the daily backup and remove its units, leaving manual `just backup` intact
uninstall-backup-timer:
	systemctl --user disable --now backup.timer 2>/dev/null || true
	rm -f ~/.config/systemd/user/backup.timer ~/.config/systemd/user/backup.service
	systemctl --user daemon-reload
	systemctl --user reset-failed backup.service 2>/dev/null || true
	@echo "PASS uninstall-backup-timer"

# before wiping this machine: a backup, then what no backup covers
pre-reset:
	scripts/backup.sh
	@echo "You are almost ready to reset your machine: \
	- ensure the beet and beetmash asset buckets have been pushed \
	- ensure assets/ has been pushed: just push-assets \
	- your age identity ~/.config/beet/age/keys.txt is in NO repo or bucket: confirm the USB backup restores (just setup-age-identity <backup> on another machine) before wiping \
	"

# best-effort apply these settings for windows
@windows-push:
	cp -r ./stow/zed/.config/zed/. "/mnt/c/Users/$(cmd.exe /c 'echo %USERNAME%' 2>/dev/null | tr -d '\r')/AppData/Roaming/Zed"
	@echo "PASS windows-push"


### OPTIONAL

install-ollama:
	curl -fsSL https://ollama.com/install.sh | sh
	# general use
	ollama pull qwen3.5:9b
	# abliterated
	ollama pull huihui_ai/qwen3.5-abliterated:9b
