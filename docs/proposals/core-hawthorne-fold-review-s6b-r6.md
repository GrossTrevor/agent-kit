fix-needed

# core-hawthorne-fold, S6b round 6: the narrow review of fix round 5 (hw_fold_held lists the admin dirs with find)

**Verdict: request changes.** Fix round 5 closes R5-1 to R5-3 for real, and it reopens nothing from rounds 1 to 5. But
its listing goes through a named temp file in `$TMPDIR`. If another process unlinks that file between `find` and the
read, the read fails silently and the fold folds a range a worktree holds (R6-1). Main (`9f69615`) refuses that case 8
times out of 8. HEAD folds it 8 times out of 8. Fix round 5 introduced it. D-4 A made this the last round tonight, so
R6-1 goes into the brief. A 5-line candidate fix is tested below. The decision for the check-in is in
`docs/proposals/core-hawthorne-fold-review-s6b.md`.

- Branch: `ship/core-0-4-0-s6b-core-hawthorne-fold` at `f852b51`. The change under review is `git diff HEAD^1 HEAD`:
  `lib/hawthorne/run.sh` lines 908 to 914 and the new lines 28 to 36 of `release-notes.md`. Compared with main at
  `9f69615`.
- Reviewed against: D-4 A (the cap: R5-1 to R5-3 only, then this narrow review), round 5's review
  (`docs/proposals/core-hawthorne-fold-review-s6b-r5.md`), plan.md `## S6b` step 3.
- `agent-verify diff`: RISK, 8 files. Needs attention: "untested: file" for `lib/hawthorne/run.sh` and for
  `tests/test-hawthorne-fold-review-r3.sh`, `-r4.sh` and `-r5.sh`. That is expected: the repo has no stack module, and
  its tests run through `tests/run.sh`. No dependency changes, no deleted tests.
- Verify logs: `.agent/logs/fast-01-extra-tests-run-sh.log` was written at 00:46, after HEAD's commit at 00:38. It
  shows 195 suites with 0 failing, `test-hawthorne-fold-review-r5.sh (tests 174)` among them. The full log (23:15) is
  older than rounds 5 and 6. I re-ran the fold suites on HEAD (`suites.sh`). All pass: fold 288, -report 159,
  -review-r1 121, -review-r2 44, -review-r3 92, -review-r4 216, -review-r5 174, contract-fold 983.
- Rounds 4 and 5 re-run on HEAD (`rerun.sh`): r4 `repro.sh` passed 50 of 50. In `repro2.sh` and `repro3.sh` every
  held layout is refused. Only the controls fold (relative, relative-repair, intact), as on round 5's HEAD. In r5
  `repro5.sh`, dotdot, noglob and unreadable are refused on both mocks. The cases left are the three known limits:
  forged folds, and orphan and linked are refused. Nothing reopened.
- No false refusal for intact worktrees: the r5 suite's fold side passes. This repo's own 27 worktrees
  (`git worktree list`, one locked) go through HEAD's `hw_fold_held` with rc 0 and nothing reported
  (`unit-read.sh` section 4).

All repro scripts are in `.agent/tmp/review-s6b-r6/` in the main checkout. `repro6.sh` uses round 5's harness
(`tests/lib.sh`, a throwaway `$WORK` and `HOME`, both mocks, `RUN_FOLD_FIXUPS=on`). Each case says what it wants:
3 means held, so refuse and leave the ship branch alone; 0 means nothing holds, so fold. `run6.sh` runs it against
scratch cores from HEAD and `9f69615`, with outputs in `repro6-head.out` and `repro6-main.out`.

## Answers to the lead's questions

- **Is `find` looked up on PATH?** Yes, like everything else: `bin/hawthorne` starts with `#!/usr/bin/env bash`, and
  `git`, `jq`, `mktemp`, `cat`, `find`, `head` and `grep` are all looked up on PATH (`tools.sh`). Bash also imports
  exported functions (`BASH_FUNC_<name>%%`). A fake `find` on PATH (pathfind) or an exported `find` function (funcfind)
  makes HEAD fold a held range where main refuses. But a fake `git` that answers `for-each-ref` with nothing (pathgit)
  makes main fold it too. So this is the same class as before, not a new one: R6-4 below, a known-limit line.
- **TMPDIR pointing somewhere odd:** it fails closed. With a missing dir or a read-only dir, the dirty check's own
  `mktemp` fails first, and the fold refuses with "can't read the tree's state" (exit 3). That is the same on main.
  `TMPDIR=<common>/worktrees` gives a false refusal on HEAD ("admin entry …/tmp.XXXX, which is not a directory") where
  main folds. That fails closed and nobody sets it (dropped below). The candidate removes it.
- **A race between find and the loop:** this is R6-1. Unlinking the temp file makes the read fail open. An admin dir
  added after `find` runs isn't read, but the glob and `git worktree list` had that same window, and the existing known
  limit (nothing else writes while the fold runs) covers it.
- **Names with newlines:** NUL-safe. An admin dir renamed `hold<NL>x`, with hold's `.git` pointed at it, is still
  read by git, and the fold refuses it on both mocks (case newline). `-hold` is refused too (case dashname).
