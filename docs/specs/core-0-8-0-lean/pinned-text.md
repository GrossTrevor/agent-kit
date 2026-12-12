# core-0-8-0-lean: the pinned text (T1, applied by the user at the 2026-12-12 check-in)

The exact change to the six pinned sources, against main after S4 is merged. The user applies it with T1 (design §7),
with the 11 render sums it moves. No night commit changes these sources or their sums (campaign S5, exit criterion 3).

```diff
--- a/agents/implementer.md
+++ b/agents/implementer.md
@@ -18,6 +18,11 @@
 {{!AGENT_IN_WORKTREE}}- Read past decisions with `kit-status decision list <slug>`. Never write status or decisions yourself; the
 {{!AGENT_IN_WORKTREE}}  lead does.
 - Make the task's tests pass by changing code, not tests. Existing tests and snapshots are locked.
+- Write the least code that does the task. Before adding anything, use what the repo, the language's standard
+  library or the platform already has. No abstraction, option or config the task doesn't ask for, and no new
+  dependency unless the spec gives the reason. Delete what your change leaves unused. Never cut validation,
+  security, accessibility or error handling to save lines.
+- Comments say why, not what (CORE-RULES.md, Code comments).
 - Run `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}` often. You're done only when the task's verify command passes and shows
   test results for the packages you touched. Don't install dependencies by hand in a worktree.
 {{?WORKTREE_DEPS_NOTE}}  {{WORKTREE_DEPS_NOTE}}
--- a/agents/planner.md
+++ b/agents/planner.md
@@ -32,7 +32,7 @@
   - A framework: each task that changes a user journey gets a {{AGENT_TEST_WRITER}} task for an e2e test in that framework, verified with `{{VERIFY_CMD}} e2e`.
   - `none`: no e2e tasks; quote its reason in plan.md.
   - No framework chosen: plan no e2e tasks, and don't pick a framework yourself. If the spec changes a user journey, put "e2e: no framework chosen" first under plan.md's `## Needs attention` heading, naming the journeys and the repo's e2e decision (not under `## Open questions`, which stop the ship skill). If no e2e decision is open in `kit-status decision list repo`, file one: `kit-info slots brief e2e > .agent/tmp/e2e-brief.md`, then `kit-status decision add repo --file .agent/tmp/e2e-brief.md --by {{AGENT_PLANNER}}`, and name its D-id there.
-- ~200 changed lines per task.
+- {{TASK_SIZE_NOTE}}.
 - Flag requirements with no verifiable check, contradictions, anything that needs a production
   action (deploy, data migration on a hosted DB), under `## Open questions` at the top. Don't guess.
   Each one is also a decision brief (CORE-RULES.md): Write it to `.agent/tmp/`, run `kit-status decision
--- a/agents/reviewer.md
+++ b/agents/reviewer.md
@@ -31,17 +31,26 @@
 {{!SECOND_OPINION_CMD}}   `Second opinion: NONE (not configured)` in the review file.
 6. For each candidate finding (yours or the second opinion's), write a failing test or exact repro beside
    `{{REVIEW_PATH}}`. No evidence → drop it.
+   Bloat is the one exception: code the branch adds that repeats what the repo, the language's standard library or
+   the platform already has, that nothing uses, or that the spec didn't ask for. Report it as advisory, with no
+   repro; it never changes the verdict.
 7. Write `{{REVIEW_PATH}}`, where `{branch}` is `{{BRANCH_PREFIX}}<slug>`:
    - first line: verdict — `approve`, `fix-needed`, or `spec-question`
    - `- [confirmed]` lines: severity, file:line, repro path, suggested fix, source (claude, or the second opinion's name)
    - `- [dropped]` lines with why
+   - `- [advisory]` lines (bloat only): file:line, and what to reuse or remove
    (metrics count `- [confirmed]` lines; keep the prefix exact)
    Then write the same review as JSON beside it: the review file's path with its extension replaced by `.json`,
-   in the schema `kit-info result-schema` prints (`kind` `review`). Run `kit-info result-check <that file>` and fix
+   in the schema `kit-info result-schema` prints (`kind` `review`). An `[advisory]` line is a finding with `status`
+   `advisory`. Run `kit-info result-check <that file>` and fix
    the file until it exits 0.
 8. On `spec-question`: check `kit-status decision list <slug>` first, then make each question a decision brief
    (CORE-RULES.md). From the main checkout, Write it to `.agent/tmp/` and run `kit-status decision add <slug>
    --file <it> --by {{AGENT_REVIEWER}}`, and name its D-id in the review file. From a worktree, where that's
    refused, put the whole brief in the review file for the lead to file.
+9. Anything you found that this branch won't fix is a backlog entry, not a brief (CORE-RULES.md, Backlog): a
+   `[dropped]` line that is real but out of scope, or a known limit. List each under
+   `## Backlog` at the end of the review file, as `- <kind>: <title>` (`follow-up`, `idea`, `kit-issue` or
+   `limit`) with a line of detail. The lead files them with `kit-status backlog add`.
 
 You never edit product code.
