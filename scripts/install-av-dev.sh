#!/usr/bin/env bash
# What a dev machine needs to build and test audio and video software, beet's
# `beet_av` above all, and to run its audio rig (the `audio-rig` skill in the
# beet repo, `.agents/skills/audio-rig`), which hears and sees on virtual
# devices so no test ever touches the real speakers, microphone or camera.
#
# - clang, cmake, pkgconf, pipewire, alsa-lib: building `beet_av`. cpal reaches
#   PipeWire natively through bindgen (libclang and the PipeWire headers), and
#   the Opus codec builds libopus from source with CMake.
# - v4l2loopback-dkms with the headers of every installed kernel, so DKMS builds
#   the module for each, and v4l2loopback-utils: the rig's virtual camera. The
#   module loads at boot with no devices, and its control device is opened to
#   the seat's user (files/av/), so the rig adds and removes its own camera with
#   no root on every run.
# - v4l-utils: `v4l2-ctl`, with which the rig waits for its camera's first frame.
# - speech-dispatcher: Chromium on Linux speaks through it, so without it a
#   browser's speech synthesis has no voices. The rig runs a private instance of
#   its own, espeak-ng alone over PipeWire, so the stock config's `dummy` module
#   (which plays through aplay) never reaches the real speakers.
#
# espeak-ng, ffmpeg and chromium, which the rig also uses, come from
# `just install-apps`.
#
# Idempotent: pacman takes --needed and every file is reinstalled whole. Run
# directly (`bash scripts/install-av-dev.sh`) or via `just install-av-dev`.
set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
FILES="${REPO}/files/av"

# every installed kernel's headers, by the package each module tree names
headers=()
for pkgbase in /usr/lib/modules/*/pkgbase; do
	headers+=("$(cat "${pkgbase}")-headers")
done

sudo pacman -S --noconfirm --needed \
	alsa-lib \
	clang \
	cmake \
	pipewire \
	pkgconf \
	speech-dispatcher \
	v4l-utils \
	v4l2loopback-dkms \
	v4l2loopback-utils \
	"${headers[@]}"

sudo install -Dm644 "${FILES}/v4l2loopback-modules-load.conf" /etc/modules-load.d/v4l2loopback.conf
sudo install -Dm644 "${FILES}/v4l2loopback-modprobe.conf" /etc/modprobe.d/v4l2loopback.conf
sudo install -Dm644 "${FILES}/70-v4l2loopback.rules" /etc/udev/rules.d/70-v4l2loopback.rules
sudo udevadm control --reload
# loaded now rather than at the next boot; a no-op if it already is
sudo modprobe v4l2loopback
sudo udevadm trigger --name-match=v4l2loopback

# read the access back rather than trusting the rule: the rig needs to write it
for _ in $(seq 20); do
	[ -w /dev/v4l2loopback ] && break
	sleep 0.1
done
if [ ! -w /dev/v4l2loopback ]; then
	echo "install-av-dev: /dev/v4l2loopback is not writable by $(id -un)" >&2
	exit 1
fi
echo "PASS install-av-dev"
