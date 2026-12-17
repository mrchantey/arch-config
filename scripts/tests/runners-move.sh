#!/usr/bin/env bash
# Proves a runner survives a move between drives: a build in it, the runner sent to another
# drive by `scripts/runners.sh` and mounted back at its path, the same build fresh, then
# the move undone and the build fresh again.
#
#   runners-move.sh <device> <runner> <drive>   ie rainbow-cat r2 ssd
#
# Run as the operator; the moves ask for sudo. The probe crate is removed after.
set -euo pipefail

[[ $# -eq 3 ]] || { sed -n '6p' "$0" | sed 's/^# *//' >&2; exit 2; }
device=$1 runner=$2 drive=$3
repo=$(cd "$(dirname "$0")/../.." && pwd)
conf=$repo/scripts/$device/runners.conf
dir=/runners/$runner
probe=$dir/repos/runners-move-probe
cache=$dir/cache/runners-move-probe

home_drive=$(awk -v r="$runner" '$1 == "runner" && $2 == r { print $3 }' "$conf")
[[ $home_drive ]] || { echo "$runner is not in $conf" >&2; exit 1; }
[[ $home_drive != "$drive" ]] || { echo "$runner is already on $drive" >&2; exit 1; }
[[ -w $dir ]] || { echo "$dir is not mounted and writable, run: just runners $device" >&2; exit 1; }
[[ ! -e $probe ]] || { echo "$probe exists from an earlier run, remove it" >&2; exit 1; }

moved=$(mktemp)
# the runner's own folders the probe makes as parents, removed after only if it made them
made=()
for parent in "$dir/repos" "$dir/cache"; do
	[[ -e $parent ]] || made+=("$parent")
done
# removes the probe, and after a failure puts the runner back where the mapping as written does
finish() {
	local status=$?
	rm -f "$moved"
	rm -rf "$probe" "$cache"
	if ((${#made[@]})); then rmdir --ignore-fail-on-non-empty "${made[@]}"; fi
	if ((status)) && [[ $(mounted_drive) != "$home_drive" ]]; then
		bash "$repo/scripts/runners.sh" apply "$device"
	fi
}
trap finish EXIT

# prints the drive a runner is mounted from, as the mapping names it
mounted_drive() {
	local source
	source=$(findmnt -no SOURCE "$dir")
	case $source in
		/dev/mapper/root*) echo root ;;
		/dev/mapper/runners-*) source=${source#/dev/mapper/runners-}; echo "${source%%[*}" ;;
		*) echo "unknown: $source" ;;
	esac
}

# a build of the probe, failing if cargo compiled anything when `fresh` is asked for
build() {
	local out
	out=$(cd "$probe" && cargo build -v 2>&1)
	if [[ ${1:-} == fresh ]]; then
		if grep -q Compiling <<< "$out"; then
			echo "FAIL: rebuilt after the move:" >&2
			grep Compiling <<< "$out" >&2
			exit 1
		fi
		grep -q Fresh <<< "$out" || { echo "FAIL: no fresh units:" >&2; echo "$out" >&2; exit 1; }
	fi
}

# the expected drive, or fail
expect_on() {
	local on
	on=$(mounted_drive)
	[[ $on == "$1" ]] || { echo "FAIL: $dir is on $on, expected $1" >&2; exit 1; }
	echo "ok: $dir on drive $1"
}

# 1. a workspace of two crates, building into the runner's cache as runner-provision lays it out
mkdir -p "$probe/.cargo"
(cd "$probe" && cargo new --quiet --vcs none --lib dep && cargo new --quiet --vcs none app)
printf '[workspace]\nmembers = ["app", "dep"]\nresolver = "3"\n' > "$probe/Cargo.toml"
printf 'dep = { path = "../dep" }\n' >> "$probe/app/Cargo.toml"
printf '[build]\nbuild-dir = "%s/build"\ntarget-dir = "%s/target"\n' "$cache" "$cache" > "$probe/.cargo/config.toml"
expect_on "$home_drive"
build
build fresh

# 2. sent to the other drive, mounted back at its path
sed "s/^runner $runner .*/runner $runner $drive/" "$conf" > "$moved"
bash "$repo/scripts/runners.sh" apply "$moved"
expect_on "$drive"
build fresh
echo "ok: fresh on drive $drive"

# 3. and back, as the mapping is written
bash "$repo/scripts/runners.sh" apply "$device"
expect_on "$home_drive"
build fresh
echo "ok: fresh on drive $home_drive"
echo "PASS runners-move $runner $home_drive -> $drive -> $home_drive"
