# Plan anatomy

The shape every phased plan shares. The author writes it (`phased-plan-author`) and the executing agent reads and updates it (`phased-plan-execute`).

## Where things live

Every plan file lives in the integration checkout's `.agents/`, the first entry of `git worktree list`. `.agents/` is gitignored, so nothing in it travels by a merge: every worktree reads and writes these files there, by absolute path, never from a copy.

- `plans/<plan>.md`, the plan.
- `plans/<plan>-design.md`, its design decisions, when it has any, cited as "`<plan>` design item N".
- `reports/<plan>.md`, its record.
- `plans/ledger.md`, the handoffs between plans.

Each file has one writer, the agent running its plan. Every other agent reads it.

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
Waiting:
- 8 on Bluesky's hosted spaces, check: an authenticated `getSpace` on the test account answers 200
- 20 on `workers-deploy` phase 5.2 landed in main
Questions:
1. Does a discard by target cover moved patches?
	- a) yes, by the target's current address
	- b) no, a moved patch is discarded by its document
Last landed: 19.1 on 2026-12-12 (record, phase 19.1)
```

- **Phase** is the one running, or the next to run.
- **Waiting** names each blocked phase with a check an agent can run. Another plan's phase is checked against main (`phased-plan-execute`, "Gates"), never by a date or another plan's Next.
- **Questions** are for the operator, numbered, their options lettered, a) taken if no answer comes.
- **Last landed** points at the record and says nothing more.

What landed, what changed on the way and what it taught is the record's. A Next that has grown past a screen has a history in it: move it to the record.

## Numbers

Items are numbered through the whole plan and never renumbered: a new item takes the next free number and sits under the phase it belongs to, and a withdrawn one keeps its number with a line saying what replaced it. Debts share the sequence. Phases inserted by a settle or investigate phase number under it (`11.1`, `11.2`). Another plan's items and phases are cited with its name, `misc item 208`, `atmospheric-os phase 19.1`.

## Debts

One entry per open debt: what is wrong, where, and the phase that owns it, or Horizon, or Unowned with its likely owner. A closed debt leaves the list, recorded by the phase that closed it. A debt in code another plan is changing is handed through the ledger, never only listed here.

## The record

`reports/<plan>.md`, one section per phase, in order: what landed and where, deviations argued, verification with its commands, debts opened or closed, lessons that bind, and anything left for the operator. Never a run log.

## The ledger

`plans/ledger.md` holds what one plan hands another, one row each:

```md
| from | to | what | status |
| --- | --- | --- | --- |
| misc item 196 | atmospheric-os | `beet_scene --no-default-features` fails on `Records` | open |
```

The receiving plan's agent folds each open row into its own Debts or phases at its next phase start and marks it `taken, <plan> debt N`. Gates are not kept here: a plan's waiting phases name them, and main answers them.
