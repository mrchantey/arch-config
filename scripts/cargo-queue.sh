#!/usr/bin/env bash
set -euo pipefail

# One build slot per user, without sharing build artifacts between worktrees.
if (( $# == 0 )) || [[ $1 == --help || $1 == -h ]]; then
	printf '%s\n' 'Usage: cargo-queue <cargo arguments>' \
		'Run one queued Cargo command at a time across worktrees.' \
		'The lock lasts for the whole command. For a long-lived program, queue cargo build, then run its binary separately.'
	exit 0
fi

lock_dir="${XDG_CACHE_HOME:-$HOME/.cache}/cargo-queue"
mkdir -p -m 700 "$lock_dir"
exec 9>"$lock_dir/build.lock"
if ! flock -n 9; then
	printf '%s\n' 'cargo-queue: waiting for the current Cargo command to finish' >&2
	flock 9
fi

# The parent holds the lock. Do not let a detached child (eg sccache) inherit it.
nice -n 10 cargo "$@" 9>&-
