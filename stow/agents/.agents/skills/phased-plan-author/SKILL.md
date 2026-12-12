---
name: phased-plan-author
description: Write, split or restructure a phased plan in .agents/plans, for long-running agents to execute one phase at a time with reviews between. Use when asked to write or update a plan document or to divide work between plans. Running a plan is phased-plan-execute.
---

# Phased plan: authoring

A plan sequences work for agents running for a long time unwatched, each phase started cold. Every item must be executable from the plan, the docs it cites and the tree. The shape every plan shares, which the executing agent reads too, is [anatomy.md](anatomy.md).

## Where it goes

A new plan is a folder, `.agents/plans/queue/<plan>/index.md`, with an empty `record.md` beside it ([anatomy.md](anatomy.md), "Where things live"). Name it for what it delivers, never for a tree or a catch-all (`misc`). A plan about to run at once goes straight to `plans/current/`.

## The task is enormous, and every item is required

State it in the plan's introduction. Every numbered item in every phase is a requirement: none is optional, and a phase is complete only when each item is done, tested and recorded. There is no limit on time, tokens or sub-agents, and wide mechanical work (sweeping markup, renames, porting tests, surveying call sites) is fanned out to sub-agents with disjoint write scopes, the phase's own agent owning and verifying the result. The agent stops only for a real prerequisite or a decision the plan cannot make, records the blocker and never marks deferred work complete.

## Verbs

Every phase heading carries exactly one verb, usually `build`:

- `settle`: define words, rules and principles. Delivers documentation (site docs, READMEs, module docs, design items) and the plan edited.
- `investigate`: find out. Delivers a report under `.agents/reports/` and the plan edited. One spanning many crates or systems fans out one sub-agent per crate or system against one rubric, the phase's agent merging the findings.
- `build`: code, tests and deletions.

A `settle` or `investigate` phase ends by inserting sub-phases under the phases its outcome changes, each with its own verb and a spec a fresh agent can execute, no more than necessary. It never spawns a separate plan unless the plan says so.

## A phase

- **What it waits on**, first: a phase of this plan, a phase of another plan landed in main (`waits on atmospheric-os phase 19.1`), an operator's decision, or an outside event with the check that proves it. Nothing else gates a phase.
- **Numbered items**, each one requirement, citing the docs and design items it builds rather than restating them.
- **Tests**: the cases that prove the phase, named as behaviors. **Green**: the suites that must pass.
- **Sized for one review.** A phase lands as one commit the operator reads in one sitting. Bigger, split it: a small phase lands sooner and meets less in main.
- Specs cite the tree as it stood when written. Say so where it matters, since the executing agent re-verifies every cited file and type before acting on it.

## Dividing work between plans

Plans run at once in separate worktrees and meet only in main, so a dependency between them is one plan idling until the other lands.

- **Split vertically.** Give a plan whole features, from mechanism to its consumers. Never one layer of a mechanism in one plan and the next layer in another: that makes a chain alternating between plans, every step a wait.
- **Before writing a cross-plan dependency**, ask whether the waiting plan should own the item instead. A test of a feature belongs with whoever builds the feature.
- **When one is unavoidable**, the waiting phase names the other plan's phase, and the waiting plan orders its own work so something independent runs meanwhile.
- No plan owns files, and no plan names a worktree: any tree runs any plan. Two plans touching one file is resolved by small, frequent landings (`phased-plan-execute`), never by ownership rules.

## After writing

Report the outstanding issues and likely blockers the plan raises, and any decision it needs from the operator before its first phase.
