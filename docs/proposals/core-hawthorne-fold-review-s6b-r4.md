fix-needed

# core-hawthorne-fold, S6b round 4: the review of T10 (the gitdir back-pointer check)

**Verdict: request changes.** T10 does what it says for the exact layouts in its test, and it only tightens (every
new path refuses). But the check it adds can be satisfied by writing one more file, and `hw_fold_held` still reads a
worktree through its directory and through `git worktree list`'s text, both of which can be made to point
elsewhere. Four ways (R4-1..R4-4) make `hawthorne fold` exit 0 and rewrite the range's oldest commit while another
worktree's own ref, its HEAD, or another branch still holds it. One of them (R4-3) needs no edit under `.git` at all,
only `git worktree add` with an unusual path. All four fail open in the sense Settled gives (plan.md:31-33: the fold
is the relaxation), and all four are already there at main `9f69615`. T10 didn't add them, but it doesn't close
them either. Under plan.md S6b step 3 (D-13 A) each gets a fix with a test in `tests/test-hawthorne-fold-review-r4.sh`,
and that fix gets its own review. One candidate change closes all four (below, tested on a scratch core).

- Branch: `ship/core-0-4-0-s6b-core-hawthorne-fold` at `75f1841`, compared with main at `9f69615` (S6 merged).
- Reviewed against: plan.md `### T10` and `## S6b`, Settled ("what fails open against main"),
  `docs/proposals/core-hawthorne-fold-review-s6-r2.md` (H1, H3).
- `agent-verify diff`: RISK, 3 files. Needs attention: "untested: file lib/hawthorne/run.sh" and
  "untested: file tests/test-hawthorne-fold-review-r3.sh". This is expected for this repo: it has no stack module
  (`full-warnings.txt`: "no stack module checks this repo"), and its tests run through `tests/run.sh`. No dependency
  changes and no deleted tests.
