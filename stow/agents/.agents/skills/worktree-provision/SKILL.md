---
name: worktree-provision
description: Set a repository's numbered worktrees (wt1 to wtN beside its integration checkout) to a count, idempotently, linking each to the integration checkout's shared .agents files and removing any above the count that is safe to remove. Use when asked to add, remove or reset worktrees, or to set the worktree count to N.
---

# Worktree provision

The workflow of `phased-plan-execute`: one integration checkout, the first entry of `git worktree list`, and numbered worktrees beside it at `<parent>/worktrees/<repo>/wt1` .. `wtN`, none with a domain of its own.

```sh
~/.agents/skills/worktree-provision/provision.sh N
```

- **Adds** each missing `wt1` to `wtN`, detached at the integration checkout's branch.
- **Links**, in every one of them, each gitignored top-level entry of the integration checkout's `.agents/` but `tmp` (each tree's own scratch), so `.agents/plans`, `.agents/reports` and the rest resolve to the one copy from any tree. A tracked entry (`skills`, arch-config's `tasks`) every tree already has by git. A link to an entry since removed is unlinked, and a new entry is linked on the next run.
- **Removes** each `wtM` above N, deleting its `target/` and `tmp/` with it, unless it has uncommitted changes, commits the branch lacks, or a process running in it.
- **Refuses**, for that tree alone, to replace a real file or folder with a link, or to add a tree where something not a worktree already sits. Move such a file into the integration checkout's `.agents/` first.

Run twice, it changes nothing. It exits 1 if it refused anything, each reason on stderr, having done everything else. It never touches a worktree not named `wtN`.
