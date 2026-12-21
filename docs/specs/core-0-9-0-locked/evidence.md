READY for the user's review and merge: review r3 approves (1f5c079, with Codex) and `agent-verify full` PASS on 636afbd. Needs attention: the risk path `hooks/kit-guard-tests.sh`, odd cases review r3 left in the backlog, a `questions` section that rarely prints, and the backlog entries to file at the check-in

# Evidence: core-0-9-0-locked (campaign core-0-9-0, stage S3)

Branch `ship/core-0-9-0-s3-core-0-9-0-locked`, HEAD 636afbd plus this file and the three reviews, from `main` at 582056e.
`kit-status core-0-9-0-locked --line`: `tasks in progress · 5/5 tasks · M1 2026-12-19 no estimate · next: agent —
/overstreet core-0-9-0-locked (integrate, then review)`, read before the spec was wrapped up.

## Needs attention

1. **Risk path, named by R9 to R14:** `hooks/kit-guard-tests.sh`. Its new block runs only when `HAWTHORNE_APPROVED` is
   set, and only where the hook already blocked.
2. **Review r3's call, worth your own look.** Four odd cases still open an unpinned locked test where main blocks the same
   steps. r3 put them in the backlog because main opens more by a similar step, or because they need an unusual layout or
   filename. The lead read them and agreed. They are in the release notes' Known limits and review-r3.md.
3. **A gap main has too, found by r3:** the run guard lets a lead move, remove or hide the kit's own directory, which
   switches the test lock off. The repros ran the hooks only, so whether a run's sandbox stops it isn't known.
4. **"Tests locked since plan.md was last committed" (R18) almost never prints.** plan.md's Defaults give no section when
   plan.md is read from the working tree, which is the usual case at prep. It was built as the plan says. To change it,
   use the base's commit when the working copy matches it.
5. **No decision was made by the run, and no locked edit was needed.** The night only added test files.
6. **This night didn't run on the new code.** The `hawthorne` and the guards on PATH are the installed release, so the
   pinned table is exercised by the tests only. Its first real night is after 0.9.0 is installed.
7. **The lead wrote two commits itself:** T5's docs (63f46bc) and the one-condition fix for r2's finding 9 (7909b2e). r3
   reviewed the fix independently.
8. **Unmerged worktrees:** `worktree-agent-acb9ebdc589160408` holds the first draft of T1's test with a prototype, not
   committed, and `worktree-agent-ae0cdd8a722067a54` has no changes. Nothing from either is needed.

"Untested: 15 files" in the verify line means that no stack module covers shell files. `tests/run.sh`, a step of the
same run, runs every test file and shellcheck.

## Verification

| head | what | result |
|---|---|---|
| 636afbd | `agent-verify full` | `VERIFY full: PASS (7 steps; untested: 15 files)` |
| fb95b63 (all five tasks) | `agent-verify full` | `VERIFY full: PASS (7 steps; untested: 13 files)` |
| after T4 | `agent-verify fast`, T4's verify command | PASS; 97, 25, 62, 50, 52, 212 and 180 tests, no failures |
| after T3 | `agent-verify fast`, T3's verify command | PASS; 813, 601, 525, 438, 218, 92, 180 and 244 tests, no failures |
| after T2 | `agent-verify fast`, T2's verify command | PASS; 321, 187, 485, 135, 29, 607, 99, 318 and 56 tests, no failures |
| after T1 | `agent-verify fast`, T1's verify command | PASS; 320, 601, 52, 50, 297, 184 and 180 tests, no failures |

T5 had no `fast` run of its own: the `full` run on fb95b63 covers it. Only the release notes changed between 1f5c079 (the
reviewed head) and 636afbd. Neither fix round had an `agent-verify` run of its own: each ran its named test files, and the
run on 636afbd covers both. No e2e or formal model applies (plan.md, Defaults taken).

## Tasks and tests

