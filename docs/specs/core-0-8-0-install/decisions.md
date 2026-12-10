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

### D-2: Where does INSTALL_EXTRA_RULES go in KA_KEYS, and how does it reach the stage branch so fast is green for T2?            [blocks: S2 prep, T2, T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by planner · **Decided:** 2026-12-09
**Answer (user):** A: the key after ENABLE_EXCLUDES (fixture line 92). The user's test(T3) adds the fixture lines there, then the lead commits feat(T4) registering the key with its ADAPTER.md and MIGRATION.md rows at the check-in. By the user.
**Unblocked:** S2 prep, T2, T4
**Why it matters now:** design.md puts the key after `INSTALL_CODEX_RULES` (fixture line 89), which a locked test pins, and the key lands with T4, the second task: T2 and T4 would both park on `fast`.
**Context:**
- `tests/test-install-keys.sh:82-83` pins the twelve keys after `REQUIRED_TOOLS`. Scratch copy of cd05bd5 with design.md's placement: 1 of 189 fails.
- The fixture lines alone: `tests/test-kit-info.sh` fails 3 of 178.
- The key after `ENABLE_EXCLUDES` (fixture line 92) with ADAPTER.md and MIGRATION.md rows: both pass, and so does the whole `tests/run.sh`, 305 of 305.
- S1 appends its key last, so line 92 merges cleanly. Precedent: core-0-8-0-verify D-3 A.
**Options:**
  A. At the check-in the user's `test(T3)` adds the line after `ENABLE_EXCLUDES`; the lead's `feat(T4)` registers the key there, with both doc rows. T4 does the rest tonight, the web mock's line included.
  B. design.md's placement, plus a user edit to the locked test-install-keys.sh (its key list and "twelve").
  C. Defer: T2 parks on `fast`.
**Recommendation:** A because it needs no locked edit beyond the two fixture lines and keeps tasks.md's order. Confidence: high.
  What would change it: a ruling that no code lands outside a night task.
  If it turns out wrong: revert the one commit; T4 adds the same lines tonight.
**Timeline impact:** A: none. B: none, one more locked edit. C: S2 and M2 move a night.
