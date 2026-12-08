fix-needed

# core-0-7-0-tidy: review, stage S2c

Branch `ship/core-0-7-0-s2c-core-0-7-0-tidy` at `23af74b`, against `main` (merge-base `d02f932`). Reviewed against
requirements.md (R1 to R20), design.md, decisions.md (D-1 to D-5) and release-notes.md, not only the diff.

**Change report** (`agent-verify diff`): RISK, one risk path, `rules/CORE-RULES.md`. R16 (D-2 A) explains it. No
dependency change, no deleted test. Its "untested" lines mean no stack module (js, py) checks this repo; the tests run
in the `extra-tests-run-sh` step.

**Verify logs:** the last `agent-verify full` (`.agent/logs/full-01-extra-tests-run-sh.log`, 03:08) ran every new
test file and passed: `test-kit-info-tidy.sh` 321, `-sessions` 178, `-script` 854, `-readonly` 339, `-health` 41,
`test-core-rules-background.sh` 42; 287 of 287 files pass, shellcheck clean, gitleaks found no leaks.

**Codex second opinion:** run twice, `codex review --base main` and `codex exec "Review the diff against main per
REVIEW.md. Report only bugs you can demonstrate."`. Each of its findings was checked with a repro below (confirmed) or
dropped with the reason.

**Repros:** `.agent/review/ship/core-0-7-0-s2c-core-0-7-0-tidy/` (`common.sh` and `repro-<n>-*.sh`). Each builds its own
scratch kit (the web mock, a throwaway HOME) under `$TMPDIR`, runs `kit-info tidy` there, runs the generated script
only in that scratch repo, and deletes the scratch tree. Run one with `bash <path>`.

## Findings

- [confirmed] **medium** · `lib/tidy.sh:162-174` (`tidy_dirty`, the `done < <(git status …; printf '\0')` at :171):
  a `git status` that fails reads as clean. A really dirty worktree with an unreadable index lists `clean up`, is
  counted by health's `WARN tidy` (`:242`) and goes in the script. Only git's own refusal stops the removal, and the
  script then exits 128 there, so nothing after that line ever runs. This is AGENTS.md Traps' `while … < <(cmd)` hiding
  a failure, in a check that decides deletion. Repro: `repro-1-status-failure-reads-clean.sh` (status exits 128;
  listing `clean up`; `WARN tidy repo: 2 …`; the script stops with `fatal: … index file smaller than expected`). Fix: end
  the substitution with an exit sentinel (as `tidy_scan` does at :70), and on failure mark the worktree kept (for example
  `kept: status unreadable`) in `tidy_scan` and skip it in `tidy_health_count`. Source: claude, codex.
- [confirmed] **medium** · `lib/tidy.sh:331-334` (no run-time check before `git -C <repo> worktree remove <path>`):
  a detached worktree listed `clean up` that gets a commit before the user runs the script is still removed. The script
  exits 0 with `Done.`, and the new commit is on no ref (`git fsck` shows it unreachable). The design's "State machine"
  (design.md:104-108) says every change between listing and running is caught; this one isn't. A worktree on a branch is
  safe, because `del_branch` stops on the moved branch. Repro: `repro-4-detached-head-moved.sh`. Fix: needs a locked
  test edit either way (the locked script test pins `del_branch` as the only function at :168 and each command line at
  :196-202; the locked T2 test pins a stale detached worktree as `clean up` at :237 and :312), so it is spec question
  **D-6** below. Source: codex (its P1), confirmed by claude.
