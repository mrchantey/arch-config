---
name: worktree-provision
description: Set a repository's numbered worktrees (wt1 to wtN beside its integration checkout) to a count, idempotently, linking the integration checkout to its folder in the agents repo and each worktree to the integration checkout's shared .agents files and removing any above the count that is safe to remove. Use when asked to add, remove or reset worktrees, or to set the worktree count to N.
---

# Worktree provision

The workflow of `phased-plan-execute`: one integration checkout, the first entry of `git worktree list`, and numbered worktrees beside it at `<parent>/worktrees/<repo>/wt1` .. `wtN`, none with a domain of its own.

```sh
~/.agents/skills/worktree-provision/provision.sh N
```

- **Links** the integration checkout's `.agents/` to its repository's folder in the agents repo (`phased-plan-execute`, The trees), each entry of `agents/<repo>/` linked by name, where that folder exists.
- **Adds** each missing `wt1` to `wtN`, detached at the integration checkout's branch.
- **Links**, in every worktree, the gitignored top-level entries of the integration checkout's `.agents/`, except the worktree-local `tmp` and `pete.md`. Tracked entries (`skills`, arch-config's `tasks`) come from Git. Provisioning removes stale shared links and any `pete.md` links it previously made to the integration checkout. It leaves any regular `pete.md` file in place.
- **Removes** each `wtM` above N, deleting its `target/` and `tmp/` with it, unless it has uncommitted changes, commits the branch lacks, or a process running in it.
- **Refuses**, for that tree alone, to replace a real file or folder with a link, or to add a tree where something not a worktree already sits. Move such a file into the integration checkout's `.agents/` first, or into the agents repo where the integration checkout's own entry is real.

Run twice, it changes nothing. It exits 1 if it refused anything, each reason on stderr, having done everything else. It never touches a worktree not named `wtN`.
