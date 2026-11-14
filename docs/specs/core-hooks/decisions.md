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
