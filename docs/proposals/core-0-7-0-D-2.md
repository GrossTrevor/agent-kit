### D-2: Should campaign core-0-7-0 run its stages by night only, or by day and night?   [blocks: campaign]  [reversible: yes]
**Why it matters now:** the cadence sets the dates in campaign.md and when S2's and S3's specs must be approved.
**Context:**
- Today is Sunday 2026-12-06; core-0-7-0-status' M1 targets 2026-12-09, and so does the roadmap's v0.7.0 (`docs/specs/roadmap-1-0/requirements.md`).
- core-0-4-0 ran by day and night (its D-4 A) and spilled into extra runs four times (`docs/specs/core-0-4-0/campaign.md`).
**Options:**
  A. Nights only: 0.7.0 around Thursday 2026-12-10 at the earliest; specs get written while runs build.
  B. Day and night: done around 2026-12-08 if nothing spills; S2's and S3's specs approved Monday morning, with no slack.
  C. Defer: the default is A.
**Recommendation:** A because spills have been the norm, and B leaves no time to write specs. Confidence: medium.
  What would change it: the 2026-12-09 date mattering more than a calm pace.
  If it turns out wrong: a check-in adds a day run.
**Timeline impact:** A: release about a day after 2026-12-09. B: on the date, if nothing spills.
