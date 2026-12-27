#!/usr/bin/env bash
# Free disk space without losing anything that can't be rebuilt or re-downloaded.
#
#   disk-cleanup.sh survey                             report what is using the disk
#   disk-cleanup.sh sweep [--hours N] [--dry-run] [PATH..]   delete stale cargo build units
#   disk-cleanup.sh prune [--dry-run] [PATH..]          clear cargo intermediates and user caches
#
# PATH limits sweep and prune to the cargo profiles under it, ie one checkout
# (default ~/me and each runner's cache, `/runners/*/cache`); prune then leaves
# the user caches alone.
#
# Cargo never collects its own garbage: a profile keeps every unit it ever built
# in `build/<crate>/<hash>`, one per feature set, profile and dependency variant,
# so targets grow until the disk fills. Beet's targets gain about 100G a day per
# active checkout or runner, nearly all of it variants no build uses anymore.
#
# `sweep` deletes those: every unit no build within the last N hours used,
# directly or as a dependency (how that is told: the header of sweep.py). N
# defaults to 24, or 6 once the profile's own drive is 85% full, a runner's
# drive being filled by its runners alone. A timer runs it hourly
# (`install-disk-sweep-timer` in arch-config's justfile), so it never needs a
# manual run unless the disk fills faster than that. A swept unit an agent wants
# back costs a rebuild, the sccache in $SCCACHE_DIR turning most of it into hits.
#
# `prune` is the big hammer: every intermediate of every profile, so every tree's
# next build is a full one.
#
# `target/` is not cargo's alone: beet keeps tofu work dirs (`target/infra`,
# whose state lives in S3), dev TLS certs, local stores and sometimes downloads
# there, so never `rm -rf target`. Both work only inside a cargo profile dir, ie
# any dir holding `.cargo-lock`, or `.cargo-build-lock` where cargo's build-dir
# is split from its target, as in a runner's `cache/build`, keeping the final binaries beside them so
# symlinks like ~/.cargo/bin/beet still run, and holding the profile's cargo
# locks so no build starts mid-delete. A profile whose lock a running build or
# rust-analyzer check holds is skipped.
#
# An older cargo, ie the esp toolchain's, keeps its units in `deps` and
# `.fingerprint`, often in a profile a newer one shares. `sweep` leaves those to
# `prune` and still sweeps the rest.
#
# `du` reports uncompressed sizes, the disk is zstd compressed, so real savings
# are smaller. Trust the `df` delta.
#
# Needs sudo, so printed rather than run: the pacman cache and system journal.
set -euo pipefail

here=$(dirname "$(readlink -f "$0")")
# where cargo targets are searched for, unless paths are given
roots=("$HOME/me")
for cache in /runners/*/cache; do
	if [[ -d $cache ]]; then roots+=("$cache"); fi
done
# cargo intermediates inside a profile dir, all rebuildable; older cargo keeps
# fingerprints and per-crate output in `.fingerprint` and `deps` instead
intermediates=(deps build examples incremental .fingerprint)

dry_run=false
hours=""

main() {
	local command=${1:-}
	shift || true
	parse_args "$@"
	case "$command" in
	survey) survey ;;
	sweep) sweep ;;
	prune) prune ;;
	*)
		sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'
		exit 1
		;;
	esac
}

parse_args() {
	local paths=()
	while (($#)); do
		case "$1" in
		--dry-run) dry_run=true ;;
		--hours)
			hours=${2:?--hours needs a number}
			shift
			;;
		*) paths+=("$(readlink -f "$1")") ;;
		esac
		shift
	done
	if ((${#paths[@]})); then
		roots=("${paths[@]}")
		scoped=true
	else
		scoped=false
	fi
}

survey() {
	df -h /
	echo
	echo "## Largest under ~ (uncompressed)"
	# Keep partial results from unreadable dirs and consume the full pipeline under pipefail.
	{ du -xh --max-depth=3 "$HOME" 2>/dev/null || true; } | sort -h -r | awk '$1 ~ /[GT]$/ && count++ < 40'
	echo
	echo "## Runners"
	{ du -sh /runners/*/* 2>/dev/null || true; } | sort -h -r
	echo
	echo "## Cargo profile dirs"
	find_profiles | xargs -r -d '\n' du -sh 2>/dev/null | sort -h -r
	echo
	echo "## System"
	du -sh /var/cache/pacman/pkg 2>/dev/null || echo "Pacman cache includes unreadable dirs; size may be incomplete."
	journalctl --disk-usage 2>/dev/null || echo "Journal usage unavailable without additional permissions."
}

