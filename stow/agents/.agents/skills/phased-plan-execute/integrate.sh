#!/usr/bin/env bash
# Keeps the integration checkout's branch level with its upstream, and lands worktree
# commits on both, under a lock every worktree of the repository shares.
#
#   integrate.sh pull   fast-forward the integration checkout to its upstream
#   integrate.sh land   pull, then push this worktree's HEAD upstream and fast-forward
#                       the integration checkout to it
#   integrate.sh adopt -m <message>
#                       move the integration checkout's uncommitted changes to tracked
#                       files into this worktree as one commit of their own, so the
#                       next land carries them; the agent judges first that they are
#                       finished work, never a wip or a controversial change
#
# The agents repository, `agents` beside the integration checkout (ie ~/me/agents), holds a folder
# per repository named as its integration checkout is: where this one's exists, pull
# rebases the agents repository onto its upstream too, and land commits and pushes it
# after the branch lands.
#
# exit 0: done
# exit 3: the branch moved (land only): rebase onto it, retest, retry
# exit 4: the integration checkout has uncommitted changes, listed on stderr: adopt
#         them if they are finished work, else relay the refusal
# exit 1: refused, the reason on stderr
set -euo pipefail

refuse() {
	echo "integrate: $*" >&2
	exit 1
}

verb=${1:-}
[[ "$verb" == pull || "$verb" == land || "$verb" == adopt ]] \
	|| refuse "usage: integrate.sh pull|land|adopt -m <message>"

integration=$(git worktree list --porcelain | awk '/^worktree /{print $2; exit}')
branch=$(git -C "$integration" symbolic-ref --short HEAD)
upstream=$(git -C "$integration" rev-parse --abbrev-ref "$branch@{upstream}") \
	|| refuse "$branch has no upstream"
remote=${upstream%%/*}

# held for the fetch, the checks, the push and the fast-forward, released on exit
exec 9>"$(git rev-parse --path-format=absolute --git-common-dir)/integrate.lock"
flock 9

# adopt: the integration checkout's uncommitted changes become a commit here
if [[ "$verb" == adopt ]]; then
	[[ "${2:-}" == -m && -n "${3:-}" ]] || refuse "usage: integrate.sh adopt -m <message>"
	here=$(git rev-parse --show-toplevel)
	[[ "$here" != "$integration" ]] || refuse "adopt from a worktree, never the integration checkout"
	[[ -z "$(git status --porcelain --untracked-files=no)" ]] || refuse "$here has uncommitted changes"
	git merge-base --is-ancestor "$(git -C "$integration" rev-parse HEAD)" HEAD \
		|| refuse "rebase onto $branch first, so its changes apply where they were made"
	patch=$(mktemp)
	trap 'rm -f "$patch"' EXIT
	git -C "$integration" diff HEAD --no-renames --binary >"$patch"
	[[ -s "$patch" ]] || { echo "integrate: $integration has nothing to adopt"; exit 0; }
	git apply --check --index "$patch" \
		|| refuse "the changes in $integration do not apply here, relay them to the operator"
	git apply --index "$patch"
	git commit --quiet -m "$3"
	# cleared only once committed here, and only if nobody changed them meanwhile
	if ! git -C "$integration" diff HEAD --no-renames --binary | cmp -s - "$patch"; then
		refuse "$integration changed while adopting: its changes are committed here, clear them there by hand"
	fi
	git -C "$integration" diff HEAD --no-renames --name-only -z \
		| xargs -0 git -C "$integration" restore --staged --worktree --source=HEAD --
	echo "integrate: adopted $integration's changes as $(git rev-parse --short HEAD)"
	exit 0
fi

if [[ -n "$(git -C "$integration" status --porcelain --untracked-files=no)" ]]; then
	echo "integrate: $integration has uncommitted changes:" >&2
	git -C "$integration" status --short --untracked-files=no >&2
	exit 4
fi

# pull: the integration checkout only ever fast-forwards to its upstream
git -C "$integration" fetch --quiet "$remote" "${upstream#*/}"
if ! git -C "$integration" merge-base --is-ancestor "$branch" "$upstream"; then
	refuse "$branch has commits $upstream lacks, or they diverged"
fi
git -C "$integration" merge --ff-only --quiet "$upstream"

# the agents repository, when it holds a folder for this repository
agents="$(dirname "$integration")/agents"
repo=$(basename "$integration")
[[ -d "$agents/$repo" && -e "$agents/.git" ]] || agents=""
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
	git -C "$agents" add --all -- "$repo"
	if ! git -C "$agents" diff --cached --quiet; then
		git -C "$agents" commit --quiet -m "$repo: $(basename "$here") landed $(git log -1 --format=%s "$sha")"
	fi
	git -C "$agents" pull --quiet --rebase --autostash \
		&& git -C "$agents" push --quiet \
		|| refuse "$branch landed, but $agents could not push, resolve it there"
	echo "integrate: $(basename "$agents") at $(git -C "$agents" rev-parse --short HEAD)"
fi
