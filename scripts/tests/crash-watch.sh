#!/usr/bin/env bash
# Which journal events reach omarchy-crash-watch (header of `scripts/crash-watch/journalctl`).
# A stand-in journalctl prints the events, so no journal is read and nothing crashes.
#
# Usage: scripts/tests/crash-watch.sh
set -euo pipefail

filter="$(dirname "$(realpath "$0")")/../crash-watch/journalctl"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT

cat >"$root/events" <<'EVENTS'
{"ID":"keep-app","COREDUMP_EXE":"/usr/lib/chromium/chromium","COREDUMP_CGROUP":"/user.slice/app.slice/app.scope","COREDUMP_CWD":"/home/pete"}
{"ID":"keep-oom","USER_UNIT":"app-Hyprland-chromium-1a2b3c4d.scope"}
{"ID":"drop-oomtest","USER_UNIT":"oomtest-1.scope"}
{"ID":"drop-runner-binary","COREDUMP_EXE":"/runners/r4/cache/build/debug/build/a/out/a-1"}
{"ID":"drop-target","COREDUMP_EXE":"/home/pete/me/beet/target/debug/beet"}
{"ID":"drop-cargo-bin","COREDUMP_EXE":"/home/pete/me/arch-config/stow/cargo/.cargo/bin/beet"}
{"ID":"drop-agent","COREDUMP_EXE":"/usr/bin/node","COREDUMP_CGROUP":"/user.slice/agents.slice/agents-r9.slice/a.scope"}
{"ID":"drop-runner-cwd","COREDUMP_EXE":"/usr/lib/chromium/chromium","COREDUMP_CWD":"/runners/r5/repos/beet"}
EVENTS
printf '#!/bin/sh\ncat "%s/events"\n' "$root" >"$root/journalctl"
chmod +x "$root/journalctl"

kept=$(CRASH_WATCH_JOURNALCTL="$root/journalctl" "$filter" | jq -r .ID | paste -sd' ')
[[ $kept == "keep-app keep-oom" ]] || {
	echo "FAIL crash-watch: kept '$kept'" >&2
	exit 1
}
echo "PASS crash-watch"
