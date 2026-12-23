#!/usr/bin/env bash
set -euo pipefail

# One build slot per user, without sharing build artifacts between worktrees.
if (( $# == 0 )) || [[ $1 == --help || $1 == -h ]]; then
	printf '%s\n' 'Usage: cargo-queue <cargo arguments>' \
		'       cargo-queue --exec <command> [arguments]' \
		'Run one queued command at a time across worktrees, Cargo or, with --exec, any other, ie a just recipe that builds.' \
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

lock_dir="${XDG_CACHE_HOME:-$HOME/.cache}/cargo-queue"
mkdir -p -m 700 "$lock_dir"
exec 9>"$lock_dir/build.lock"
if ! flock -n 9; then
	printf '%s\n' 'cargo-queue: waiting for the current command to finish' >&2
	flock 9
fi

# The parent holds the lock. Do not let a detached child (eg sccache, or an adb server)
# inherit it, as a plain `flock <lock> <command>` does, holding the queue until it exits.
nice -n 10 "${command[@]}" 9>&-
