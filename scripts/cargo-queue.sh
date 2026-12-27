#!/usr/bin/env bash
set -euo pipefail

# On a machine that limits each runner's memory (`just install-runner-limits`), builds overlap across
# worktrees within its cores: every command shares one jobserver, a token a core but one, which cargo
# and make join when they inherit it. On any other, one command runs at a time, since nothing would
# hold the memory several take. Artifacts are never shared.
if (( $# == 0 )) || [[ $1 == --help || $1 == -h ]]; then
	printf '%s\n' 'Usage: cargo-queue <cargo arguments>' \
		'       cargo-queue --exec <command> [arguments]' \
		'Run a command that builds, Cargo or, with --exec, any other, ie a just recipe.' \
		'       cargo-queue --stalled   the builds stopped for want of memory, and what frees each' \
		"Where the machine limits each runner's memory, all of them share its cores (CARGO_QUEUE_CORES overrides" \
		'how many) and nothing waits its turn. Elsewhere one runs at a time, the merging runner first.'
	exit 0
fi

# How much of the last minute every process of a build's unit <cgroup> spent waiting on memory, a
# percentage: a build held at its runner's limit with no swap left is never killed, only slowed until
# it stops. One that is merely squeezed waits a little.
STALLED=${CARGO_QUEUE_STALLED:-50}
stall() { awk '/^full/ {split($3, kv, "="); printf "%d", kv[2]}' "$1/memory.pressure" 2>/dev/null || true; }
# names a stalled build's unit <cgroup> and the one command that frees it
say_stalled() {
	local unit=${1##*/} runner
	runner=$(basename "$(dirname "$1")" .slice)
	printf 'cargo-queue: STALLED %s in %s, %s%% of the last minute waiting on memory, holding %sM. To stop it: systemctl --user kill --signal=SIGKILL %s\n' \
		"$unit" "$runner" "$2" "$(( $(cat "$1/memory.current" 2>/dev/null || echo 0) >> 20 ))" "$unit"
}
if [[ $1 == --stalled ]]; then
	manager=/sys/fs/cgroup$(systemctl --user show -P ControlGroup)
	while IFS= read -r build; do
		share=$(stall "$build")
		(( ${share:-0} < STALLED )) || say_stalled "$build" "$share"
	done < <(find "$manager" -type d \( -name '*build-*.scope' -o -name 'beet-env-*.scope' \) 2>/dev/null)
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

dir="${XDG_CACHE_HOME:-$HOME/.cache}/cargo-queue"
mkdir -p -m 700 "$dir" "$dir/builds"

if [[ ! -e ${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/agents-.slice.d/runner-limits.conf ]]; then
	# A queued command queuing again, as a recipe's own steps do, runs in the slot it already has.
	holder=${CARGO_QUEUE_HOLDER:-}
	if [[ $holder =~ ^[0-9]+$ ]] && tr '\0' ' ' 2>/dev/null <"/proc/$holder/cmdline" | grep -q cargo-queue; then
		exec "${command[@]}"
	fi
	# `build.lock` is the slot. `first.lock` is held shared by a merge's command while it waits for
	# the slot, so any other that gets the slot meanwhile hands it back.
	exec 8>"$dir/first.lock" 9>"$dir/build.lock"
	said=""
	waiting() {
		[[ -n $said ]] || printf 'cargo-queue: waiting for %s\n' "$1" >&2
		said=1
	}
	take_slot() { flock -n 9 || { waiting 'the current command to finish'; flock 9; }; }
	# every other merge on the machine waits on the one holding the factory's merge lock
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
	# The parent holds the slot. A detached child (eg sccache, or an adb server) inherits neither
	# lock, which would hold the slot until it exits.
	status=0
	CARGO_QUEUE_HOLDER=$$ nice -n 10 "${command[@]}" 8>&- 9>&- || status=$?
	exit "$status"
fi

# one is left to the desktop, as cargo's own cap leaves (stow/cargo)
cores=${CARGO_QUEUE_CORES:-$(( $(nproc) - 1 ))}

# `pool.lock` orders the starts. Each build then holds a lock on a file of its own in `builds`,
# naming the pool it draws on, and removes the file as it ends well.
exec 8>"$dir/pool.lock"
flock 8

# A build killed outright never gives back the tokens it held, and a fifo cannot say how many. So
# a file whose lock is free, its build dead, spoils the pool: this build starts a full one, and the
# builds still on the old one finish there. The cores are oversubscribed until they do, never short.
pool=$(cat "$dir/current" 2>/dev/null || true)
fresh=""
[[ -p $pool ]] || fresh=1
live=()
for build in "$dir"/builds/*; do
	[[ -e $build ]] || continue
	if flock -n "$build" true; then
		rm -f "$build"
		fresh=1
	else
		live+=("$(cat "$build")")
	fi
done
# a fifo no build holds open has lost its tokens
(( ${#live[@]} )) || fresh=1

if [[ -n $fresh ]]; then
	pool=$dir/pool.$$.$RANDOM
	mkfifo -m 600 "$pool"
	exec 7<>"$pool"
	# each build runs one job beside the tokens it draws
	(( cores < 2 )) || printf '+%.0s' $(seq $((cores - 1))) >&7
	printf '%s' "$pool" >"$dir/current"
	for old in "$dir"/pool.*; do
		[[ -p $old && $old != "$pool" ]] || continue
		printf '%s\n' "${live[@]}" | grep -qxF "$old" || rm -f "$old"
	done
else
	exec 7<>"$pool"
fi

build=$dir/builds/$$
exec 9>"$build"
flock 9
printf '%s' "$pool" >&9
flock -u 8

# The build runs in a scope of its own beneath its runner's slice, the runner's whose folder this is
# called in, else the slice this runs in: a session reopened after a restart is in the desktop app's
# until its plan is next continued, and a build there would be the app's to die for. So its memory is
# its own and never the agent's that started it. Out of memory, the kernel kills the build before
# that agent and the least urgent runner's first, always whole: each is raised above this process the
# further the less its slice weighs, as beet_infra's `EnvironmentUnit` raises an engine's.
place=()
watcher=""
slice=$(sed -n 's/^0:://p' /proc/self/cgroup)
if [[ $slice == */user@*.service/*.slice* ]] && systemctl --user show-environment >/dev/null 2>&1; then
	manager=${slice%%.service/*}.service
	slice=${slice%.slice*}.slice
	[[ ! $PWD/ =~ ^/runners/([rc][0-9]+)/ ]] || slice=$manager/agents.slice/agents-${BASH_REMATCH[1]}.slice
	weight=$(cat "/sys/fs/cgroup$slice/cpu.weight" 2>/dev/null || echo 100)
	score=$(( $(cat /proc/self/oom_score_adj) + 100 + 50000 / (100 + weight) ))
	unit=build-$$-$RANDOM.scope
	# Says once, here and in the journal, when the build stalls, and again if it recovers and stalls.
	# Stopping it is its runner's to choose.
	(
		exec 7>&- 8>&- 9>&-
		said=""
		while sleep "${CARGO_QUEUE_WATCH:-30}" && [[ -d /proc/$$ ]]; do
			share=$(stall "/sys/fs/cgroup$slice/$unit")
			if (( ${share:-0} < STALLED )); then
				said=""
			elif [[ -z $said ]]; then
				said=1
				say_stalled "/sys/fs/cgroup$slice/$unit" "$share" | tee >(logger -t cargo-queue) >&2
			fi
		done
	) &
	watcher=$!
	place=(systemd-run --user --scope --quiet --collect --slice="${slice##*/}" --unit="$unit"
		--property=OOMPolicy=kill -- choom --adjust=$(( score > 1000 ? 1000 : score )) --)
fi

# The parent holds the pool open and its own file locked. A detached child (eg sccache, or an adb
# server) inherits neither, which would count this build as running until it exits.
status=0
MAKEFLAGS="-j --jobserver-auth=fifo:$pool" nice -n 10 "${place[@]}" "${command[@]}" 7>&- 8>&- 9>&- || status=$?
if [[ -n $watcher ]]; then
	# the watcher before its sleep, whose end it would report
	resting=$(pgrep -P "$watcher" || true)
	{ kill "$watcher"; wait "$watcher"; kill $resting; } 2>/dev/null || true
fi
# killed by a signal: the file is left for the next build to find its tokens lost
(( status > 128 )) || rm -f "$build"
exit "$status"