sweep() {
	local before profile
	before=$(free_bytes)
	if [[ -n $hours ]]; then
		echo "sweep: units unused for ${hours}h"
	else
		echo "sweep: units unused for 24h, or 6h on a drive 85% full"
	fi
	while IFS= read -r profile; do
		locked "$profile" sweep_profile
	done < <(find_profiles)
	report "$before"
}

prune() {
	local before profile
	before=$(free_bytes)
	# 1. cargo intermediates
	while IFS= read -r profile; do
		locked "$profile" prune_profile
	done < <(find_profiles)
	# 2. user caches, each tool pruning only what it can refetch
	if ! $scoped; then
		run mise prune --yes
		# a long-running `uv run`, ie the tts server, holds the cache lock indefinitely
		run env UV_LOCK_TIMEOUT=5 uv cache prune
		run npm cache clean --force
		run find "$HOME/.cache/yay" -mindepth 1 -maxdepth 1 -type d -exec rm -rf {} +
	fi
	# 3. report
	report "$before"
	echo "Needs sudo, run if wanted:"
	echo "  sudo paccache -rk1 && sudo paccache -ruk0   # pacman cache: $(du -sh /var/cache/pacman/pkg 2>/dev/null | cut -f1)"
	echo "  sudo journalctl --vacuum-size=500M          # journal"
}

# every cargo profile dir under $roots, one per line; a split build-dir's
# profiles sit under `cache/build` in a runner
find_profiles() {
	{
		find "${roots[@]}" \
			\( -name .git -o -name node_modules \
			-o \( \( -path '*/target/*' -o -path '*/cache/build/*' \) \
			\( -name deps -o -name build -o -name examples -o -name incremental \) \) \) -prune \
			-o -type f \( -name .cargo-lock -o -name .cargo-build-lock \) -printf '%h\n' 2>/dev/null || true
	} | sort -u
}

# runs `$2 <profile>` while holding the profile's cargo locks, skipping a profile cargo
# holds; a dry run deletes nothing so takes no locks, never blocking a build
locked() {
	local profile=$1 func=$2 lock fd fds=() busy=false
	if $dry_run; then
		"$func" "$profile"
		return
	fi
	for lock in "$profile"/.cargo-*lock; do
		[[ -e $lock ]] || continue
		exec {fd}<"$lock"
		fds+=("$fd")
		flock -n "$fd" || {
			busy=true
			break
		}
	done
	if $busy; then
		echo "skip (cargo running): $profile"
	else
		"$func" "$profile"
	fi
	for fd in "${fds[@]}"; do exec {fd}<&-; done
}

sweep_profile() {
	local profile=$1
	local flags=()
	$dry_run && flags+=(--dry-run)
	python3 -I "$here/sweep.py" "$profile" "${hours:-$(default_hours "$profile")}" "${flags[@]}" || echo "failed: sweep $profile"
}

prune_profile() {
	local profile=$1
	if $dry_run; then
		echo "$(du -sch "${intermediates[@]/#/$profile/}" 2>/dev/null | tail -1 | cut -f1)	$profile"
	else
		echo "prune: $profile"
		(cd "$profile" && rm -rf "${intermediates[@]}" && find . -maxdepth 1 -type f \( -name 'lib*.rlib' -o -name 'lib*.rmeta' -o -name '*.d' \) -delete)
	fi
}

# 24h, or 6h once the drive holding a path is 85% full
default_hours() {
	local used
	used=$(df --output=pcent "$1" | tail -1 | tr -dc '0-9')
	if ((used >= 85)); then echo 6; else echo 24; fi
}

report() {
	local after
	after=$(free_bytes)
	echo
	if $dry_run; then
		echo "Dry run, nothing deleted, $(numfmt --to=iec "$after") free."
		return
	fi
	echo "Freed $(numfmt --to=iec -- $((after - $1))), $(numfmt --to=iec "$after") now free."
}

run() {
	if $dry_run; then echo "would run: $*"; else "$@" || echo "failed: $*"; fi
}

free_bytes() {
	df --output=avail -B1 / | tail -1
}

main "$@"
