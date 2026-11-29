fix-needed

# core-hawthorne-fold: review, stage S6, round 1

Branch `ship/core-0-4-0-s6-core-hawthorne-fold` at `e3e1494` (T2, T4, T6, T8), diffed with `git diff 8d2bc36...HEAD`.
The reference is main at the run's `base_sha`, **`8d2bc362739f94283401691aa6113c3b8cce21f2`**: `060f3d2` (0.5.0) plus
one docs-only commit. "Fails open" below means against that sha, read as plan.md's Settled reads it. Main has no fold,
so any way to make `hawthorne fold` rewrite a held commit, leave a different tree, leave the branch off its pre-fold sha
after a failure, or move another branch fails open.

Repros are in `.agent/tmp/review-s6-r1/` in the main checkout:
- `repro.sh`: one script, cases F1-F7. Each asserts what the fold or the report should do, so every `not ok` line
  reproduces a finding. On `e3e1494` it gives 13 `not ok` lines out of 15 (`repro.out`). Run it with
  `bash .agent/tmp/review-s6-r1/repro.sh`. It is written as a test, so the fix round can copy each case into
  `tests/test-hawthorne-fold-review-r1.sh`.
- `repro-submodule.sh`: F9. It reuses `repro.sh`'s setup and gives 1 `not ok` line out of 2.
- `guard-compare.sh` with `guard-cmds.txt`: 54 commands through `hw_forbidden`, on HEAD and on a clone at `8d2bc36`.
- `fixture-compare.sh`: the overlay fixture's sections compared with a render from `8d2bc36`'s code.
- `codex-exec.out` and `codex-review.out`: the Codex second opinion.

## Findings

| id | severity | fails open vs 8d2bc36 | file:line | one line | repro |
|---|---|---|---|---|---|
| F1 | high | yes | lib/hawthorne/run.sh:863 | `hw_fold_back` runs `reset --hard <pre>` on whatever branch HEAD is on: it moves another branch, and the ship branch stays folded | repro.sh F1 |
| F2 | high | yes | lib/hawthorne/run.sh:909-921 | check 8 can't see a linked worktree's own refs (`refs/worktree/*`, `refs/bisect/*`), so the fold rewrites commits they hold | repro.sh F2, F2b |
| F3 | medium | yes | lib/hawthorne/run.sh:952-969 | refs aren't checked again after the rebase: a ref made during the fold (by a `pre-rebase` hook) holds a rewritten commit, and the fold exits 0 | repro.sh F3 |
| F4 | high | yes | lib/hawthorne/run.sh:970, :92-99 | the record is written after the rebase. With the run lock held, `st_update` dies with exit 2 ("refused"), the branch stays folded, and nothing is recorded | repro.sh F4 |
| F5 | medium | no | lib/hawthorne/report.sh:137-142 | the undo step is `branch -f <ship> <before>` whatever came after the fold: it drops a later commit, or a second fold's fixes | repro.sh F5, F5b |
| F6 | low | no | lib/hawthorne/report.sh:140 | the undo step leaves the branch name unquoted: a valid `--ship` name holding `$` is expanded when pasted and makes another branch | repro.sh F6 |
| F7 | low | no | lib/hawthorne/run.sh:936 | check 9 reads `fixup!  x` (two spaces) as aimed at ` x`, but git skips every space and folds it into `x` | repro.sh F7 |
| F8 | low | no | docs/specs/core-hawthorne-fold/release-notes.md:19-21 | the known limits leave out `git -P`, `git -p`, a space-separated `--git-dir <x>` or `--work-tree <x>`, and `"git"`, all of which skip the new entry | guard-compare.sh |
| F9 | low | no | lib/hawthorne/run.sh:833 | check 6 skips every directory entry, so a staged submodule change passes; the rebase stops, and the reset unstages the change | repro-submodule.sh |

