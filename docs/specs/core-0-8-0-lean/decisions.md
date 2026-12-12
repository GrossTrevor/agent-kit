# Decisions — core-0-8-0-lean

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-8-0-lean`.

### D-1: Add `TASK_SIZE_NOTE` to the locked list of WORKFLOW-RULES' keys, and move the rules line into T1?   [blocks: T5, T6, R5, R14]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-12 by planner · **Decided:** 2026-12-12
**Answer (user):** A (the user, 2026-12-12 check-in): T1's patch also changes rules/WORKFLOW-RULES.md:34 to "Small tasks ({{TASK_SIZE_NOTE}})" and adds TASK_SIZE_NOTE to tests/test-pipeline-rules.sh's key list. T6 no longer owns WORKFLOW-RULES.md.
**Unblocked:** R5, R14
**Why it matters now:** R5 renders "Small tasks ({{TASK_SIZE_NOTE}})" in WORKFLOW-RULES, but a locked test pins the exact set of keys that file names, so T6 can't land it.
**Context:**
- `tests/test-pipeline-rules.sh:176-180` asserts WORKFLOW-RULES.md names exactly 16 keys. On the scratch copy (T1 applied, line 34 changed), it fails 1 of 133 checks. design §1 said no test pins the line; none pins "~200 lines", but this pins the key set.
- If the locked list gains the key while the line is still T6's, the test fails from T1 until T6, turning `fast` red for T3 and T4.
**Options:**
  A. T1's patch also changes `rules/WORKFLOW-RULES.md:34` and adds `TASK_SIZE_NOTE` to the list at `:176-178`. Both pass at once at the default; T6 no longer owns WORKFLOW-RULES.md.
  B. WORKFLOW-RULES keeps "~200 lines" in S5; R5's second half and R14's WORKFLOW-RULES half become a known limit and a backlog follow-up.
  C. defer: the night does B.
**Recommendation:** A because it is a one-line source edit and a one-word list edit, applied attended with T1. Confidence: high.
  What would change it: the user wanting T1's patch frozen as reviewed today.
  If it turns out wrong: `test-pipeline-rules.sh` fails at T1's verify; reverting is two lines.
**Timeline impact:** A none; B none (R5 partly deferred to a later release); C none.

### D-2: R13's workspace WARN needs two locked-test edits: make them with T1, or ship B-102's docs alone in S5?   [blocks: T5, T6, R13]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-12 by planner · **Decided:** 2026-12-12
**Answer (user):** B (the user, 2026-12-12 check-in): S5 ships R12's ADAPTER.md and MIGRATION.md guidance only. R13's kit-info health WARN is deferred to a backlog follow-up whose locked edits (tests/test-review-keys-0-8-0.sh, tests/test-kit-health-precommit.sh) come at a later check-in; core-0-8-0-review D-1 B's condition (no locked edit) holds.
**Unblocked:** T5, T6, R13
**Why it matters now:** core-0-8-0-review D-1 B chose the WARN "with no locked edit"; that turns out impossible, because the workspace mock as committed is exactly the case R13 warns.
**Context:**
- The workspace mock is `multi-repo-workspace` with the default `SECOND_OPINION_CMD` (no `<repo>`), so R13 WARNs on it. tasks.md T5's "both mocks as committed print no line" contradicts R13.
- A trial WARN on the scratch copy fails 7 checks in `tests/test-review-keys-0-8-0.sh:338-356` (no SECOND_OPINION line, same output).
- `tests/test-kit-health-precommit.sh:1013-1018` compares workspace health with a pinned `kit-info`: 2 checks fail with the trial WARN.
**Options:**
  A. T1's patch also makes both locked tests drop a `WARN adapter SECOND_OPINION_CMD` line before comparing. T6 adds the WARN; T5 pins it.
  B. Keep D-1 B's "no locked edit": S5 ships R12's ADAPTER.md and MIGRATION.md sentences only; the WARN becomes a backlog follow-up whose locked edits come at a later check-in.
  C. defer: the night does B.
**Recommendation:** B because the docs carry the fix, and D-1 B's condition was the user's. Confidence: medium.
  What would change it: the user wanting the health check in 0.8.0 more than a small T1.
  If it turns out wrong: a workspace kit misses the warning until the follow-up; cost is one more task later.
**Timeline impact:** A none if added today; B none; C none.