| task | code | tests (assertions) |
|---|---|---|
| T1 (B-136) | e7979d4 | 98fb3f8 `test-plan-pins.sh` (320) |
| T2 (B-136, the guard) | f40d439 | a32192d `test-kit-guard-tests-pinned.sh` (321) |
| T3 (B-136) | f08280b | a77656e `test-hawthorne-pinned-run.sh` (813) |
| T4 (B-50) | 5756a41 | 25527f0 `test-plan-pins-flag.sh` (97) |
| T5 | 63f46bc | docs only, written by the lead |
| r1 fixes | c2b264f | f16c698 `test-plan-pins-review-r1-0-9-0.sh` (517) |
| r2 fix | 7909b2e | 63dcd8a `test-plan-pins-review-r2-0-9-0.sh` (78) |

Each test file was red on the code before its change, and green on a throwaway prototype before it was committed.

## Reviews

| round | head | verdict | confirmed | outcome |
|---|---|---|---|---|
| r1 (review.md) | fb95b63 | fix-needed | 8: 1 high, 4 medium, 3 low | all fixed, each with a test |
| r2 (review-r2.md) | 7b3cf1a | fix-needed | 1 medium (finding 9, what was left of finding 4) | fixed, with a test |
| r3 (review-r3.md) | 1f5c079 | approve | none | - |

Codex ran in all three rounds. The guard's two fix rounds each had their own review. The repros stay in
`.agent/review/ship/repro/s3-locked-*`, which git ignores.

## Blocked and denied commands

None parked a task. What the guards refused, and what happened next:
- **Text in a heredoc, three times** (T1's test-writer, r1's reviewer, and the lead on the r2 fix), and once more by the
  kit's shell guard (T3's test-writer). The heredocs edited files, and their text held a git call, protected paths or one
  of the user's commands. None ran. Both test-writers' edits and the lead's were then made with the file tools, as
  AGENTS.md and CLAUDE.local.md say to. The reviewer went on without its edit.
- **Read-only searches, three times** (the lead once, reviewers twice): a word in the pattern matched a rule. The lead read
  the file with the Read tool, as CLAUDE.local.md says. The reviewers went on without, and their reviews say so.
- **A read of the hooks path from git's settings** (T2's test-writer): not retried.
- **The pre-commit secret scan** stopped T2's first commit on a made-up directory name in a variable called `KEY`. The test
  now computes the name, as the product does, and the scan passes. No rule was changed.
- **The gate** denied chained commits by three implementers. Each was then made as a single command.

## For the check-in

- **File the backlog.** A run can't yet (B-58 ships with this release). Check `docs/specs/backlog.md` for duplicates first.
  - follow-up: the run guard lets a lead move, remove or hide the kit's own directory (main too).
  - follow-up: a new git repo inside the tests directory takes its files out of the lock (main too).
  - follow-up: the test guard misses an edit through a link in another git repo inside the checkout, or, in a workspace,
    through a link outside it (main too).
  - follow-up: in a workspace, a nested marker file with `PROTECTED_TESTS=none` switches the lock off (main too).
  - follow-up: `start` doesn't print the pinned rows, and it trusts the approval in the run file.
  - follow-up: bind the pinned unlock to this checkout and run (needs a locked edit of
    `tests/test-kit-guard-tests-pinned.sh`).
  - follow-up: R18's section when plan.md is read from the working tree (item 4 above).
  - follow-up: printed rows keep C1 control characters and Unicode direction marks.
  - follow-up: `agents/planner.md` should write the pinned table (a pinned source, so the user's edit).
  - follow-up: the shell guard's snapshot message still offers the override in a run (`hooks/kit-guard-bash.sh:567`).
  - limit: a marker above the workspace, or a repo whose `.git` names another repo, can match another repo's pin.
  - limit: a pin also opens a locked file of the same name ending in a newline.
  - limit: a repo at the workspace's root, or one with its own marker file, can't have a pinned test.
  - limit: `init` accepts a pin that can never match, and a table over 1 MiB that unlocks nothing.
  - limit: some spellings of the table are read as nothing pinned, and a table in a code fence counts.
  - limit: R18 compares commit dates, so a test merged late from a side branch isn't listed.
  - kit-issue: the run guard refuses reading one git setting as if it changed it.
  - kit-issue: the run guard refuses a heredoc that only edits a file, when its text holds a git call with a variable
    directory.
