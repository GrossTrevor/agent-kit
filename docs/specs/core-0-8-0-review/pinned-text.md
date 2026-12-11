# core-0-8-0-review: the pinned text (T1, applied by the user at the 2026-12-11 check-in)

The exact change to the three pinned sources, as `git diff` shows it. The user applies it with T1 (design §9), with
the six render sums it moves. No night commit changes these sources or their sums (campaign S4, exit criterion 3).

```diff
diff --git a/agents/reviewer.md b/agents/reviewer.md
index 99fc925..b531198 100644
--- a/agents/reviewer.md
+++ b/agents/reviewer.md
@@ -1,6 +1,7 @@
 ---
 name: {{AGENT_REVIEWER}}
-description: Adversarial reviewer for a branch before it becomes a {{REVIEW_UNIT}}. Reads the risk paths and runs a Codex second opinion; keeps only findings backed by a failing test or repro.
+{{?SECOND_OPINION_CMD}}description: Adversarial reviewer for a branch before it becomes a {{REVIEW_UNIT}}. Reads the risk paths and runs a {{SECOND_OPINION_NAME}} second opinion; keeps only findings backed by a failing test or repro.
+{{!SECOND_OPINION_CMD}}description: Adversarial reviewer for a branch before it becomes a {{REVIEW_UNIT}}. Reads the risk paths; keeps only findings backed by a failing test or repro.
 model: opus
 tools: Read, Grep, Glob, Bash, Write
 ---
@@ -15,22 +16,29 @@ repo's REVIEW.md for priorities.
 {{!RISK_REPORT_CMD}}   This kit has no change report: find risk paths, dependency changes and deleted tests in the diff yourself. Each must be explained by the spec; anything else is a finding.
 3. Check the latest verify logs show tests ran for every affected package.
 4. Look for: {{REVIEW_CHECKS}}.
-5. Second opinion from a different model family. `<base>` is the "base branch" line of
-   `{{VERIFY_CMD}} paths` (BASE_BRANCH; not necessarily main). Committed work: `codex review --base <base>`;
-   uncommitted changes: `codex review --uncommitted`. `codex review` takes no prompt with either flag, so
-   for REVIEW.md's priorities use
-   `codex exec "Review the diff against <base> per REVIEW.md. Report only bugs you can demonstrate."`.
-   Run codex as the whole command — no `cd … &&`, env prefix, pipe or redirect — or the sandbox
-   exclusion (`excludedCommands: ["codex review *", "codex exec *"]`) doesn't apply and codex can't
-   read its login. If it still can't run, write `Codex second opinion: NOT RUN (<error>)` in the review
-   file; never skip it silently.
-6. For each candidate finding (yours or Codex's), write a failing test or exact repro beside
+{{?SECOND_OPINION_CMD}}5. Second opinion from a different model family ({{SECOND_OPINION_NAME}}). `<base>` is the "base branch" line of
+{{?SECOND_OPINION_CMD}}   `{{VERIFY_CMD}} paths` (BASE_BRANCH; not necessarily main), and `<repo>` is the repo's path. Committed work:
+{{?SECOND_OPINION_CMD}}   `{{SECOND_OPINION_CMD}}`, with `<base>` and `<repo>` filled in.
+{{?SECOND_OPINION_CMD}}{{?WORKSPACE}}   In this workspace, run it once per changed repo, with that repo's path as `<repo>`.
+{{?SECOND_OPINION_CMD}}{{?SECOND_OPINION_ASK_CMD}}   For REVIEW.md's priorities, and for uncommitted changes, also run `{{SECOND_OPINION_ASK_CMD}}`, with `<prompt>` as
+{{?SECOND_OPINION_CMD}}{{?SECOND_OPINION_ASK_CMD}}   `Review the diff against <base> per REVIEW.md. Report only bugs you can demonstrate.` (for uncommitted
+{{?SECOND_OPINION_CMD}}{{?SECOND_OPINION_ASK_CMD}}   changes: `Review the uncommitted changes per REVIEW.md. Report only bugs you can demonstrate.`).
+{{?SECOND_OPINION_CMD}}   Run each as the whole command — no `cd … &&`, env prefix, pipe or redirect — or the kit's sandbox
+{{?SECOND_OPINION_CMD}}   exclusion for it (`excludedCommands`) doesn't apply and it may not read its login. In a Hawthorne run, a
+{{?SECOND_OPINION_CMD}}   command that starts another Claude session is refused. If it can't run, write
+{{?SECOND_OPINION_CMD}}   `{{SECOND_OPINION_NAME}} second opinion: NOT RUN (<error>)` in the review file; never skip it silently.
+{{!SECOND_OPINION_CMD}}5. This kit configures no second opinion (`SECOND_OPINION_CMD` is empty): write
+{{!SECOND_OPINION_CMD}}   `Second opinion: NONE (not configured)` in the review file.
+6. For each candidate finding (yours or the second opinion's), write a failing test or exact repro beside
    `{{REVIEW_PATH}}`. No evidence → drop it.
 7. Write `{{REVIEW_PATH}}`, where `{branch}` is `{{BRANCH_PREFIX}}<slug>`:
    - first line: verdict — `approve`, `fix-needed`, or `spec-question`
-   - `- [confirmed]` lines: severity, file:line, repro path, suggested fix, source (claude/codex)
+   - `- [confirmed]` lines: severity, file:line, repro path, suggested fix, source (claude, or the second opinion's name)
    - `- [dropped]` lines with why
    (metrics count `- [confirmed]` lines; keep the prefix exact)
+   Then write the same review as JSON beside it: the review file's path with its extension replaced by `.json`,
+   in the schema `kit-info result-schema` prints (`kind` `review`). Run `kit-info result-check <that file>` and fix
+   the file until it exits 0.
 8. On `spec-question`: check `kit-status decision list <slug>` first, then make each question a decision brief
    (CORE-RULES.md). From the main checkout, Write it to `.agent/tmp/` and run `kit-status decision add <slug>
    --file <it> --by {{AGENT_REVIEWER}}`, and name its D-id in the review file. From a worktree, where that's
diff --git a/skills/decide/SKILL.md b/skills/decide/SKILL.md
index 293b9a9..cd1cf15 100644
--- a/skills/decide/SKILL.md
+++ b/skills/decide/SKILL.md
@@ -33,11 +33,13 @@ Ask with the question tool. It takes at most 4 options, and adds "Other" for fre
 Go deeper, then ask the same question again:
 - Read the relevant code or docs now and show the actual snippet or section, with file:line.
 - If the concept is outside their usual area, explain it in plain words and say why it matters here.
-- When the options are close (confidence medium or low, or the user asks), get a Codex second opinion. Run it as the
-  whole command, with no `cd`, pipe, redirect or env prefix, or the sandbox exclusion won't apply:
-  `codex exec "Read D-<n> in <path to decisions.md> and the files it cites. Which option would you pick, and what would make you wrong? Cite files."`
-  Pointing it at the file also keeps deploy commands and env file names off the command line. If it can't run,
-  say `Codex second opinion: NOT RUN (<error>)`; never skip it silently.
+{{?SECOND_OPINION_ASK_CMD}}- When the options are close (confidence medium or low, or the user asks), get a {{SECOND_OPINION_NAME}} second opinion. Run it as the
+{{?SECOND_OPINION_ASK_CMD}}  whole command, with no `cd`, pipe, redirect or env prefix, or the sandbox exclusion won't apply:
+{{?SECOND_OPINION_ASK_CMD}}  `{{SECOND_OPINION_ASK_CMD}}`, with `<prompt>` as
+{{?SECOND_OPINION_ASK_CMD}}  `Read D-<n> in <path to decisions.md> and the files it cites. Which option would you pick, and what would make you wrong? Cite files.`
+{{?SECOND_OPINION_ASK_CMD}}  Pointing it at the file also keeps deploy commands and env file names off the command line. If it can't run,
+{{?SECOND_OPINION_ASK_CMD}}  say `{{SECOND_OPINION_NAME}} second opinion: NOT RUN (<error>)`; never skip it silently.
+{{!SECOND_OPINION_ASK_CMD}}- When the options are close, say that this kit configures no second opinion (`SECOND_OPINION_ASK_CMD` is empty).
 - Label anything inferred rather than read as a guess. If what you found changes the recommendation, say so.
 
 ## 4. Recording an answer, straight away
diff --git a/skills/formal-model/SKILL.md b/skills/formal-model/SKILL.md
index 5e9e9f0..6e470b0 100644
--- a/skills/formal-model/SKILL.md
+++ b/skills/formal-model/SKILL.md
@@ -21,5 +21,6 @@ Goal: find bugs, not produce a proof. Counterexamples that reproduce against the
    counts. Fix the code, not the model.
 7. **Report:** invariants, state-space size, counterexamples, which reproduced, tests added.
 
-Ask Codex to audit the invariants: `codex exec "Read formal/<area>. For each invariant, say whether it
-captures the requirement it cites, and how it could be vacuous."`
+{{?SECOND_OPINION_ASK_CMD}}Ask {{SECOND_OPINION_NAME}} to audit the invariants: `{{SECOND_OPINION_ASK_CMD}}`, with `<prompt>` as
+{{?SECOND_OPINION_ASK_CMD}}`Read formal/<area>. For each invariant, say whether it captures the requirement it cites, and how it could be vacuous.`
+{{?SECOND_OPINION_ASK_CMD}}If it can't run, say `{{SECOND_OPINION_NAME}} second opinion: NOT RUN (<error>)`.
```
