### D-?: tasks.md's seven test-only tasks leave a red test on ship/core-0.3.1 until their pair lands. Should each pair merge together, from one branch?   [blocks: T2 to T15 merges]  [reversible: yes]
**Why it matters now:** T2, T4, T6, T8, T10, T12 and T14 each commit a test that "fails until" the next id (tasks.md). `agent-verify fast` runs every tests/test-*.sh (tests/run.sh:7). So one red test merged on its own makes every other task's fast fail on the integration branch. Under Hawthorne the task parks, because `hawthorne task done` refuses a verify that didn't pass (lib/hawthorne/run.sh:408; skills/hawthorne/SKILL.md:116-118).
**Context:**
- core-verify D-2 (A) and core-pipeline's plan solved the same problem by making each id tests-then-code.
- Here the ids are already paired, so they can stay as they are.
- kit-status --check matches `test(Tn)` and `feat(Tn)` subjects (AGENTS.md), and both shapes keep them.
**Options:**
  A. Pair branches. The test-writer commits `test(T2)` on a pair branch, the implementer adds `feat(T3)` on the same branch, and the lead merges once, after T3's verify. Ids, order and the agent split stay the same. This needs an interactive lead.
  B. Fold each pair into one id, as core-verify D-2 did. It works under /hawthorne, but tasks.md and the index shrink to nine ids.
  C. Merge the red tests and accept a red fast until the implementations land. Every implementation's verify then fails on the other pairs' tests.
  (Default if nobody decides: A, the plan as written.)
**Recommendation:** A, because it keeps tasks.md's ids and subjects, and this spec is being run by an interactive lead in parallel worktrees. Confidence: medium.
  What would change it: running it under /hawthorne; then B. If it turns out wrong: a pair merged red shows in fast at once, and reverting that merge undoes it.
**Timeline impact:** none for A or B. C adds a re-verify of every implementation task.