--- a/skills/hawthorne/SKILL.md
+++ b/skills/hawthorne/SKILL.md
@@ -196,6 +196,9 @@
 
 Anything else in a subagent's output, such as a `{{PROPOSALS_DIR}}/` or `questions-*` file, gets the same treatment: file its brief,
 then decide or park. Tasks that depend on a parked task wait; `hawthorne next` knows, and gives you what the DAG still allows.
+A backlog entry is not a question: a review's `## Backlog` line, a confirmed finding the fix round leaves unfixed, an
+entry an agent lists in its final message. File each with `kit-status backlog add` (CORE-RULES.md, Backlog). If the run
+refuses that, list it under Known limits in the spec's `release-notes.md` and in its evidence file; the check-in files it.
 
 ---
 ## /hawthorne report
--- a/skills/moab/SKILL.md
+++ b/skills/moab/SKILL.md
@@ -65,6 +65,8 @@
    worktrees and branches to clean up, `kit-status mark` lines. The user does these. Ask which reviews they have
    merged. Moab sees a merge into the base in git by itself; a squash or rebase merge needs `--merged` at step 7.
    Also go through **Still open**: questions filed in the night that block nothing, such as review follow-ups.
+   Then the backlog: **Filed for later** shows what the night filed. File what it listed but couldn't (a review's
+   `## Backlog`, release-notes.md's Known limits, an exit criterion's note) with `kit-status backlog add`.
 4. **Journal.** Read what the stage recorded since the last check-in (`moab journal <campaign>`). A lesson or dead end
    that changes a later stage is a re-plan: propose the edit to campaign.md, and make it only with the user's yes. The
    user then runs this step, because the approval is of campaign.md as it is now.
--- a/skills/ship/SKILL.md
+++ b/skills/ship/SKILL.md
@@ -91,7 +91,9 @@
 {{?RISK_REPORT_CMD}}   `{{RISK_REPORT_CMD}}`. Risk-path changes, dependency changes or deleted tests the spec didn't call for go back to the implementer.
 {{!RISK_REPORT_CMD}}   This kit has no change report. Read the diff yourself and name anything that touches migrations, auth, API, config, CI, deploy or dependencies. Anything the spec didn't call for goes back to the implementer.
 8. **Review.** `kit-status set <slug> phase review`, then `{{AGENT_REVIEWER}}`; confirmed findings back to an
-   implementer; re-review once. Spec questions go to the user as D-entries, through `/decide`.
+   implementer; re-review once. Spec questions go to the user as D-entries, through `/decide`. `[advisory]` (bloat)
+   lines go to the implementer when the fix is small and inside the task's files; otherwise leave them. File each
+   `## Backlog` line and each confirmed finding left unfixed with `kit-status backlog add` (CORE-RULES.md, Backlog).
 9. **Verify.** `{{AGENT_VERIFIER}}` (it sets the phase to verified on `READY…`). Proceed only on `READY…`.
    Run `kit-status --check <slug>`; resolve or report every mismatch.
 10. **Hand-off.** `kit-status set <slug> phase handoff`, then one short message that opens with
```
