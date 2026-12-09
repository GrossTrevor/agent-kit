# Decisions — core-0-8-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-8-0`.

### D-1: What budget should campaign core-0-8-0 have?            [blocks: moab approve core-0-8-0, S1's preflight]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A: 8 days, 10 hours a night, no dollar caps. By the user.
**Unblocked:** S1's preflight
**Why it matters now:** preflight refuses a stage once the days or the money run out, so the budget decides how many spilled nights the campaign can absorb before it stops itself.
**Context:**
- campaign.md "## Stages": six one-night stages, S1 on 2026-12-10 to S6 on 2026-12-15 (roadmap-1-0 D-5 A).
- core-0-7-0's final report (`.agent/moab/archive/core-0-7-0/final-report.md`): 4 planned stages became 8 runs, finished on day 3 of 7 with 10 hours a night and no dollar caps.
- core-0-8-0-install D-1 A puts two extra review rounds by day; S3 to S6's specs are still to be written by day.
**Options:**
  A. 8 days, 10 hours a night, no dollar caps: six nights plus two spare, as 0.7.0 ran.
  B. 10 days, 10 hours a night, no dollar caps: four spare nights; a slip shows later.
  C. 7 days, 10 hours a night: one spare night; the campaign stops after a second spill.
**Recommendation:** A because 0.7.0 needed its spare nights only for stages split at the check-in, and two spare nights cover one split each for the two riskiest stages (S4, S5). Confidence: medium.
  What would change it: a stage needing two extra runs, or a spec for S3 to S6 slipping a day.
  If it turns out wrong: preflight FAILs on days left; a re-plan adds days and the user approves campaign.md again.
**Timeline impact:** none for A or B (0.8.0 earliest 2026-12-16 either way); C risks stopping before S6.

### D-2: Should campaign core-0-8-0 have a check-in every morning, or allow one unattended night after a clean one?            [blocks: moab approve core-0-8-0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A: a check-in every morning (UNATTENDED_NIGHTS: 1). By the user.
**Unblocked:** moab approve core-0-8-0
**Why it matters now:** campaign.md's Options line is read at approval; `UNATTENDED_NIGHTS: 2` lets moab start a night without a check-in after a clean night.
**Context:**
- campaign.md "## Scope limits": the user applies S4's and S5's pinned text, with its render sums, at the check-in before those nights (roadmap-1-0 D-5 A), and each stage's locked fixture lines go in at the check-in before it.
- S3 to S6's specs are written and approved by day, before their nights; a stage without an approved, planned spec doesn't start.
- core-0-7-0 ran `UNATTENDED_NIGHTS: 1` and every night had a check-in (its final report).
**Options:**
  A. 1: a check-in every morning (the locked default).
  B. 2: one night in two may skip the check-in after a clean night; in practice only S2 to S3 could, since S3 needs its spec and S4 and S5 need attended edits.
**Recommendation:** A because almost every night needs the user at a check-in anyway (a spec approval, a locked edit or pinned text), so B saves little and drops a review of the night before. Confidence: high.
  What would change it: S3 to S6's specs all approved early, with no locked edits.
  If it turns out wrong: a night waits on a check-in that could have been skipped; a re-plan sets 2.
**Timeline impact:** none for either option.
