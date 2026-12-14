#!/usr/bin/env bash
# provision.sh N: link the integration checkout's .agents to its folder in the agents
# repository, make wt1 to wtN exist beside it, each linking the integration checkout's
# shared .agents entries, and remove any wtM above N.
# Idempotent: a second run changes nothing. Refuses, changing nothing for that tree,
# where a change could lose work.
set -euo pipefail

count=${1:-}
[[ "$count" =~ ^[0-9]+$ ]] || { echo "usage: provision.sh N" >&2; exit 1; }

integration=$(git worktree list --porcelain | awk '/^worktree /{print $2; exit}')
branch=$(git -C "$integration" symbolic-ref --short HEAD)
root="$(dirname "$integration")/worktrees/$(basename "$integration")"
shared="$integration/.agents"
status=0
refuse() { echo "provision: $*" >&2; status=1; }
running_in() {
	local cwd
	for proc in /proc/[0-9]*; do
		cwd=$(readlink "$proc/cwd" 2>/dev/null) || continue
		[[ "$cwd" == "$1" || "$cwd" == "$1/"* ]] && return 0
	done
	return 1
}

# Link each entry of this repository's folder in the agents repository (`agents`
# beside the integration checkout) into the integration checkout's .agents.
agents="$(dirname "$integration")/agents/$(basename "$integration")"
if [[ -d "$agents" ]]; then
	mkdir -p "$shared"
	for entry in "$agents"/* "$agents"/.[!.]*; do
		[[ -e "$entry" ]] || continue
		link="$shared/$(basename "$entry")"
		if [[ -L "$link" ]]; then
			[[ "$(readlink "$link")" == "$entry" ]] && continue
			ln -sfn "$entry" "$link"
		elif [[ -e "$link" ]]; then
			refuse "$link is a real file or folder, move it into $agents first"
			continue
		else
			ln -s "$entry" "$link"
		fi
		echo "provision: linked $link"
	done
fi

# Share gitignored top-level .agents entries except worktree-local paths.
links=()
for entry in "$shared"/* "$shared"/.[!.]*; do
	[[ -e "$entry" ]] || continue
	name=$(basename "$entry")
	case "$name" in tmp|pete.md) continue ;; esac
	if git -C "$integration" check-ignore -q ".agents/$name"; then
		links+=("$name")
	fi
done

registered=$(git -C "$integration" worktree list --porcelain | awk '/^worktree /{print $2}')

for ((i = 1; i <= count; i++)); do
	tree="$root/wt$i"
	if ! grep -qxF "$tree" <<<"$registered"; then
		if [[ -e "$tree" ]]; then
			refuse "$tree exists but is not a worktree of $integration"
			continue
		fi
		git -C "$integration" worktree add --quiet --detach "$tree" "$branch"
		echo "provision: added $tree"
	fi
	mkdir -p "$tree/.agents/tmp"
	for name in "${links[@]}"; do
		link="$tree/.agents/$name"
		if [[ -L "$link" ]]; then
			[[ "$(readlink "$link")" == "$shared/$name" ]] && continue
			ln -sfn "$shared/$name" "$link"
		elif [[ -e "$link" ]]; then
			refuse "$link is a real file or folder, move it into $shared first"
			continue
		else
			ln -s "$shared/$name" "$link"
		fi
		echo "provision: linked $link"
	done
	# Remove stale shared links and pete.md links made by older runs.
	for link in "$tree/.agents"/* "$tree/.agents"/.[!.]*; do
		[[ -L "$link" ]] || continue
		target=$(readlink "$link")
		[[ "$target" == "$shared/"* ]] || continue
		if [[ ! -e "$link" || ( "$link" == "$tree/.agents/pete.md" && "$target" == "$shared/pete.md" ) ]]; then
			rm "$link"
			echo "provision: unlinked $link"
		fi
	done
done

# numbered trees above the count
while read -r tree; do
	number=${tree##*/wt}
	[[ "$tree" == "$root/wt$number" && "$number" =~ ^[0-9]+$ && "$number" -gt "$count" ]] || continue
	if [[ -n "$(git -C "$tree" status --porcelain)" ]]; then
		refuse "$tree has uncommitted changes, kept"
	elif ! git -C "$tree" merge-base --is-ancestor HEAD "$branch"; then
		refuse "$tree has commits $branch lacks, kept"
	elif running_in "$tree"; then
		refuse "$tree has a process running in it, kept"
	else
		git -C "$integration" worktree remove "$tree"
		echo "provision: removed $tree"
	fi
done <<<"$registered"

exit $status
