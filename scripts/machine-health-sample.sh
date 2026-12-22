#!/usr/bin/env bash
# What each runner costs and how full the machine is, once a minute: a row a slice and one for the
# machine, appended to `$XDG_STATE_HOME/machine-health/<host>/<date>.tsv`, a file a day opening on its
# header, which beet_egress's machine-health source ingests and the factory's nightly review reads.
# `machine-health-sample.service` (stow/systemd) runs it beneath `agents.slice`, from boot by the
# user's linger (`just install-machine-health-sampler`).
#
# Columns: time, slice, memory current and peak (MiB), cpu usage (s, cumulative), io read and
# written (MiB, cumulative), then the some-avg60 of memory, cpu and io pressure, and for the
# `machine` row the builds waiting on cargo-queue's lock, the cpus idle over the last minute and the
# memory available (MiB). A column a row has no value for is `-`. beet_egress checks the header and
# that every row renders back to its line, so a change here is a change to its source.
set -euo pipefail
dir=${XDG_STATE_HOME:-$HOME/.local/state}/machine-health/$(hostname)
header='time\tslice\tmem_mib\tpeak_mib\tcpu_s\tread_mib\twrite_mib\tmem_some60\tcpu_some60\tio_some60\tqueued\tidle_cpus\tavail_mib\n'
user=/sys/fs/cgroup/user.slice/user-$(id -u).slice/user@$(id -u).service
mkdir -p "$dir"

# some avg60 of one pressure file
avg60() { awk '/^some/{split($3, kv, "="); print kv[2]}' "$1" 2> /dev/null || echo -; }
# cumulative rbytes and wbytes across devices, in MiB
io() { awk '{for (i = 2; i <= NF; i++) {split($i, kv, "="); if (kv[1] == "rbytes") r += kv[2]; if (kv[1] == "wbytes") w += kv[2]}} END{printf "%d\t%d", r / 1048576, w / 1048576}' "$1" 2> /dev/null || printf -- '-\t-'; }
idle_ticks() { awk '/^cpu /{print $5 + $6}' /proc/stat; }
# builds waiting on cargo-queue's lock: each `flock 9` cargo-queue blocks in, and each
# `flock <lock> <command>` a justfile takes the lock with that has not yet started its command
queued() {
	local count pid
	count=$(pgrep -f -c '^flock 9$' || true)
	for pid in $(pgrep -f '^flock \S*cargo-queue/build\.lock ' || true); do
		pgrep -P "$pid" > /dev/null || count=$((count + 1))
	done
	echo "$count"
}

last_idle=$(idle_ticks)
while sleep 60; do
	now=$(date -Iseconds)
	out=$dir/$(date +%F).tsv
	[[ -s $out ]] || printf "$header" > "$out"
	for cgroup in "$user/agents.slice" "$user"/agents.slice/agents-*.slice "$user/app.slice" "$user/session.slice"; do
		[[ -d $cgroup ]] || continue
		printf '%s\t%s\t%d\t%d\t%d\t%s\t%s\t%s\t%s\t-\t-\t-\n' "$now" "$(basename "$cgroup")" \
			$(($(cat "$cgroup/memory.current") >> 20)) $(($(cat "$cgroup/memory.peak") >> 20)) \
			$(($(awk '/^usage_usec/{print $2}' "$cgroup/cpu.stat") / 1000000)) "$(io "$cgroup/io.stat")" \
			"$(avg60 "$cgroup/memory.pressure")" "$(avg60 "$cgroup/cpu.pressure")" "$(avg60 "$cgroup/io.pressure")" >> "$out"
	done
	idle=$(idle_ticks)
	queued=$(queued)
	printf '%s\tmachine\t-\t-\t-\t-\t-\t%s\t%s\t%s\t%s\t%s\t%d\n' "$now" \
		"$(avg60 /proc/pressure/memory)" "$(avg60 /proc/pressure/cpu)" "$(avg60 /proc/pressure/io)" "$queued" \
		"$(awk -v d=$((idle - last_idle)) 'BEGIN{printf "%.1f", d / 100 / 60}')" \
		$(($(awk '/^MemAvailable/{print $2}' /proc/meminfo) >> 10)) >> "$out"
	last_idle=$idle
done
