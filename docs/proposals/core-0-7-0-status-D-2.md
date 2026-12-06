### D-2: What target date should core-0-7-0-status's one milestone (merged to main) have?   [blocks: spec]  [reversible: yes]
**Why it matters now:** the target decides whether kit-status calls this spec on track or at risk, and I can't invent a date you didn't give.
**Context:**
- The roadmap targets 2026-12-09 for all of v0.7.0, as an estimate (`docs/specs/roadmap-1-0/requirements.md`, Milestones).
- This spec is about 13 points; repo D-9 put v0.7.0 at about 25, with IB-7, IB-5, IB-12 and REL-0.7.0 still to spec.
- Today is 2026-12-06; recent stages took a night plus a fix round each.
**Options:**
  A. 2026-12-09, the roadmap's date. The rest of v0.7.0 likely slips, and kit-status shows it.
  B. `none`: no at-risk warnings for this spec.
  C. Defer: the spec keeps A's table until you edit it and run `kit-status sync`.
**Recommendation:** A because it reuses a date you set, and kit-status flags at once if it can't hold. Confidence: medium.
  What would change it: wanting 12-09 kept for the whole release, so this spec needs an earlier date only you can pick.
  If it turns out wrong: an at-risk line; moving it is one table edit and a sync.
**Timeline impact:** none for any option; the date only changes what kit-status reports.
