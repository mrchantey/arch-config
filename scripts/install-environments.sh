#!/usr/bin/env bash
# What a dev machine needs to run beet's isolation engines, `beet_infra`'s
# environments (`host`, `sandbox`, `container`), and their tests, which every
# full `beet_infra` run turns on, the nightly's included.
#
# - podman: the `container` engine, run rootless. Also a `sandbox` mapping
#   subordinate ids runs a rootless podman inside.
# - socat: the test fixture's tool, the client reaching the gateway from inside
#   an environment whose network is closed.
# - aria2: hakoniwa's own suite fetches through `aria2c`, and beet_fork's
#   `just test`, which the nightly runs, runs that suite for its fork.
# - shadow's `newuidmap` and `newgidmap` with the user's subordinate id ranges in
#   `/etc/subuid` and `/etc/subgid`: rootless podman, and a `sandbox` declaring
#   `UserIds::Subordinate`, map them. `useradd` assigns a range, but a user made
#   another way may have none, so one is assigned past every existing range.
# - the user's systemd: `host` runs each process in a transient user scope
#   (`systemd-run --user --scope`) and kills it whole. Checked, never installed.
#
# Idempotent: pacman takes --needed and an existing range is left alone. Run
# directly (`bash scripts/install-environments.sh`) or via `just install-environments`.
set -euo pipefail

user=$(id -un)
count=65536

sudo pacman -S --noconfirm --needed podman shadow socat aria2

# the first id past every range already assigned, never below the login.defs minimum
next_free() {
	awk -F: -v min=100000 '{ end = $2 + $3; if (end > min) min = end } END { print min }' "$@"
}
if ! grep -q "^${user}:" /etc/subuid 2>/dev/null; then
	start=$(next_free /etc/subuid)
	sudo usermod --add-subuids "${start}-$((start + count - 1))" "${user}"
fi
if ! grep -q "^${user}:" /etc/subgid 2>/dev/null; then
	start=$(next_free /etc/subgid)
	sudo usermod --add-subgids "${start}-$((start + count - 1))" "${user}"
fi

# read each requirement back rather than trusting the steps above
fail() {
	echo "install-environments: $1" >&2
	exit 1
}
grep -q "^${user}:" /etc/subuid || fail "no subordinate uid range for ${user}"
grep -q "^${user}:" /etc/subgid || fail "no subordinate gid range for ${user}"
for bin in newuidmap newgidmap; do
	getcap "/usr/bin/${bin}" | grep -q cap_set || fail "/usr/bin/${bin} lacks its capability"
done
systemctl --user show-environment >/dev/null 2>&1 || fail "no user systemd for ${user}"
[ "$(podman info --format '{{.Host.Security.Rootless}}')" = true ] || fail "podman does not run rootless"
echo "PASS install-environments"