- **A dir readable only through an ACL:** not run, because there is no `setfacl` in the sandbox. By reasoning: bash's
  `-r` and `-x` checks honour ACLs, and for the owner the ACL's owner entry is the mode bits. No evidence either way,
  so dropped.
- **Does it reopen R4-1 to R4-4 or anything earlier?** No (see above).
- **Release-notes lines:** orphan (line 28) and linked (line 30) are true, per repro5's orphan and linked outputs. The
  orphan line's "until it has a commit" is reasoned, not run. The R5-6 line (32 to 35) is true, and is now tested at
  the level of the two reads the fold makes. `probe-store.sh` on git 2.53 forges O three ways: a forged O packed by
  `repack -a -d`, a commit-graph written while O was forged (with the real loose O put back afterwards), and the real
  O removed with a forged copy in an `objects/info/alternates` store. Each one hides `other` from both
  `for-each-ref --contains` and `merge-base --is-ancestor`. It was not run end to end through the fold, but the
  loose-object case was (r5 forged), and the fold makes only those reads. The wording can stay as it is. The noglob
  line (36) holds for the mock's `WORKSPACE_REPOS=src/*` (case noglobws: exit 2, "can't list the repos", branch
  unchanged), but it is too broad (R6-3).

## Findings

- [confirmed] R6-1 medium: lib/hawthorne/run.sh:910-913. Repro: `run6-race-n.sh` (HEAD folds 8 of 8, main refuses 8
  of 8), plus the function-level `unit-read.sh`. The listing writes `find`'s output to a named `mktemp` file and reads it
  back by path. The `done < "$tmp"` redirect isn't checked. If another process unlinks or replaces the file first, the
  array is empty and the function reports that nothing holds the range. Fix: read `find` through a process
  substitution, with its exit status appended as a final chunk that must say `find-exit=0`
  (`splice-candidate.py`, tested below). Source: claude and codex.
- [confirmed] R6-2 medium: lib/hawthorne/run.sh:828-837. Repro: `run6-racedirty.sh` (main and HEAD, 3 of 3 each).
  This is outside round 6's scope and already on main. `hw_repo_dirty` has the same pattern, and fix round 5 copied
  it. The same concurrent deleter hides an uncommitted tracked edit, the rebase stops on it, and `hw_fold_back`'s
  `reset --hard` throws the edit away. Fix: the same sentinel read for `git status -z` (not in the candidate). Source:
  claude.
- [confirmed] R6-3 low: docs/specs/core-hawthorne-fold/release-notes.md:36. Repro: `noglob-repos.sh`. Under
  `SHELLOPTS=noglob`, only a glob in `WORKSPACE_REPOS` (the default, `src/*`) lists nothing. A literal
  `WORKSPACE_REPOS` or a kit's `kit_list_repos` still lists the repos, and the fold then goes on. Fix: reword (below).
  Source: codex.
- [confirmed] R6-4 medium: lib/hawthorne/run.sh:911 (and every git call). Repro: `repro6.sh` cases pathfind, funcfind
  and pathgit. The fold trusts PATH and exported functions: anything that replaces `find` or `git` can make it read
  nothing. This fails open on main too (pathgit), so it is the same class. Fix: a known-limit line (below). There is
  no general fix. Source: claude.
- [dropped] `SHELLOPTS=noclobber` (codex): HEAD and main both exit 2. The dirty check's own `mktemp` redirect fails
  before `hw_fold_held` runs (`repro6-codex-*.out`). It fails closed and is not new.
- [dropped] A regular file `<common>/worktrees/..note` (codex): HEAD refuses ("…/..note, which is not a directory")
  where main folds (`repro6-codex-*.out`). It fails closed. Since the round 4 fix, every non-directory entry is refused
  by design (a file named `note` matched `*`), and round 5 only adds names starting with `..`. Git never writes files
  there.
- [dropped] `TMPDIR=<common>/worktrees`: a false refusal on HEAD (case tmpinwt). It fails closed, and the TMPDIR is
  contrived. The candidate removes it (no temp file).
- [dropped] `umask 0400`: `mktemp`'s file becomes write-only and `hw_fold_held` returns 0 with nothing reported
  (`unit-read.sh` section 2). But end to end, `st_update`'s own `mktemp` file is unreadable too. So the pre-rebase
  state write dies (exit 2, branch unchanged) on HEAD and main alike (cases umask and umaskshared). Folded into R6-1.
- [dropped] A missing or read-only TMPDIR: exit 3, "can't read the tree's state", on HEAD and main alike.
- [dropped] Newline and leading-dash admin dir names: refused on both mocks.
- [dropped] A dir readable only through an ACL: not run (no `setfacl`), so no evidence.
- [dropped] An admin dir added between `find` and the loop: the same window as the glob and `worktree list`. The
  existing known limit covers it.

### R6-1: an unlinked listing file reads as "nothing holds"

- **Fails open against main `9f69615`:** yes (main refuses 8 of 8). **Introduced by fix round 5:** yes. The round 4
  glob and main's here-string have no named file.
