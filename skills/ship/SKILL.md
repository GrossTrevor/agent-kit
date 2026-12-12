---
name: {{SKILL_SHIP}}
{{!AGENT_IN_PLACE}}description: Run an approved spec through the full pipeline (planner, test-writers, parallel implementers in worktrees, change report, Claude + Codex review, verifier) and hand the user an evidence bundle. Never deploys, pushes or opens the review unit.
{{?AGENT_IN_PLACE}}description: Run an approved spec through the full pipeline (planner, test-writers and implementers one task at a time in the main checkout, change report, Claude + Codex review, verifier) and hand the user an evidence bundle. Never deploys, pushes or opens the review unit.
---
# /{{SKILL_SHIP}} <spec slug>

You are the lead: coordination and judgment, not typing code.

{{?WORKSPACE}}{{!AGENT_IN_PLACE}}This repo is a workspace of several git repos. Every git step below (the clean tree, the branch, the worktrees, the merges, the cleanup) happens in each repo the spec changes, never only at the workspace root.
{{?WORKSPACE}}{{?AGENT_IN_PLACE}}This repo is a workspace of several git repos. Every git step below (the clean tree, the branch, each task's commits) happens in each repo the spec changes, never only at the workspace root.

{{!SPECS_UNTRACKED}}1. **Preconditions.** `{{SPECS_DIR}}/<slug>/` exists and the user approved it (otherwise /{{SKILL_SPEC}}). The
{{!SPECS_UNTRACKED}}   repo is kit-enabled (`{{VERIFY_CMD}} paths`; its base branch must resolve, with no warning). The spec and the
{{!SPECS_UNTRACKED}}   kit config (`{{ENABLE_MARKER}}`) are **committed on the base branch** and `git status` is clean: agent
{{!SPECS_UNTRACKED}}   worktrees are made from commits, so anything uncommitted is invisible to them. If not, stop and ask the user
{{!SPECS_UNTRACKED}}   to commit (or to let you).
{{?SPECS_UNTRACKED}}1. **Preconditions.** `{{SPECS_DIR}}/<slug>/` exists in the main checkout and the user approved it (otherwise
{{?SPECS_UNTRACKED}}   /{{SKILL_SPEC}}). Specs are personal in this kit: never commit anything under `{{SPECS_DIR}}/`. Run
{{?SPECS_UNTRACKED}}   `kit-info specs-ignored`. On exit 1, stop: give the user one numbered step for each repo it prints, appending
{{?SPECS_UNTRACKED}}   every line it prints after that repo (relative to the repo, which git needs) to that repo's `.git/info/exclude`
{{?SPECS_UNTRACKED}}   (write an action script when more than one repo needs it).
{{?SPECS_UNTRACKED}}   The repo is kit-enabled (`{{VERIFY_CMD}} paths`; its base branch must resolve, with no warning). The kit config
{{?SPECS_UNTRACKED}}   (`{{ENABLE_MARKER}}`) is **committed on the base branch** and `git status` is clean: agent worktrees are made
{{?SPECS_UNTRACKED}}   from commits, so anything uncommitted is invisible to them. If not, stop and ask the user to commit (or to let
{{?SPECS_UNTRACKED}}   you).
{{?WORKSPACE}}   Check this in each repo, and note the base branch of each repo.
   Run `kit-status init <slug>` and `kit-status sync <slug>`.
   **Resuming** (`{{BRANCH_PREFIX}}<slug>` exists, for example after `/decide`): read `kit-status <slug> --json`,
   switch to `{{BRANCH_PREFIX}}<slug>`, and continue from the first unfinished step. An uncommitted `decisions.md`
   doesn't count against a clean tree. If its open decisions still block the next step, stop and point to `/decide`.
2. **Branch.** Create the integration branch `{{BRANCH_PREFIX}}<slug>` from the base branch.
{{?WORKSPACE}}   Create it in each repo the spec changes, with the same name.
3. **Plan.** Run `{{AGENT_PLANNER}}` (it files open questions as D-entries and sets the phase to planned). Open
   questions: stop, open with `kit-status <slug> --line` and point the user to `/decide <slug>`. Reject plans
{{!SPECS_UNTRACKED}}   where parallel tasks share files. Before any worktree starts, commit `plan.md` and `decisions.md` on
{{!SPECS_UNTRACKED}}   `{{BRANCH_PREFIX}}<slug>` (`docs(<slug>): plan`), or the agents won't see them.
{{?SPECS_UNTRACKED}}   where parallel tasks share files. `plan.md` and `decisions.md` stay in the main checkout and are never
{{?SPECS_UNTRACKED}}   committed: agents read them there.
4. **Interface tasks** (shared types, schemas, migrations, shared packages) first, one at a time:
{{!AGENT_IN_PLACE}}   `{{AGENT_TEST_WRITER}}`, then `{{AGENT_IMPLEMENTER}}`, then merge into `{{BRANCH_PREFIX}}<slug>`.
{{?AGENT_IN_PLACE}}   `{{AGENT_TEST_WRITER}}`, then `{{AGENT_IMPLEMENTER}}`, in place on `{{BRANCH_PREFIX}}<slug>` as step 5 says.
{{?AGENT_BY_PLACE}}   Before each spawn here too, run `kit-info isolation` as step 5's **Where each task runs** says, and follow its
{{?AGENT_BY_PLACE}}   answer: a task it puts in place has nothing to merge.
{{?SPECS_UNTRACKED}}   Every spawn brief, here and below, names the spec by its absolute path: the main checkout's `{{SPECS_DIR}}/<slug>/`.
{{!AGENT_IN_PLACE}}5. **Fan out.** For each ready task: `{{AGENT_TEST_WRITER}}`, then `{{AGENT_IMPLEMENTER}}` (worktrees, background,
{{!AGENT_IN_PLACE}}   at most 5 in flight). Start the next ready task as one finishes. When a test-writer reports a
{{!AGENT_IN_PLACE}}   behaviour-preserving task, run the mutations it lists yourself, after the implementer's change, in
{{!AGENT_IN_PLACE}}   a scratch worktree. Confirm each makes a test fail, then discard the scratch worktree.
{{!AGENT_IN_PLACE}}   With implementers in flight, end your turn and wait for them; don't run `{{VERIFY_CMD}}` on a branch
{{!AGENT_IN_PLACE}}   that's red on purpose.
{{?AGENT_BY_PLACE}}   **Where each task runs.** Before each spawn, run `kit-info isolation <the root of the repo the task changes>`.
{{?AGENT_BY_PLACE}}   On `worktree`, run the task as above, passing `isolation: worktree` on each spawn. On `none`, run it in place,
{{?AGENT_BY_PLACE}}   in the foreground: in that repo's main checkout on `{{BRANCH_PREFIX}}<slug>`, `{{AGENT_TEST_WRITER}}`, which commits
{{?AGENT_BY_PLACE}}   `test(<id>)` before the implementer starts, then `{{AGENT_IMPLEMENTER}}`, which commits `feat(<id>)`, then
{{?AGENT_BY_PLACE}}   `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}`, then `kit-status set <slug> task <id> done --branch {{BRANCH_PREFIX}}<slug>`. An in-place
{{?AGENT_BY_PLACE}}   task waits until every worktree task touching the same repo has merged. Its mutations run on a `cp` copy of
{{?AGENT_BY_PLACE}}   each file, put back after.
{{?AGENT_BY_PLACE}}   In place, before `{{AGENT_IMPLEMENTER}}` starts, check that `git status --porcelain` is empty and, when the
{{?AGENT_BY_PLACE}}   test-writer just ran, HEAD is its `test(<id>)` commit; otherwise (a task whose plan says its tests are already
{{?AGENT_BY_PLACE}}   committed, or a resumed task) its tests are committed at HEAD: a test file left uncommitted isn't locked.
{{?AGENT_IN_PLACE}}5. **One task at a time, in place.** Agents run in the main checkout of each repo the task changes, on
{{?AGENT_IN_PLACE}}   `{{BRANCH_PREFIX}}<slug>`, in the foreground, never in a worktree. For each ready task, in DAG order:
{{?AGENT_IN_PLACE}}   `kit-status set <slug> task <id> start --owner <agent>`; `{{AGENT_TEST_WRITER}}`, which commits `test(<id>)`
{{?AGENT_IN_PLACE}}   before the implementer starts, so the test guard's HEAD lock covers its tests; `{{AGENT_IMPLEMENTER}}`, which
{{?AGENT_IN_PLACE}}   commits `feat(<id>)`; `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}`; then
{{?AGENT_IN_PLACE}}   `kit-status set <slug> task <id> done --branch {{BRANCH_PREFIX}}<slug>`. Then the next ready task.
{{?AGENT_IN_PLACE}}   Before `{{AGENT_IMPLEMENTER}}` starts, check that `git status --porcelain` is empty and, when the
{{?AGENT_IN_PLACE}}   test-writer just ran, HEAD is its `test(<id>)` commit; otherwise (a task whose plan says its tests are already
{{?AGENT_IN_PLACE}}   committed, or a resumed task) its tests are committed at HEAD: a test file left uncommitted isn't locked.
{{?AGENT_IN_PLACE}}   When a test-writer reports a behaviour-preserving task, run the mutations it lists yourself, after the
{{?AGENT_IN_PLACE}}   implementer's change: `cp` each file it names aside, make the change, confirm a test fails, and copy the
{{?AGENT_IN_PLACE}}   file back. Don't run `{{VERIFY_CMD}}` while an agent is still working.
{{!AGENT_IN_PLACE}}   **You keep the status**, here in the main checkout; agents in worktrees can't. For each plan task:
{{!AGENT_IN_PLACE}}   `kit-status set <slug> task <id> start --owner <agent>` when you launch it, and
{{!AGENT_IN_PLACE}}   `kit-status set <slug> task <id> done --branch <its branch>` when it finishes.
{{?AGENT_IN_PLACE}}   **You keep the status**, as above; agents never write it.
   `… block --reason-file <f>` and `… unblock` for anything stuck. A brief in a task's `{{PROPOSALS_DIR}}/`
   or `questions-<task-id>.md`: file it with `kit-status decision add`, then point the user to `/decide`.
{{!AGENT_IN_PLACE}}6. **Integrate.** Merge finished task branches into `{{BRANCH_PREFIX}}<slug>` in DAG order; `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}`
{{!AGENT_IN_PLACE}}   after each merge (dependents of shared packages are checked automatically). Failures go back to
{{!AGENT_IN_PLACE}}   the owning implementer. `{{VERIFY_CMD}} {{VERIFY_FULL_MODE}}` runs here, on `{{BRANCH_PREFIX}}<slug>` in the main checkout, one
{{!AGENT_IN_PLACE}}   build at a time, not in parallel task worktrees.
{{?AGENT_IN_PLACE}}6. **Integrate.** There is nothing to merge: every task committed on `{{BRANCH_PREFIX}}<slug>`, and
{{?AGENT_IN_PLACE}}   `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}` ran after each (dependents of shared packages are checked automatically).
{{?AGENT_IN_PLACE}}   Failures go back to the owning implementer. `{{VERIFY_CMD}} {{VERIFY_FULL_MODE}}` runs here, on `{{BRANCH_PREFIX}}<slug>`
{{?AGENT_IN_PLACE}}   in the main checkout, once.
{{?WORKSPACE}}{{!AGENT_IN_PLACE}}   Merge in each repo, and run the kit's checks in each repo.
{{?WORKSPACE}}{{?AGENT_IN_PLACE}}   Run the kit's checks in each repo.
7. **Change report.**
{{?RISK_REPORT_CMD}}   `{{RISK_REPORT_CMD}}`. Risk-path changes, dependency changes or deleted tests the spec didn't call for go back to the implementer.
{{!RISK_REPORT_CMD}}   This kit has no change report. Read the diff yourself and name anything that touches migrations, auth, API, config, CI, deploy or dependencies. Anything the spec didn't call for goes back to the implementer.
8. **Review.** `kit-status set <slug> phase review`, then `{{AGENT_REVIEWER}}`; confirmed findings back to an
   implementer; re-review once. Spec questions go to the user as D-entries, through `/decide`. `[advisory]` (bloat)
   lines go to the implementer when the fix is small and inside the task's files; otherwise leave them. File each
   `## Backlog` line and each confirmed finding left unfixed with `kit-status backlog add` (CORE-RULES.md, Backlog).
9. **Verify.** `{{AGENT_VERIFIER}}` (it sets the phase to verified on `READY…`). Proceed only on `READY…`.
   Run `kit-status --check <slug>`; resolve or report every mismatch.
10. **Hand-off.** `kit-status set <slug> phase handoff`, then one short message that opens with
    `kit-status <slug> --line`, then the verdict line and the "Needs attention" items; the evidence
    file (`{{EVIDENCE_PATH}}`, where `{branch}` is `{{BRANCH_PREFIX}}<slug>`); what the user must do themselves (migrations, env vars,
{{!SPECS_UNTRACKED}}    deploy steps); what you're unsure about; and the steps below. Commit any
{{!SPECS_UNTRACKED}}    uncommitted `decisions.md` on `{{BRANCH_PREFIX}}<slug>` first so the {{REVIEW_UNIT}} carries it.
{{?SPECS_UNTRACKED}}    deploy steps); what you're unsure about; and the steps below. `decisions.md` stays in the main
{{?SPECS_UNTRACKED}}    checkout, never on `{{BRANCH_PREFIX}}<slug>`.
{{?WORKSPACE}}    Say which repo each step is for, and repeat the push and the {{REVIEW_UNIT}} steps in each repo.
{{?HANDOFF_TEMPLATE}}    This kit has its own hand-off steps: run `kit-status handoff <slug>` (it only reads) and give the user its
{{?HANDOFF_TEMPLATE}}    steps as printed, in place of the push and the {{REVIEW_UNIT}} steps; in a workspace it already prints one
{{?HANDOFF_TEMPLATE}}    group per repo that has `{{BRANCH_PREFIX}}<slug>`. Number the steps after them on from its last step.

