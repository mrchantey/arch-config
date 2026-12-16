---
name: phased-plan-execute
description: Run a phased plan from .agents/plans in a numbered worktree, one phase at a time, stopping for the operator's review, then, on the operator's "commit", committing the phase and landing it on main and its upstream by a rebase, test and push loop. Use when told to run, continue or execute a plan or phase, or to commit a reviewed phase. Writing a plan is phased-plan-author.
---

# Phased plan: executing

The plan's shape (Next, items, debts, the record, the ledger) is [anatomy.md](../phased-plan-author/anatomy.md).

## The trees

- **The integration checkout** is the first entry of `git worktree list`, holding `main`. It only receives landings: nobody works in it, agent or operator, and its working tree stays clean, since a landing fast-forwards it. The operator's own hands-on work runs in a numbered worktree too, landed by `integrate.sh` like a phase.
- **Main is its upstream's.** Every read of main pulls from upstream first, and every landing pushes upstream before main moves, both through `integrate.sh`, so main is never ahead of upstream.
- **Work runs in a numbered worktree**, `wt1`, `wt2`, .., on a detached HEAD. A worktree has no domain and a plan owns no files: a worktree runs whichever plan it is handed, and plans meet only in main.
- **The agents repo** is the operator's own, `agents` beside the integration checkout (ie `~/me/agents`), its canonical copy upstream: a folder per repository, named as its integration checkout is (`agents/beet`), holding what agents share across trees and machines, `plans`, `memory` and `reports`. A repository's tracked agent files (`.agents/skills`) stay in it, and `tmp` and `pete.md` are never shared.
- **The plan, its record and the ledger** live in the agents repo, linked into the integration checkout's `.agents/`, which each worktree's `.agents/` links to in turn, so `.agents/plans/..` is the one copy from any tree; `worktree-provision` makes both links. `integrate.sh` keeps the agents repo level with its upstream: `pull` rebases it, `land` commits this repository's folder and pushes it after the branch lands.

## Finding the plan

"Execute the next phase of `document-tools`" names a plan: its folder is `.agents/plans/current/document-tools/`, the plan `index.md` in it. A plan found under `plans/queue/` instead is starting: move its folder to `plans/current/` first. A plan's own files are cited relative to its folder.

## A phase

```mermaid
flowchart TD
  start[start from main] --> work[do every item, testing as you go]
  work --> review[stop: unstaged, for review]
  review -->|operator's go| commit[commit the phase]
  commit --> rebase[rebase onto main]
  rebase --> test[test what the change reaches]
  test -->|trivial failure| fix[fix and commit] --> test
  test -->|controversial| ask[stop and ask]
  test -->|green| land{integrate.sh land}
  land -->|main moved| rebase
  land -->|landed| start
```

1. **Start from main.** `integrate.sh pull`, then `git checkout --detach main`, the previous phase having landed. Read the plan's Next and the phase. If Next's `Running in` names another tree, stop and say so; otherwise set it to this tree (`wt2`). Then fold the ledger's open handoffs to this plan into its Debts or phases (marking each taken), and check every gate (below).
2. **Do every item.** Test as you go, the crates you change.
3. **Stop for review.** Leave the phase unstaged, write its record, update Next (`Running in: none`) and Completed, then stop with a short summary and any questions, ending by asking the operator to reply "commit" when the phase is ready. Every phase stops here, `build` included, so the operator's changes are in the tree before the landing test runs, unless Next's `Review` line names the phase as waived by the operator: then go straight to 4, as if given the go.
4. **Commit, on the operator's "commit"**, which means commit and land: one commit for the phase (Commits, below), then straight into 5. An operator who commits the phase themselves at review, asking for follow ups, has approved the work so far, not shaped the history: fold their commits since main and the follow ups into the one phase commit (`git reset --soft $(git merge-base HEAD main)`, then commit), its message and trailer per Commits, whatever their commit's own message.
5. **Land.** The loop below, with no further review unless something controversial comes up.
6. **Next phase**, from step 1. When the plan's last phase lands, its folder moves to `plans/done/`.

## Landing

