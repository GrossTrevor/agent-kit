fix-needed

# core-hawthorne-fold: review, stage S6, round 2

Branch `ship/core-0-4-0-s6-core-hawthorne-fold` at `04cff56` (T2-T8, round 1 at `f3d57b2`, and fix round 1: `test(fix-r1)`
`4b33c28`, `feat(fix-r1)` `9fc4a48`). This is repo D-3 A's "one more round". The reference is main at the run's
`base_sha`, **`8d2bc362739f94283401691aa6113c3b8cce21f2`**. "Fails open" below means against that sha, as plan.md's
Settled reads it, plus the lead's list for this round: any way to make `hawthorne fold` rewrite a commit it must not,
leave a different tree, leave the branch off its pre-fold sha after a failure, move another branch, or exit 0 or 2 with
the branch moved and no record. Main has no fold, so each of these fails open. The lead's rule makes each one high.

Repros are in `.agent/tmp/review-s6-r2/` in the main checkout:
- `repro.sh`: cases G1-G6, built on round 1's template (web mock, `RUN_FOLD_FIXUPS=on`). Each asserts what the fold
  or the report should do, so a `not ok` line reproduces a finding. On `04cff56` it gives 7 `not ok` out of 10. G1b and
  G2 are checks that hold. Run it with `bash .agent/tmp/review-s6-r2/repro.sh` (about 45 s, because G1 and G1b wait
  out the lock).
- `guard-compare.sh`, `guard-cmds.txt` and `guard-cmds-wrappers.txt`: commands run through `hw_forbidden` on HEAD and
  on a clone at `8d2bc36`.
- `codex-exec.out` and `codex-review.out`: the Codex second opinion.

## Findings

| id | severity | fails open vs 8d2bc36 | file:line | one line | repro |
|---|---|---|---|---|---|
| G1 | high (narrow trigger) | yes | lib/hawthorne/run.sh:877 | when the reset can't run and the run lock is held, `hw_fold_halt`'s `cmd_halt` dies: exit 2, the branch folded, no fold record, no halt | repro.sh G1 |
| G4 | high (narrow trigger) | yes | lib/hawthorne/run.sh:893-897 | `hw_fold_held` reads a linked worktree's refs with `git -C <path>`; with that worktree inside the checkout and its `.git` file gone, it reads the main repo instead, and the fold rewrites a commit the worktree's `refs/worktree` ref holds | repro.sh G4 |
| G5 | high (fault injection) | yes | lib/hawthorne/run.sh:97, :993 | `st_update` ignores `mv`'s status, so fix round 1's `if ! ( hw_fold_record … )` can't see a record that wasn't saved: exit 0, the branch folded, no record | repro.sh G5 |
| G3 | low | no | lib/hawthorne/run.sh:972-975, :866 | an edit made to a tracked file while the fold runs (another writer) makes git refuse to start, and `hw_fold_back`'s `reset --hard` discards that edit | repro.sh G3 |
| G6 | low | no | lib/hawthorne/report.sh:155-156, :342 | a ship name holding twelve digits is redacted inside the undo step's block, so the step names `ship/n[id]`, which git refuses (harmless, but wrong) | repro.sh G6 |
| G7 | low, docs | no | docs/specs/core-hawthorne-fold/release-notes.md:19-23 | the known limit leaves out `git -c alias.<x>=rebase <x>` and the wrappers `HW_C` doesn't know (`nice`, `ionice`, `stdbuf`, `! `), all allowed on HEAD and on 8d2bc36 | guard-compare.sh |

