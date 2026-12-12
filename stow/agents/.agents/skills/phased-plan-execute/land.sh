#!/usr/bin/env bash
# Lands this worktree's HEAD on the integration checkout's branch by fast-forward,
# under a lock every worktree of the repository shares.
#
# exit 0: landed
# exit 3: the branch moved since this worktree last rebased: rebase, retest, retry
# exit 1: refused, the reason on stderr
set -euo pipefail

integration=$(git worktree list --porcelain | awk '/^worktree /{print $2; exit}')
here=$(git rev-parse --show-toplevel)
if [[ "$here" == "$integration" ]]; then
	echo "land: run from a worktree, never the integration checkout" >&2
	exit 1
fi
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
	echo "land: $here has uncommitted changes" >&2
	exit 1
fi
branch=$(git -C "$integration" symbolic-ref --short HEAD)
sha=$(git rev-parse HEAD)

# held only for the check and the fast-forward, released when this process exits
exec 9>"$(git rev-parse --path-format=absolute --git-common-dir)/land.lock"
flock 9

if [[ -n "$(git -C "$integration" status --porcelain --untracked-files=no)" ]]; then
	echo "land: $integration has uncommitted changes, refusing to fast-forward it" >&2
	exit 1
fi
if ! git merge-base --is-ancestor "$branch" "$sha"; then
	echo "land: $branch moved, rebase onto it and retest" >&2
	exit 3
fi
git -C "$integration" merge --ff-only --quiet "$sha"
echo "land: $branch at $(git rev-parse --short "$sha")"