{{?METRICS_FILE}}**Log.** After the hand-off, run `kit-metrics log <slug>`.

If an agent failed for lack of knowledge, propose the edit to the repo's agent docs or rules that would have
prevented it.

## Hand-off steps

Give these as copy-ready steps in CORE-RULES.md's step format: one command per block, numbered from 1, a blank line
{{!AGENT_IN_PLACE}}before every `---`. Fill in the real slug, remote and branch names, and the action script's path. The user opens the {{REVIEW_UNIT}} and reports
{{?AGENT_IN_PLACE}}before every `---`. Fill in the real slug, remote and branch names. The user opens the {{REVIEW_UNIT}} and reports
each step afterwards; you never push, open it or run `kit-status mark` yourself.
{{?HANDOFF_TEMPLATE}}Step 1 here stands for the steps `kit-status handoff <slug>` prints: give them in its place, as printed.

---

{{!HANDOFF_TEMPLATE}}**Step 1 — Push the integration branch** (expect: `branch '{{BRANCH_PREFIX}}<slug>' set up to track` the remote branch)
{{!HANDOFF_TEMPLATE}}```bash
{{!HANDOFF_TEMPLATE}}git push -u origin {{BRANCH_PREFIX}}<slug>
{{!HANDOFF_TEMPLATE}}```
{{?HANDOFF_TEMPLATE}}**Step 1 — Send `{{BRANCH_PREFIX}}<slug>` for review, the kit's way**
{{?HANDOFF_TEMPLATE}}The steps `kit-status handoff <slug>` printed, as printed. Number the steps below on from its last one.

