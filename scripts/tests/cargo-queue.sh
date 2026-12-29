#!/usr/bin/env bash
# Proves `scripts/cargo-queue.sh` runs one command at a time, a merge's first, in a unit of its own on
# a machine that limits its runners' memory and killed once stalled there, and that a process a command leaves behind never holds
# the slot, against stand-ins for `cargo` and the factory's `merge-lock.sh`.
#
#   cargo-queue.sh   prints a line a check
set -euo pipefail
queue=$(cd "$(dirname "$0")/.." && pwd)/cargo-queue.sh
root=$(mktemp -d)
trap 'kill $(cat "$root"/*.pid 2> /dev/null) 2> /dev/null || true; rm -rf "$root"' EXIT
failed=0
check() {
	local what=$1
	shift
	if "$@" > /dev/null 2>&1; then echo "ok   $what"; else echo "FAIL $what"; failed=1; fi
}

factory="$root/me/factory/.agents/scripts"
mkdir -p "$root/bin" "$factory"
export HOME="$root" XDG_CONFIG_HOME="$root/config" XDG_CACHE_HOME="$root/cache" PATH="$root/bin:$PATH"
dir="$root/cache/cargo-queue"
printf '#!/usr/bin/env bash\necho "cargo $*"\n' > "$root/bin/cargo"
# leaves a process behind, as an adb client leaves its server
cat > "$root/bin/leave" << 'STUB'
#!/usr/bin/env bash
setsid sleep 60 < /dev/null > /dev/null 2>&1 &
echo $! > "$1"
STUB
# `check` succeeds for the runner merging, here whoever sets MERGING
printf '#!/usr/bin/env bash\n[[ $1 == check && -n ${MERGING:-} ]]\n' > "$factory/merge-lock.sh"
chmod +x "$root/bin/"* "$factory/merge-lock.sh"

# A machine that has not opted in: one slot.
slot="$dir/build.lock"
check "with no runner limits, arguments reach cargo" test "$("$queue" test -p "a b")" = "cargo test -p a b"
status=0
"$queue" --exec bash -c 'exit 7' || status=$?
check "an exit code is kept" test "$status" = 7
check "a queued command queuing again runs at once" \
	test "$(timeout 10 "$queue" --exec bash -c '"$1" --exec echo nested' _ "$queue")" = nested
"$queue" --exec sleep 2 &
sleep 0.5
check "a holder that has ended gives nothing" \
	test "$(CARGO_QUEUE_HOLDER=999999999 timeout 0.5 "$queue" --exec echo ran 2> /dev/null || echo waited)" = waited
wait
"$queue" --exec leave "$root/slot.pid"
check "a process left behind does not hold the slot" flock -n "$slot" true
"$queue" --exec sleep 2 &
sleep 0.5
check "a second command waits" test "$(flock -n "$slot" true || echo held)" = held
check "and runs once the first ends" test "$("$queue" --exec echo ran 2> "$root/waited")" = ran
check "saying it waited" grep -q waiting "$root/waited"

# each names itself in `order` as it gets the slot, queued in the order below
queued() { "$queue" --exec bash -c 'echo "$1" >> "$2"; sleep 0.2' _ "$1" "$root/order" 2> /dev/null & }
"$queue" --exec sleep 2 &
sleep 0.3
queued other-1
sleep 0.3
queued other-2
sleep 0.3
MERGING=1 queued merge-1
sleep 0.3
MERGING=1 queued merge-2
wait
check "a merge's commands go next" test "$(head -n 2 "$root/order" | sort | xargs)" = "merge-1 merge-2"
check "and every other still runs" test "$(tail -n +3 "$root/order" | sort | xargs)" = "other-1 other-2"
check "leaving both locks free" flock -n "$slot" flock -n "$dir/first.lock" true
mv "$factory/merge-lock.sh" "$factory/away"
check "a machine with no factory still queues" test "$("$queue" --exec echo ran)" = ran
mv "$factory/away" "$factory/merge-lock.sh"

# One that has: the same slot, the build in a unit of its own.
mkdir -p "$XDG_CONFIG_HOME/systemd/user/agents-.slice.d"
touch "$XDG_CONFIG_HOME/systemd/user/agents-.slice.d/runner-limits.conf"
check "with them, arguments reach cargo" test "$("$queue" test -p "a b")" = "cargo test -p a b"
status=0
"$queue" --exec bash -c 'exit 7' || status=$?
check "a command's exit code is kept" test "$status" = 7
status=0
"$queue" --exec 2> /dev/null || status=$?
check "--exec alone is refused" test "$status" = 2
"$queue" --exec sleep 2 &
sleep 0.5
check "one still runs at a time" test "$(flock -n "$slot" true || echo held)" = held
wait
check "a command queuing again runs in the slot it has" \
	test "$(timeout 10 "$queue" --exec bash -c '"$1" --exec echo nested' _ "$queue")" = nested
"$queue" --exec leave "$root/limited.pid"
check "a process left behind holds nothing" flock -n "$slot" true
if [[ $(cat /proc/self/cgroup) == */user@*.slice* ]]; then
	check "a build runs in a unit of its own" grep -q '/build-[0-9-]*\.scope$' <<< "$("$queue" --exec cat /proc/self/cgroup)"
	check "one queued within it stays there" test "$("$queue" --exec bash -c 'cat /proc/self/cgroup; "$1" --exec cat /proc/self/cgroup' _ "$queue" | sort -u | wc -l)" = "$(sort -u /proc/self/cgroup | wc -l)"
	runner=$(find /runners -mindepth 1 -maxdepth 1 -name 'r[0-9]*' 2> /dev/null | head -n 1)
	[[ -z $runner ]] || check "beneath the runner's slice whose folder it is" \
		grep -q "/agents.slice/agents-${runner##*/}.slice/build-" <<< "$(cd "$runner" && "$queue" --exec cat /proc/self/cgroup)"
	check "killed before what started it" test "$("$queue" --exec cat /proc/self/oom_score_adj)" -gt "$(cat /proc/self/oom_score_adj)"
	"$queue" --exec bash -c 'kill -KILL $$' 2> /dev/null || true
	check "a killed build frees the slot" flock -n "$slot" true

	# a runner at its limit with no swap, this shell's queue in it as an agent's is
	tight=oomtest-queue$$.slice
	# from no runner's folder, whose slice the build would go to
	within() (cd / && CARGO_QUEUE_WATCH=1 CARGO_QUEUE_STALLED_FOR=8 systemd-run --user --quiet --scope --slice="$tight" "$queue" --exec "$@")
	systemctl --user set-property --runtime "$tight" MemoryHigh=64M MemorySwapMax=0
	within bash -c 'head -c 300M /dev/zero | tail' > /dev/null 2> "$root/stalled" & stalled=$!
	sleep 3
	check "a build at its runner's limit is not killed at once" kill -0 "$stalled"
	check "the next one runs once it is killed" test "$(timeout 60 "$queue" --exec echo next)" = next
	status=0
	wait "$stalled" || status=$?
	check "it fails" test "$status" != 0
	check "saying why" grep -q 'KILLED build-.* waiting on memory' "$root/stalled"
	check "in the journal too" grep -q "KILLED build-.* in $tight" <<< "$(journalctl --user -t cargo-queue --since -2min --no-pager; journalctl -t cargo-queue --since -2min --no-pager)"
	check "one that fits is left alone, however long" within sleep 12
	systemctl --user stop "$tight"
	systemctl --user revert "$tight" 2> /dev/null
fi
exit $failed
