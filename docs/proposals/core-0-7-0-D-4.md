### D-4: Should campaign core-0-7-0 check in every morning, or allow one unattended night after a clean one?   [blocks: campaign]  [reversible: yes]
**Why it matters now:** `UNATTENDED_NIGHTS` goes in campaign.md's Options, which the user approves before S1.
**Context:**
- Moab is experimental; `UNATTENDED_NIGHTS: 2` skips at most one check-in, and only after a clean night (`skills/moab/SKILL.md`).
- Every stage here starts from main after the user merges the stage before (campaign D-2 A).
**Options:**
  A. A check-in every morning (`UNATTENDED_NIGHTS: 1`).
  B. `UNATTENDED_NIGHTS: 2`.
  C. Defer: the default is A.
**Recommendation:** A because each stage waits on a merge anyway. Confidence: high.
  What would change it: stacking stages on unmerged branches.
  If it turns out wrong: a check-in changes the option and the user re-approves.
**Timeline impact:** none.
