#!/usr/bin/env bash
# Keeps the integration checkout's branch level with its upstream, and lands worktree
# commits on both, under a lock every worktree of the repository shares.
#
#   integrate.sh pull   fast-forward the integration checkout to its upstream
#   integrate.sh land   pull, then push this worktree's HEAD upstream and fast-forward
#                       the integration checkout to it
#
# Where the integration checkout's .agents/plans links into a repository of its own
# (the shared agent files, ie beet-private), pull rebases it onto its upstream too,
# and land commits it and pushes it after the branch lands.
#
# exit 0: done
# exit 3: the branch moved (land only): rebase onto it, retest, retry
# exit 1: refused, the reason on stderr
set -euo pipefail

refuse() {
	echo "integrate: $*" >&2
	exit 1
}

verb=${1:-}
[[ "$verb" == pull || "$verb" == land ]] || refuse "usage: integrate.sh pull|land"

integration=$(git worktree list --porcelain | awk '/^worktree /{print $2; exit}')
branch=$(git -C "$integration" symbolic-ref --short HEAD)
upstream=$(git -C "$integration" rev-parse --abbrev-ref "$branch@{upstream}") \
	|| refuse "$branch has no upstream"
remote=${upstream%%/*}

# held for the fetch, the checks, the push and the fast-forward, released on exit
exec 9>"$(git rev-parse --path-format=absolute --git-common-dir)/integrate.lock"
flock 9

[[ -z "$(git -C "$integration" status --porcelain --untracked-files=no)" ]] \
	|| refuse "$integration has uncommitted changes"

# pull: the integration checkout only ever fast-forwards to its upstream
git -C "$integration" fetch --quiet "$remote" "${upstream#*/}"
if ! git -C "$integration" merge-base --is-ancestor "$branch" "$upstream"; then
	refuse "$branch has commits $upstream lacks, or they diverged"
fi
git -C "$integration" merge --ff-only --quiet "$upstream"

# the shared agent files' repository, when .agents/plans links into one
agents=""
if [[ -L "$integration/.agents/plans" ]]; then
	agents=$(git -C "$(realpath "$integration/.agents/plans")" rev-parse --show-toplevel 2>/dev/null) || agents=""
fi
if [[ -n "$agents" ]]; then
	git -C "$agents" pull --quiet --rebase --autostash \
		|| refuse "$agents could not rebase onto its upstream, resolve it there"
fi
[[ "$verb" == pull ]] && { echo "integrate: $branch at $(git -C "$integration" rev-parse --short HEAD)"; exit 0; }

# land
here=$(git rev-parse --show-toplevel)
[[ "$here" != "$integration" ]] || refuse "land from a worktree, never the integration checkout"
[[ -z "$(git status --porcelain --untracked-files=no)" ]] || refuse "$here has uncommitted changes"
sha=$(git rev-parse HEAD)
if ! git merge-base --is-ancestor "$branch" "$sha"; then
	echo "integrate: $branch moved, rebase onto it and retest" >&2
	exit 3
fi
# upstream first, so the integration checkout is never ahead of it; a rejected
# push means someone pushed since the fetch
if ! git push --quiet "$remote" "$sha:refs/heads/${upstream#*/}"; then
	echo "integrate: $upstream moved or refused the push, pull, rebase and retest" >&2
	exit 3
fi
git -C "$integration" fetch --quiet "$remote" "${upstream#*/}"
git -C "$integration" merge --ff-only --quiet "$sha"
echo "integrate: $branch and $upstream at $(git rev-parse --short "$sha")"

# the shared agent files as they stand at this landing
if [[ -n "$agents" ]]; then
	git -C "$agents" add --all
	if ! git -C "$agents" diff --cached --quiet; then
		git -C "$agents" commit --quiet -m "sync: $(basename "$here") landed $(git log -1 --format=%s "$sha")"
	fi
	git -C "$agents" pull --quiet --rebase \
		&& git -C "$agents" push --quiet \
		|| refuse "$branch landed, but $agents could not push, resolve it there"
	echo "integrate: $(basename "$agents") at $(git -C "$agents" rev-parse --short HEAD)"
fi
