### D-A: Fix R2-1 and R2-2 (bl_check regressions from the F1-F4 fix round) before S3 merges, or merge as it is?            [blocks: S3 merge]  [reversible: yes]
**Why it matters now:** review-r2.md reads `fix-needed` with both findings open. Merging ships two known `--check` bugs unless S4 fixes them before the tag.
**Context:**
- R2-1, medium (`lib/status/backlog.sh:322`): past 128 KiB of parsed backlog, a clean file reads as "can't be read", exit 1. This repo's 66 entries are about 17 KB as JSON.
- R2-2, low (`:329-335`): an unknown kind hides a bad status in the same entry; release-notes.md's `--check` bullet is false until fixed.
- Filed as B-64 and B-65 (target v0.7.0), and in Known limits. Each fix is a few lines plus a new test file; no locked test changes (review-r2.md).
**Options:**
  A. Fix both before the merge: one small task and a re-review of it.
  B. Merge S3 now; S4 fixes B-64 and B-65 before the tag.
  C. defer — the default is B, with Known limits as written.
**Recommendation:** A because this branch introduced both, in a check every kit runs, and the fixes are small. Confidence: medium.
  What would change it: S4's night is already full; then B.
  If it turns out wrong: A only delays S3's merge. Under B, if S4 drops it, a kit with a large backlog gets a false MISMATCH and exit 1, fixed in a patch.
**Timeline impact:** A moves M2 (2026-12-10) by an hour to a night (a guess). B: none for S3; S4 gains one S task.