---

{{!HANDOFF_TEMPLATE}}**Step 2 — Open the {{REVIEW_UNIT}}**
{{!HANDOFF_TEMPLATE}}Open it from `{{BRANCH_PREFIX}}<slug>` to the base branch in the browser, and paste the hand-off message as its description.
{{?HANDOFF_TEMPLATE}}**Step 2 — Describe the {{REVIEW_UNIT}}**
{{?HANDOFF_TEMPLATE}}Paste the hand-off message as its description, unless the kit's steps already gave it one.

---

**Step 3 — Report the open {{REVIEW_UNIT}}**
```bash
kit-status mark <slug> pr-open
```

---

**Step 4 — Report the merge** (optional: after the {{REVIEW_UNIT}} is merged)
```bash
kit-status mark <slug> merged
```

---

{{!AGENT_IN_PLACE}}**Step 5 — Clean up merged worktrees**
{{!AGENT_IN_PLACE}}```bash
{{!AGENT_IN_PLACE}}bash <absolute path to the action script>
{{!AGENT_IN_PLACE}}```
{{!AGENT_IN_PLACE}}
{{!AGENT_IN_PLACE}}---
{{!AGENT_IN_PLACE}}
{{!AGENT_IN_PLACE}}**Step 6 — Report a deploy** (optional: after each deploy; use the stage's name)
{{?AGENT_IN_PLACE}}**Step 5 — Report a deploy** (optional: after each deploy; use the stage's name)
```bash
kit-status mark <slug> deployed <stage>
```

---
{{!AGENT_IN_PLACE}}
{{!AGENT_IN_PLACE}}## Cleaning up
{{!AGENT_IN_PLACE}}
{{!AGENT_IN_PLACE}}Worktrees whose branches are merged into `{{BRANCH_PREFIX}}<slug>` (`git branch --merged`) are cleaned up by the user.
{{!AGENT_IN_PLACE}}Inside the sandbox `git worktree remove/prune` fails ("Device or resource busy" on `.git/worktrees/*`), so the last
{{!AGENT_IN_PLACE}}step runs an action script instead: write it with the file tool (CORE-RULES.md's step format says where and how). It
{{!AGENT_IN_PLACE}}removes each merged worktree, prunes, and deletes the merged worktree branches, with an `echo` before each command.
{{?WORKSPACE}}{{!AGENT_IN_PLACE}}Do this in each repo: one section in the script per repo, each starting with a `cd` into that repo.