- [confirmed] **low** · `lib/tidy.sh:298-305` (`IFS=$'\t' read -r id nm st ep` over jq's `@tsv`): tab is IFS
  whitespace, so an empty field collapses. A session with a null or empty name shows its state as its name and its
  epoch as its state, its age as `?`, and a 12-day-old one is never stale (no R10 comment, not counted), against R7
  and R10. Repro: `repro-2-session-empty-name.sh` (`session s-noname  failed  1788963200  ?  age unknown`, while the
  same session with a name reads `12d  stale`). Fix: have jq join the fields with a non-whitespace separator (`\u001f`)
  and read with `IFS=$'\x1f'`, or map empty fields to `-` in jq. Source: claude, codex.
- [confirmed] **low** · `lib/tidy.sh:291` (`timeout "$secs" claude agents …`, no `-k`): a CLI that ignores or hangs
  on SIGTERM is never killed, so R7's 20 s bound doesn't hold. The listing and `--script` wait for it, for ever if it
  never exits. Repro: `repro-3-timeout-no-kill.sh` (a 1 s bound through `KIT_TIDY_SESSIONS_SECS`, with a stub that
  ignores TERM: 8 s elapsed). Fix: `timeout -k 2 "$secs" …`, and read exit 137 as "took too long" too. Source: codex,
  confirmed by claude.
- [confirmed] **low** · `lib/tidy.sh:118-131` (the worktree verdict): a stale, held, clean worktree with a populated
  submodule lists `clean up`, but `git worktree remove` without `--force` refuses it (`working trees containing
  submodules cannot be moved or removed`). The script stops there on every run, and the stale branches after it are
  never deleted. Repro: `repro-5-submodule-worktree.sh`. Fix: keep such a worktree (`kept: submodules`, for example
  when the worktree's git dir has `modules/` or its index holds a populated gitlink); never `--force`. Source: codex,
  confirmed by claude.
- [confirmed] **low** · `rules/CORE-RULES.md:99-104` (`## Background work`): R16 (requirements.md:139-147) says what
  the section SHALL say, and four clauses are missing: Monitor "with a timeout sized to the job", "never use Monitor as
  a timer", "or name each one you leave running and why", and give the script "as an action script (Copy-ready
  steps)". The locked `tests/test-core-rules-background.sh` checks keywords only, so it passes. Repro:
  `repro-8-r16-clauses.sh` (lists each R16 clause as present or MISSING). Fix: reword the four bullets to carry those
  clauses. The section is 6 lines and may grow to 10, so no locked edit is needed. Source: claude.
- [confirmed] **low** · `docs/specs/core-0-7-0-tidy/release-notes.md:38`: says health counts worktrees "held by the
  base". `tidy_health_count` (`lib/tidy.sh:223-240`) also counts ones held by a remote-tracking base or a
  `BRANCH_PREFIX` branch, as R15 says (held by R2). Repro: `repro-7-health-vs-listing.sh` (health counts `wt-ship`,
  held by `ship/x`, `wt-rem`, held by `origin/main`, and the detached `wt-det`: 4). Fix: "held (by the base, its
  remote-tracking branch, or a `BRANCH_PREFIX` branch)". Source: claude.
- [confirmed] **low** · `lib/tidy.sh:171` with `git worktree remove` (`:334`): ignored files don't make a worktree dirty,
  and `worktree remove` deletes them without `--force`. A stale worktree whose only copy of `.agent/review/x.md` (ignored
  here through `.git/info/exclude`) lives there lists as clean, and the script deletes the note. Nothing in the listing,
  the script or the release notes says so. Repro: `repro-6-ignored-files-removed.sh`. Fix: spec question **D-7** below.
  Its default is a known-limit line in release-notes.md. Source: claude.

## Dropped

- [dropped] `del_branch`'s compare then `branch -D` is not atomic (codex P1, `lib/tidy.sh:378-381`): the window is
  between two consecutive git calls in a script the user runs by hand, on a branch idle 7+ days. A repro would have to
  fake the concurrent writer, so there's no realistic evidence. An atomic `git update-ref -d refs/heads/<b> <sha>` would
  also give up `branch -D`'s refusal of a checked-out branch. Sequential moves are caught (R9; the script test's
  moved-branch case passes).
- [dropped] `refs/remotes/?*/<base>` (`lib/tidy.sh:79`, `:231`) also matches `refs/remotes/origin/x/main`. That is R2's
  literal `refs/remotes/*/<base>`, remote names may hold a `/`, and a commit on any remote-tracking ref is on a remote.
  No loss shown.
- [dropped] A prunable detached worktree is pruned whatever holds its HEAD: design.md section 3, row 2, decides that
  explicitly (R8 step 2).
- [dropped] `export GIT_OPTIONAL_LOCKS=0` (`lib/tidy.sh:7`) applies to the whole `kit-info` process, health's own `git
  status` included. It only stops index refreshes: no output changes, and every locked test passes.
- [dropped] R15 agreement between `tidy_health_count` and `tidy_scan`: repro 7's mixed repo (held by the base, by
  `origin/main`, by `ship/x`, detached, dirty, locked, fresh, unmerged) gives health 4 and the listing 4 worktree
  `clean up` rows. Health only WARNs (`hline WARN` leaves `H_FAIL` alone), moab preflight maps WARN to a note
  (`lib/moab/stage.sh:243`), and nothing prints when the count is 0 or can't be read.
- [dropped] R13: repro 7 snapshots the `.git` tree (names, sizes, mtimes), every worktree's files, HEADs, refs and the
  worktree list, before and after `tidy`, `--script`, `--days 0` and health. Nothing changed.
- [dropped] Sessions (R7, D-1 A): the CLI is called only at `lib/tidy.sh:289` (`command -v`) and `:291` (`timeout …
  agents --json --all --cwd <root> </dev/null 2>/dev/null`), the shape is checked with `jq -e` before use, and no path
  under `~/.claude/` appears in the code. Ids and states go through `tidy_plain` (control characters become `?`) before
  the `#` comment, so a newline can't start a command line. Health never calls it.
