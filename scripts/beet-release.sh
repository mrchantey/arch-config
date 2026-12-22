#!/usr/bin/env bash
# Installs the beet this machine runs from the latest green night (the factory's design item 28,
# the nightly-test skill): the newest `nightly-<date>` tag whose binary the night released, a
# download copied into cargo's bin in place of `just install-cli`'s link into a checkout's target,
# which changes whenever that checkout builds. The factory's server is restarted on it.
# `beet-release.timer` (stow/systemd) runs it hourly and at boot, `just install-beet-release-timer`
# installs it.
#
#   beet-release.sh           install the newest released binary if it is not the one installed
#   beet-release.sh --build   build the newest tag here instead, what the notification's button runs
#
# The download is cheap, so a machine off overnight catches up when it boots, and it never
# compiles unasked (docs/timers.md). A tag still without a binary a day after its night, its
# release having failed, is put to the operator once as a notification whose button builds it
# here: beet and beet_fork cloned side by side, each at the tag, built as `install-cli` builds
# under `cargo-queue`. BEET_RELEASE_ORIGIN names where the repositories clone from and
# BEET_RELEASE_ASSETS where a tag's binary downloads from, `<assets>/<tag>/<asset>`, by default the
# operator's GitHub and beet's releases.
set -euo pipefail
origin=${BEET_RELEASE_ORIGIN:-https://github.com/mrchantey}
assets=${BEET_RELEASE_ASSETS:-$origin/beet/releases/download}
# the name the factory's `nightly.py release` uploads under
asset="beet-$(uname -m)-unknown-linux-gnu.zst"
root=${XDG_DATA_HOME:-$HOME/.local/share}/beet-release
state=${XDG_STATE_HOME:-$HOME/.local/state}/beet-release
bin=${CARGO_HOME:-$HOME/.cargo}/bin/beet
repos=(beet beet_fork)
mkdir -p "$root" "$state" "$(dirname "$bin")"
exec 9>"$state/lock"
flock -n 9 || { echo "beet-release: already running" >&2; exit 0; }

# moves the new binary into place, records its tag and restarts the server on it
install_bin() {
	local tag=$1 file=$2
	chmod 755 "$file"
	mv -f "$file" "$bin"
	echo "$tag" > "$state/installed"
	echo "beet-release: installed $tag at $bin"
	systemctl --user try-restart factory-server.service
}

# the tag's sources in clones of their own, built and installed
build() {
	local tag=$1
	for repo in "${repos[@]}"; do
		[[ -d $root/$repo/.git ]] || git clone --quiet "$origin/$repo" "$root/$repo"
		git -C "$root/$repo" fetch --quiet --tags --force origin
		git -C "$root/$repo" rev-parse --verify --quiet "refs/tags/$tag" > /dev/null ||
			{ echo "beet-release: $repo has no $tag, which the night tags beside beet's" >&2; exit 1; }
		git -C "$root/$repo" -c advice.detachedHead=false checkout --quiet --force "$tag"
	done
	# what `just install-cli` builds, queued behind the agents' builds
	cargo-queue build --release --manifest-path "$root/beet/Cargo.toml" --target-dir "$root/target" \
		-p beet-cli --all-features
	install -m 755 "$root/target/release/beet" "$bin.new"
	install_bin "$tag" "$bin.new"
}

# puts a tag without a binary to the operator once, the button building it in a unit of its own
notify_missing() {
	local tag=$1 choice
	grep -qxF "$tag" "$state/notified" 2> /dev/null && return 0
	echo "$tag" >> "$state/notified"
	echo "beet-release: $tag has no released binary" >&2
	choice=$(timeout 8h notify-send -a beet-release -w -A build="Build here" \
		"Nightly beet $tag has no binary" \
		"Its release failed, so $(hostname) keeps ${installed:-the beet it has}. Building here takes the machine for a while.") ||
		true
	[[ $choice == build ]] || return 0
	systemd-run --user --collect --unit=beet-release-build --slice=agents.slice \
		-p Nice=19 -p IOSchedulingClass=idle /usr/bin/bash -lc "exec '$0' --build"
}

mapfile -t tags < <(git ls-remote --tags --refs "$origin/beet" 'nightly-*' | sed 's|.*refs/tags/||' | sort -r)
if ((${#tags[@]} == 0)); then
	echo "beet-release: beet has no nightly tag yet, $bin left as it is"
	exit 0
fi
installed=$(cat "$state/installed" 2> /dev/null || true)
if [[ ${1:-} == --build ]]; then
	build "${tags[0]}"
	exit 0
fi

# the newest tag with a binary, a newer one still releasing or failed passed over
for tag in "${tags[@]}"; do
	[[ $tag == "$installed" && -x $bin && ! -L $bin ]] && break
	if curl -fsSL --retry 2 "$assets/$tag/$asset" -o "$state/$asset" 2> /dev/null; then
		zstd -dqf "$state/$asset" -o "$bin.new"
		rm -f "$state/$asset"
		install_bin "$tag" "$bin.new"
		exit 0
	fi
	# a night releases the same day, so a binary missing since yesterday failed
	if [[ $tag == "${tags[0]}" && ${tag#nightly-} < $(date +%F) ]]; then
		notify_missing "$tag"
	fi
done
echo "beet-release: ${installed:-nothing} installed, nothing newer released"