- [confirmed] G1, high (the lead's rule; the trigger is narrow), fails open against 8d2bc36 (exit 2, with the branch
  moved and no fold record). Where: `lib/hawthorne/run.sh:873-880`. Fix round 1 put `hw_fold_refuse` in a subshell
  (`:876`) but not `cmd_halt` (`:877`), whose `st_update` dies with exit 2 when the lock is held. Repro: `repro.sh` G1, round 1's F1
  trigger (a `post-rewrite` hook that runs `git checkout -q other`) plus a line in the same hook that leaves
  `.agent/hawthorne/.lock`. Both writes wait 10 s and die. Result: exit 2, `ship` at the folded sha (not pre), 0 fold
  records, `stop_reason` null. Only the pre-rebase note names the pre-fold sha. The lead never sees "halted", and the
  skill (`SKILL.md:159-160`) only says to stop on a halt. Codex found the same, independently (`codex-exec.out`, item 2).
  Fix: run `cmd_halt` in a subshell too. When it fails, print one line that the lead stops on, then `return 3`, so the
  verb never exits 2 after the rebase: `( cmd_halt other --detail "…" ) || say "halted: other, but the run file couldn't
  record it: $FOLD_SHIP is at $now, wanted $2. Stop: end your turn."`. Optional, sturdier: make the pre-rebase write a fold record
  (`outcome: "started"`, `before: pre`) instead of a bare note, and have the report flag a `started` record with no
  later outcome. Test (`tests/test-hawthorne-fold-review-r2.sh`, both mocks): this hook and lock. The exit is 3, not 0
  or 2, and the output holds "halted" with both shas. Source: claude, codex.
