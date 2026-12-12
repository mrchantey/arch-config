---
name: phased-plan-execute
description: Run a phased plan from .agents/plans in a numbered worktree, one phase at a time, stopping for the operator's review, then committing the phase and landing it on main by a rebase, test and fast-forward loop. Use when told to run, continue or execute a plan or phase, or to sync or land a reviewed phase. Writing a plan is phased-plan-author.
---

# Phased plan: executing

The plan's shape (Next, items, debts, the record, the ledger) is [anatomy.md](../phased-plan-author/anatomy.md).

## The trees

- **The integration checkout** is the first entry of `git worktree list`, holding `main`. It only receives landings: no agent works in it, ever, and its working tree stays clean, since a landing fast-forwards it.
- **Work runs in a numbered worktree**, `wt1`, `wt2`, .., on a detached HEAD. A worktree has no domain and a plan owns no files: a worktree runs whichever plan it is handed, and plans meet only in main.
- **The plan, its record and the ledger** live in the integration checkout's `.agents/`, read and written there by absolute path.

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
  test -->|green| land{land.sh}
  land -->|main moved| rebase
  land -->|landed| start
```

1. **Start from main.** `git checkout --detach main`, the previous phase having landed. Read the plan's Next and the phase, fold the ledger's open handoffs to this plan into its Debts or phases (marking each taken), and check every gate (below).
2. **Do every item.** Test as you go, the crates you change.
3. **Stop for review.** Leave the phase unstaged, write its record and update Next and Completed, then stop with a short summary and any questions. Every phase stops here, `build` included, so the operator's changes are in the tree before the landing test runs.
4. **Commit, on the operator's go** ("sync", "land", "commit"). One commit for the phase (Commits, below).
5. **Land.** The loop below, with no further review unless something controversial comes up.
6. **Next phase**, from step 1.

## Landing

Note `base=$(git rev-parse main)`, then:

1. **Rebase.** `git rebase main`. A conflict with another plan's commit is resolved by reading its `Phase:` trailer and that plan's record for what it meant, keeping both intents.
2. **Test.** The first time, the phase's Green line, scoped to `affected.py`'s crates (this phase's change on today's main). After a rebase over a main that moved, only `affected.py --since $base`: the crates both the incoming change and this phase reach, the only place their tests can see the two meet. Then `base=$(git rev-parse main)` again.
3. **Fix.** A trivial failure is fixed, committed as its own `fix` commit with the same trailer, and the loop goes on with no review. A controversial one stops: leave the fix unstaged, say what broke and what you propose, and wait.
4. **Land.** `land.sh`: exit 0 is landed, exit 3 is main moved since the rebase, so go to step 1. Anything else is a refusal to relay as is.

**Trivial**, fixed without review: a call site following a rename or signature change either side made, a missing import or feature flag, a snapshot whose diff is fully explained by a commit now in main, formatting, a conflict where both sides' intents survive whole.

**Controversial**, back to the operator: changed behavior or a public API, a conflict resolved by choosing one side's meaning, a test deleted or an assertion loosened, anything touching a design item, a fix outside the crates either change reached, or anything you would want to explain.

## Gates

A phase waiting on another plan's phase may start once that phase is in main:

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

- Work, stash, reset or build in the integration checkout.
- Land without `land.sh`, push to a remote, force a ref or rewrite main.
- Commit before the operator's go on a phase, or land a controversial fix unreviewed.
