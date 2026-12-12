# Plan anatomy

The shape every phased plan shares. The author writes it (`phased-plan-author`) and the executing agent reads and updates it (`phased-plan-execute`).

## Where things live

Every plan file lives in the integration checkout's `.agents/`, the first entry of `git worktree list`. A repo gitignores `.agents/*` and re-includes only what it tracks, `skills` always and the odd repo's own (arch-config's `tasks`), so `plans`, `reports`, `memory`, `tmp` and any other untracked entry never travel by a merge. Each worktree's `.agents/` links every untracked entry but `tmp`, each tree's own scratch, to the integration checkout's (`worktree-provision`), so `.agents/plans/..` names the one copy from any tree.

Nor do they travel between machines, but by backup: a plan runs on the device holding it. A gate on a plan held by another device is still answered by main, since every landing goes through upstream.

A plan is a folder named for it, in one of three places by its state:

- `plans/queue/<plan>/`, written and not started.
- `plans/current/<plan>/`, being run.
- `plans/done/<plan>/`, its last phase landed.

The folder holds `index.md` (the plan), `record.md` (its record) and whatever else is the plan's own: `design.md` (its design decisions, cited as "`<plan>` design item N"), `schemas/`, `scripts/` (tools its phases rerun, which never live in one tree's tmp), `archive/` (plans it replaced). The folder moves whole between the three, so a plan is cited by its name (`the atmospheric-os plan`, `atmospheric-os item 12`) and its own files relative to its folder, never by a path that names its state. `plans/ledger.md` holds the handoffs between plans, and `reports/` the history no plan owns.

Each file has one writer, the agent running its plan. Every other agent reads it. A plan never names a worktree: any tree runs any plan.

## Sections

In order:

1. **Title and introduction.** What the plan delivers and why, its scope against other plans, and the statement that the task is enormous and every item required (`phased-plan-author`).
2. **Next.** Below.
3. **Overview.** Requirements, decisions taken, the target, diagrams. Cites the docs that hold the architecture, never restates them.
4. **What governs every phase.** Numbered rules that bind every phase of this plan alone. A rule every plan shares belongs in the repo's `AGENTS.md` or a skill.
5. **Debts.** Below.
6. **Phases.** `### Phase N (verb): what it delivers`, inserted ones `#### Phase N.1 (verb): ..`.
7. **Horizon.** Not planned, kept so it is not rediscovered.
8. **Completed.** One line per phase, newest first: the date, the phase and its record section. The body is the record's.

## Next

Next is replaced after every phase, never appended to, and fits on one screen:

```md
## Next

Model: Opus
Effort: High
Phase: 13.4 (build), patches read, written and reviewed as text
Running in: none
Waiting:
- 8 on Bluesky's hosted spaces, check: an authenticated `getSpace` on the test account answers 200
- 20 on `workers-deploy` phase 5.2 landed in main
Operator:
- Sign the four test accounts in once on this machine
Questions:
1. Does a discard by target cover moved patches?
	- a) yes, by the target's current address
	- b) no, a moved patch is discarded by its document
Last landed: 19.1 on 2026-12-12 (record, phase 19.1)
```

- **Phase** is the one running, or the next to run.
- **Running in** claims the plan for one worktree while a phase runs (`Running in: wt2`), set when a phase starts and back to `none` when it stops, so two trees never run one plan.
- **Waiting** names each blocked phase with a check an agent can run. Another plan's phase is checked against main (`phased-plan-execute`, "Gates"), never by a date or another plan's Next.
- **Operator** lists what waits on the operator's own hands (a sign-in, a deploy's go-ahead), each with where it is recorded.
- **Questions** are for the operator, numbered, their options lettered, a) taken if no answer comes.
- **Review**, only when the operator waived the review stop for some phases, names them, who waived it and when (`Review: Pete waived the stop for phases 1 to 5 on 2026-12-12`).
- **Last landed** points at the record and says nothing more.

What landed, what changed on the way and what it taught is the record's. A Next that has grown past a screen has a history in it: move it to the record.

## Numbers

Items are numbered through the whole plan and never renumbered: a new item takes the next free number and sits under the phase it belongs to, and a withdrawn one keeps its number with a line saying what replaced it. Debts share the sequence. Phases inserted by a settle or investigate phase number under it (`11.1`, `11.2`). Another plan's items and phases are cited with its name, `misc item 208`, `atmospheric-os phase 19.1`.

## Debts

One entry per open debt: what is wrong, where, and the phase that owns it, or Horizon, or Unowned with its likely owner. A closed debt leaves the list, recorded by the phase that closed it. A debt in code another plan is changing is handed through the ledger, never only listed here.

## The record

`record.md` in the plan's folder, one section per phase, in order: what landed and where, deviations argued, verification with its commands, debts opened or closed, lessons that bind, and anything left for the operator. Never a run log.

## The ledger

`plans/ledger.md` holds what one plan hands another, one row each:

```md
| from | to | what | status |
| --- | --- | --- | --- |
| misc item 196 | atmospheric-os | `beet_scene --no-default-features` fails on `Records` | open |
```

The receiving plan's agent folds each open row into its own Debts or phases at its next phase start and marks it `taken, <plan> debt N`. Gates are not kept here: a plan's waiting phases name them, and main answers them.
