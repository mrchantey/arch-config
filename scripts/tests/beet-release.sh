#!/usr/bin/env bash
# Proves `scripts/beet-release.sh` installs the newest released nightly binary and compiles only
# when asked, against local upstreams, a local release directory and stand-ins for `cargo-queue`,
# `notify-send`, `systemd-run` and `systemctl`, so no beet is compiled and nothing outside the
# sandbox is touched. Each binary prints the tag it stands for.
#
#   beet-release.sh   prints a line a check
set -euo pipefail
script=$(cd "$(dirname "$0")/.." && pwd)/beet-release.sh
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
failed=0
check() {
	local what=$1
	shift
	if "$@" > /dev/null 2>&1; then echo "ok   $what"; else echo "FAIL $what"; failed=1; fi
}

for repo in beet beet_fork; do
	mkdir -p "$root/work/$repo"
	git -C "$root/work/$repo" init -q -b main
	for night in one two three four; do
		echo "$night" > "$root/work/$repo/file"
		git -C "$root/work/$repo" add -A && git -C "$root/work/$repo" commit -qm "$night"
	done
	git clone -q --bare "$root/work/$repo" "$root/origin/$repo"
done
# a night's tag on its own commit, the first night three commits back
tag() { git -C "$root/origin/$1" tag "$2" "main~$3"; }
# a night's released binary, as `nightly.py release` uploads it
asset="beet-$(uname -m)-unknown-linux-gnu.zst"
publish() {
	mkdir -p "$root/assets/$1"
	printf '#!/bin/sh\necho %s\n' "$1" | zstd -q -o "$root/assets/$1/$asset"
}
mkdir -p "$root/bin"
# the build: the checked out tag, as the binary
cat > "$root/bin/cargo-queue" << 'STUB'
#!/usr/bin/env bash
while (($#)); do case $1 in --manifest-path) manifest=$2; shift ;; --target-dir) target=$2; shift ;; esac; shift; done
mkdir -p "$target/release"
printf '#!/bin/sh\necho %s\n' "$(git -C "$(dirname "$manifest")" describe --tags --exact-match)" > "$target/release/beet"
STUB
# the operator presses the button, each notification and build recorded
printf '#!/bin/sh\necho "$*" >> "%s/notified"\necho build\n' "$root" > "$root/bin/notify-send"
printf '#!/bin/sh\necho "$*" >> "%s/built"\n' "$root" > "$root/bin/systemd-run"
printf '#!/bin/sh\n' > "$root/bin/systemctl"
chmod +x "$root/bin/"*
release() {
	PATH=$root/bin:$PATH BEET_RELEASE_ORIGIN=$root/origin BEET_RELEASE_ASSETS=file://$root/assets \
		CARGO_HOME=$root/cargo XDG_DATA_HOME=$root/data XDG_STATE_HOME=$root/state "$script" "$@"
}
installed() { [[ $("$root/cargo/bin/beet") == "$1" && ! -L $root/cargo/bin/beet ]]; }
says() { release | grep -q "$1"; }
refuses() { ! release "$@"; }

check "no tag leaves the binary alone" says 'no nightly tag'
check "nor installs one" test ! -e "$root/cargo/bin/beet"
for repo in beet beet_fork; do tag "$repo" nightly-2020-01-01 3; tag "$repo" nightly-2020-01-02 2; done
publish nightly-2020-01-01
publish nightly-2020-01-02
release > /dev/null
check "the newest released binary is installed" installed nightly-2020-01-02
check "nothing is compiled" test ! -d "$root/data/beet-release/target"
check "a second run installs nothing" says 'nothing newer released'
# a night today still releasing, passed over without a word
today=nightly-$(date +%F)
for repo in beet beet_fork; do tag "$repo" "$today" 1; done
release > /dev/null
check "a release still due today is waited for" installed nightly-2020-01-02
check "without a word" test ! -e "$root/notified"
# rewound: an older night whose release failed is now the newest
for repo in beet beet_fork; do git -C "$root/origin/$repo" tag -d "$today" > /dev/null; tag "$repo" nightly-2020-01-03 1; done
release > /dev/null
check "a failed release is put to the operator" grep -q 'nightly-2020-01-03 has no binary' "$root/notified"
check "and its button builds it in a unit of its own" grep -q -- '--build' "$root/built"
check "and keeps the installed beet" installed nightly-2020-01-02
release > /dev/null
check "once" test "$(wc -l < "$root/notified")" -eq 1
release --build > /dev/null
check "--build compiles the newest tag" installed nightly-2020-01-03
tag beet nightly-2020-01-04 0
check "a tag beet_fork lacks refuses to build" refuses --build
check "and leaves the installed beet" installed nightly-2020-01-03
exit "$failed"
