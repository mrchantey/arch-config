#!/usr/bin/env bash
# mise-tool — every CLI tool we keep through mise, linked onto PATH under the tool's own
# name, ie ~/.local/bin/codex -> this script, which installs the tool on first use and
# updates it on every run, as omarchy's wrappers did.
#
#   mise-tool.sh --link     link every tool below into ~/.local/bin (`just install-mise-tools`)
#   <tool> [args...]        run the tool, by the name this script was linked as
#
# Ours rather than omarchy's: `omarchy-mise-install` no longer writes a wrapper, it only
# removes an exact copy of the one it once wrote, so it took claude and codex from a
# machine that re-ran `just install-mise-tools`. Being links, these are also never taken
# for omarchy's own by `scripts/remove-preinstalls.sh`.
#
# A coding agent runs in `agents.slice` (stow/systemd), capped below the machine with
# everything it starts, as Zed's do through their `agent_servers` command (stow/zed): a scope execs in place,
# keeping the terminal, its stdio and its Ctrl+C. One already in `agents.slice` or a
# runner's `agents-<runner>.slice` beneath it stays there, and without a user systemd,
# ie over ssh with no session, it runs where it is.
#
# MISE_MINIMUM_RELEASE_AGE=0 bypasses mise's release cooldown, which would otherwise hold
# a new release back for days, and `--quiet` keeps `mise use` off stdout, which a piped
# tool's caller parses (docs/dev-tooling.md).
set -euo pipefail

# name, then its mise package
tools=(
	"claude claude"
	"codex codex"
	"gh gh"
	"wrangler npm:wrangler"
	"cf npm:cf"
	"skills npm:skills"
)
# the coding agents, which run in agents.slice
agents=(claude codex)

if [[ ${1:-} == --link ]]; then
	mkdir -p ~/.local/bin
	for tool in "${tools[@]}"; do
		ln -sfn "$(readlink -f "${BASH_SOURCE[0]}")" ~/.local/bin/"${tool%% *}"
	done
	exit 0
fi

name=$(basename "$0")
pkg=
for tool in "${tools[@]}"; do
	[[ ${tool%% *} == "$name" ]] && pkg=${tool#* }
done
[[ -n $pkg ]] || { echo "mise-tool: no package for $name" >&2; exit 1; }

export MISE_MINIMUM_RELEASE_AGE=0
mise use -g --quiet "$pkg" || exit 1

for agent in "${agents[@]}"; do
	[[ $agent == "$name" ]] || continue
	if ! grep -qE '/agents(-[^/]+)?\.slice/' /proc/self/cgroup \
		&& [[ -S ${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/systemd/private ]]; then
		exec systemd-run --user --scope --quiet --slice=agents.slice -- mise x "$pkg" -- "$name" "$@"
	fi
done
exec mise x "$pkg" -- "$name" "$@"
