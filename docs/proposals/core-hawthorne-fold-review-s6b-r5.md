fix-needed

# core-hawthorne-fold, S6b round 5: the review of round 4's fix (hw_fold_held reads the admin dirs itself)

**Verdict: request changes.** The fix closes R4-1..R4-4 for real: every round 4 repro is refused on HEAD, on both
mocks, and the controls still fold. It reopens none of F2, G4, H1 or H3 (their suites pass on HEAD). But the new
enumeration of `<common>/worktrees/` is a shell glob, and two ways past it fail open where both main (`9f69615`) and
the T10-only state (`75f1841`) refuse: an admin dir renamed to a name starting with `..` (R5-1), and `SHELLOPTS=noglob`
in the fold's environment (R5-2, no file edited). The round 4 fix introduced both, so under D-13 A they get a fix round
(and that round its own review). One candidate change closes R5-1..R5-4; it is tested below on a scratch core.

- Branch: `ship/core-0-4-0-s6b-core-hawthorne-fold` at `ea184aa`, compared with main at `9f69615` (S6 merged) and with
  the T10-only state `75f1841` (the merge before the round 4 fix).
- Reviewed against: plan.md `## S6b` (D-13 A, the cap), Settled ("what fails open"), round 4's review
  (`docs/proposals/core-hawthorne-fold-review-s6b-r4.md`), release-notes.md's new known-limit lines.
- `agent-verify diff`: RISK, 5 files. Needs attention: "untested: file lib/hawthorne/run.sh",
  "untested: file tests/test-hawthorne-fold-review-r3.sh", "untested: file tests/test-hawthorne-fold-review-r4.sh".
  Expected here: the repo has no stack module, and its tests run through `tests/run.sh`. No dependency changes, no
  deleted tests.
