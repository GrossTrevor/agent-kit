# core-0-7-0-tidy: release notes

The CHANGELOG lines for release-0-7-0 (which owns CHANGELOG.md, VERSION, README.md and MIGRATION.md), the new test
files, the user's locked edits, the user's steps and the known limits. Built from the requirements (R1 to R20), the
decisions D-1 to D-8 (`kit-status decision list core-0-7-0-tidy`) and the merged `feat(Tn)` commits of this spec.

## CHANGELOG lines

A minor release addition: one new `kit-info` command, one new `kit-info health` line and one new rules section. No new
adapter key. With no linked worktree that has been idle for 7 days, `kit-info health` prints what it did in 0.6.2.

**New command**
- `kit-info tidy [--days <n>] [--no-sessions] [--script]` (R1 to R14, R17): lists what is stale in each repo of the
  kit: its linked worktrees, its `worktree-*` branches and its `BRANCH_PREFIX` branches. Each row shows its age, what
  holds its commits, and a verdict (`clean up`, or `kept: <why>`; a worktree whose `git status` fails is `kept: status unreadable`, and one with a
  populated submodule is `kept: submodules`, because git refuses to remove it and the script never uses `--force`). A summary line follows, with the counts of stale
  worktrees, branches and sessions, and how many are to clean up.
  - `--days <n>` sets the idle age, from 0 to 3650 (default 7). Anything else prints the usage line and exits 2, before
    anything is read.
  - `--no-sessions` skips the sessions list, so the claude CLI is never called.
  - `--script` prints an action script instead of the listing: an `rm_worktree` guard that removes a worktree only
    while its HEAD is still the commit that was listed (D-6 A), `worktree prune`, and a `del_branch` guard that
    deletes a branch only if it still points at the commit that was listed. Either guard stops the script, naming
    both commits, when something moved. It never uses `--force`. A
    session is only ever a `#` comment in it, never a command. With nothing to clean it prints the nothing-to-clean
    form. You read the script and run it yourself.
  - **`kit-info tidy` and `--script` write nothing.** Every git call is read-only and takes no optional locks, so not
    even an index is refreshed. A property test checks this on 40 or more generated repos.
  - Sessions come from `claude agents --json --all --cwd <root>` with a 20 s timeout (`timeout -k 2`: the CLI is killed 2 s after the first signal if it ignores it; see Known
    limits for its children), and stdin from `/dev/null`
    (D-1 A). Any failure prints `sessions: not checked: <why>` and the listing goes on. Claude Code's own files under
    `~/.claude/` are never read.
  - **D-4's answer (A):** only the base branch, or a remote-tracking branch of the base, holds a `BRANCH_PREFIX`
    branch. A `BRANCH_PREFIX` branch that only another `BRANCH_PREFIX` branch holds (a stacked stage) is listed
    `kept: unmerged` and is never in the script. `BRANCH_PREFIX` branches still hold `worktree-*` branches.
  - An unreadable repo is named, the other repos still list, and the exit is 1. Outside a kit root it refuses as
    `kit-info repos` does (exit 2).

**New health line**
- `kit-info health` prints `WARN tidy <repo>: <n> merged worktrees idle 7+ days: kit-info tidy lists them, and
  kit-info tidy --script prints their cleanup`, one line per repo that has any (R15). It counts the worktrees the
  script would remove: idle 7 days or more, held (by the base, its remote-tracking branch, or a `BRANCH_PREFIX`
  branch), clean, readable, with no populated submodule, unlocked, and not the checkout you are in. A WARN
  never makes health exit 1, and with no such worktree health's output is unchanged. Health never calls the claude
  CLI.

**New rule**
- `rules/CORE-RULES.md` gains `## Background work` after `## Status` (R16, D-2 A): wait for a notification instead of
  polling, use Monitor only for what nothing notifies, stop what you started, and leave cleanup of worktrees,
  branches and sessions to the user through `kit-info tidy --script`. It is four bullets (8 lines with its heading) and carries R16's clauses: Monitor with a
  timeout sized to the job and never as a timer, name what you leave running and why, and give the cleanup as an
  action script. No agent prompt or skill
  changed, so no render sum moved.

**Docs**
- `bin/kit-info`'s header lists `tidy`, and AGENTS.md's `kit-info` `--help` range matches (R17). AGENTS.md says
  `kit-info tidy` is read-only and its script is the user's.

## Test files

New, all mode 100755, shellcheck clean, with no twelve-digit run, none needing git history (R18):
- `tests/test-kit-info-tidy.sh` (T2): the listing, holders, ages, verdicts, the summary line, `--days` bounds, an
  unreadable repo, and `--help`, on both mocks.
- `tests/test-kit-info-tidy-sessions.sh` (T4): sessions from a stub claude, ISO and epoch-ms start times, each
  "not checked" reason, `--no-sessions`, and no read of `~/.claude/`.
