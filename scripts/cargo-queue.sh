#!/usr/bin/env bash
set -euo pipefail

# Runs one command that builds at a time on this machine, across worktrees, the merging runner's
# next. On a machine that limits each runner's memory (`just install-runner-limits`) it also runs in
# a unit of its own, so out of memory the build dies and never the agent that started it. Artifacts
# are never shared.
if (( $# == 0 )) || [[ $1 == --help || $1 == -h ]]; then
	printf '%s\n' 'Usage: cargo-queue <cargo arguments>' \
		'       cargo-queue --exec <command> [arguments]' \
		'Run a command that builds, Cargo or, with --exec, any other, ie a just recipe.' \
		'       cargo-queue --stalled   the builds stopped for want of memory, and what frees each' \
		'One runs at a time, the merging runner first.'
	exit 0
fi

# The share of its time, a percentage, that every process of a build waits on memory once it has
# stalled: held at its runner's limit with swap full it is never killed, only slowed until it all but
# stops. One merely squeezed waits a tenth at most.
STALLED=${CARGO_QUEUE_STALLED:-30}
# how much of the last minute the unit <cgroup> spent so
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
mkdir -p -m 700 "$dir"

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

# Where the runners are limited the build runs in a scope of its own beneath its runner's slice, the
# runner's whose folder this is called in, else the slice this runs in: a session reopened after a
# restart is in the desktop app's until its plan is next continued, and a build there would be the
# app's to die for. So its memory is its own and never the agent's that started it. Out of memory,
# the kernel kills the build before that agent and the least urgent runner's first, always whole:
# each is raised above this process the further the less its slice weighs, as beet_infra's
# `EnvironmentUnit` raises an engine's.
place=()
watcher=""
slice=$(sed -n 's/^0:://p' /proc/self/cgroup)
limits=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/agents-.slice.d/runner-limits.conf
if [[ -e $limits && $slice == */user@*.service/*.slice* ]] && systemctl --user show-environment >/dev/null 2>&1; then
	manager=${slice%%.service/*}.service
	slice=${slice%.slice*}.slice
	[[ ! $PWD/ =~ ^/runners/([rc][0-9]+)/ ]] || slice=$manager/agents.slice/agents-${BASH_REMATCH[1]}.slice
	weight=$(cat "/sys/fs/cgroup$slice/cpu.weight" 2>/dev/null || echo 100)
	score=$(( $(cat /proc/self/oom_score_adj) + 100 + 50000 / (100 + weight) ))
	unit=build-$$-$RANDOM.scope
	# Kills a build stalled for minutes, a merge's too: every other on the machine waits behind it.
	# Its runner sees it fail, told why here and in the journal.
	(
		exec 8>&- 9>&-
		build=/sys/fs/cgroup$slice/$unit
		window=${CARGO_QUEUE_STALLED_FOR:-300}
		times=() waits=()
		while sleep "${CARGO_QUEUE_WATCH:-30}" && [[ -d /proc/$$ ]]; do
			# read without a fork, since this too is slowed at the runner's limit
			{ read -r _ && read -r _ _ _ _ waited; } 2>/dev/null <"$build/memory.pressure" || continue
			times+=("$SECONDS") waits+=("${waited#total=}")
			(( SECONDS - times[0] >= window )) || continue
			share=$(( (waits[-1] - waits[0]) / (10000 * (SECONDS - times[0])) ))
			times=("${times[@]:1}") waits=("${waits[@]:1}")
			(( share >= STALLED )) || continue
			printf 'cargo-queue: KILLED %s in %s, stalled: %s%% of the last %ss waiting on memory, holding %sM. Its runner is at its memory limit: free what else it holds, or build with fewer jobs, ie -j 4\n' \
				"$unit" "${slice##*/}" "$share" "$window" "$(( $(<"$build/memory.current") >> 20 ))" | tee >(logger -t cargo-queue) >&2
			systemctl --user kill --signal=SIGKILL "$unit"
			break
		done
	) &
	watcher=$!
	place=(systemd-run --user --scope --quiet --collect --slice="${slice##*/}" --unit="$unit"
		--property=OOMPolicy=kill -- choom --adjust=$(( score > 1000 ? 1000 : score )) --)
fi

# The parent holds the slot. A detached child (eg sccache, or an adb server) inherits neither lock,
# which would hold the slot until it exits.
status=0
CARGO_QUEUE_HOLDER=$$ nice -n 10 "${place[@]}" "${command[@]}" 8>&- 9>&- || status=$?
if [[ -n $watcher ]]; then
	# the watcher before its sleep, whose end it would report
	resting=$(pgrep -P "$watcher" || true)
	{ kill "$watcher"; wait "$watcher"; kill $resting; } 2>/dev/null || true
fi
exit "$status"