- **Severity:** medium. It needs a concurrent process that deletes the files `mktemp` makes in the fold's `TMPDIR`: a
  background loop and a `TMPDIR=` prefix on `hawthorne fold`. Nothing in policy.sh refuses either one. That puts it
  below R5-1 and R5-2, because the fold's known limits already assume that no other process writes during a fold
  (for the checkout).
- **Repro:** `repro6.sh` case race (web). hold is detached at the base and holds ALPHA in `refs/worktree/hold`. A
  deleter (`deleter.sh`) runs `rm -f "$TMPDIR"/tmp.*` in a loop while the fold runs with `TMPDIR` set to that dir.
  `run6-race-n.sh HEAD head`: fold exit 0 and the ship branch rewritten, 8 of 8. `run6-race-n.sh 9f69615 main`: exit 3,
  8 of 8. In `run6-race.sh`'s first HEAD run only the first call was raced, and the after-check's second
  `hw_fold_held` caught it and reset the branch. In the 8 runs above both calls were raced.
- **Candidate fix (`splice-candidate.py`, run by `candidate-fix.sh`):**

  ```bash
  fin=""
  while IFS= read -r -d '' d || { fin=$d; false; }; do ents+=("$d"); done \
    < <(find "$common/worktrees" -mindepth 1 -maxdepth 1 -print0 2>/dev/null; printf 'find-exit=%s' "$?")
  [[ "$fin" == find-exit=0 ]] || return 1
  ```

  There is no path for another process to touch. A read that fails, or a `find` that fails, leaves `fin` not equal to
  `find-exit=0`, so the fold refuses. It works in bash 3.2 and later. On a scratch core it is shellcheck clean.
  Results: race folded 0 of 8 times. `repro6.sh` gives the same results as HEAD, except that tmpinwt now folds.
  `repro5.sh` is the same as HEAD. r4 `repro.sh` passes 50 of 50. test-hawthorne-fold 288 of 288, -review-r3 92 of 92,
  -review-r4 216 of 216, -review-r5 174 of 174, and test-contract-fold 983 of 983 all pass. Its test would go in a new
  `tests/test-hawthorne-fold-review-r6.sh`: the race case and a control that folds.

### R6-2: the same pattern in the dirty check discards an uncommitted edit (already on main)

- **Fails open against main:** no, because main does the same. **Introduced by fix round 5:** no (it is the pattern
  round 5 copied). **Severity:** medium (data loss of the run's own uncommitted work, with R6-1's reach).
- **Repro:** `run6-racedirty.sh` (`repro6d.sh`, made by `mk-racedirty.py`). `a.txt` has an uncommitted line, nothing
  holds the range, and the deleter runs. main and HEAD, 3 runs each: exit 3, "the rebase stopped (error: Please commit
  or stash them.)", and the edit is gone.
- **Candidate fix:** the same sentinel read for `git status --porcelain -z`. It is not tested here.

### R6-3: the noglob known limit is broader than what happens

- **Fails open:** no (a doc line). **Introduced by fix round 5:** yes. **Severity:** low.
- **Repro:** `noglob-repos.sh` runs HEAD's `kc_repos` under `SHELLOPTS=noglob`. With `src/*` it lists nothing
  (status 1). With `src/pkga` it lists `src/pkga`. With a `kit_list_repos` it lists that function's repos.
- **Fix (wording):** "Under `SHELLOPTS=noglob`, a workspace whose `WORKSPACE_REPOS` is a glob (the default `src/*`)
  stops at "can't list the repos" (exit 2, nothing changed). With literal paths or `kit_list_repos`, the fold lists the
  repos and reads each one's worktrees as usual."

### R6-4: the fold trusts PATH and exported functions

- **Fails open against main:** yes, for this instance: main refuses pathfind and funcfind because it doesn't call
  `find`. But the class fails open on main too (pathgit). **Introduced by fix round 5:** no. `find` joins `git`, `jq`
  and `mktemp`, which main already calls from PATH. **Severity:** medium (an environment prefix, R5-2's reach).
- **Repro:** `repro6.sh` cases pathfind (`PATH=<dir with a find that prints nothing>:$PATH`), funcfind
  (`BASH_FUNC_find%%=() { :; }`) and pathgit (a `git` that answers `for-each-ref` with nothing, while branch `other`
  holds ALPHA). HEAD folds all three. Main folds pathgit and refuses the other two.
- **Fix:** a known-limit line: "The fold trusts the tools it finds on PATH and the shell's environment: a PATH entry or
  an exported function that replaces `git`, `find` or another tool it calls can make it see nothing holding the range."
  Refusing `BASH_FUNC_*` in the environment would close the function half. PATH can't be pinned without breaking
  kits.

Codex second opinion: run. `codex review --base main` reported one P2, R5-7 again (the r4 suite bails on a git
without `--relative-paths`; still open, in the brief). `codex exec`, with REVIEW.md's priorities and a narrow prompt,
reported four items. The read failure (R6-1, found on my side too) is confirmed. `noclobber` and `..note` were dropped
because they fail closed (`noclobber` also fails on main). The noglob note (R6-3) is confirmed.
