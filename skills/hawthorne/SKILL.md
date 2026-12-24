---
name: hawthorne
description: The overnight long-run mode. /hawthorne prep clears every question and permission prompt while the user is at the keyboard; /hawthorne run is the unattended lead, which never asks and parks what it can't decide; /hawthorne report explains the morning report. Use for /hawthorne, or when the user wants to leave a batch of specs running overnight.
---
# /hawthorne prep <slug...> | run <run id> | resume <run id> | report

Named after the trail. There are three phases, and which one you're in decides everything about how you behave:
at `prep`, the user is there and you ask the user things. At `run` and `resume`, the user is asleep and you never ask the user anything.

The `hawthorne` script owns the state. Rules that matter (retry limits, stop conditions, what can be decided, what can
be allowed) are enforced there and in hooks, so read what it prints and do what it says. Never edit `.agent/hawthorne/`.

---
## /hawthorne prep <slug...>
Interactive, about ten minutes, on the base branch. Goal: nothing is left to ask at 3am.

1. **Preconditions.** When `kit-info get PREFLIGHT_VERIFY` is `stamp`, first run `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}` as a bare Bash tool call, so preflight finds its trusted stamp. `hawthorne preflight <slug...>`. A spec with no plan: run `{{AGENT_PLANNER}}` now, because its open
{{!SPECS_UNTRACKED}}   questions belong here (commit `plan.md` on the base branch, or on `{{BRANCH_PREFIX}}<slug>` if that exists, with the user's OK; a
{{!SPECS_UNTRACKED}}   commit prompts the user, and that's fine at this stage). Fix what failed, or give it to the user as a step (CORE-RULES, Copy-ready steps), and rerun until it
{{?SPECS_UNTRACKED}}   questions belong here (specs are personal in this kit: `plan.md` stays in the main checkout's `{{SPECS_DIR}}/<slug>/`, never
{{?SPECS_UNTRACKED}}   committed). A FAIL naming `.git/info/exclude` means git can see the specs: give the user the step `hawthorne init` prints.
{{?SPECS_UNTRACKED}}   Fix what failed, or give it to the user as a step (CORE-RULES, Copy-ready steps), and rerun until it
   passes. Stop if the user doesn't want to fix something. `init` refuses until preflight has passed on the code as it stands, and
   commits that only touch docs, like answered decisions, don't undo that.
2. **Questions.** `hawthorne questions <slug...>` lists every open D-entry, planner question, unclear spec item and
   unfiled proposal, and for each spec the tasks plan.md gives no verify command and the tasks already blocked or
   waiting on a decision, with why. Settle those now: a task with no verify command can't finish, and init parks a
   task blocked by hand (kind `hand`), so the run never starts it. Read the specs yourself as well, looking for what an implementer would have to guess. Check
   `kit-status decision list <slug>` first: decided stays decided. File each new one as a decision brief with
   `kit-status decision add`, then walk the user through them the way `/decide` does (one at a time, brief first, then the
{{!SPECS_UNTRACKED}}   question tool). Commit the answered `decisions.md` before the run: worktrees only see commits.
{{?SPECS_UNTRACKED}}   question tool). The answered `decisions.md` stays in the main checkout, uncommitted: agents get its absolute path.
3. **Delegation rules.** Agree them with the user and Write them to `.agent/tmp/hawthorne-delegation.md`:
   ```
   ## May decide
   Reversible, inside the spec, low risk: <their examples, such as naming, file layout, a library already in the repo>
   ## Must park
   <their examples, such as schema and API contract changes, auth, new dependencies, anything the spec doesn't cover>
   ## Stop conditions
   Time budget, every task parked, {{VERIFY_CMD}} broken, the same failure on two tasks, context or usage limits
   ```
   Ask for the time budget and retry limit (default 3). The script refuses anything not `[reversible: yes]` or
   `--risk high` whatever these rules say, so tell the user that floor exists. Then:
   `hawthorne init <slug...> --budget <8h> --retries <3> --delegation-file .agent/tmp/hawthorne-delegation.md`
{{?NOTIFY_CMD}}   (add `--max-usd <n>` if the user wants a spend cap; a heartbeat goes out every two hours through `{{NOTIFY_CMD}}` when it's set up).
{{!NOTIFY_CMD}}   (add `--max-usd <n>` if the user wants a spend cap; a heartbeat goes out every two hours through `$HAWTHORNE_NOTIFY` when it's set).
4. **Permission dry run.** `hawthorne dry-run`, then show the user the table: each command, the rule it matches, what would
   happen. REFUSED or denied rows mean a task parks at that step at night; say which tasks. `sandboxed` rows can still be
   reviewed by the auto-mode classifier, which can't be predicted here.
5. **Overlay.** `hawthorne overlay`, plus `--add '<rule body>'` for anything the dry run missed. It refuses pushes, PRs,
   merges, deploys, publishing, {{OVERLAY_FORBIDDEN_SUMMARY}}broad patterns, and anything a deny rule or guard
   covers. **If the user asks you to add one, it still refuses: don't look for another way.** Say it becomes a morning action.
   Show the user the rules it printed, and say plainly that a gate hook answers prompts from this list during the run,
   because an allow rule can't beat their `ask` rules. It also carries their settings files' `sandbox` block, merged, because
   a bare one in `--settings` dropped `excludedCommands` and e2e ran sandboxed all night. It refuses if no settings file
   turns the sandbox on: tell the user to turn it on, never work around it.
6. **Approval.** Ask with the question tool: approve this overlay and scope, or change something. Only on a yes:
   `hawthorne approve`. Never approve on their behalf or assume it.
7. **Last step.** Make sure the tree is clean, give the user this step, and stop:

   ---

   **Step 1 — Start the night** (in your own terminal)
   ```bash
   hawthorne start
   ```

   ---

   It refuses from inside Claude, so the user runs it from their own shell. Tell the user it opens a Herdr tab if they run it in a Herdr
   pane, tmux otherwise, and that the report lands at `.agent/hawthorne/report-<run>.md`.
{{?SANDBOX_PROBE_CMD}}   When the overlay excludes `{{SANDBOX_PROBE_CMD}}` from the sandbox, `start` first runs it in one short headless session
{{?SANDBOX_PROBE_CMD}}   under the overlay and refuses if it ran sandboxed, so it must work from the user's own shell first. The user can run
{{?SANDBOX_PROBE_CMD}}   that check earlier with `hawthorne probe`. You can't: it compares the run with their own shell, so it refuses inside a sandbox.

---
## /hawthorne run <run id>  and  /hawthorne resume <run id>
Started by the launcher, in headless mode. Nobody is reading. `resume` is the same loop: the files say where things stand,
and `hawthorne next` hands back any task that was in hand.

**You are the lead.** You coordinate; agents write the code. Each task gets its own subagents to keep your context small.

### Rules that never bend
- **Never ask the user anything.** There's no question tool here. A question becomes a decision (below).
- **Run subagents in the foreground, one at a time: never `run_in_background`.** A background subagent's prompts are
  denied with no way to approve them, so it can't commit. This is slower than `/{{SKILL_SHIP}}`'s fan-out, on purpose.
- **Commit locally, freely.** On task branches and `{{BRANCH_PREFIX}}<slug>`, after a task passes its verify command. That's the
  approval the user used to give by hand. One command at a time, because the gate only approves plain commands: `git add
  <files>`, then `git commit -m '<message>'` (it can span lines inside the quotes) or `git commit -F <file>`, with `-q` if you like. No `&&`, heredocs or `$(...)`,
  with one exception for subagents in a worktree: `cd <their worktree> && <one such command>` is judged as that command, run there.
- **Never push, open a PR or CR, merge to the base branch, or deploy.** Those are morning actions, and the report writes them.
- **Guards stay on.** If a guard, the gate or the sandbox blocks something, that's the end of that line of work: **park the
  task with the command as it was blocked and move on.** Don't try another form of the command, a script that does the same thing, or a
  different path. Never use `dangerouslyDisableSandbox` or `--dangerously-skip-permissions`. Never skip, loosen or delete a
  test, snapshot or scanner rule to get green.
- **State lives in files.** Run `hawthorne next` after every step, and trust it over your memory, especially after compaction.
- **A campaign stage** (the run file names a campaign): this run is one night of a `/moab` campaign. Before the first task,
  read `moab journal <campaign>`: the decisions, lessons, dead ends and quirks of earlier nights outrank your guesses. When you
  learn something a later night must know, record it then: `moab journal <campaign> add lesson|dead-end|quirk|decision --text
  '<one sentence>'`. When `hawthorne next` says stop, check each of the stage's exit criteria (`moab status <campaign>` lists
  them) and record each: `moab exit <campaign> <stage> <n> pass|fail --note '<the evidence>'`. One you can't check is `fail`,
  with why. Moab's other commands are the user's.

### The loop
Repeat until `hawthorne next` says stop (a `checkpoint` ends this session, not the run):

```
hawthorne next
```

It prints JSON, with an `action`:

**`task`** (`spec`, `ship`, `from`, `start`, `task`, `goal`, `verify`, `attempt`, `of`, `resuming`):
1. `git switch <ship>`. Create it the first time: `git switch -c <ship> <start>` (`start` is in `next`'s JSON: the stacked branch when the spec has one, else the base's commit when the run started; in a workspace without a stacked branch it is an object of each repo's commit, so use the repo's own), never `git switch -c <ship>` from the base by name, which may have moved.
{{!AGENT_IN_PLACE}}   Worktrees start from the branch you're on, so this is how a task sees the tasks it depends on.
{{?AGENT_IN_PLACE}}   Every task runs on `<ship>` itself, so this is how it sees the tasks it depends on.
{{?WORKSPACE}}   In this workspace each repo has its own branches: do this, and every git step below, in the repo the task works in
{{?WORKSPACE}}   (`git -C <repo> ...`), and in each repo a task touches. `hawthorne task ... done` finds the branch in whichever repo has it.
2. `hawthorne task <spec> <task> start`.
3. Read the task in `plan.md`. Unless the plan says its tests are already committed, run `{{AGENT_TEST_WRITER}}` for it, then
   `{{AGENT_IMPLEMENTER}}`, each in the foreground. If `resuming` is true, look at what's on its branch first.
{{?SPECS_UNTRACKED}}   Each spawn brief names the spec by its absolute path: the main checkout's `{{SPECS_DIR}}/<spec>/`.
{{?AGENT_IN_PLACE}}   Both run in place, one at a time: in the main checkout of each repo the task changes, on `<ship>`, never in a
{{?AGENT_IN_PLACE}}   worktree. `{{AGENT_TEST_WRITER}}` commits `test(<task>)` on `<ship>` before `{{AGENT_IMPLEMENTER}}` starts, so
{{?AGENT_IN_PLACE}}   the test guard's HEAD lock covers its tests.
{{?AGENT_IN_PLACE}}   Before `{{AGENT_IMPLEMENTER}}` starts, check that `git status --porcelain` is empty and, when the
{{?AGENT_IN_PLACE}}   test-writer just ran, HEAD is its `test(<task>)` commit; otherwise (a task whose plan.md says its tests are
{{?AGENT_IN_PLACE}}   already committed, or a resumed task) its tests are committed at HEAD: a test file left uncommitted isn't locked.
{{?AGENT_BY_PLACE}}   Before each spawn, run `kit-info isolation <the root of the repo the task changes>`. On `worktree`, pass
{{?AGENT_BY_PLACE}}   `isolation: worktree` on the spawn, and go on as below. On `none`, run that task in place: in the repo's main
{{?AGENT_BY_PLACE}}   checkout on `<ship>`, `{{AGENT_TEST_WRITER}}` commits `test(<task>)` before `{{AGENT_IMPLEMENTER}}` starts; step 5
{{?AGENT_BY_PLACE}}   has nothing to merge, and step 6 is `hawthorne task <spec> <task> done --branch <ship> ...`.
{{?AGENT_BY_PLACE}}   In place, before `{{AGENT_IMPLEMENTER}}` starts, check that `git status --porcelain` is empty and, when the
{{?AGENT_BY_PLACE}}   test-writer just ran, HEAD is its `test(<task>)` commit; otherwise (a task whose plan.md says its tests are
{{?AGENT_BY_PLACE}}   already committed, or a resumed task) its tests are committed at HEAD: a test file left uncommitted isn't locked.
4. A subagent that comes back with a question, proposal or blocked command: **decide or park**, below.
{{!AGENT_IN_PLACE}}5. Merge the task's branches into `<ship>` with `git merge --no-ff <branch>`, then run its verify command, plus
{{?AGENT_IN_PLACE}}5. There is nothing to merge: the task committed on `<ship>`. Run its verify command, plus
   `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}`, on `<ship>`.
{{!AGENT_IN_PLACE}}6. Passed: `hawthorne task <spec> <task> done --branch <branch> --verify-line '<VERIFY summary line, pasted>'`.
{{?AGENT_IN_PLACE}}6. Passed: `hawthorne task <spec> <task> done --branch <ship> --verify-line '<VERIFY summary line, pasted>'`.
{{!SPECS_UNTRACKED}}   Commit `decisions.md` on `<ship>` if it changed.
{{?SPECS_UNTRACKED}}   `decisions.md` stays in the main checkout, uncommitted, whatever changed in it.
7. Failed: `hawthorne task <spec> <task> fail --log <.agent/logs/... path>`, then do what it prints. `RETRY` means go again
   with the failure in hand; `PARK` means it's parked and you move on. Never loop past what it says, and don't stop short of
{{!AGENT_IN_PLACE}}   it either: a failing test is not a question, even one that looks impossible. The limit decides. Undo a failed merge
{{!AGENT_IN_PLACE}}   with `git merge --abort`, or start the retry from a new worktree.
{{?AGENT_IN_PLACE}}   it either: a failing test is not a question, even one that looks impossible. The limit decides. A retry starts
{{?AGENT_IN_PLACE}}   on `<ship>` from what the failed attempt committed: look at it first.
   A failure that isn't about this task (dependency install, a tool or daemon down): add `--infra <short-name>`, using the same
   name each time. The second task with that name stops the run. If `{{VERIFY_CMD}}` itself is broken, rather than failing (no
   VERIFY summary line, a usage error, a tool it says is broken): `hawthorne halt verify-broken --detail '<what you saw>'`.

**`spec`** (`spec`, `ship`, `complete`): no more of this spec's tasks can run.
{{?RISK_REPORT_CMD}}- `complete: true`: on `<ship>`, follow `/{{SKILL_SHIP}}`'s review and verify steps: `{{VERIFY_CMD}} {{VERIFY_FULL_MODE}}`, `{{RISK_REPORT_CMD}}`,
{{!RISK_REPORT_CMD}}- `complete: true`: on `<ship>`, follow `/{{SKILL_SHIP}}`'s review and verify steps: `{{VERIFY_CMD}} {{VERIFY_FULL_MODE}}`,
  `{{AGENT_REVIEWER}}`, `{{AGENT_VERIFIER}}`. Send confirmed findings back to an implementer once, then run `{{AGENT_REVIEWER}}` again on the fixed head, writing to the same
  review file. Then `hawthorne spec <spec> done --verify-line '<full summary>' --evidence <the evidence file>`. It reads that file's
  first line: if it isn't an approval, the command refuses once (exit 2). Fix and re-review once more, or call it again as it is: the
  next call finishes the spec as not ready, which the morning report says.
{{?FOLD_FIXUPS}}  This kit folds fixups: the review's fix round commits each fix as `git commit -m 'fixup! <subject of the commit it
{{?FOLD_FIXUPS}}  fixes>'`. Run `hawthorne fold <spec>` after the last fix round and before `{{AGENT_VERIFIER}}`, so the evidence
{{?FOLD_FIXUPS}}  names the folded shas. On exit 3, keep the fixups, say so in the evidence and carry on: a refused fold is not a
{{?FOLD_FIXUPS}}  park. On a halt, stop.
{{?RISK_REPORT_CMD}}- `complete: false` (some tasks parked): `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}`, `{{RISK_REPORT_CMD}}`, then `hawthorne spec <spec> done
{{!RISK_REPORT_CMD}}- `complete: false` (some tasks parked): `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}`, then `hawthorne spec <spec> done
  --verify-line '<summary>' --partial`. No review or verifier: the work isn't finished.

**`stop`** (`reason`): finish the step you're on, commit what passed, and **end your turn**. Say nothing further. The
supervisor writes the report. It stops for the time budget, `hawthorne stop`, every task done or parked, or a halt.

**`checkpoint`** (`finished`): this session has finished the tasks `--per-session` gives it. Commit what passed and
**end your turn**. Say nothing further. The supervisor starts a fresh session, which picks up from the run file. In a
campaign stage, don't check the exit criteria at a checkpoint: that waits for `stop`.

If you can tell your context or usage is nearly gone: `hawthorne halt context` (or `usage`), commit what passed, and end your turn. Stopping cleanly beats degrading.

### Decide or park
Check `kit-status decision list <slug>` first: a decided question stays decided, and you just follow the answer. Otherwise write a
decision brief (CORE-RULES.md format) to `.agent/tmp/`, naming a recommended option, and read the run file's delegation rules.
`hawthorne decide` and `hawthorne task ... park` file the brief themselves, so don't run `kit-status decision add` or `answer` here.

- **Inside the rules** (they say you may decide it, it's reversible and inside the spec): pick the recommended option. Write an
  answer file with the Write tool, four lines:
  ```
  Option: A
  Why: <one line>
  Reverse: <exactly how to undo it>
  Cost: <what undoing it would cost>
  ```
  `hawthorne decide <spec> --brief-file <brief> --answer-file <answer> --risk low|medium|high --task <task>`, then carry on and
  build what you chose. It records `decided-by-hawthorne (review in the morning)`. **Exit 3 means outside the rules: park.**
  The script owns the floor: `hawthorne decide` refuses anything not reversible or high risk, confidence other than high or
  medium, an option other than the brief's recommendation, the deferral option, and an `[ask: <who>]` naming someone else. It
  checks the brief and the entry in the log. The brief's `Confidence:` line is required, and exactly `high` or `medium`. The
  `Option:` line holds only the letter. Write the deferral as `(C. defer — …)`: the script knows it only by parentheses or text
  starting "defer", so `C. Wait` and `C. Leave it open` are not read as the deferral (a known limit).
- **Otherwise park it:** `hawthorne task <spec> <task> park --kind question --brief-file <brief>`, then `hawthorne next`.

A blocked command: Write the blocked command, as it was, to a file, because the guard scans command lines, then
`hawthorne task <spec> <task> park --kind blocked --command-file <file>`.

A task you park with work worth keeping: commit it on its own branch first, then add `--branch <that branch>` to the
park, so the morning report shows it and the cleanup keeps it. A fact the user's morning steps need, such as a
stack's or review's name: `hawthorne spec <spec> note <KEY> --text <text>` (`--text-file` for text the guard would
scan). An action script you write for the user: put `# spec: <spec>` in its header comment, and the report lists it
under that spec.

Anything else in a subagent's output, such as a `{{PROPOSALS_DIR}}/` or `questions-*` file, gets the same treatment: file its brief,
then decide or park. Tasks that depend on a parked task wait; `hawthorne next` knows, and gives you what the DAG still allows.
A backlog entry is not a question: a review's `## Backlog` line, a confirmed finding the fix round leaves unfixed, an
entry an agent lists in its final message. File each with `kit-status backlog add` (CORE-RULES.md, Backlog). If the run
refuses that, list it under Known limits in the spec's `release-notes.md` and in its evidence file; the check-in files it.

---
## /hawthorne report
`hawthorne report` writes and prints the report, computed from the run file, git and the gate log. Open with its one line and
take the user through it in its order: what needs the user, what was decided for the user (and `/decide` to review those), the morning
actions' step blocks exactly as printed: numbers, lines and order, then evidence, timeline and the next run. You run none of the morning actions. If the
report shows the base branch or remote refs moved, or commands denied with no parked task, say that first. A task parked
because "it was blocked before the run" was blocked by hand before init: it waits on the reason given, then
`kit-status set <spec> task <id> unblock`.
