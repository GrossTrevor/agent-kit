fix-needed

# core-hawthorne-fold, S6c round 7: the narrow review of fix round 6 (T12: the fold's two listings read through a process substitution with an exit sentinel)

**Verdict: request changes (small; nothing in T12's code).** The two new reads are sound. I tried signals, a closed
stdin, a stdin that holds a sentinel, `ulimit` (`-n`, `-f`, `-v`, `-u`), `TMOUT`, IFS, 13 `SHELLOPTS` options, 12
`BASHOPTS` options, names that spell the sentinel, and rename entries. None of them made either read end early with
`*-exit=0`, or report "clean" or "nothing holds" when it shouldn't. R6-1 and R6-2 are closed: the r6 suite passes 214
of 214 on HEAD and fails 64 against main. There are four findings, and none of them fails open against main
(`40705ee`):

- the r6 suite doesn't notice when both sentinel checks are removed (R7-2, codex);
- two of T12's release-notes lines say more or less than the fold does (R7-3, codex; R7-4);
- a data-loss edge that was already on main: a tracked file named only `\n` (R7-1, codex).

Under D-13 A, none of them needs a fix round. R7-1 is either a known limit or a one-line fix (tested below). R7-2 is a
new test file. R7-3 and R7-4 are rewordings.

- Branch: `ship/core-0-4-0-s6c-core-hawthorne-fold` at `0e81557`. The change under review is `git diff main...HEAD`:
  `lib/hawthorne/run.sh` (`hw_repo_dirty` 828-838, `hw_fold_held` 910-915), `release-notes.md` lines 36-40 and the new
  `tests/test-hawthorne-fold-review-r6.sh`. Compared with main at `40705ee` (S6b's merge).
- Reviewed against: plan.md T12 and `## S6c` step 2, D-5 A, D-13 A, and round 6's review
  (`docs/proposals/core-hawthorne-fold-review-s6b-r6.md`).
- `agent-verify diff`: RISK, 3 files. Needs attention: "untested: file" for `lib/hawthorne/run.sh` and for
  `tests/test-hawthorne-fold-review-r6.sh`. That is expected: the repo has no stack module, and its tests run through
  `tests/run.sh`. No dependency changes, no deleted tests.
- Verify logs: `.agent/logs/full-01-extra-tests-run-sh.log` was written at 03:10, after HEAD's commit at 02:54. It
  shows 196 suites with 0 failing, among them `test-hawthorne-fold-review-r6.sh (tests 214)`, every other fold suite
  and shellcheck (277 files). Gitleaks found nothing, and there is nothing risky in the added lines.

All repro scripts and outputs are in `.agent/tmp/review-s6c-r7/` in the main checkout. Every run uses a scratch core
made with `git archive` under `$TMPDIR`. The end-to-end runs use tests/lib.sh's throwaway `$WORK` and `HOME`, like
round 6's harness.

- `suite.sh` (`suite-*.out`) runs HEAD's r6 test against three cores: head, main with the test copied in, and
  `mutant`, which is HEAD with both sentinel checks replaced by `:` (`mutate.py`).
- `unit7.sh` (`unit7-head.out`, `unit7-main.out`, run by `run-unit7.sh`) extracts the two functions and probes each
  one the way the fold calls it (`out=$(fn …)`). The scratch repo has a dirty `a.txt`, and a worktree that holds the
  commit.
- `sig7.sh` (`sig7.out`, with `cons.sh`) runs HEAD's read shape over 60000 entries. It sends each signal from 1 to 31
  to the real `find` and `git` processes while they are blocked on the full pipe.
- `e2e7.sh` (`e2e7-head.out`, `e2e7-main.out`, `e2e7-mutant.out`, summary in `e2e7-summary.out`, run by
  `run-e2e7.sh`) runs `hawthorne fold` end to end on both mocks.
- `cand7.sh` (`cand7-*.out`, with `splice-r7-1.py`) tests R7-1's candidate.

## Answers to the lead's questions

- **Does the test catch the old code?** Yes. Against main it fails 64 of 214, and HEAD passes 214 of 214. But it
  doesn't catch the sentinel checks being dropped: the mutant passes 214 of 214 (R7-2).
- **A signal to the producer:** every signal that kills `find` or `git status` leaves a non-zero status in the final
  chunk, for example `…entry-054664-find-exit=143` or `?? untrackedstatus-exit=137`. A partial entry only gets glued in
  front, so the chunk can never equal `*-exit=0`. The signals that don't kill always gave the full listing and status
  0: CHLD, CONT, URG and WINCH, and STOP, TSTP, TTIN and TTOU followed by CONT. INT and QUIT gave the full listing too.
  My guess, not checked: bash ignores those two in asynchronous children. With SIGCHLD ignored when bash starts
  (python execs bash with `SIG_IGN`), the exit statuses are intact: `find-exit=1`, `status-exit=128`, and `( exit 3 )`
  gives 3.
- **Closed or redirected stdin:** with `exec 0<&-`, or a stdin that holds `x\0status-exit=0` or `x\0find-exit=0`, both
  functions report what they should. End to end, a fold run with stdin closed refuses the held range (case
  stdinclosed, exit 3).
- **`ulimit`:**
  - `-n` 3 to 5: bash says "cannot make pipe for process substitution" and then "ambiguous redirect". The loop never
    runs and the function returns 1. The stdin that holds a sentinel is never read.
  - `-n` 6 and up: a normal result.
  - `-f 0` and `-v` 50000 or 200000: no effect, because the output goes to a pipe, not a file.
  - `-u 1`: the fork fails and the function returns 254.
  - All of these fail closed.
- **`TMOUT=1` with a producer that takes 2 s:** the read times out and the function returns 1. That fails closed (a
  false refusal only when a listing takes longer than `TMOUT`). Main reads a regular file, so `TMOUT` doesn't affect
  it.
- **A producer whose output spells the sentinel:** each case is reported, not swallowed:
  - a tracked file named `status-exit=0`, with an edit (dirty prints `status-exit=0`);
  - a staged rename to `find-exit=0` (prints `find-exit=0`);
  - an admin dir named `find-exit=0` that holds the commit (held prints "the worktree …/find-exit=0 (refs/worktree/hold
    )").

  Each entry is NUL-terminated, and only the printf's chunk is unterminated, so a name can't become the final chunk.
  A rename's second, old-path record is read as an entry of its own, and dirty prints it minus three characters
  (`tus-exit=0`). That is harmless (one more line, so it fails closed) and already on main.
- **SHELLOPTS, BASHOPTS, IFS:** at the function level, these change nothing: `allexport`, `errexit`, `errtrace`,
  `functrace`, `noclobber`, `noglob`, `nounset`, `pipefail`, `posix`, `privileged`, `xtrace`, `physical`, and
  `errexit` with `inherit_errexit`; the shopt options `dotglob`, `extglob`, `failglob`, `globstar`, `lastpipe`,
  `nocaseglob`, `nocasematch`, `nullglob`, `xpg_echo`, `inherit_errexit`, `globasciiranges` and `extdebug`; and `IFS`
  set in the environment or in the shell. `keyword` makes `hw_fold_held` return 1, which fails closed. End to end:
  - `noclobber` still exits 2 with nothing changed. The dirty check has no temp file any more, so it is now
    `st_update`'s own `.tmp.*` file that refuses.
  - `errexit` exits 1 with nothing changed.
  - `noglob` in the web mock refuses a held range and folds an intact one.
- **The process substitution failing to start:** covered by `ulimit -n` and `-u` above. In each case the loop doesn't
  run, `fin` stays empty, and the function fails.
- **Exported functions:** an exported `read` that returns 1 makes main's two functions report "clean" and "nothing
  holds" (`unit7-main.out`, `func-read`). HEAD's fail, because `fin` stays empty. T12 closes that one. A `find` or
  `printf` that forges the sentinel is R6-4's class (the known limit).
- **R6-3's line** holds for a single glob, for literal paths and for the web mock (noglobweb, noglobwebok), but not
  for a list that mixes a glob and literal paths (R7-3). **R6-4's line** leaves out the dirty check (R7-4).

## Findings

- [confirmed] R7-1 low: lib/hawthorne/run.sh:835, read at :955-956. Repro: `e2e7.sh` case newline (`e2e7-head.out`,
  `e2e7-main.out`; both mocks) and `unit7.sh` `name-newline-only`. Fails open vs main: no, because main does the same.
  A tracked file named `\n` has an uncommitted edit, and nothing holds the range. `git status -z` says ` M \n\0` and
  exits 0, `hw_repo_dirty` prints `\n\n`, and `$(…)` strips both newlines. Check 6 then reads the tree as clean. The
  rebase stops ("Please commit or stash them."), `hw_fold_back`'s `reset --hard` runs, and the edit is gone: 0 copies
  left, on HEAD and main, web and workspace. Fix: print the path with its newlines spelled out,
  `printf '%s\n' "${p//$'\n'/\\n}"` (`splice-r7-1.py`, tested below), or add a known-limit line. Source: codex
  (repro'd end to end by claude).
- [confirmed] R7-2 medium: tests/test-hawthorne-fold-review-r6.sh:196-199. Repro: `suite.sh` (`suite-mutant.out`:
  214 of 214 pass with both `[[ "$fin" == *-exit=0 ]] || return 1` lines removed) and `e2e7.sh` cases failfind and
  failstatus (`e2e7-head.out` against `e2e7-mutant.out`). Fails open vs main: no. This is a test gap, and HEAD's code
  is right. Fix: a new test file (the r6 file is now locked) with two deterministic failing producers on both mocks:
  a `find` on PATH that prints nothing and exits 1 while hold holds ALPHA, and a `git` that exits 128 on `status`
  while `a.txt` has an uncommitted line. Each wants exit 3, the branch unchanged and the line kept. Source: codex.
- [confirmed] R7-3 low: docs/specs/core-hawthorne-fold/release-notes.md:36-38. Repro: `e2e7.sh` cases noglobmix and
  noglobmixctl (workspace). The kit's `WORKSPACE_REPOS` is `src/*` and then `src/pkgb`. Under `SHELLOPTS=noglob` the
  fold exits 0 and prints nothing, and pkga's two fixups are left unfolded. The line says exit 2. Without noglob (the
  control), it folds pkga. Fails open vs main: no (a doc line, and nothing unsafe changes). Fix: reword (below).
  Source: codex.
- [confirmed] R7-4 low: docs/specs/core-hawthorne-fold/release-notes.md:39-40. Repro: `e2e7.sh` case nostatus
  (web). A `git` first on PATH answers `status` with nothing and exit 0, and runs the real git otherwise. `a.txt` has
  an uncommitted line. The fold exits 3 ("the rebase stopped"), and the line is gone: 0 copies, on HEAD and main. The
  line names only "nothing holding the range". Fails open vs main: no (the same class). Fix: reword (below). Source:
  claude.
- [dropped] A signal to `find` or `git status` (`sig7.out`): a terminating signal always leaves a non-zero status in
  the final chunk, and the others leave the full listing.
- [dropped] SIGCHLD ignored at start (`sig7.out`): the statuses are intact.
- [dropped] A closed stdin, or a stdin that holds a sentinel (`unit7-*.out`; e2e stdinclosed): correct results.
- [dropped] `ulimit -n`, `-f`, `-v`, `-u` (`unit7-*.out`): each one fails closed or has no effect.
- [dropped] `TMOUT=1` (`unit7-head.out` tmout-1, tmout-env; e2e tmout): it fails closed. A false refusal happens only
  when a producer is slower than `TMOUT`.
- [dropped] Names that spell the sentinel, and rename entries (`unit7-*.out`): all are reported. The extra old-path
  line of a rename fails closed and is already on main.
- [dropped] SHELLOPTS, BASHOPTS and IFS (`unit7-*.out`; e2e noclobber, errexit, noglobweb, noglobwebok): no change
  from the baseline, or fails closed.
- [dropped] An exported `read` (`unit7-*.out` func-read): HEAD fails closed where main fails open. The forging
  variants are R6-4's known limit.

### R7-1: a tracked file named only `\n` reads as a clean tree (already on main)

- **Fails open against main `40705ee`:** no (main does the same). **Introduced by fix round 6:** no. It is the print
  in the loop, which T12 didn't touch.
- **Severity:** low. It needs a tracked top-level path made only of newlines, and only that file's uncommitted edit
  is lost. Any other dirty path makes the output non-empty, and so does a path like `dir/\n`. An untracked file of
  that name isn't at risk, because the reset doesn't touch untracked files.
- **Candidate fix (`cand7.sh`):** in `hw_repo_dirty`, `printf '%s\n' "${p//$'\n'/\\n}"`. On a scratch core it is
  shellcheck clean. With it, case newline refuses on both mocks with "the tree isn't clean: \n" and the line is kept
  (6 of 6). test-hawthorne-fold passes 288 of 288, -review-r5 174 of 174, -review-r6 214 of 214, and test-contract-fold
  983 of 983. `hw_tree_dirty` (run.sh:144, the run's own clean-tree check) prints the same way. I didn't run a repro
  for it, so it is not a finding. A fix would treat both the same.
- **If it stays a known limit instead:** "A tracked file whose whole name is newlines, with an uncommitted change,
  reads as a clean tree: the rebase stops, and the reset discards that change."

### R7-2: nothing tests the sentinel checks themselves

- **Fails open against main:** no. HEAD's code refuses both failing producers. **Severity:** medium. These two checks
  are the whole fail-closed half of T12. Removing them changes nothing the suite sees, yet then the fold folds a held
  range (failfind: mutant exit 0, `ship/fold-demo` rewritten) and loses an uncommitted edit (failstatus: mutant exit 3
  after a stopped rebase, 0 copies left). HEAD refuses both ("can't list the refs and worktrees…" and "can't read the
  tree's state"), and the edit is kept. The race cases can't catch this: after T12, neither producer reads `TMPDIR`.
  AGENTS.md says fix rounds here have loosened what they fixed more than once.
- **Fix:** a new test file (for example `tests/test-hawthorne-fold-review-r7.sh`), with the failfind and failstatus
  cases from `e2e7.sh` on both mocks, and an intact control that folds.

### R7-3: the noglob line doesn't cover a list that mixes globs and literal paths

- `kc_repos` (lib/common.sh:238-252) returns the status of the last entry's test. Under noglob, a glob entry matches
  nothing. With a glob followed by a literal path, it returns 0 with only the literal repos. The fold then folds those
  repos, skips the rest without saying so, and exits 0. With the glob last it returns 1, which is "can't list the
  repos".
- **Wording:** "Under `SHELLOPTS=noglob`, each glob in `WORKSPACE_REPOS` (the default `src/*`) matches nothing. When
  the list's last entry is a glob, the fold stops at "can't list the repos" (exit 2, nothing changed). Otherwise it
  folds only in the repos named by literal paths and skips the others without saying so. With `kit_list_repos`, the
  fold lists the repos and reads each one's worktrees as usual."

### R7-4: the PATH and environment line leaves out the dirty check

- **Wording:** "The fold trusts the tools it finds on PATH and the shell's environment: a PATH entry or an exported
  function that replaces `git`, `find` or another tool it calls can make it see nothing holding the range, or see a
  dirty tree as clean, and then the rebase stops and the reset discards the uncommitted change."

Codex second opinion: run. `codex review --base main` (`codex-review.out`) reported one P2: the r6 suite would pass
with the exit-marker checks removed. That is confirmed by the mutant (R7-2). `codex exec`, with REVIEW.md's
priorities and the narrow prompt (`codex-exec.out`), reported two items, and both are confirmed end to end: the
newline-named tracked file (R7-1, which codex built with an in-memory index; reproduced here with a real committed
file) and the mixed noglob list (R7-3). Neither codex run reported a way to forge or cut short the sentinel.
