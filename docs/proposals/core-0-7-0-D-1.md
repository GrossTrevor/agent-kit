### D-1: Which stages should campaign core-0-7-0 run for v0.7.0?   [blocks: campaign]  [reversible: yes]
**Why it matters now:** campaign.md's Stages section can't be written until the split is chosen, and two v0.7.0 rows can't run overnight here.
**Context:**
- v0.7.0's other rows: IB-7 M, IB-5 M, IB-12 L, IB-12.1 S, FB-6 S, IA-3 S, REL-0.7.0 S (`docs/specs/roadmap-1-0/plan.md`).
- IB-12 sits in the same kit-status files as core-0-7-0-status (roadmap plan.md, 0.7.0).
- FB-6 reads two project repos' `.agent/`; IA-3 is setup on the user's machine (roadmap rows).
**Options:**
  A. Four stages: S1 core-0-7-0-status, S2 IB-7 and IB-5, S3 IB-12 and IB-12.1, S4 the release; FB-6 and IA-3 by hand.
  B. Three stages, the release folded into S3: one run fewer, a much fuller S3.
  C. Defer: the default is A.
**Recommendation:** A because IB-12 is an L, and a release on top of it would likely spill. Confidence: medium.
  What would change it: a hard date that needs one run fewer.
  If it turns out wrong: a check-in merges S4 into S3, or splits S3.
**Timeline impact:** A: four nights. B: three, if S3 doesn't spill.
