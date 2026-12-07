### D-3: What target dates should core-0-7-0-tidy's two milestones have?   [blocks: spec]  [reversible: yes]
**Why it matters now:** the targets decide whether kit-status calls this spec on track or at risk, and I can't invent a date you didn't give.
**Context:**
- Campaign D-8 B, yours: S2 (this spec) runs Tuesday night 2026-12-08, and 0.7.0 lands 2026-12-12 at the earliest, the budget's last day, with no spare night (`docs/specs/core-0-7-0/campaign.md`, Goal).
- A stage needs an approved, planned spec before its prep (campaign Risks, row 3).
- The spec is about 11 tasks, all small or medium; S1c ran 8 tasks in one night.
**Options:**
  A. M1 (approved and planned) 2026-12-08; M2 (merged to main) 2026-12-09, the check-in after S2's night. kit-status flags at once if S2 slips.
  B. `none` for both: no at-risk lines, and the campaign alone tracks the dates.
  C. Defer: the spec keeps A's table until you edit it and run `kit-status sync`.
**Recommendation:** A because both dates follow from D-8 B, which you set. Confidence: high.
  What would change it: moving S2 to another night at Tuesday's check-in.
  If it turns out wrong: an at-risk line in kit-status; moving it is one table edit and a sync.
**Timeline impact:** none for any option; the dates only change what kit-status reports.