- `tests/test-kit-info-tidy-script.sh` (T6): the script's exact shape, R11's forbidden set over 200 or more entries,
  R12's run in place over 20 or more repos, a moved branch or a dirtied worktree stopping the script, and odd paths.
- `tests/test-kit-info-tidy-readonly.sh` (T6): R13, a before and after snapshot of 20 or more repos per mock across
  four invocations.
- `tests/test-kit-info-tidy-health.sh` (T8): the `WARN tidy` line, the cases that give none, and no change to the rest
  of health's output.
- `tests/test-core-rules-background.sh` (T10): the `## Background work` section's place, length and required words.
- `tests/test-kit-info-tidy-review-fixes.sh` (S2c fix round): regression cases for the review's findings, on both mocks:
  a failing `git status` is `kept: status unreadable`, a nameless session still ages, a CLI that ignores the first
  signal is killed, a populated submodule is `kept: submodules`, and R16's four clauses.
- `tests/test-kit-info-tidy-moved-head.sh` (D-6 A, at the 2026-12-08 check-in): `rm_worktree` on both mocks: a
  detached or branch worktree that got a commit after the listing stops the script and keeps the commit; an unchanged
  one is removed; one deleted after the listing is "already gone"; a script that removes no worktree has no
  `rm_worktree`.
- `tests/test-kit-info-tidy-gone-head.sh` (D-6 A, fix round 2): a worktree whose directory is missing or unsearchable
  when the script runs is checked against the HEAD git records for it: moved, the script stops and the commit stays
  recorded; unmoved, or with no record left, it is "already gone".

## The user's locked edits

Two, each made at a check-in:
- D-5 A: `tests/test-kit-info-tidy.sh`, T2's own test, was edited so `row_of br <name>` counts a branch row by its
  first field. The test asked for a holder name in another row and a one-row count that no output could both give.
- D-6 A (2026-12-08): `tests/test-kit-info-tidy-script.sh` (its header, `fmt_check`'s function check, `remove_line`,
  the main-checkout check and the "two removes come first" check) and `tests/test-kit-info-tidy-review-fixes.sh`
  (the readable worktree's remove line) now expect `rm_worktree <repo> <path> <HEAD sha>` where they expected
  `git -C <repo> worktree remove <path>`.

Every other test file passes unchanged.

## The user's steps

None beyond release-0-7-0's. A kit needs no new key. To clean up, run `kit-info tidy --script`, read it, and run what
it prints yourself.

## Known limits

- A branch that was squash-merged reads as unmerged: its commits are not in the base's history, so it is listed
  `kept: unmerged` and is never in the script.
- Sessions depend on the claude CLI's `agents --json`. If its shape changes, or the CLI is missing, slow or failing,
  tidy prints `sessions: not checked: <why>`. In the sandbox the list may also come back short.
- Sessions are listed for the kit root that `kit-info root` gives. Run from a linked worktree, that is the
  worktree, so only that worktree's sessions show. Run it from the main checkout to see them all.
- Dead locks are listed, not unlocked. A locked worktree is `kept: locked`, with its reason, and the script never
  names it. Unlock it by hand if the lock is dead.
- A session is never cleaned up by the script. It appears only as a `#` comment.
- Reviewer's note, from reading the code: health's count (`tidy_health_count` in `lib/tidy.sh`) repeats the age and
  holder logic of `tidy_scan` so it can check the cheap facts first. A change to R2's holders or R3's age rule must
  touch both.
- Reviewer's note, from reading the code: ages come from the modification time of each linked worktree's `HEAD` and
  `index`, whichever is newer. A tool that touches them (a plain `git status`) makes a worktree look fresh.
- `rm_worktree` compares the worktree's HEAD when the script runs with the one listed. A commit made after the
  listing and then left behind by moving HEAD back to the listed commit (`git checkout --detach <sha>`, `reset --hard`)
  passes the check, and the commit goes with the worktree's reflog. Re-list right before running the script.
- Ignored files in a removed worktree (such as notes under `.agent/`) are deleted with it, because they don't make a
  worktree dirty and `git worktree remove` deletes them without `--force` (D-7, deferred by the user: this note is
  its default). Keep anything you need out of a worktree's ignored paths before running the script.
- The sessions timeout bounds the claude CLI's own process, not its children, under uutils `timeout` (as on Ubuntu's
  default `/usr/bin/timeout`): a child that ignores the signal can keep `kit-info tidy` waiting past 20 s. GNU
  `timeout` doesn't have this. `--no-sessions` skips the call (D-8 B).
- A worktree whose `git status` fails is kept (`kept: status unreadable`), but its reasons also say `submodules`
  even when it has none, because the submodule check can't read the index either. The verdict is right; the extra
  reason is not (D-8 B).
