### D-?: May /onboard write E2E_FRAMEWORK into a repo's config without asking, when the kit's default and the detected surface agree?   [blocks: core-pipeline T6; capability-slots T7, T8]  [reversible: yes]
**Why it matters now:** the two S3 specs say opposite things for the same onboarding step, and the onboard template core-pipeline writes in T6 needs one.
**Context:**
- core-pipeline R15: the agent writes `E2E_FRAMEWORK` only after the user answers the e2e brief.
- capability-slots R30: when the slot is filled only by the kit's default and `kit-info slots suggest e2e` agrees, write it without asking and say so in the hand-off; otherwise file the brief.
- Nothing new runs either way: the kit's default already fills the slot. Writing it pins the choice, so a later kit default doesn't move it.
- Onboarding stages its files and commits nothing; the user sees the staged line (web kit onboard step 9).
**Options:**
  A. capability-slots R30: write when they agree, name it in the hand-off; brief otherwise. One question fewer in the common case.
  B. core-pipeline R15: always file the brief and wait. Every onboarding asks, even when the answer is obvious.
  C. Write nothing when they agree (the kit default fills the slot); brief only when unfilled or they disagree. Nothing pinned.
**Recommendation:** A, because the user still reviews the staged line, and it saves a question. Confidence: medium.
  What would change it: wanting every committed config line to come from an answer. If it turns out wrong: the user deletes one staged line.
**Timeline impact:** none for any option.
