#!/usr/bin/env bash
# Proves `scripts/cargo-queue.sh` runs one command at a time and that a process a command leaves
# behind never keeps the lock, and that a merge's command goes next, against a lock of its own and
# stand-ins for `cargo` and the factory's `merge-lock.sh`.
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
export HOME="$root" XDG_CACHE_HOME="$root/cache" PATH="$root/bin:$PATH"
lock="$root/cache/cargo-queue/build.lock"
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

check "arguments reach cargo" test "$("$queue" test -p "a b")" = "cargo test -p a b"
check "--exec runs any command" test "$("$queue" --exec echo "a b")" = "a b"
status=0
"$queue" --exec bash -c 'exit 7' || status=$?
check "a command's exit code is kept" test "$status" = 7
status=0
"$queue" --exec 2> /dev/null || status=$?
check "--exec alone is refused" test "$status" = 2

check "a queued command queuing again runs at once" \
	test "$(timeout 10 "$queue" --exec bash -c '"$1" --exec echo nested' _ "$queue")" = nested
"$queue" --exec sleep 2 &
sleep 0.5
check "a holder that has ended gives nothing" \
	test "$(CARGO_QUEUE_HOLDER=999999999 timeout 0.5 "$queue" --exec echo ran 2> /dev/null || echo waited)" = waited
wait

"$queue" --exec leave "$root/queued.pid"
check "the process left behind is alive" kill -0 "$(cat "$root/queued.pid")"
check "it does not hold the lock" flock -n "$lock" true
# the fault this guards against, so the check above is known to catch it
flock "$lock" leave "$root/plain.pid"
check "under plain flock it would" test "$(flock -n "$lock" true || echo held)" = held
kill "$(cat "$root/plain.pid")"

"$queue" --exec sleep 2 &
sleep 0.5
check "a second command waits" test "$(flock -n "$lock" true || echo held)" = held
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
check "leaving both locks free" flock -n "$lock" flock -n "$root/cache/cargo-queue/first.lock" true
rm "$factory/merge-lock.sh"
check "a machine with no factory still queues" test "$("$queue" --exec echo ran)" = ran
exit $failed