- Verify logs: `.agent/logs/full-01-extra-tests-run-sh.log` (23:15, after HEAD's 22:59 commit) shows `tests/run.sh`
  with 193 suites, 0 failing. Every fold suite is among them, `test-hawthorne-fold-review-r3.sh (tests 92)` included.
  I re-ran `tests/test-hawthorne-fold-review-r3.sh` on HEAD: 92/92.
- The && / || chains in the new lines are right. `gd=$(…) && [[ … ]] && [[ "$(cat …)" -ef … ]] || { refuse; return 0; }`
  groups as `(a && b && c) || d`, so a failed rev-parse, a missing or unreadable gitdir file, or a mismatch each
  print the refusal and return 0 (refused). Nothing falls through to for-each-ref. A failed for-each-ref returns 1,
  which the caller refuses as "can't list".
- An intact worktree still folds, in the web mock and in the workspace (src/pkga): `repro3.sh` cases `intact`, plus
  the r3 test's own Intact block.

Repro scripts are in `.agent/tmp/review-s6b-r4/` in the main checkout. Each runs the core by path under a throwaway
`$WORK` (tests/lib.sh), on both mocks with `RUN_FOLD_FIXUPS=on`. In every case a linked worktree `hold` holds the
range's oldest commit (ALPHA) in its own `refs/worktree/hold`, or in its HEAD, or a branch `other` holds it. Wanted:
exit 3 and the ship branch unchanged. A `not ok` line reproduces a finding. `against-main.sh` runs the same scripts on
a scratch core taken from `9f69615`. `candidate-fix.sh` splices `candidate-held.sh` into a scratch core taken from
HEAD and runs all the repros and the fold suites against it.

## Findings

- [confirmed] R4-1 high: lib/hawthorne/run.sh:903-904. One more file satisfies the back-pointer check, so H1 and H3
  stay open. Repro: `.agent/tmp/review-s6b-r4/repro.sh` (cases backptr-main, fake-admin, decoy-backptr, embedded,
  gitdir-env) and `repro2.sh` (symlink-git). Fix: candidate below. Source: claude.
- [confirmed] R4-2 high: lib/hawthorne/run.sh:892-906. An edit to the admin dir's own `gitdir` file makes
  `worktree list` name the main checkout (skipped) or leave the worktree out of the list. Repro: `repro.sh` (cases
  admin-main, admin-gone). Fix: candidate below. Source: claude.
- [confirmed] R4-3 high: lib/hawthorne/run.sh:892-896. A worktree path with a newline breaks the `--porcelain` parse
  (no `-z`), so the worktree's HEAD and refs are never read. No file edited. Repro: `repro.sh` (case nl). Fix:
  candidate below (or at least `--porcelain -z`). Source: claude.
- [confirmed] R4-4 medium: lib/hawthorne/run.sh:889, 905, 908. Replace refs, `info/grafts` and `shallow` hide
  containment from `for-each-ref --contains` and `merge-base`. Repro: `repro.sh` (case replace), `repro2.sh`
  (replace-file, grafts), `repro3.sh` (shallow). Fix: candidate below. Source: claude.
- [confirmed] R4-5 low: docs/specs/core-hawthorne-fold/release-notes.md:35-38. The known limit's remedy
  (`git worktree repair`) keeps relative links when `worktree.useRelativePaths=true`, so the fold stays refused.
  Repro: `repro2.sh` (case relative-repair). Fix: say `git worktree repair --no-relative-paths`, or drop the limit
  with the candidate. Source: codex.
- [dropped] Codex P2 "valid relative-path worktrees block folding" (run.sh:903). Reproduced (`repro2.sh` case
  relative: exit 3 on both mocks), but it is by design. plan.md T10 owns it as a known limit, and the release notes
  record it. It fails closed. The candidate below removes it as a side effect.
- [dropped] Editing the admin dir's `commondir` to point at a clone (`repro.sh` commondir): refused on both mocks.
  Per-worktree refs are read from the admin dir, not the common dir.
- [dropped] Symlinked admin dir (hold's `.git` names its real admin dir through a symlink; `symlink-admin`), and the
  admin gitdir naming hold by a symlinked path (`symlink-path`): refused on both mocks. These read the right refs.
- [dropped] `GIT_COMMON_DIR=<repo>/.git`, `GIT_WORK_TREE=<hold>` and `GIT_CEILING_DIRECTORIES=<repo>/.claude/worktrees`
  in the fold's environment (`common-env`, `worktree-env`, `ceiling-env`, web): refused.
- [dropped] `core.worktree`, in hold's `config.worktree` or in the shared config (`probe-corewt.sh`): `--show-toplevel`
  then prints the other directory, so the existing toplevel check refuses. The admin dir read is still hold's own.
- [dropped] A lock reason with a newline (`probe-git.sh`): git quotes it in `--porcelain`, and it comes after HEAD.
- [dropped] `GIT_NAMESPACE` (`probe-git.sh`): for-each-ref ignores it.

### R4-1: one more file satisfies the back-pointer check (H1 and H3 stay open)

- **Fails open against main (9f69615):** yes (the fold's relaxation, Settled). Also present at `9f69615`
  (`against-main.sh`: all cases exit 0 there). T10 added a check that these layouts pass.
- **Severity:** high. It's the same class as H1 and H3 (a deliberate edit under `.git` or an env prefix), which D-3 A
  chose to fix, and here it costs one file more than H1 did. `symlink-git` costs exactly what H1 costs: one change.
- **Repro:** `.agent/tmp/review-s6b-r4/repro.sh` and `repro2.sh`. On HEAD, each of these exits 0 and rewrites
  ALPHA on both mocks, except gitdir-env, which is web only:
  - backptr-main: H1 main (hold's `.git` file says `gitdir: <repo>/.git`), plus `<repo>/.git/gitdir` holding
    `<hold>/.git`. The check compares `$gd/gitdir` with `$path/.git` and passes.
  - fake-admin: hold's `.git` names a new directory that holds `HEAD`, `commondir` (the repo's `.git`) and a `gitdir`
    file naming `<hold>/.git`.
  - decoy-backptr: H1 decoy, plus decoy's admin `gitdir` file edited to name `<hold>/.git`. `worktree list` then
    lists hold twice and never lists decoy.
  - embedded: hold's `.git` replaced by an embedded repo (`git init`, objects through `info/alternates`) whose
    `.git/gitdir` names itself.
  - symlink-git: hold's `.git` file replaced by a symlink to decoy's `.git` file. `-ef` follows the link, so decoy's
    own back-pointer passes for hold.
  - gitdir-env: H3 (`GIT_DIR=<repo>/.git` in the fold's environment), plus `<repo>/.git/gitdir` naming `<hold>/.git`.
- **Candidate fix:** stop reading a worktree through its directory. See "The candidate" below.

### R4-2: the admin dir's own gitdir file decides where `worktree list` says the worktree is

- **Fails open against main (9f69615):** yes. Also present at `9f69615`. Not touched by T10.
- **Severity:** high. One file edit, and hold's directory and `.git` file are left untouched, so the worktree keeps
  working normally.
- **Repro:** `repro.sh`. Each case exits 0 and rewrites ALPHA on both mocks:
  - admin-main: `<repo>/.git/worktrees/hold/gitdir` is edited to name `<repo>/.git`. `worktree list` prints hold's
    entry as `worktree <repo>`, and `[[ "$path" -ef "$r" ]] && continue` skips it as "this checkout", along with its
    HEAD line.
  - admin-gone: the same file is removed. `worktree list` drops the entry entirely, so hold is never read.
- **Candidate fix:** enumerate `$(git rev-parse --git-common-dir)/worktrees/*` directly, and refuse an entry whose
  `gitdir` file is missing or whose directory is gone. See below.

### R4-3: a worktree path with a newline is read as two entries, the second being the main checkout

- **Fails open against main (9f69615):** yes. Also present at `9f69615`. Not touched by T10.
- **Severity:** high. It edits no file. It uses only `git worktree add`, which no forbidden-list entry names
  (`lib/hawthorne/policy.sh:58-76`), and it hides a worktree whose HEAD is the range's oldest commit, the most basic
  "held" case.
- **Repro:** `repro.sh` case nl (both mocks):
  `git -C <repo> worktree add --detach <repo>/.claude/worktrees/d <base>`, then
  `git -C <repo> worktree add --detach "<repo>/.claude/worktrees/d"$'\n'"worktree <repo>" <ALPHA>`.
  `worktree list --porcelain` (no `-z`) prints `worktree …/d` and then `worktree <repo>` for that one entry. The loop
  checks d (intact, holds nothing), then sets `path=<repo>` and skips it, and the HEAD line that follows is skipped as
  this checkout's. The fold exits 0 and rewrites ALPHA, which that worktree has checked out.
- **Candidate fix:** the admin-dir enumeration below doesn't parse the porcelain output at all. The minimum fix is
  `git worktree list --porcelain -z` read with `read -r -d ''`.

### R4-4: replace refs, grafts and a shallow file hide a branch that holds the range

- **Fails open against main (9f69615):** yes. Also present at `9f69615`. Not touched by T10.
- **Severity:** medium. It needs a deliberate write under `.git`, or `git replace`, which the run's forbidden list
  refuses (policy.sh:61). `.git/refs/replace/<sha>`, `.git/info/grafts` and `.git/shallow` can still be written as
  files.
- **Repro:** web mock. A branch `other` at ALPHA gets one commit O. Then one of: `git replace --graft O <base>`
  (replace), the same replace ref written as a file (replace-file), `O <base>` in `.git/info/grafts` (grafts), or O in
  `.git/shallow` (shallow). `for-each-ref --contains ALPHA` no longer lists `other`, so the fold exits 0 and rewrites
  ALPHA, which `other` still holds.
- **Candidate fix:** refuse when `info/grafts` exists or the repo is shallow, and read containment with
  `git --no-replace-objects`. Better still, refuse any `refs/replace/*` or export `GIT_NO_REPLACE_OBJECTS=1` for the
  whole fold, so the rebase and the checks read the same history. That last part is untested.

### R4-5 (Codex): the release note's remedy doesn't work when `worktree.useRelativePaths=true`

- **Fails open against main:** no (fails closed). **Severity:** low (doc).
- **Repro:** `repro2.sh` case relative-repair (web). With `worktree.useRelativePaths=true`, `git worktree repair`
  rewrites the admin `gitdir` as `../../../.claude/worktrees/rel/.git`, and the fold still refuses with "whose git dir
  is not its own".
- **Fix:** `git worktree repair --no-relative-paths` in the note. With the candidate below, relative worktrees fold
  (`repro2.sh` relative and relative-repair: exit 0), and the known-limit line can go.

## The candidate (one change for R4-1..R4-4)

`.agent/tmp/review-s6b-r4/candidate-held.sh` replaces `hw_fold_held` only, and the after-check reuses it. In order:

1. Refuse when `GIT_DIR`, `GIT_COMMON_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`,
   `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_NAMESPACE`, `GIT_REPLACE_REF_BASE`, `GIT_GRAFT_FILE` or
   `GIT_SHALLOW_FILE` is set. Not `GIT_CONFIG_PARAMETERS` or `GIT_CONFIG_COUNT`: Claude Code's sandbox sets both, and
   a first draft that refused them refused every fold.
2. Refuse when `info/grafts` exists or the repo is shallow.
3. Read the main refs with `--no-replace-objects`.
4. Read every entry of `<common>/worktrees/`, whether or not `worktree list` lists it:
   - Refuse when the entry is a symlink or not a directory, when its `gitdir` file is missing, or when its directory
     is gone (resolving a relative gitdir against the admin dir, as git does; this keeps r1's F2 prunable refusal).
   - Refuse when its own common dir isn't this repo's, or when git can't read its HEAD.
   - Then check its HEAD with `merge-base` (exit 0 held, 1 not, anything else fails), and its
     `refs/worktree`, `refs/bisect` and `refs/rewritten` with `git --git-dir=<admin dir> for-each-ref`.

On a scratch core (`candidate-fix.sh`):
- shellcheck is clean.
- `repro.sh`: 50/50 (every case refused, ship unchanged, both mocks).
- `repro2.sh`: symlink-git, replace-file and grafts are refused. The relative cases fold (the 6 `not ok` lines there
  are the relative and relative-repair controls, correctly exit 0).
- `repro3.sh`: shallow is refused, plain and head are refused, and intact folds on both mocks (the 4 `not ok` lines
  are the intact controls, correctly exit 0).
- test-hawthorne-fold 288/288, -report 155/155, -review-r1 114/114, -review-r2 36/36, -review-r3 92/92,
  test-contract-fold 983/983. The scratch copy has no `docs/specs`, so the release-notes cases SKIP.

The implementer writes it with the file tools. The tests come first, in the new `tests/test-hawthorne-fold-review-r4.sh`
(mode 100755, both mocks): the cases from `repro.sh`, `repro2.sh` and `repro3.sh`, with relative, intact and the
workspace as controls that must still fold.

## Questions for the lead (none blocks the fix round under D-13 A)

- **Scope of the fix round.** Plan step 3 caps S6b at one fix round with its own review, and what's left goes to
  `docs/proposals/core-hawthorne-fold-review-s6b.md`. R4-3 needs no `.git` edit and is the strongest case for fixing
  now. R4-4 needs writes under `.git` that the guard only partly refuses. If the round is to stay small, the default
  I'd take is to fix R4-1..R4-3 (the admin-dir enumeration) and R4-4's grafts, shallow and `--no-replace-objects`
  parts, and record "a replace ref changes what the rebase sees" as a known limit.
- **A behaviour change to note in the release notes:** with the candidate, relative-path worktrees fold, and the fold
  refuses when one of the listed `GIT_*` variables is set (`GIT_DIR=… hawthorne fold` is refused outright, not only
  in the H3 layout).

Codex second opinion: run. `codex review --base main` reported P2, the relative paths, dropped above. `codex exec`
with REVIEW.md's priorities reported the same P2 and the P3 that is R4-5. A first `codex exec` with a prompt asking
for bypass commands declined to answer and reported nothing.