- [confirmed] F1, high, fails open against 8d2bc36 (it moves another branch, and leaves the ship branch off its
  pre-fold sha after a failure). Where: `lib/hawthorne/run.sh:858-869` (`hw_fold_back`). The reset at `:863` runs
  whether or not HEAD is the ship branch, and the check that HEAD is the ship branch only comes after it (`:864`). Repro:
  `repro.sh` F1. A `post-rewrite` hook that runs `git checkout other` once the rebase is done (`$1 = rebase`) gives exit
  3 and a halt. `other` is moved from trunk to the ship branch's pre-fold sha, and the ship branch is left at the folded
  sha. `stop_detail` names only the ship branch, not `other`. The report then says "the fixups are still on `<ship>`"
  (`lib/hawthorne/report.sh:133`, printed for every outcome but `folded`), which is false in this case. Codex reached the
  same reset with another process switching the checkout. Fix: in `hw_fold_back`, read `symbolic-ref -q HEAD` first.
  Only when it is `refs/heads/<ship>`, abort and `reset --hard <pre>`. Otherwise (and when the rebase is still in
  progress after the abort) reset nothing, and return 1 so that `hw_fold_halt` halts. The halt's detail should name
  the branch HEAD is on. In `report.sh:133`, say "the fixups are still on" only when the record's `after` is null or
  equals its `before`; otherwise say the branch was left at `<after>`. Test: F1 in `tests/test-hawthorne-fold-review-r1.sh`
  (`other` unchanged and the ship branch at pre, or a halt that names both). Source: claude, codex.
