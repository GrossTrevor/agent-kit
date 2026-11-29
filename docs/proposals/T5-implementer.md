### D-T5-1: What does the lead do with a failed in-place attempt's commits?            [blocks: none]  [reversible: yes]
**Why it matters now:** In place, a failed task leaves its test(...) and any partial feat(...) commits on the ship branch. The in-place Hawthorne text only says "a retry starts on the ship branch from what the failed attempt committed: look at it first". If nobody decides, the lead improvises per run.
**Context:** requirements.md, design.md and decisions.md of core-pipeline-places say nothing about failed attempts (grep for retry, failed attempt, partial found nothing). In worktree mode a failed attempt's branch is simply not merged. The test guard's HEAD lock means a retry's test-writer cannot rewrite the committed tests; the implementer must build on the partial feat commit or add a follow-up commit.
**Options:**
  A. Keep the wording (look first, build on it) — no history rewrite, ship branch keeps failed commits; the final diff is still correct.
  B. Reset the ship branch to the last done task's commit before each retry — clean history, but rewrites commits and would drop the locked test commit (re-committing it is a test edit).
  C. defer — option A stays.
**Recommendation:** A because B conflicts with the HEAD lock. Confidence: medium. What would change it: a spec rule on history cleanliness. If wrong: the failed commits are visible in the ship branch log; squash at review.
**Timeline impact:** none for each option.
