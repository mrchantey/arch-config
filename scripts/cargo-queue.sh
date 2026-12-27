#!/usr/bin/env bash
set -euo pipefail

# One build slot per user, without sharing build artifacts between worktrees.
if (( $# == 0 )) || [[ $1 == --help || $1 == -h ]]; then
	printf '%s\n' 'Usage: cargo-queue <cargo arguments>' \
		'       cargo-queue --exec <command> [arguments]' \
		'Run one queued command at a time across worktrees, Cargo or, with --exec, any other, ie a just recipe that builds.' \
		'The build of the runner merging goes next, ahead of every other waiting.' \
		'The lock lasts for the whole command. For a long-lived program, queue cargo build, then run its binary separately.'
	exit 0
fi

command=(cargo "$@")
if [[ $1 == --exec ]]; then
	command=("${@:2}")
	if (( ! ${#command[@]} )); then
		printf '%s\n' 'cargo-queue: --exec needs a command' >&2
		exit 2
	fi
fi

# A queued command queuing again, as a recipe's own steps do, runs in the slot it already has.
holder=${CARGO_QUEUE_HOLDER:-}
if [[ $holder =~ ^[0-9]+$ ]] && tr '\0' ' ' 2>/dev/null <"/proc/$holder/cmdline" | grep -q cargo-queue; then
	exec "${command[@]}"
fi

lock_dir="${XDG_CACHE_HOME:-$HOME/.cache}/cargo-queue"
mkdir -p -m 700 "$lock_dir"
# `build.lock` is the slot. `first.lock` is held shared by a merge's command while it waits for
# the slot, so any other that gets the slot meanwhile hands it back.
exec 8>"$lock_dir/first.lock" 9>"$lock_dir/build.lock"

said=""
waiting() {
	[[ -n $said ]] || printf 'cargo-queue: waiting for %s\n' "$1" >&2
	said=1
}
take_slot() {
	flock -n 9 || { waiting 'the current command to finish'; flock 9; }
}

# Every other merge on the machine waits on the one holding the factory's merge lock.
if "$HOME/me/factory/.agents/scripts/merge-lock.sh" check >/dev/null 2>&1; then
	flock -s 8
	take_slot
else
	take_slot
	until flock -n 8; do
		flock -u 9
		waiting "the merge's build"
		# held by the merge's command until it has the slot
		flock 8
		flock -u 8
		take_slot
	done
fi
flock -u 8

# The parent holds the lock. Do not let a detached child (eg sccache, or an adb server)
# inherit it, as a plain `flock <lock> <command>` does, holding the queue until it exits.
CARGO_QUEUE_HOLDER=$$ nice -n 10 "${command[@]}" 8>&- 9>&-