- [dropped] Quoting and order (R8): every path and name in the script is `printf %q`'d (`lib/tidy.sh:326-346`, echo
  messages included), shas come from `for-each-ref`, there is no `--force` anywhere, and remove, prune, delete is the
  order per repo. D-4 A holds: a `BRANCH_PREFIX` branch is held only by the base or a remote-tracking base (`:116`,
  `:143`); repro 7 shows `ship/x` kept `unmerged`.
- [dropped] Process note, not a bug: `docs/proposals/T2-impl.md` is D-5's brief, already filed in decisions.md. It can
  leave the branch before the PR.

## Spec questions

Filed by the lead (this review ran in an unattended run and doesn't write `decisions.md`). Both briefs pass `dec_lint`.
Copies are in `.agent/tmp/s2c-review-brief-head.md` and `.agent/tmp/s2c-review-brief-ignored.md`; `kit-status`
assigns the ids. D-6 blocks the merge more than D-7 does. Its options A and B need a locked test edited, so a run
can't land them (AGENTS.md, Hawthorne). D-7 can safely take its default.

### D-6: Should `kit-info tidy --script` refuse to remove a worktree whose HEAD moved after the listing?   [blocks: S2c merge]  [reversible: yes]
**Why it matters now:** a detached worktree listed `clean up` that gets a commit before the script runs is still removed, leaving that commit on no ref (review-s2c.md, repro 4). Every code fix needs a locked test edit.
**Context:**
- R9 checks the commit for branches only (requirements.md:101). The design's "State machine" (design.md:104-108) claims every change between listing and running is caught; this one isn't.
- A worktree on a branch is safe: the commit moves the branch, and `del_branch` stops.
- Locked `tests/test-kit-info-tidy-script.sh:168` pins `del_branch` as the only function, :196-202 pin each command line; locked `tests/test-kit-info-tidy.sh:237,312` pin a stale detached worktree as `clean up`.
**Options:**
  A. A helper `rm_worktree <repo> <path> <sha>` that stops when HEAD moved. Closes the gap; two locked checks edited.
  B. List detached worktrees `kept: detached`. Edits the T2 test's two detached checks; misses one switched to detached later.
  (C. defer — ship as is, with a known-limit line in release-notes.md; a run's default.)
**Recommendation:** A because it covers every HEAD change, as R9 does for branches. Confidence: medium.
  What would change it: wanting S2c merged now with no locked edit.
  If it turns out wrong: an extra STOP; re-listing prints a fresh script.
**Timeline impact:** A or B: about 20 minutes at the check-in plus one fix task; C: none.

### D-7: Should `kit-info tidy --script` remove a worktree that holds ignored files, such as `.agent/` notes?   [blocks: S2c merge]  [reversible: yes]
**Why it matters now:** the listing calls such a worktree clean, and `git worktree remove` deletes ignored files without `--force` (review-s2c.md, repro 6), so a note that exists only there is lost, unannounced.
**Context:**
- R1: dirty means holding "names ... git doesn't have" (requirements.md:59); the design's `git status --untracked-files=all` leaves ignored files out (design.md:30).
- This repo ignores `.agent/` (`.git/info/exclude`), where agents write reviews and evidence.
- Counting every ignored file would keep nearly every worktree with build output (a guess).
**Options:**
  A. Count ignored files under `.agent/` as dirty (`kept: dirty`). Keeps kit notes; one more status call per candidate; no locked test seems to pin it (a guess).
  B. Remove as now, with a known-limit line in release-notes.md. No code change.
  (C. defer — a run's default is B's line only.)
**Recommendation:** B because notes normally reach the ship branch or the main checkout's `.agent/`, and A guesses which ignored paths matter. Confidence: low.
  What would change it: agents keeping the only copy of evidence in a worktree's `.agent/`.
  If it turns out wrong: a missing note shows up at review; A is a few lines in lib/tidy.sh.
**Timeline impact:** none for B or C; A adds one small task.

## For the fix round

AGENTS.md: a fix round that touches a guard, a hook or the installer gets its own review. This one touches none, but
`lib/tidy.sh` decides what a deletion script names, so a short re-review of the fix round is worth it. New cases go in
new test files (every file here is locked). The `tidy_dirty` and submodule fixes change verdicts only for inputs the
locked generators don't make (a guess, from reading them).