- [confirmed] G4, high (the lead's rule; the trigger is narrow), fails open against 8d2bc36 (it rewrites a commit a
  worktree's own ref holds). Where: `lib/hawthorne/run.sh:893-897`. `[[ -d "$path" ]]` passes, and `git -C "$path"
  for-each-ref … refs/worktree refs/bisect refs/rewritten` runs in whatever repo git finds from that directory. Repro:
  `repro.sh` G4. A linked worktree at `$P/.claude/worktrees/hold` (inside the main checkout, where agent worktrees
  live, and ignored, so check 6 passes) is detached below the range. `refs/worktree/hold` is at the range's oldest
  commit, and the worktree's `.git` file is removed. `git worktree list` still lists it (`prunable`), and
  `git rev-parse worktrees/hold/refs/worktree/hold` in the main repo still resolves. Result: exit 0, folded. Fix:
  before reading a worktree's refs, check that git reads that directory as itself, and treat anything else as held
  (fail-closed). For example, `top=$(git -C "$path" rev-parse --show-toplevel 2>/dev/null) && [[ "$top" -ef "$path" ]]
  || { printf 'the worktree %s, which git cannot read as itself\n' "$path"; return 0; }`. Or treat a worktree whose
  porcelain block has a `prunable` line as held. Test: G4 as written. Exit 3, the ship branch unchanged, on both mocks.
  Source: claude.
- [confirmed] G5, high (the lead's rule; only by fault injection), fails open against 8d2bc36 (exit 0, the branch
  moved, no record). Where: `st_update` (`lib/hawthorne/run.sh:96-97`) runs `mv "$tmp" "$RUN_JSON"` without checking
  it, and returns `hw_unlock`'s 0. `st_update` is the same on 8d2bc36, but fix round 1's rollback at `:993` relies on
  its status. Repro: `repro.sh` G5. An `mv` shim first on PATH fails only for the write whose source holds a `folded`
  record. Result: exit 0, "folded 2 fixups", 0 fold records. The plan already accepts this style of trigger: T6 tests
  a `git reset --hard` that fails through a wrapper. Fix: `mv "$tmp" "$RUN_JSON" || { rm -f "$tmp"; hw_unlock; die
  "couldn't update $RUN_JSON; nothing was changed"; }`. That only tightens every verb, and the fold's existing record
  failure path then resets to pre and exits 3. Test: G5's shim. Exit 3, the ship branch at pre. Source: codex.
- [confirmed] G3, low, doesn't fail open against 8d2bc36 under the run's model (one foreground lead, and the fold is
  synchronous, so nothing else writes the checkout; round 1 dropped "another process" triggers on the same grounds).
  Where: `lib/hawthorne/run.sh:972-975` with `hw_fold_back` `:866`. Repro: `repro.sh` G3. A git shim appends to the
  tracked `a.txt` just before the real `rebase -i`. git refuses ("Please commit or stash them"), and
  `hw_fold_back` runs `reset --hard <pre>`. Exit 3, the branch at pre, the edit gone. A hook can't trigger it: git
  checks the tree before `pre-rebase` runs. Known limit. A cheap tightening, for later: reset only when the ship ref or
  HEAD moved, or a rebase is in progress. Source: codex (`codex review`, P1).
- [confirmed] G6, low, doesn't fail open against 8d2bc36 (main prints no undo step, and the push steps print branch
  names through the same redaction). Repro: `repro.sh` G6, with `--ship fold-demo=ship/n<twelve digits>`. The block
  reads `branch -f ship/n[id] <short>`, which git refuses as an invalid name, so nothing moves. Known limit, or a
  one-line tightening: print the prose instead of the step when the command holds twelve digits in a row. Round 1
  dropped this for the push steps; the lead asked that the undo step never be wrong when printed, so it is listed here.
  Source: codex (`codex exec`, item 3).
- [confirmed] G7, low, docs, doesn't fail open against 8d2bc36. Repro: `guard-compare.sh` on HEAD and on `8d2bc36`,
  with `guard-cmds.txt` and `guard-cmds-wrappers.txt`. `git -c alias.r=rebase r x`, `nice git rebase x`, `! git rebase
  x`, `ionice …` and `stdbuf …` are allowed on both. So are `nice git push` and `! git push`: an old `HW_C` gap, outside
  this spec. The overlay's allow list doesn't hold them either, so the gate still asks. Fix: name them in the known
  limit. Source: claude.

## Round 1, rechecked (F1-F9)

- **F1 closed.** `hw_fold_back` (`:860-872`) aborts only while a rebase is in progress, returns 1 when the abort fails
  or leaves one, and resets only when `symbolic-ref HEAD` is `refs/heads/<ship>`. `hw_fold_halt` names the branch HEAD
  is on. The report says "still on" only when `after` is null or equals `before`, and otherwise "was left at". Round
  1's `repro.sh` F1: `other` is unchanged; the ship branch stays folded with a halt that names both (the fix round 1
  design). The only gap left is G1, the halt's own write.
- **F2 and F3 closed** for every case round 1 named. `hw_fold_held` runs in check 8 (`:938`) and in the after-check
  (`:984`, where "can't tell" counts as held). Each other worktree's `refs/worktree`, `refs/bisect` and `refs/rewritten`
  are read, and a missing directory counts as held. The gap left is G4. Round 1's F2, F2b and F3 each give exit 3, with
  the branch at pre.
- **F4 closed** for the lock case. The note before the rebase (`:971`) dies with nothing changed, as round 1's F4
  shows (exit 2, the branch at pre). The success record and the refusals after the rebase run in subshells, and `repro.sh` G1b shows
  that the record failing resets to pre and exits 3. The gaps left are G1 (the halt) and G5 (a write that fails silently).
- **F5 closed.** One step per repo, for the newest fold only, printed only while `refs/heads/<ship>` is at that record's
  full `after`. Otherwise a line says the branch has moved. Round 1's F5 prints no step after a later commit, and F5b's
  one step leaves the tree as it was. The step's prose says "Only while … is still at <after>". Codex's point that the
  command doesn't check that itself is dropped below.
- **F6 closed.** The path, the ship name and the sha each go through `printf %q`. Round 1's F6: the step is
  `ship/review\$USER`, and running it moves the right branch.
- **F7 closed.** `"fixup! "[[:space:]]*` refuses before `"fixup! "*` (`:949`). Round 1's F7 now gives exit 3. Check 9
  still agrees with git's `todo_list_rearrange_squash` lookup by title. A unique, older, exact-subject target is always
  found by title before git tries a commit name or a prefix.
- **F8 closed** (release-notes.md:19-23), apart from G7's additions.
- **F9 closed.** Only `??` entries that are directories or other non-files are skipped (`:834`). `repro-submodule.sh`
  gives 2 of 2 ok: a staged submodule change is refused, and stays staged. A rename's second `-z` field is never
  `??`, so it counts as dirty (fail-closed).

## What holds (checked, no finding)

- **The guard.** `git diff e3e1494 HEAD -- lib/hawthorne/policy.sh lib/hawthorne/overlay.sh bin/ hooks/` is empty, so
  round 1's 54-command comparison stands. A re-run of `guard-compare.sh` on HEAD matches round 1. The entry is in
  command position. `git commit -m 'fixup! add alpha'`, `git commit -m "fixup! git rebase notes"`, `hawthorne fold x &&
  git commit -m "fixup! a"` and `git -c rebase.autoSquash=true commit -m x` pass. `hawthorne fold x; git rebase x`,
  `git rebase|cat`, `git rebase&`, `command git rebase x`, `exec git rebase x`, `GIT_DIR=.git git rebase x` and
  `git -c alias.r=!git\ rebase r x` are refused. Push, pull, amend, the hook skips, config, update-ref, gh, publish,
  claude, and the user's own commands keep their labels.
- **The rebase is bound to the ship branch.** G2 (a `pre-rebase` hook that switches to a branch with its own fixups):
  git has already read the branch, so `other` is untouched and the fold succeeds on the ship branch. Codex's version of
  this needs another process between check 5 and the rebase, which the run's model rules out (as in round 1).
- **The range.** The start is an ancestor (check 3), and there are no merges (check 7), so `start..ship` is a chain and
  every holder of any commit in it holds the oldest. The after-check's re-run of check 8 uses the pre-fold oldest. When
  that commit kept its sha, the only ref holding it is the ship branch, which is excluded. A hook that tags it gives a
  false refusal, which is fail-closed.
- **Tests ran.** `bash tests/test-hawthorne-fold-review-r1.sh` on `04cff56`: 121 of 121 ok. Round 1's `repro.sh`: 11 of
  13. Its two `not ok` lines are the designs fix round 1 chose (F1 halts with the branch folded; F5 prints no step once
  the branch has moved). `repro-submodule.sh`: 2 of 2. No test was edited or deleted: the fix round added
  `tests/test-hawthorne-fold-review-r1.sh` only (`git show --stat 4b33c28 9fc4a48`).

## Dropped

- [dropped] Codex (`codex review`, P1): another process switches the checkout between check 5 and the rebase, and the
  rebase rewrites that branch. This is out of the run's model, as round 1 dropped it. The hook form (G2) is bound to the
  ship branch. Add it to G3's known limit.
- [dropped] Codex (`codex review`, P2): the undo command doesn't check the tip when it runs. The step is right when
  printed. Its prose says to run it only while the branch is at `<after>`, and plan Settled chose `branch -f`. A form
  that checks for itself, `git update-ref refs/heads/<ship> <before> <after>`, is worth considering for 0.6.x.
- [dropped] Codex (`codex review`, P2): the report skips a spec's fold lines when no task is done, or the ship branch
  is missing. Round 1 dropped the same thing: the skill folds only on `complete: true`, and the run Markdown's
  `## Folds` shows every record.
- [dropped] Codex (`codex review`, P2) is the same as G5 (confirmed above, through `codex exec`'s repro).

## Process notes

- `agent-verify diff` and `.agent/change-report.md`: NOT RUN, because the lead forbade every `agent-verify` mode. By
  hand: the fix round changed `lib/hawthorne/run.sh`, `lib/hawthorne/report.sh`, release-notes.md and one new test
  file. All are named in round 1's fixes. There are no dependency files and no deleted tests.
- Codex second opinion: both forms ran to the end.
  - `codex review --base 8d2bc362739f94283401691aa6113c3b8cce21f2` (`codex-review.out`) raised 5 items: G3 and G5 were
    confirmed, and three were dropped above.
  - `codex exec` with REVIEW.md's priorities and this round's fail-open list (`codex-exec.out`) raised 3: G5, G1 and
    G6, all confirmed.
- Verdict `fix-needed`: G1, G4 and G5 fail open against `8d2bc36`. Plan step 5 gives them fix round 2, with cases in
  `tests/test-hawthorne-fold-review-r2.sh` (`repro.sh` G1, G4 and G5, on both mocks). G5's fix touches `st_update`,
  which every verb shares. Fix round 2's own review should re-read `st_update`, `hw_fold_halt` and `hw_fold_held`.
- No decision brief: every fix here sits inside the campaign's Delegation (how a finding that only tightens is fixed).
- Known-limit lines proposed for release-notes.md (G3, G6, G7):
  - "The fold assumes nothing else writes the checkout while it runs. An edit made to a tracked file during the fold is
    discarded when the fold resets the branch, and a branch switch made by another process isn't guarded against."
  - "A ship branch name or repo path holding twelve digits in a row is redacted in the morning report, so its undo step
    names `[id]` and git refuses it. Read the full shas in the run file then."
  - Add to the raw-rebase limit: "an inline alias (`git -c alias.<x>=rebase <x>`), and the wrappers the run's guard
    doesn't know (`nice`, `ionice`, `stdbuf`, a leading `! `), which skip the push entry too."
