# Decisions — core-pipeline

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-pipeline`.

### D-1: Should each core-pipeline id be tests-then-code in one Hawthorne task, since tasks.md's test-only T1 and T3 can't pass alone?   [blocks: core-pipeline T1-T7, S3a prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-18 by web-planner · **Decided:** 2026-11-18
**Answer (user):** A: keep the seven ids in order; each id is its own tests (a new test file), then its code, as plan.md lists (WORKFLOW-RULES moves to T3, the all-template test to T7). tasks.md's lines are updated to match. Chosen by the user at the 2026-11-18 check-in, as core-verify D-2: A.
**Unblocked:** core-pipeline, T1-T7, S3a, prep
**Why it matters now:** T1 and T3 commit only tests that stay red until a later id. Hawthorne needs fast to pass on the stage branch after every task, so both would park, and everything behind them would wait.
**Context:**
- Hawthorne runs the verify and `agent-verify fast` after each merge (`skills/hawthorne/SKILL.md:116-118`) and refuses a line that isn't a pass (`lib/hawthorne/run.sh:408`).
- core-verify D-2 (A) settled the same problem: ids kept, each one tests-then-code.
- No agent can edit a test that's already on the branch HEAD (journal, S2g).
**Options:**
  A. Keep the seven ids in order, each a test-writer step and then an implementer step. WORKFLOW-RULES moves to T3 and the all-template test to T7. plan.md is written this way, and tasks.md gets updated.
  B. Keep tasks.md's split. T1 and T3 park, and S3a does nothing more for this spec.
  C. Defer: S3a runs plan.md as written (A).
**Recommendation:** A, because it lets the spec run tonight and repeats your core-verify choice. Confidence: high.
  What would change it: wanting tests reviewed before any code is written. If it turns out wrong: each id still commits its tests separately and first, so they can be reviewed on their own.
**Timeline impact:** A: none. B: S3a delivers no core-pipeline work, and S3b and S4a each slip about a night.