- [confirmed] F2, high, fails open against 8d2bc36 (it rewrites a commit another ref holds). Where:
  `lib/hawthorne/run.sh:909-921`. `for-each-ref` in the main checkout lists only the shared refs and the main
  checkout's own per-worktree refs. A linked worktree's `refs/worktree/*` and `refs/bisect/*` are invisible to it, and
  the worktree loop reads only each worktree's HEAD. ADAPTER.md's check 8 promises "every ref but the ship branch".
  Repro: `repro.sh` F2 makes a linked worktree detached at the start with `refs/worktree/hold` at the range's oldest
  commit: exit 0, folded. F2b runs `git bisect start --no-checkout <oldest> <start>` in a linked worktree: exit 0,
  folded, with `refs/bisect/bad` still at the old commit. Fix: in the worktree loop, for each worktree other than this
  checkout, also run `git -C <path> for-each-ref --contains <oldest> --format='%(refname)' refs/worktree refs/bisect
  refs/rewritten` (or that worktree's whole `for-each-ref`, minus the ship branch), and refuse when it prints anything.
  Refuse when that command fails, or when the path is missing (a prunable worktree): fail-closed. Test: F2 and F2b.
  Source: codex (F2), claude (F2b).
- [confirmed] F3, medium, fails open against 8d2bc36 (when the fold exits 0, a ref holds a commit it rewrote), but
  only through a hook: the rebase runs the repo's `pre-rebase`, `post-checkout` and `post-rewrite` hooks after check 8.
  Where: the after-check at `lib/hawthorne/run.sh:952-969` never looks at the refs again. Repro: `repro.sh` F3. A
  `pre-rebase` hook tags the range's oldest commit: exit 0, and `refs/tags/hold` holds the pre-fold commit, which isn't
  on the ship branch any more. Fix: in the after-check, run check 8 again (the shared refs, F2's per-worktree refs and
  the worktree HEADs) against the pre-fold oldest commit, and treat a hit as a difference: `hw_fold_back` and exit 3.
  Test: F3. Source: codex.
- [confirmed] F4, high, fails open against 8d2bc36 (after a failure, exit 2, the branch isn't at its pre-fold sha).
  Where: `lib/hawthorne/run.sh:970`. Checks 1-9 make no write, so the first `st_update` (`:92-99`, through `hw_lock`
  at `:71-78`) comes after the rebase. When the lock is held for 10 s (a stale `.lock` left by a killed hawthorne, or
  another writer), or when the jq write fails, `die` exits 2. `bin/hawthorne`'s header says exit 2 is "refused". The
  branch stays folded, no record is written, and the morning report has no undo step. Repro: `repro.sh` F4 (a
  `.lock` file in place): exit 2, the branch moved, 0 records. Fix: write a note through `st_update` before the rebase
  (for example "fold of `<ship>` in `<repo>` starting at `<pre>`"), so that a lock or write failure dies before
  anything changes. Then run the success record in a subshell (`( hw_fold_record … )`). If it fails, `hw_fold_back`
  and exit 3, or `hw_fold_halt` when the reset doesn't hold. The refusal paths after the rebase (`:955`, `:966`) need
  the same guard. Test: F4. Source: codex.
- [confirmed] F5, medium, doesn't fail open against 8d2bc36 (main prints no undo step), but the step can be wrong.
  Where: `lib/hawthorne/report.sh:118-142` prints `git -C <repo> branch -f <ship> <before>` for every fold record,
  without checking where the branch is now. Repro: `repro.sh` F5 commits on the ship branch after the fold (a round-2
  review file, the evidence) and runs the printed step. The commit is dropped and the tree changes, though the fold
  being undone was tree-identical. F5b folds twice (after fix round 1, then after fix round 2): the report prints two
  undo steps, and the first one, run alone, drops round 2's fix. Fix: print the step only for the newest fold of each
  repo, and only when `refs/heads/<ship>` is still at that record's full `after` sha when the report is written.
  Otherwise print one line saying the branch has moved since the fold (n commits on top), with the short before sha.
  Mention that the step is only safe while the branch is still at `<after short>`, in the step's prose. Test: F5 and
  F5b (each printed step, run alone, leaves the tree as it was). Source: codex (both `codex exec` and `codex review`),
  claude (F5b).
- [confirmed] F6, low, doesn't fail open against 8d2bc36. Where: `lib/hawthorne/report.sh:140`. The path goes through
  `printf %q`, but `$ship` doesn't. `hawthorne init --ship` accepts any name `git check-ref-format --branch` allows,
  including `$`. Repro: `repro.sh` F6, with `--ship fold-demo=ship/review$USER`. Pasted into bash with `USER=reviewer`,
  the step makes a new branch `ship/reviewreviewer` at the before sha and leaves the real ship branch folded. Fix:
  `printf %q` the ship name (and the sha) in the command. The kit's existing push steps (`report.sh:101`) leave branch
  names unquoted too, but they are outside this spec. Test: F6. Source: codex.
- [confirmed] F7, low, doesn't fail open against 8d2bc36 (only commits in the range are rewritten, and the tree is
  identical). Where: `lib/hawthorne/run.sh:936`, `t=${s#fixup! }`. git's autosquash skips every space after `fixup!`
  (sequencer.c, `todo_list_rearrange_squash`), and check 9 strips exactly one. Repro: `repro.sh` F7, with commits `add
  alpha`, ` add alpha` (a plain `git commit -m ' add alpha'` keeps the leading space) and `fixup!  add alpha`. Check 9
  passes it as aimed at ` add alpha`, git folds it into `add alpha`, and the fold exits 0. Fix: strip all leading
  whitespace from `t` as git does, or refuse a fixup whose text after `fixup! ` starts with whitespace. Test: F7.
  Source: claude.
- [confirmed] F8, low, docs, doesn't fail open against 8d2bc36 (each command is allowed there too). Where:
  `docs/specs/core-hawthorne-fold/release-notes.md:19-21`. Repro: `guard-compare.sh` on HEAD. `git -P rebase x`,
  `git -p rebase x`, `git --git-dir .git rebase x`, `git --work-tree . rebase x` and `"git" rebase x` all pass, because
  `HW_GIT` (`policy.sh:13`) knows only `-c`/`-C <x>` and `--long[=x]`. The known limit lists three spellings, not these.
  Fix: list them as well; widening `HW_GIT` stays parked (plan Settled). Test: none needed (a docs line);
  `test-hawthorne-fold-review-r1.sh` may grep for it. Source: claude.
- [confirmed] F9, low, doesn't fail open against 8d2bc36 (the branch, its tree and every other ref stay as they
  were), but it breaks R4's "change nothing". Where: `lib/hawthorne/run.sh:828-837` (`hw_repo_dirty`, `:833`) treats
  every entry whose path is a directory as a sandbox mask, tracked changes included. Repro: `repro-submodule.sh`. A
  submodule whose new commit is staged (`M  sub`) passes check 6, the rebase stops, and `hw_fold_back`'s `reset --hard`
  puts the index back. Exit 3 with "the rebase stopped". Afterwards `sub` is ` M` (unstaged): its checkout keeps the
  new commit, and the staging is lost. Fix: skip a directory only when its status is `??` (untracked), the only form
  a sandbox mask takes; any tracked change counts as dirty. Test: F9. Source: codex (`codex review`).

