# Decisions — core-0-8-0-install

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-8-0-install`.

### D-1: What target dates should core-0-8-0-install's two milestones have?            [blocks: spec approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A: M1 2026-12-10, M2 2026-12-13. By the user.
**Unblocked:** spec approval
**Why it matters now:** `kit-status` forecasts and flags overdue milestones from these dates, and the spec can't be approved with targets nobody chose.
**Context:**
- requirements.md "## Milestones": M1 spec approved with the S2 fixture lines in place; M2 merged into main after both extra review rounds.
- roadmap-1-0 D-5 A: S2 is the second night (2026-12-11 if S1 runs on 2026-12-10), with no dependency on S1, and its extra rounds run by day while S3 and S4 run at night.
- T2 and T4 each change the installer: one extra review round each (AGENTS.md, "Rules for changes"; the user's 0.8.0 constraints).
**Options:**
  A. M1 2026-12-10, M2 2026-12-13: S2 the night of 2026-12-11, then one extra round on 2026-12-12 and one on 2026-12-13.
  B. M1 2026-12-10, M2 2026-12-12: both extra rounds on one day; tight if either finds something.
  C. No dates: both milestones target none; no forecast and no overdue flags.
**Recommendation:** A because it budgets one day per extra round and still lands before release-0-8-0's night. Confidence: medium.
  What would change it: S1 or S2 moving a night (then both dates move with it).
  If it turns out wrong: `kit-status` shows M2 at risk; edit the table's targets.
**Timeline impact:** none for any option; the dates only describe the plan.