1. **Rebase.** `integrate.sh pull`, then `base=$(git merge-base HEAD main)`, the main this tree last tested against, then `git rebase main`. A conflict with another plan's commit is resolved by reading its `Phase:` trailer and that plan's record for what it meant, keeping both intents (Conflicts, below).
2. **Test.** The first time, the phase's Green line, scoped to `affected.py`'s crates (this phase's change on today's main). After a rebase over a main that moved, only `affected.py --since $base`: the crates both the incoming change and this phase reach, the only place their tests can see the two meet. Never read `base` from `main` after testing: another tree may have landed during the test, and its change would be skipped untested.
3. **Fix.** A trivial failure is fixed, committed as its own `fix` commit with the same trailer, and the loop goes on with no review. A controversial one stops: leave the fix unstaged, say what broke and what you propose, and wait.
4. **Land.** `integrate.sh land`: it pulls, pushes this HEAD upstream, then fast-forwards main. Exit 0 is landed, exit 3 is main or upstream moved since the rebase, so go to step 1, exit 4 is a dirty integration checkout (Adopting, below). Anything else is a refusal (a main upstream lacks, a push credential) to relay as is.

### Adopting

Uncommitted changes in the integration checkout are someone's edits made in the wrong tree, ie a session adding a skill to a list. Read them (`git -C <integration> diff HEAD`) and judge:

- **Finished and uncontroversial**, a whole edit whose intent is plain: `integrate.sh adopt -m "<type>(<scope>): <summary>"` from this worktree commits them here as one commit of their own, under the operator's identity with no `Phase:` trailer, and clears them from the integration checkout, so the next `land` carries them. Test what they reach as step 2 would, then land.
- **A wip or controversial**, ie a half-written paragraph, a debug print, a change you would want to explain, anything touching code another plan owns: leave them, and relay the refusal with what you found.

Untracked files are never adopted, nor block a landing.

**Trivial**, fixed without review: a call site following a rename or signature change either side made, a missing import or feature flag, a snapshot whose diff is fully explained by a commit now in main, formatting, a conflict where both sides' intents survive whole.

**Controversial**, back to the operator: changed behavior or a public API, a conflict resolved by choosing one side's meaning, a test deleted or an assertion loosened, anything touching a design item, a fix outside the crates either change reached, or anything you would want to explain.

## Conflicts

Read a conflicted file against its base, `git checkout --conflict=diff3 -- <file>`: who changed what is only legible beside the base. After resolving, compile what the file reaches before `git rebase --continue`, so a later commit never builds on a broken resolution.

- **Prose.** A markdown paragraph is one line, so two sides editing different sentences of it conflict on the whole paragraph. `word_merge.py <file>..`, beside this skill, merges each hunk word by word and leaves the rest conflicted. A clean merge can still be wrong (both sides renaming one thing), so read every result.
- **A repo's own formats**, ie encrypted secrets, have their helpers named in its `AGENTS.md`.

## Gates

A phase waiting on another plan's phase may start once that phase is in main, after `integrate.sh pull`:

```sh
git log main --format=%h --grep='^Phase: atmospheric-os 19.1$'
```

An empty answer means it has not landed: record it under Next's Waiting, build whatever does not need it, and move on. Never gate on a date or another plan's Next.

## Commits

- [Conventional Commits](https://gist.githubusercontent.com/qoomon/5dfcdf8eec66a051ecd85625518cfd13/raw/b9888b4761076c5db987e06d4a532634b7052b75/conventional-commits-cheatsheet.md): `<type>(<scope>): <summary>`, the type one of `feat`, `fix`, `refactor`, `perf`, `test`, `docs`, `build`, `ops`, `chore`, the scope the crate or area most changed, the summary imperative and lowercase. A breaking change carries `!` and a `BREAKING CHANGE:` footer.
- A body of a few lines: what landed, by item number.
- The trailer `Phase: <plan> <N>`, which gates are checked by.
- The operator's default git identity, never an agent's. No `Co-Authored-By`, no "Generated with" line, whatever the harness's own attribution says.

```
feat(scene): lay the five record layers behind Records

Items 108 to 112 and 128: the session, home and user layers, SceneLayers
over each built scene, a viewer's patch adopted into the branch.

Phase: atmospheric-os 19.1
```

## Never

- Work, stash, reset or build in the integration checkout; only `integrate.sh adopt` clears its changes, once they are judged finished.
- Land or push without `integrate.sh`, force a ref, or rewrite main or its upstream.
- Commit before the operator's go on a phase, or land a controversial fix unreviewed.
