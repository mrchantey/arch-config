#!/usr/bin/env bash
# Proves `scripts/cargo-queue.sh` runs one command at a time, a merge's first, on a machine that does
# not limit its runners' memory, and beside each other on one pool of tokens on one that does, that a
# build killed outright never leaves the pool short, and that a process a command leaves behind
# never counts as a build, against a pool of its own and stand-ins for
# `cargo` and the factory's `merge-lock.sh`.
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
export HOME="$root" XDG_CONFIG_HOME="$root/config" XDG_CACHE_HOME="$root/cache" PATH="$root/bin:$PATH" CARGO_QUEUE_CORES=4
dir="$root/cache/cargo-queue"
printf '#!/usr/bin/env bash\necho "cargo $*"\n' > "$root/bin/cargo"
# leaves a process behind, as an adb client leaves its server
cat > "$root/bin/leave" << 'STUB'
#!/usr/bin/env bash
setsid sleep 60 < /dev/null > /dev/null 2>&1 &
echo $! > "$1"
STUB
# a build: draws <n> tokens, says so with the pool it drew on, waits for <go>, returns them
cat > "$root/bin/build" << 'STUB'
#!/usr/bin/env bash
pool=${MAKEFLAGS##*fifo:}
exec 5<> "$pool"
read -r -N "$2" -t 5 -u 5 tokens
echo "$pool ${#tokens}" > "$1.drew"
until [[ -e $1.go ]]; do sleep 0.05; done
printf '%s' "$tokens" >&5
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
check "no pool is made" test -z "$(find "$dir" -name 'pool.*')"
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

# One that has: a pool.
mkdir -p "$XDG_CONFIG_HOME/systemd/user/agents-.slice.d"
touch "$XDG_CONFIG_HOME/systemd/user/agents-.slice.d/runner-limits.conf"

# starts build <name> drawing <n> tokens, answering once it has
start() {
	"$queue" --exec build "$root/$1" "$2" &
	for _ in $(seq 100); do [[ ! -s $root/$1.drew ]] || return 0; sleep 0.05; done
}
drew() { cut -d' ' -f2 "$root/$1.drew"; }
pool() { cut -d' ' -f1 "$root/$1.drew"; }
# lets build <name> finish
finish() { touch "$root/$1.go"; wait "$2" || true; }

check "arguments reach cargo" test "$("$queue" test -p "a b")" = "cargo test -p a b"
check "--exec runs any command" test "$("$queue" --exec echo "a b")" = "a b"
status=0
"$queue" --exec bash -c 'exit 7' || status=$?
check "a command's exit code is kept" test "$status" = 7
status=0
"$queue" --exec 2> /dev/null || status=$?
check "--exec alone is refused" test "$status" = 2
# as a recipe does whose own steps queue
check "a queued command may queue again" test "$(timeout 10 "$queue" --exec "$queue" --exec echo ran)" = ran
if [[ $(cat /proc/self/cgroup) == */user@*.slice* ]]; then
	check "a build runs in a unit of its own" grep -q '/build-[0-9-]*\.scope$' <<< "$("$queue" --exec cat /proc/self/cgroup)"
	runner=$(find /runners -mindepth 1 -maxdepth 1 -name 'r[0-9]*' 2> /dev/null | head -n 1)
	[[ -z $runner ]] || check "beneath the runner's slice whose folder it is" \
		grep -q "/agents.slice/agents-${runner##*/}.slice/build-" <<< "$(cd "$runner" && "$queue" --exec cat /proc/self/cgroup)"
	check "killed before what started it" test "$("$queue" --exec cat /proc/self/oom_score_adj)" -gt "$(cat /proc/self/oom_score_adj)"
fi
check "a build that ends well leaves nothing" test -z "$(ls "$dir/builds")"

"$queue" --exec leave "$root/queued.pid"
check "the process left behind is alive" kill -0 "$(cat "$root/queued.pid")"
check "it does not count as a build" test -z "$(ls "$dir/builds")"

start one 2; one=$!
start two 1; two=$!
check "two builds overlap on one pool" test "$(pool one)" = "$(pool two)"
check "which holds a token a core, less each build's own" test "$(drew one) $(drew two)" = "2 1"
start three 1; three=$!
check "and nothing beyond it" test "$(drew three)" = 0
finish three $three

# the whole build killed, its queue and its command, as an out of memory kill does
pkill -KILL -P $one || true
kill -KILL $one
wait $one 2> /dev/null || true
start four 3; four=$!
check "a killed build's tokens are whole for the next" test "$(drew four)" = 3
check "on a pool of its own" test "$(pool four)" != "$(pool two)"
check "the older build keeps the pool it has" test -p "$(pool two)"
finish two $two
finish four $four

# the command alone killed, its queue left to end
"$queue" --exec bash -c 'kill -KILL $$' 2> /dev/null || true
start five 3; five=$!
check "a killed command's are too" test "$(drew five)" = 3
finish five $five
start six 3; six=$!
check "an idle machine refills" test "$(drew six)" = 3
check "and keeps one pool" test "$(find "$dir" -name 'pool.*' -type p | wc -l)" = 1
finish six $six
exit $failed
