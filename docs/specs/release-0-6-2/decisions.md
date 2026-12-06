# Decisions — release-0-6-2

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide release-0-6-2`.

### D-1: Which branch does the 0.6.2 release commit land on, and when can it start?   [blocks: release-0-6-2 T1, T2, T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by spec · **Decided:** 2026-12-06
**Answer (user):** A, by the user, 2026-12-06: after the user merges core-0-6-2's PR, the release lands on its own `ship/release-0-6-2` cut from `origin/main`, as its own small PR (0.6.1's shape).
**Unblocked:** T2, T3
**Why it matters now:** release-check builds from the committed head, and the tarball is built once (R11). A release
cut from a branch that changes afterwards leaves a stale tarball.
**Context:**
- core-0-6-2 is done on `ship/core-0-6-2` (16/16 tasks, 126 commits, pushed), not yet merged (`kit-status core-0-6-2`).
- 0.6.1 was cut on `ship/release-0-6-1` from main after core-0-6-1 merged: one commit, `a653147`, PR #28.
- 0.6.0 was cut on a branch stacked on its feature's ship branch (PR #26).
- `tools/make-release.sh` won't overwrite a tarball without `--force` (AGENTS.md).
**Options:**
  A. After you merge core-0-6-2: `ship/release-0-6-2` from `origin/main`, its own small PR (0.6.1's shape). The
     tarball is exactly main's code; the release waits on your merge.
  B. Now: `ship/release-0-6-2` stacked on `ship/core-0-6-2` at `b62a6ed`, merged after it. Starts today; a change to
     core-0-6-2's PR means a rebase and a rebuilt tarball.
  C. The release commit on `ship/core-0-6-2` itself, one PR. No wait, but any review fix there means a rebuild.
**Recommendation:** A because the tarball then matches main exactly, as 0.6.1's did. Confidence: medium.
  What would change it: wanting 0.6.2 before core-0-6-2 merges, for the work kit's notifier fixes.
  If it turns out wrong: switch to B, about one session; nothing is built yet.
**Timeline impact:** A: starts after your merge. B and C: today.

### D-2: Target dates for release-0-6-2's two milestones, or none?   [blocks: release-0-6-2 Milestones table]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by spec · **Decided:** 2026-12-06
**Answer (user):** A, by the user, 2026-12-06: no dates; both milestone targets stay `none`.
**Unblocked:** release-0-6-2 Milestones table
**Why it matters now:** the Milestones table needs a target or `none` for each row, and kit-status forecasts against
it. No date has been given for this release.
**Context:**
- M1: spec approved, D-1 and D-2 answered. M2: release-check PASS 0.6.2 and the tarball built, the release branch
  ready for your PR (requirements.md, Milestones).
- core-0-6-2's M2 target, 2026-12-05, has passed with its tasks done (`kit-status core-0-6-2`).
- Roadmap's critical path runs REL-0.6.2 → IA-7 (`docs/specs/roadmap-1-0/plan.md`), so 0.7.0 waits on this.
- Under D-1 A, M2 can't start before you merge core-0-6-2's PR.
- Guess: three size-S tasks; kit-status' rate is 18.7 points a day, so the work is well under a day, plus
  release-check's run of the whole suite.
**Options:**
  A. No dates: both targets `none`.
  B. M1 2026-12-06 and M2 2026-12-07 (a guess: one day after approval, and after your merge under D-1 A).
  C. Dates you name.
**Recommendation:** A because under D-1 A, M2 waits on your merge, and only you know its date. Confidence: medium.
  What would change it: a date the work kit needs 0.6.2 by, since it waits on the notifier fixes.
  If it turns out wrong: kit-status shows no slip; add dates later by editing the table and running kit-status sync.
**Timeline impact:** none for any option; dates change only what kit-status reports.