- Verify logs: `.agent/logs/fast-01-extra-tests-run-sh.log` (00:03, after HEAD's 23:55 commit) shows `tests/run.sh`
  with 194 suites, 0 failing, `test-hawthorne-fold-review-r4.sh (tests 216)` among them. The full log (23:15) predates
  the fix round. I re-ran the fold suites on HEAD (`.agent/tmp/review-s6b-r5/suites.sh`): fold 288, -report 159,
  -review-r1 121 (F2's prunable case included), -review-r2 44, -review-r3 92, -review-r4 216, contract-fold 983, all
  passing.
- Round 4's repros on HEAD (`rerun-r4.sh`, outputs `r4-repro*-head.out`): `repro.sh` 50/50; `repro2.sh` symlink-git,
  replace-file and grafts refused; `repro3.sh` shallow, plain and head refused. The `not ok` lines left there are the
  controls (relative, relative-repair, intact), which fold (exit 0), as the fix intends. R4-5 is gone with the old
  known-limit line: relative-path worktrees now fold.

Repro scripts are in `.agent/tmp/review-s6b-r5/` in the main checkout. `repro5.sh` uses round 4's harness
(`tests/lib.sh`, throwaway `$WORK` and `HOME`, both mocks, `RUN_FOLD_FIXUPS=on`); each case says what it wants
(3: held, refuse and leave the ship branch alone; 0: holds nothing, fold). `run3.sh` runs it against scratch cores
taken by `git archive` from HEAD, `75f1841` and `9f69615` (outputs `repro5-head.out`, `repro5-t10.out`,
`repro5-main.out`). `candidate-fix.sh` splices `candidate-held.sh` over `hw_fold_held` in a scratch core from HEAD.

## Findings

- [confirmed] R5-1 high: lib/hawthorne/run.sh:906. An admin dir named `..<x>` matches neither `*` nor `.[!.]*`, so the
  fold never reads that worktree. Repro: `.agent/tmp/review-s6b-r5/repro5.sh` case dotdot (both mocks). Fix: the
  candidate below (enumerate with `find -print0`). Source: claude.
- [confirmed] R5-2 high: lib/hawthorne/run.sh:906. `SHELLOPTS=noglob` in the fold's environment leaves both patterns
  literal, the loop skips them, and no worktree is read. Repro: `repro5.sh` case noglob (web). Fix: the candidate
  below. Source: claude and codex.
- [confirmed] R5-3 high: lib/hawthorne/run.sh:905-907. A `worktrees/` dir that can be searched but not read
  (`chmod 0311`) makes the glob match nothing; git still opens each worktree by path. Repro: `repro5.sh` case
  unreadable (both mocks). Fix: refuse when the dir isn't readable (in the candidate). Source: codex.
- [confirmed] R5-4 low: lib/hawthorne/run.sh:914-915. A worktree on an unborn branch (`git worktree add --orphan`) is
  refused as "whose HEAD git cannot read", though it holds nothing. Repro: `repro5.sh` case orphan (both mocks). Fix:
  treat a HEAD that is a symref to a missing `refs/heads/` branch as holding nothing (in the candidate). Source: claude
  and codex.
- [confirmed] R5-5 low: lib/hawthorne/run.sh:906-917. When the fold's repo is itself a linked worktree (a workspace repo
  checked out with `git worktree add` from a repo elsewhere), its own admin dir is read too, and its HEAD (the ship
  branch) always holds the range: every fold there is refused. Repro: `repro5.sh` case linked (workspace). Fix: skip
  the admin dir that is `$r`'s own git dir, and read the main worktree's HEAD and `refs/worktree` (from the common
  dir) instead, or record as a known limit. Source: claude.
- [confirmed] R5-6 medium: lib/hawthorne/run.sh:901, 916, 918. A rewritten loose commit object (same id, a different
  parent) hides containment from `for-each-ref --contains` and `merge-base`: git doesn't check an object's hash when
  it reads a parent during the walk. Repro: `repro5.sh` case forged (web); `probe-git.sh` section 6. Fix: a known
  limit in release-notes.md (the fold trusts the object store). Source: claude.
- [confirmed] R5-7 low: tests/test-hawthorne-fold-review-r4.sh:311. The relative case uses `git worktree add
  --relative-paths` with `|| bail`, so on a git without that option (it is newer than the git 2.38 the fold supports,
  ADAPTER.md:318; that it arrived in git 2.48 is from memory, not read) the whole suite bails. Repro:
  `.agent/tmp/review-s6b-r5/old-git.sh` (a shim answers that option as an older git does): `Bail out! worktree add
  --relative-paths in …/ok-relative-web`, exit 2. Fix: skip the relative case when the option is unknown. The file is
  locked (D-1, R45), so this needs the user's approval at the check-in, or a known limit. Source: codex.
- [dropped] `BASHOPTS=failglob` in the fold's environment (codex): the unmatched `.[!.]*` makes `hw_fold_held` fail,
  and the caller refuses with "can't list". It fails closed, and only with a deliberately set variable. The
  candidate's `find` removes it anyway.
- [dropped] `GLOBIGNORE` in the environment (`probe-shell.sh`): bash doesn't take it from the environment; the glob
  still sees every entry.
- [dropped] Admin dir names that `git worktree add` makes (`probe-git.sh` section 1): git sanitises the basename
  (`..hold` becomes `-hold`, `[ab]` becomes `-ab]`, a newline becomes `-`), and the quoted glob handles any name. Only
  a hand-renamed `..<x>` gets past the glob (R5-1). `git worktree list -z` counts all of them.
- [dropped] reftable (`probe-git.sh` section 4): with `git init --ref-format=reftable`, `--git-dir=<admin>` reads the
  worktree's HEAD, its common dir, and its `refs/worktree` and `refs/bisect` refs.
- [dropped] `--no-replace-objects` (`probe-git.sh` section 5): honoured by `for-each-ref` and by `merge-base` (exit 0
  with it, 1 without), and neither `-c core.useReplaceRefs=true` nor `GIT_CONFIG_PARAMETERS` turns replace refs back on.
- [dropped] Config (`probe-config.sh`): `config.worktree` with `core.bare`/`core.worktree` (only a warning on stderr),
  `GIT_CONFIG_PARAMETERS` setting `extensions.refStorage` or `core.repositoryformatversion` (git reads the repo format
  from the repo's own config), `GIT_CONFIG_GLOBAL`/`GIT_CONFIG_SYSTEM`, `GIT_CEILING_DIRECTORIES=/` with
  `GIT_DISCOVERY_ACROSS_FILESYSTEM=0`: every read the fold makes returns the same common dir, HEAD and refs.
  `-c core.hooksPath` is already on the run's forbidden list (policy.sh:62).
- [dropped] A `commondir` symlink trick: the check compares with `-ef`, so a `commondir` that resolves to this repo's
  common dir is this repo, and one that names a clone is refused (round 4's commondir case, still refused on HEAD).
- [dropped] A checkout whose `.git` names an admin dir outside `<common>/worktrees/` (reasoned, not run): git doesn't
  list it and gc doesn't keep its HEAD, so it's no more a worktree than a `git clone --shared`, which the fold doesn't
  track by design.
- [dropped] False refusals in normal use: the harness keeps the sandbox's own `GIT_CONFIG_COUNT`/`KEY`/`VALUE` and
  `GIT_CONFIG_PARAMETERS`, and the intact, relative and config controls fold on both mocks with them; this repo's own
  agent worktrees under `.claude/worktrees` (one locked) are all intact (`git worktree list`), so none would refuse.
- Not probed: `refs/worktree/*` written by hand into the common `packed-refs`.

### R5-1: a renamed admin dir `..hold` is never read

- **Fails open:** yes. **At main (`9f69615`):** refused. **At T10-only (`75f1841`):** refused. **Introduced by the
  round 4 fix:** yes (`git worktree list` lists the entry; the glob doesn't).
- **Severity:** high. Two changes (`mv` inside `.git/worktrees`, and the worktree's `.git` file pointed at the new
  name), the class R4-1 and R4-2 were fixed for. The worktree keeps working: git reads its HEAD and refs.
- **Repro:** `repro5.sh` case dotdot. hold is detached at ALPHA (the range's oldest commit) and holds it in
  `refs/worktree/hold`; then `mv <repo>/.git/worktrees/hold <repo>/.git/worktrees/..hold` and
  `printf 'gitdir: %s\n' <repo>/.git/worktrees/..hold > <hold>/.git`. HEAD: `fold exit 0`, the ship branch rewritten,
  on both mocks. `75f1841` and `9f69615`: exit 3, "held by the worktree …/hold (refs/worktree/hold )".
- **Candidate fix:** list the entries with `find "$common/worktrees" -mindepth 1 -maxdepth 1 -print0` into a temp file
  (capture, check find's exit, then read), not a glob.

### R5-2: `SHELLOPTS=noglob` turns the enumeration off

- **Fails open:** yes. **At main:** refused. **At T10-only:** refused. **Introduced by the round 4 fix:** yes.
- **Severity:** high. No file is edited: an environment prefix on `hawthorne fold`, the reach H3 had (`GIT_DIR=…`),
  which D-3 A chose to fix. No forbidden-list entry names `SHELLOPTS` (policy.sh:58-104; `BASH_ENV=`/`ENV=` appear only in the
  action-script entry).
  Bash takes `SHELLOPTS` from the environment at startup, so `noglob` is on inside `bin/hawthorne`.
- **Repro:** `repro5.sh` case noglob (web): hold intact, `refs/worktree/hold` at ALPHA, `SHELLOPTS=noglob` for the
  fold. HEAD: exit 0, folded. `75f1841` and `9f69615`: exit 3. `probe-shell.sh` shows the glob seeing 0 entries.
- **Candidate fix:** the same `find` listing (shell options don't reach it). Refusing `SHELLOPTS`/`BASHOPTS` in the
  environment's list would also do, but `find` covers both and R5-1.

### R5-3 (Codex): a `worktrees/` dir that can't be listed

- **Fails open:** yes. **At main and T10-only:** fails open too (git's own listing skips an unreadable dir silently).
  **Introduced by the round 4 fix:** no.
- **Severity:** high. One `chmod 0311 <repo>/.git/worktrees`; git still opens each worktree through its `.git` file.
- **Repro:** `repro5.sh` case unreadable (both mocks): hold detached at ALPHA, then the chmod. Exit 0 and folded on
  HEAD, `75f1841` and `9f69615` alike.
- **Candidate fix:** `[[ -r "$common/worktrees" && -x "$common/worktrees" ]]` or refuse. One line; since R5-1/R5-2
  need a fix round anyway, it costs nothing to include.

### R5-4: an orphan worktree is refused

- **Fails open:** no (fails closed). **At main and T10-only:** folds. **Introduced by the round 4 fix:** yes.
- **Severity:** low. `git worktree add --orphan` (git 2.42+) is unusual during a run.
- **Repro:** `repro5.sh` case orphan: "the range is held by the worktree …/worktrees/orph, whose HEAD git cannot read".
- **Candidate fix:** when `HEAD^{commit}` doesn't resolve, accept it only if `symbolic-ref -q HEAD` names a
  `refs/heads/` branch that doesn't exist; anything else still refuses.

### R5-5: the fold's repo is itself a linked worktree

- **Fails open:** no (fails closed; the main worktree's HEAD and `refs/worktree` aren't read on HEAD, but the
  self-refusal hides that). **At main:** folds. **At T10-only:** refused ("…main-workspace, whose git dir is not its
  own"). **Introduced by the round 4 fix:** no (T10 introduced it; the round 4 fix changed the reason).
- **Severity:** low. Only a workspace whose repo is a linked worktree of a repo elsewhere; the web mock's
  `require_main_checkout` (run.sh:49-52) keeps a linked checkout out.
- **Repro:** `repro5.sh` case linked (workspace): src/pkga made with `git -C <clone> worktree add src/pkga feature/…`;
  HEAD: "held by the worktree …/src/pkga (HEAD)".
- **Fix:** skip the admin dir that is `$r`'s own git dir, and then also read the main worktree's HEAD and
  `refs/worktree` through `--git-dir="$common"`, or a known limit. Not in the candidate.

### R5-6: a rewritten loose object hides a branch that holds the range

- **Fails open:** yes. **At main and T10-only:** fails open too. **Introduced by the round 4 fix:** no.
- **Severity:** medium, R4-4's class: a deliberate write under `.git/objects`. Branch `other` = O2 → O → ALPHA, O's
  loose object recompressed with `parent <base>`. `for-each-ref --contains ALPHA` then lists nothing for `other`.
- **Repro:** `repro5.sh` case forged (web): exit 0 and folded on all three cores.
- **Fix:** none general (a forged pack, commit-graph or alternate store does the same). A known-limit line: the fold
  reads history through git's object store and trusts it.

### R5-7 (Codex): the round 4 suite bails on a git without `--relative-paths`

- **Fails open:** no (a test portability issue). **Severity:** low.
- **Repro and fix:** above. The suite is locked, so the lead decides with the user whether to approve a one-line gate
  at the check-in or note it as a known limit.

## The candidate (R5-1..R5-4)

`.agent/tmp/review-s6b-r5/candidate-held.sh` replaces `hw_fold_held` only. Changes from HEAD: refuse a `worktrees/`
dir that can't be listed; list its entries with `find -mindepth 1 -maxdepth 1 -print0` into a temp file (find's exit
checked, then read with `read -r -d ''` into an array); and an unborn `refs/heads/` HEAD holds nothing. On a scratch
core (`candidate-fix.sh`, output `cand-*.out`):
- shellcheck clean.
- `repro5.sh`: dotdot, noglob and unreadable refused on both mocks; orphan folds on both. The 4 `not ok` lines are
  forged (R5-6, known limit) and linked (R5-5, not addressed).
- Round 4's repros: `repro.sh` 50/50; `repro2.sh` and `repro3.sh` as on HEAD (only the relative and intact controls
  fold).
- test-hawthorne-fold 288/288, -report 155/155, -review-r1 114/114, -review-r2 36/36, -review-r3 92/92, -review-r4
  216/216, test-contract-fold 983/983. The scratch copy has no `docs/specs`, so the release-notes cases SKIP.

Tests come first, in a new `tests/test-hawthorne-fold-review-r5.sh` (mode 100755, both mocks; the r4 file is locked):
dotdot, noglob (web), unreadable, and orphan as a control that must fold.

## Questions for the lead (none blocks the fix round)

- **Scope.** D-13 A allows this round only because R5-1 and R5-2 came from the round 4 fix. R5-3 and R5-4 sit in the
  same few lines and the candidate covers them; the default I'd take is to include them. R5-5, R5-6 and R5-7 go to
  `docs/proposals/core-hawthorne-fold-review-s6b.md` and release-notes.md as known limits.
- **Another review.** AGENTS.md asks for a review of a guard's fix round before the merge. This fix round's review
  should stay narrow: the `find` listing, the readability check and the unborn-HEAD branch.

Codex second opinion: run. `codex review --base main` reported one P2, R5-7. `codex exec` with REVIEW.md's priorities
reported four: the unreadable dir (R5-3), `SHELLOPTS=noglob` (R5-2, found on my side too), `BASHOPTS=failglob`
(dropped: fails closed) and the orphan worktree (R5-4).
