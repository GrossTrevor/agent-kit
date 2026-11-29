fix-needed

# core-hawthorne-fold: review, stage S6, fix round 2's own review

Branch `ship/core-0-4-0-s6-core-hawthorne-fold` at `4220c30` (fix round 2: `test(fix-r2)` `dca2dfc`, `feat(fix-r2)`
`dc05dd6`). The reference is main at the run's `base_sha`, **`8d2bc362739f94283401691aa6113c3b8cce21f2`**. "Fails open"
reads as plan.md's Settled does and as round 2 did: any way to make `hawthorne fold` rewrite a commit it must not,
leave a different tree, leave the branch off its pre-fold sha after a failure, move another branch, or exit 0 or 2
with the branch moved and no record. Main has no fold, so each of these fails open, and the lead's rule makes it high.
This is the capped last round (plan "The review" step 5): nothing here is fixed tonight. What fails open is filed in
`docs/proposals/core-hawthorne-fold-review-s6-r2.md`.

Repros are in `.agent/tmp/review-s6-r2b/` in the main checkout (untracked, written with the file tools). Each case
asserts what the fold should do, so a `not ok` line reproduces a finding. `REPRO_CORE=<dir>` runs a scratch core
instead of the checkout.
- `repro.sh`: H1 (three spellings: `decoy`, `main`, and `gone`, which is fix round 2's own G4 case as a control) and
  H2, on both mocks. On HEAD: 12 `not ok` lines out of 16 (H1 decoy and main, and H2, on both mocks; `gone` holds).
- `repro-gitdir.sh`: H3 (web mock) and a control. On HEAD: 2 `not ok` out of 4.
- `candidate-fix.sh <scratch core>`: applies the fix suggested for H1 and H3 to a scratch copy, never to the repo. On
  `/tmp/claude-1000/r2b-core`: `repro.sh` gives 12 of 16 (only H2 fails, as expected), and `repro-gitdir.sh` 4 of 4.
  `run-tests-candidate.sh` shows the fold tests still pass there (r2 36, r1 114, fold 288, report 155; fewer than
  on HEAD because the scratch copy has no `docs/specs`, so the known-limit cases are skipped).
- `run-tests.sh`: the fold and hawthorne tests on HEAD (`tests-out/`).
- `guard-cmds.txt`: `GIT_DIR=… hawthorne fold …` through round 2's `guard-compare.sh`.

## Findings

| id | severity | fails open vs 8d2bc36 | file:line | one line | repro |
|---|---|---|---|---|---|
| H1 | high (narrow trigger) | yes | lib/hawthorne/run.sh:898-901 | G4's class, still open: a linked worktree whose `.git` file points at another worktree's gitdir (or the main one) passes the new `--show-toplevel` check, its own `refs/worktree` ref isn't read, and the fold rewrites the commit that ref holds (exit 0) | repro.sh H1 decoy, H1 main |
| H3 | high (narrow trigger) | yes | lib/hawthorne/run.sh:898-901 | the same with an intact worktree, when the fold runs with `GIT_DIR=<checkout>/.git` in its environment, which the run's guard allows (exit 0, folded) | repro-gitdir.sh H3 gitdir |
| H2 | low | no (beyond F1's accepted halt design) | lib/hawthorne/run.sh:878-879 | G1 is closed as round 2 asked (exit 3, a "halted" line with both shas), but the halt still isn't recorded: the run file has only the pre-rebase note, and the morning report says nothing of the fold or where the branch was left | repro.sh H2 |

- [confirmed] H1, high (the lead's rule; the trigger is narrow), fails open against 8d2bc36 (it rewrites a commit a
  worktree's own ref holds, exit 0). Where: `hw_fold_held`, `lib/hawthorne/run.sh:898-901`. Fix round 2 checks that
  `git -C <path> rev-parse --show-toplevel` is `<path>`, but not that the git dir git then uses is that worktree's own.
  When the worktree's `.git` file says `gitdir: <repo>/.git/worktrees/decoy` (another worktree's) or `gitdir:
  <repo>/.git`, the toplevel is still `<path>`, and `for-each-ref refs/worktree refs/bisect refs/rewritten` reads the
  other admin dir's refs. `git worktree list` still lists `hold` with its own HEAD and doesn't mark it prunable, and
  `git rev-parse worktrees/hold/refs/worktree/hold` in the main repo still resolves to the range's oldest commit.
  Repro: `repro.sh` H1 decoy and H1 main, on both mocks: exit 0, "folded 2 fixups", the ship branch moved. The `gone`
  control (fix round 2's G4) is refused. Not introduced by fix round 2 (by reading, not run on `04cff56`): it only adds a
  refusal, so these layouts folded before it too. Fix (candidate, tested on a scratch copy): after the `top` check,
  require git's own dir for that path to be an admin dir whose `gitdir` file points back at it:
  `gd=$(git -C "$path" rev-parse --absolute-git-dir 2>/dev/null) && [[ -n "$gd" && -f "$gd/gitdir" ]] && [[ "$(cat
  "$gd/gitdir")" -ef "$path/.git" ]] || { printf 'the worktree %s, whose git dir is not its own\n' "$path"; return 0; }`.
  It fails closed: a worktree made with git's relative-paths option (a relative `gitdir` file) would be refused.
  Test: `repro.sh` H1 as written, in a new `tests/test-hawthorne-fold-review-r3.sh`. Source: claude.
- [confirmed] H3, high (the lead's rule; needs `GIT_DIR` set for the fold), fails open against 8d2bc36. Where: the
  same lines. With `GIT_DIR=<checkout>/.git` in the fold's environment, every `git -C <worktree>` uses the main gitdir:
  `--show-toplevel` still prints the worktree (git takes the cwd as the work tree), and `for-each-ref refs/worktree`
  reads the main checkout's per-worktree refs. Repro: `repro-gitdir.sh` H3 gitdir (a fully intact worktree whose
  `refs/worktree/hold` holds the oldest commit, detached at the base): exit 0, folded. Without `GIT_DIR` (the
  control) it is refused. The run's guard allows `GIT_DIR=/r/.git hawthorne fold fold-demo`, `env GIT_DIR=…
  hawthorne fold …` and `export GIT_DIR=…` (`guard-cmds.txt`). H1's candidate fix closes it too (the main gitdir has
  no `gitdir` file), verified on the scratch copy. Sturdier as well: unset `GIT_DIR`, `GIT_WORK_TREE`,
  `GIT_COMMON_DIR`, `GIT_INDEX_FILE` and `GIT_OBJECT_DIRECTORY` at the top of `cmd_fold`. Source: codex (`codex exec`,
  item 1), confirmed by claude's repro.
- [confirmed] H2, low, doesn't fail open beyond F1's design (exit 3, never 0 or 2, and the lead is told to stop). Where:
  `hw_fold_halt`, `lib/hawthorne/run.sh:878-879`. Repro: `repro.sh` H2 (G1's hook and lock, on both mocks). Exit 3, the
  "halted: other, but the run file couldn't record it" line naming both shas, `other` unmoved; then, with the lock
  removed, the run file has 0 fold records, `stop_reason` null and only the note "fold of … starting at <pre>", and
  `hawthorne report` has no line naming the fold, the halt or the sha the branch was left at. Since `stop_reason` is
  unset, the supervisor (`lib/hawthorne/session.sh:293`) would start a fresh lead session rather than stop (read, not
  run). This is round 2's optional sturdier fix left undone: write a fold record with `outcome: "started"` and
  `before: <pre>` before the rebase, and have the report flag a `started` record with no later outcome. Round 2's
  `repro.sh` G1 assertion ("records it") still fails on HEAD for this reason. Known limit (below). Source: claude.

## G1, G4, G5: closed?

- **G1 closed** as round 2's "Test:" line asked. `( cmd_halt … ) || say "halted: other, but the run file couldn't record
  it: …"` (`:878-879`) runs in a subshell, so its `st_update` dying (exit 2) no longer ends the verb, and
  `FOLD_HALTED=1; return 3` always runs. `cmd_fold` then exits 3 (`:1030-1033`). The subshell has no EXIT trap
  (bash resets it), but every `die` in `st_update` calls `hw_unlock` first, and `cmd_halt`'s other `die`s come before
  `hw_lock`, so no lock is left. Round 2's G1 test passes on both mocks; what is left is H2.
- **G4 closed for the spelling round 2 named** (the `.git` file removed): `repro.sh` H1 gone is refused with "which
  git cannot read as itself". The class is not closed: H1 and H3.
- **G5 closed.** `mv "$tmp" "$RUN_JSON" || { rm -f "$tmp"; hw_unlock; die …; }` (`:97`). Round 2's G5 shim now gives
  exit 3 with the branch back at pre ("the fold couldn't be recorded, so … is back at …").

## Did fix round 2 loosen anything?

- **`st_update`, every verb.** The success path is unchanged: when `mv` succeeds the function runs `hw_render` and
  `hw_unlock` exactly as before (and as on 8d2bc36). The only change is that a failed `mv`, which used to return 0 with
  the run file unchanged (`bin/hawthorne` runs `set -uo pipefail`, no `-e`), now unlocks and dies with exit 2, the same
  as a failed `jq` always did. Callers in a subshell (`( hw_fold_refuse … )`, `if ! ( hw_fold_record … )`, `( cmd_halt
  … )`) see the failure; callers in the main shell now stop where they used to carry on silently (for example the
  supervisor's writes in `hw_segment` and `hw_finalize`). That is loud, not silent, and it matches the `jq` branch.
  Tests ran on HEAD (`run-tests.sh`): review-r2 44/44, review-r1 121/121, fold 288/288, fold-report 159/159,
  contract-fold 983/983, locks 17/17, decide-floor 420/420, session-env 56/56, preflight-stamp 292/292.
- **`hw_fold_held`.** It only adds a refusal. A worktree whose toplevel isn't its own path is now held, where before
  `for-each-ref` ran in whatever repo git found. No layout that was refused before is allowed now.
- **`hw_fold_halt`.** The halt's write moved into a subshell; when it succeeds the run file and output are as before.
  When it fails, the verb exits 3 instead of 2. That is the change round 2 asked for.
- **release-notes.md.** Only the G3, G6 and G7 limits were added, worded as round 2 proposed.
- Round 2's `repro.sh` on HEAD: 7 of 10. The three `not ok` lines are G1's "records it" (H2), and G3 and G6, which are
  the known limits now documented.

## Dropped

- [dropped] Codex (`codex exec`, item 2a): an `mv` shim that renames the run file away, puts a directory in its place,
  then runs the real `mv` (which succeeds into the directory): exit 0, folded, no record. That needs a tool that does
  something `mv` never does by itself, i.e. another writer replacing the run file mid-write, outside the run's model
  as G3's known limit states. A sturdier check (re-read the record after the write) could come in 0.6.x.
- [dropped] Codex (`codex exec`, item 2b): `hw_render`'s `mktemp` failing leaves `run-<id>.md` stale while `halt`
  exits 0. Same on 8d2bc36 (`hw_render` returns 0 there too); the JSON is the record and the next write re-renders.
- [dropped] Codex (`codex exec`, item 3): a git shim on PATH that switches the checkout to `other` just before the
  rebase makes the rebase rewrite `other`. That is another process between check 5 and the rebase, which round 2
  dropped and fix round 2 documented ("a branch switch made by another process isn't guarded against"). A hook can't
  do it (round 2's G2 holds on HEAD).
- [dropped] Codex (`codex review`, P2): `merge-base --is-ancestor` failing (exit 128) counts as not held. Only
  reachable with a worktree HEAD whose history is unreadable (a corrupt object store); not from fix round 2, and no
  repro without corrupting the repo.
- [dropped] Codex (`codex review`, P2): the undo step doesn't check the tip when run. Dropped in round 2 (plan Settled
  chose `branch -f`; the prose says when to run it).
- [dropped] Codex (`codex review`, P3): `git worktree list --porcelain` without `-z` quotes unusual paths, so such a
  worktree reads as missing and the fold is refused. Fails closed, and not from fix round 2.
- [dropped] Codex (`codex review`, P3): fold refusals don't show when nothing is pushable. Dropped in rounds 1 and 2.

## Process notes

- `agent-verify diff` and `.agent/change-report.md`: NOT RUN (the lead forbade every `agent-verify` mode). By hand:
  `git show --stat dc05dd6` changes `lib/hawthorne/run.sh` and release-notes.md; `dca2dfc` adds
  `tests/test-hawthorne-fold-review-r2.sh` only. No dependency files, no deleted or edited tests.
- Codex second opinion: both ran to the end. `codex review --base 8d2bc362739f94283401691aa6113c3b8cce21f2` raised 4
  (all dropped above). `codex exec`, focused on `dc05dd6`, raised 3: item 1 confirmed as H3, items 2 and 3 dropped.
- Verdict `fix-needed`: H1 and H3 fail open against 8d2bc36. Plan step 5 caps the fix rounds here, so they are filed
  as a brief (`docs/proposals/core-hawthorne-fold-review-s6-r2.md`) for the morning check-in, not fixed tonight.
- Known-limit line proposed for release-notes.md (H2; not edited here):
  - "When the run lock is held as the fold halts with the branch left folded, the halt isn't recorded: the fold exits 3
    and prints a "halted" line with both shas, but the run file keeps only the note naming the pre-fold sha, and the
    morning report doesn't show the fold."
- If the check-in takes H1 and H3 as known limits instead (the brief's option B), proposed wording:
  - "The fold reads each linked worktree's own refs through that worktree's `.git` file. A worktree whose `.git` file
    was edited to point at another git dir, or a fold run with `GIT_DIR` set, has its own `refs/worktree`,
    `refs/bisect` and `refs/rewritten` refs read from the wrong place, so a commit only they hold can be rewritten."
