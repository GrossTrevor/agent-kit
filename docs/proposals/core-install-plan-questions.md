Three briefs from the core-install planner (docs/specs/core-install/plan.md, "Open questions"), written here because
the plan was made in a linked worktree. `kit-status decision add` takes one brief a file: split this file at each
`### D-` heading. File the first two with `kit-status decision add core-install --file <file> --by planner`, in order,
and the third with `kit-status decision add core-workflow --file <file> --by planner`. The ids are what kit-status will
assign if nothing else is filed first. All three can safely take the default tonight; the plan is written to the
defaults (D-2: A, D-3: A, D-31: B until someone decides).

### D-2: Should each core-install task id carry its own tests and then its code, re-scoped from tasks.md?   [blocks: S4a prep, T1-T19]  [reversible: yes]
**Why it matters now:** tasks.md's odd ids commit a test that stays red until the next id. Hawthorne parks a task whose verify can't pass on its own, so T1 would park tonight and S4a would stop at its first task.
**Context:**
- tasks.md:22, 40, 55, 67, 84, 102, 121, 134 and 148: "fails until T<n+1>".
- core-verify D-2 (A) and capability-slots D-2 (A) re-scoped their ids this way (capability-slots plan.md:18-22).
- The campaign's Covers lists fix the ids (campaign.md, S4a and S4b).
- plan.md "Tasks" gives each id one slice (e.g. keys, then mocks; installer check phase, then write phase), adding four test files beyond requirements.md's list (test layout is delegated).
**Options:**
  A. Keep the 19 ids and stages; each id is its tests then its code, as plan.md has it. No re-approval.
  B. Keep tasks.md's shape. The odd ids park every night, and S4 can't finish.
  C. Merge each pair into one id: 10 ids, new Covers lists, a campaign re-approval.
**Recommendation:** A, the precedent twice over. Confidence: high.
  What would change it: Hawthorne gaining a "red until" task kind. If it turns out wrong: moving a case between ids costs a task, not a stage.
**Timeline impact:** A none. B: S4 never completes. C none, plus a re-approval before prep.

### D-3: Should TOOLS_CHECK_CMD's default stay empty in 0.3.0, since changing it breaks two locked assertions?   [blocks: T10, T17]  [reversible: yes]
**Why it matters now:** tasks.md T10 changes the default to `kit-info tools`. Two locked assertions expect it empty on the workspace mock, so T10 would park tonight, and the test guard refuses agents the edit (journal, 2026-11-17 05:46).
**Context:**
- `tests/test-pipeline-ship.sh:137`: `pin "$WS" TOOLS_CHECK_CMD ''`.
- `tests/test-pipeline-ship.sh:313`: the workspace mock's onboard skill must say "install command", which only the `{{!TOOLS_CHECK_CMD}}` line has (`skills/onboard/SKILL.md:14-15`).
- The mock can't set it empty instead: `tests/test-pipeline-keys.sh:136-138` wants the core's default, unset.
- Planned in core-pipeline design.md:336 and core-install design.md:314 (MIGRATION's row).
**Options:**
  A. Keep it empty. T10 leaves it alone, and MIGRATION.md's row tells a kit to set `TOOLS_CHECK_CMD=kit-info tools`: one adapter line per kit.
  B. Change it. The user amends both lines on the S4a branch at the check-in, before prep; T10 also edits `lib/adapter.sh`, a fixture line and ADAPTER.md.
  (C. defer: the plan uses A.)
**Recommendation:** A, because it needs nothing before tonight, and a later release can change the default additively. Confidence: medium.
  What would change it: wanting every kit to get the tools check with no line of its own. If it turns out wrong: a one-line default change and the two amendments in a later release.
**Timeline impact:** A none. B needs the user's edit before S4a's prep, or T10 parks.

### D-31: S4a's twelve tasks are about 9.2 h against an 8 h night. Re-cut S4 into three stages now?   [blocks: S4a exit criteria, S4b prep, campaign re-approval]  [reversible: yes]
**Why it matters now:** S4a runs T1-T12 tonight. The tasks alone overrun the cap, so it will checkpoint near T10 and fail its installer exit criterion, and S4b as approved has no room to absorb T11-T12.
**Context:**
- Pace: 30-50 min a task with fast at about 22 min (journal, 2026-11-19 10:44); about 12 tasks a night, with no room for review (campaign Risks).
- core-install plan.md "Estimate per stage" (an estimate): S4a 8.8 h of tasks plus 20 min startup, and 11-11.8 h with a wrap-up. S4b 7.7-8.5 h with its wrap-up; T19 alone about 70 min.
- D-17 and D-27 re-cut S2 and S3 the same way.
**Options:**
  A. Cut now: S4a T1-T10 (about 7.5 h; exit: `kit-info tools` reports every tool's status), S4b T11-T16 and a review of the installer (5.9-6.4 h), S4c T17-T19 and the spec's wrap-up (4.8-5.6 h).
  B. Keep two stages. Tonight checkpoints, and the morning check-in re-plans S4b.
  (C. defer: B, which leaves the same tasks done tonight.)
**Recommendation:** A, because it plans the third night calmly and gives the installer, the riskiest code, its own review. Confidence: medium (the estimates).
  What would change it: tonight finishing T12 with time left. If it turns out wrong: S4b has slack and pulls T17 forward.
**Timeline impact:** A and B both add one night (about $60); A decides it now.
