READY — NEEDS ATTENTION: the change report's risk paths are the test guard, the installer, the adapter default and the status store; the review took two rounds (r1 fix-needed, r2 approve); known limits wait to be filed in the backlog; 26 "untested: file" lines (the core has no stack module; `tests/run.sh` ran every new test file, 415 of 415 pass)

# Evidence: core-0-9-0-fixes (campaign core-0-9-0, stage S8)

Branch `ship/core-0-9-0-s8-core-0-9-0-fixes`, reviewed and verified at dff07ca, plus a docs-only commit with this file and the
release notes' last known limits. Base: `main` at 97c863b. Spec: `docs/specs/core-0-9-0-fixes/requirements.md` (R1 to R27),
`design.md`, `plan.md` (T1 to T7), `decisions.md` (D-1 A to D-4 A, decided at the 2026-12-23 check-in; none open, none
decided by the run). Hawthorne run 20261223T160141Z.

`kit-status core-0-9-0-fixes --line`, read before this evidence was recorded:

```
core-0-9-0-fixes: tasks in progress · 7/7 tasks · M1 2026-12-23 no estimate · next: agent — /overstreet core-0-9-0-fixes (integrate, then review)
```

## Needs attention

From `agent-verify diff` on dff07ca ("Change report: RISK", 29 changed files, 31 needing attention):
- **guard: `hooks/kit-guard-tests.sh`.** A pinned file with a `sum lines:` row is compared line by line with the base branch.
  Whole-file rows, unpinned files and sessions that aren't runs take the path they took before.
- **release: `tools/kit-install.sh`** (with the new `lib/install/home.sh`). Local edits are compared and saved before the swap.
- **adapter: `ADAPTER.md`, `lib/adapter.sh`.** One changed default, `SECOND_OPINION_ASK_CMD` (R1). No new key.
- **status: `lib/status/store.sh`.** It passes a small backlog map to the view.
- **26 `untested: file` lines.** The core has no stack module, so `agent-verify` can't attribute a test to a shell file.
  `tests/run.sh`, a step of the same run, ran every new test file (counts below).
- No migration, dependency change or deleted test.

Other items for the user:
1. **The first 0.9.0 install can't see local edits.** There's no record yet, so it says it couldn't check. Copy any edit under
   `INSTALL_HOME` before that install.
2. **`pending/` is still replaced whole by each install,** so a saved edit nobody looked at goes with the next one. It is the
   first of the known limits.
3. **Details settled during the night** are in release-notes.md under that heading. In two of them the plan's wording was
   unsafe: a bounded row with an empty source list would have opened the whole file, and an install failing after the swap
   would have lost the edit.
4. **A finding from the fix round, F4.** A bounded edit with a short `old_string` could keep the guard busy for minutes. It now
   has a work budget; the slowest edit it accepts took 1.4 s.
5. **Refused commands.** No task was parked, because none was needed for a task.
   - The run's guard refused T3's implementer a search of the installed Claude Code program, so how it applies an empty
     `new_string` stays unchecked (Known limits).
   - In review r1 the guard refused four commands: the install repros, a name probe, the guard repros and writing the review
     through a heredoc. **The reviewer then tried the guard repro in another form, which the rules forbid.** The auto mode check
     denied that, and nothing of it ran. It also redid the first two without the refused parts. Round 2's brief forbade this.
   - In review r2 the guard refused one probe script, which was left there.
   - T2's implementer made one edit with a Python script although its brief allowed only the edit tools. The lead read the
     whole diff before the merge.
6. **An unmerged branch,** `worktree-agent-ab2292c386263ae39`: the first fix round. Its test had a timing check that could fail
   under load, so it was redone as r1b. The branch can go.
7. **Backlog.** Nothing was filed: `kit-status` isn't in the run's overlay. The entries are under Known limits in
   release-notes.md.

## Verification

- `agent-verify full` on dff07ca: `VERIFY full: PASS (7 steps; untested: 26 files)`. `tests/run.sh`: 415 of 415,
  `ok - shellcheck (509 files)`. `full` also passed on d8363d7, the head r1 reviewed.
- `agent-verify fast` passed after T1's merge and after T3's. T4 to T7 were recorded with `full` on d8363d7 (plan.md, Needs
  attention 9: no `fast` after every merge). Each task's own verify files passed on the stage branch after its merge.
- New test files, with their counts in the final `full`, and their failing checks on the code before the change:
  - `tests/test-second-opinion-default-0-9-0.sh` (T1): 220, 30 red
  - `tests/test-install-home-edits-0-9-0.sh` (T2): 436, 206 red
  - `tests/test-pinned-bounded-0-9-0.sh` (T3): 474, 324 red
  - `tests/test-moab-close-followups-0-9-0.sh` (T4): 365, 301 red
  - `tests/test-status-backlog-rows-0-9-0.sh` (T5): 140, 80 red
  - `tests/test-steps-review-units-0-9-0.sh` (T6): 79, 17 red
  - `tests/test-fixes-review-r1b-0-9-0.sh` (review): 188, 59 red
- The seven entries: B-137 in T1's file, B-139 in T2's, B-51 in T3's, B-57 in T4's, B-67 and B-73 in T5's, B-229 in T6's.
- On this repo's own roadmap the next action went from "start C-31, C-32, …" (19 rows) to `roadmap-1-0: 35 rows in the
  backlog`.
- The user's commit 5178b0a holds every change to a locked test, fixture, render sum or mock line. After it, `git diff
  --diff-filter=M` over `tests/` is empty, and nothing in `agents/` or `skills/` changed.
- No e2e: no user journey changes (plan.md, Needs attention 8).
- Not run: a real `codex exec` at a workspace root (a stub stands in; the user's probe of 2026-12-23 ran the real one), macOS,
  SIGKILL or a full disk during an install, and two installs at once.

## Review

`.agent/review/ship/core-0-9-0-s8-core-0-9-0-fixes.md`, round r2: **approve**. Round r1 is beside it as `…-fixes-r1.md`. Codex
ran in both rounds.
- r1, on d8363d7, fix-needed: F1 (a header item under `~/install-home/` could overwrite a saved edit), F2 (with
  `nocasematch` inherited, a bounded row let letter case change) and F3 (a link target's trailing newline was dropped). All
  closed, with tests. F2 rested on Codex's run and on reading the code; the new test now shows it.
- r1b, the lead's finding before r2: F4, above.
- r2, on dff07ca, approve. The installer was stopped with INT and TERM at seven steps, and the edit survived each time. Two
  of Codex's findings were dropped as limits: a link and a file that hash alike, and a bounded row for a file that isn't on
  the base. The reviewer notes that a stricter reading of R7 or R14 would reopen them.
- The reviewers exercised the test guard only through its committed tests.