## What holds (checked, no finding)

- **The guard entry** (`policy.sh:64`) is in command position. `guard-compare.sh` on HEAD and on `8d2bc36`: of 54
  commands, the only ones whose verdict changes are 26 rebase spellings, all from allowed to "rewriting history (use
  hawthorne fold)". The commit message `git commit -m "fix: git rebase is refused now"`, `echo git rebase`, `grep -n
  rebase …`, `git log --grep rebase`, `git -c rebase.autoSquash=true commit -m x` and `hawthorne fold x` all still pass.
  Push, pull, config and update-ref, `--amend`, `--no-verify`, `-n`, `core.hooksPath`, `gh`, publish, nested `claude`
  and the user's own hawthorne and kit-status commands keep their 0.5.0 labels. `hw_touches_base` is unchanged.
- **Settled's checks 1-9** run in the plan's order (`run.sh:880-948`). Each fails closed when its git command fails.
  The plan's added refusals and flag (Needs attention 3) are all in: the start as an ancestor (`:891`), `REVERT_HEAD`,
  `sequencer` and `BISECT_LOG` (`:840`), every ref the main checkout can see (`:909`, but not a linked worktree's
  own refs: F2), a target newer than its fixup (`:944`), and `--no-update-refs` (`:952`). The oldest commit stands for
  the whole range only because check 7 has already run, which holds. Check 6 is weaker than it reads, because it skips
  directories (F9).
- **The rebase's argv** is R6's exactly, and `GIT_SEQUENCE_EDITOR`/`GIT_EDITOR` override `sequence.editor` and
  `core.editor`. The after-check compares the tree, the fixups left, the count (`before - n`), the start as an ancestor
  and HEAD.
- **The start record** (`cmd_task` `:477-480`, `hw_start_lookup`): one write, the existing start wins, and a failed
  lookup records nothing (the fold then refuses). Nothing renders it.
- **`off` changes nothing**: `fixture-compare.sh` shows the overlay fixture's 98 lines equal a render from `8d2bc36`'s
  code. The fixture's header claim ("0.5.0 plus T2, which touches neither file") holds, and the render doesn't even
  need T2. The run Markdown's `## Folds` only appears when some spec has a record. The report's fold lines only appear
  when `.folds` isn't empty, and the reads are null-safe. The skill's lines are all `{{?FOLD_FIXUPS}}`, and
  `render_value` gives `yes` only for exactly `on`. The T8 suite pins the report and the skill against the locked
  fixtures.
- **The interface**: the health `case` FAILs anything but `off|on`. ADAPTER.md documents the key, the verb, checks
  1-9, the rebase, the reset and the undo. MIGRATION.md has a `(0.6.0)` row, the `--help` range and AGENTS.md agree
  (`2,30`), and each fixture and mock got one added line. ADAPTER.md's check 8 text ("every ref") becomes true once F2
  is fixed.
