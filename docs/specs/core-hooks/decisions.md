# Decisions — core-hooks

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-hooks`.

### D-1: shellcheck now runs, and fails on main in two files S1 may not change. Who fixes them, and when?   [blocks: S1 preflight; every core-hooks and user-steps task's verify; S1 exit criterion 1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by web-planner · **Decided:** 2026-11-14
**Answer (user):** A: the lead fixes the three findings on main now, interactively, the user reviews the diff; committed separately from docs/.
**Unblocked:** S1, preflight;, every, core-hooks, and, user-steps, task's, verify;, S1, exit, criterion, 1
**Why it matters now:** `tests/run.sh` fails on main today, so Hawthorne's preflight (verify on the base, `lib/hawthorne/run.sh:193`) refuses S1, and no task's `agent-verify fast` can pass. The night can't fix it: the spec forbids changing `lib/hawthorne/` (except R31b) and `lib/moab/`.
**Context:**
- shellcheck was installed at 22:51 on 2026-11-14 (dpkg). The last `agent-verify fast` (04:40) printed "shellcheck isn't on PATH: NOT RUN".
- Planner run of `tests/run.sh` on main: 5 pass, 1 fail, the shellcheck step. Three findings: `lib/hawthorne/session.sh:114` SC2002 (useless cat); `lib/moab/campaign.sh:37` SC2120 and `:216` SC2119 (`mb_ts` takes an argument nobody passes).
- core-hooks requirements "Must not change"; campaign.md Must park: changes to Hawthorne or Moab.
**Options:**
  A. Before prep, you fix the three on main yourself, or approve an interactive edit: about 3 lines, no behaviour change, with `tests/run.sh` green afterwards. Mind the missing-file case at session.sh:114: the line must still give 0 when `gate.log` doesn't exist.
  B. Approve a T0 task tonight for exactly those lines. That widens "the only change to lib/hawthorne/".
  C. Defer: S1 doesn't start.
**Recommendation:** A, because it's tiny, it touches files outside the night's scope, and preflight needs main green. Confidence: high.
  What would change it: if you'd rather not touch main before the run, then B. If it turns out wrong: the existing tests catch a behaviour change; revert the commit.
**Timeline impact:** A: about 10 minutes before prep. B: one more task in S1. C: S1 slips a night.

### D-2: kit_changed_source swallows two git failures that a line-52 fix can't see. Does T10 stay as planned tonight, with the gap left for a follow-up task?            [blocks: none for T10; a later stage]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-15 by hawthorne · **Decided:** 2026-11-15 · **Decided:** 2026-11-15
**Answer (user):** A, confirmed by the user at the 2026-11-15 afternoon check-in: T10 stayed as planned, and the gap is core-hooks T11 (core-workflow D-19: A), run in the daytime with /web-ship (D-20: C).
**Unblocked:** for, T10;, a, later, stage
**Answer (Hawthorne, review in the morning):** Option A. T10 stays inside its approved ownership; the gap needs its own task and tests, which the user schedules.
  To reverse: At the check-in, choose B instead: add the kit-common.sh lines to a task's owns (T10 retry or a new task) and its tests. (cost: None to undo; the follow-up task is the same work either way.)
**Unblocked:** for, T10;, a, later, stage
**Why it matters now:** T10's test-writer found that two paths inside `kit_changed_source` drop git errors themselves, so even with the line-52 fix in `hooks/kit-require-verify.sh` the Stop gate returns an empty list and exits 0 on them. R33 doesn't fully hold until those are fixed, and T10 doesn't own that file (plan.md T10 `owns`).
**Context:** (read from code by the test-writer, not run: the worktree isolation check refused the probe)
- `lib/kit-common.sh:76`: the workspace-root branch ends with `return 0`, and its loops read process substitutions, so a failing repo is never reported. That's a Stop at a workspace root.
- `lib/kit-common.sh:59-63`: a failing `git status` is dropped; it only surfaces when the later `git diff` fails too, and that call is skipped on the base branch.
- The new test covers only a `git diff` failure on a branch.
**Options:**
  A. Keep T10 as planned (line 52 only). A follow-up task, scheduled by the user at the check-in, owns `kc_repo_changed`/`kit_changed_source` status propagation plus tests for the workspace root and a status-only failure. Cost: one small task (S) on a later night; the gap stays until then.
  B. Widen T10 tonight to own those lines. T10 grows to M and crosses its approved ownership.
**Recommendation:** A, because T10 stays inside what was approved and the gap gets its own tests. Confidence: medium.
  What would change it: the user wanting S1b to close R33 completely before core-hooks ships. If it turns out wrong: a later night does it, small cost.
**Timeline impact:** A: one S task in a later stage. B: S1b runs longer tonight.
