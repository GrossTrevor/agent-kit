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

### D-2: Should WORKFLOW-RULES.md's production, data and secrets rules apply in every repo, or only in repos with the kit's enable marker?            [blocks: core-pipeline, T7 review fix]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-19 by hawthorne · **Decided:** 2026-11-19 · **Decided:** 2026-11-19
**Answer (user):** A, confirmed by the user at the 2026-11-19 check-in: WORKFLOW-RULES.md's production, data and secrets rules apply in every repo; only the Definition of done is limited to a repo with the kit's enable marker. design.md's WORKFLOW-RULES header note is updated to match.
**Unblocked:** core-pipeline, T7, review, fix
**Answer (Hawthorne, review in the morning):** Option A. keeps the web kit's meaning (WEB-RULES.md applies its safety rules in every repo) and design.md's "move unweakened"; only the Definition of done stays scoped to enabled repos.
  To reverse: restore line 3 of rules/WORKFLOW-RULES.md to "a repo that has {{ENABLE_MARKER}}" and drop the scope test file added with the fix. (cost: one line and one new test file; no other template depends on the header wording.)
**Unblocked:** core-pipeline, T7, review, fix
**Why it matters now:** design.md:235 limits the whole file to enabled repos, and T3 shipped it that way. When the web kit slims WEB-RULES.md, agents in repos that aren't enabled lose the written rules against deploying, touching hosted DBs, reading env files and pushing.
**Context:** WEB-RULES.md:3 says "every repo here", and only its Definition of done (:12) names `.kit/verify.env`. design.md:391 says these rules "move unweakened". The shell guard enforces the production, DB and secret rules "Everywhere on this machine" (hooks/kit-guard-bash.sh:4). WORKFLOW-RULES is loaded globally, next to CORE-RULES (design.md "Gives").
**Options:**
  A. The header says every repo, and only the Definition of done keeps "In a repo with {{ENABLE_MARKER}}". It matches the source and the guard, and costs one line plus a test.
  B. Keep the scoping as it is. That is shorter, but it loses written safety rules outside enabled repos after slimming.
  C. Defer. The web kit keeps its full WEB-RULES.md until this is decided, so the slimming night is blocked.
**Recommendation:** A, because the design's own security section requires the move to be unweakened, and the guard already treats these rules as machine-wide. Confidence: high. What would change it: a decision that the core's rules should govern only enabled repos. If it turns out wrong: the user restores the scoping line; the cost to undo is one line.
**Timeline impact:** A: none (a one-line fix in S3a). B: none. C: the web kit's slimming waits.