- **Tests ran.** `.agent/logs/fast-01-extra-tests-run-sh.log`: `test-contract-fold.sh` (983),
  `test-hawthorne-fold.sh` (288), `test-hawthorne-fold-report.sh` (159) and `test-kit-info-fold.sh` (159), all ok,
  190 of 190 files. The lead's `full` was still running while I reviewed. No test was deleted or edited: every changed
  test file is new (`git diff --name-status`), and the fixture and mock edits are one added line each.
- **Needs attention 4 (no refusal outside a running run).** My judgment: no refusal is needed. Whoever runs the fold,
  the same checks apply, and from their own shell the user can rewrite the branch with git anyway. A refusal keyed on
  `HAWTHORNE_RUN` or `segment_started` would break every fold case in the locked `tests/test-hawthorne-fold.sh`, which
  runs the fold in a run that was initialised but never started, with `HAWTHORNE_RUN` unset. An optional tightening
  that the locked tests allow: refuse when `.finished_at` is set, so that the morning report stays the complete record.
  Put that in release-notes.md as a known limit, or leave it. Nothing here needs the user.

## Dropped

- [dropped] Codex (`codex exec`): the redaction pass turns a branch named `ship/<twelve digits>` into `ship/[id]`. That
  isn't new: `redact_ids` runs over the whole report, and the existing push and review steps print the branch name the
  same way.
- [dropped] Codex's other trigger for F1 and F3 (another process switching the checkout or making a tag mid-fold): a
  run has one foreground lead, and nothing else writes git state then. The hook triggers in `repro.sh` reproduce the
  same code paths, so they are reported under F1 and F3.
- [dropped] Codex (`codex review`): when `merge-base --is-ancestor` errors on a worktree's HEAD (`run.sh:917`), the
  fold reads it as "not held". I found no case where the error hides a real holder. The commits between a worktree's
  HEAD and the range are local, so they can be walked. An unborn worktree (`HEAD 0000…`) holds nothing. Refusing on
  any exit but 1 would be a harmless tightening, but nothing reproduces the risk.
- [dropped] Codex (`codex review`): the report hides a fold record when the spec has no task done, because
  `hw_section_actions` skips such a spec before `hw_fold_actions`. The skill folds only on `complete: true`, when every
  task is done, and the run's Markdown `## Folds` still shows the record. Outside the flow the plan settled.
- [dropped] `git commit -m "a; git rebase b"` is refused (an over-refusal). `HW_C` treats a `;` inside quotes as a
  separator, just as the push entry does on `8d2bc36`. It only tightens.

## Process notes

- `agent-verify diff` and `.agent/change-report.md`: NOT RUN, because the lead forbade any `agent-verify` mode while
  its `full` ran. I checked by hand instead. The risk paths changed (`lib/adapter.sh`, ADAPTER.md,
  `lib/hawthorne/policy.sh`, `lib/hawthorne/run.sh`) are each named in plan.md's tasks. There are no dependency files
  and no deleted tests.
- Codex second opinion: both forms ran to the end.
  - `codex exec`, with REVIEW.md's priorities and the plan's fail-open list (`codex-exec.out`), raised 6 items: F1,
    F2, F3, F4, F5 and F6, plus the redaction item dropped above.
  - `codex review --base 8d2bc362739f94283401691aa6113c3b8cce21f2` (`codex-review.out`) raised 4 items: F9 and F5
    were confirmed, and the worktree-error and hidden-record items were dropped above.
- Verdict `fix-needed`: F1, F2, F3 and F4 fail open against `8d2bc36`. Each gets a case in
  `tests/test-hawthorne-fold-review-r1.sh`, which the test-writer writes first; `repro.sh` and `repro-submodule.sh`
  hold them as written. F1 and F4 touch the reset and the record, so round 2 should re-read `hw_fold_back` and the
  failure paths after the rebase (AGENTS.md: a fix round that touches a guard gets its own review).
