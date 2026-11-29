# core-hawthorne-fold: design

Code cited is main at `0fc8911` (before S5 merges). S5 changes `lib/hawthorne/run.sh` (`cmd_decide`) and
`skills/hawthorne/SKILL.md`, so re-read the line numbers at planning.

## 1. The start record (R5)
- In `cmd_task`'s `start` branch (`lib/hawthorne/run.sh:466-469`), before the status update: for each repo the run
  touches (`hw_repos`; one in repo mode), when `.specs[] | select(.slug == $s) | .starts[<repo>]` is null, record
  `git -C <repo> rev-parse --verify -q refs/heads/<ship>`, else the `from` branch's sha, else the base's sha.
- The record is `{repo, branch, sha, at}` in a new `starts` object on the spec's entry. A new run never inherits it, so
  each night protects what came before (R5).
- Resume reads the same run file, so a resumed run keeps the night's start.

## 2. The verb (R2, R4, R6-R10)
`cmd_fold` in `run.sh`, dispatched from `bin/hawthorne` (`fold`), under the run lock (`hw_lock`), from the main
checkout (`require_main_checkout`).
```text
cmd_fold <slug> [--repo <r>]
  RUN_FOLD_FIXUPS != on                       → die (exit 2)
  for each repo (or --repo):
    ship  = the spec's .ship;  start = .starts[repo].sha  (none → refuse)
    checks (R4), each → refuse "<reason>" (exit 3 at the end; nothing changed in that repo):
      git symbolic-ref --short HEAD == ship, and ship != that repo's base (hw_touches_base)
      hw_tree_dirty empty; no .git/rebase-merge, rebase-apply, MERGE_HEAD, CHERRY_PICK_HEAD
      range = git rev-list start..ship;  no fixup! subject in range → "nothing to fold" (exit 0)
      git rev-list --merges start..ship empty                         (brief 2 A)
      held  = for-each-ref --contains <oldest in range> over refs/heads (but ship), refs/remotes, refs/tags,
              refs/stash, plus each worktree HEAD from `git worktree list --porcelain` that isn't ship's checkout
      held empty
      each subject: squash!/amend! → refuse; fixup! <s> → exactly one non-fixup commit in range has subject <s>
    pre = rev-parse ship; tree = rev-parse ship^{tree}
    GIT_SEQUENCE_EDITOR=: GIT_EDITOR=: git -C <repo> rebase -i --autosquash <start>   (R6)
      non-zero → git rebase --abort; git reset --hard <pre>; check HEAD == pre and tree; record; refuse
    after: rev-parse ship^{tree} == tree, and no fixup! subject in start..ship
      else → git reset --hard <pre>; record; refuse "the tree changed: <git diff --stat pre..ship>"
    record {repo, branch, start, before: pre, after, fixups: n, at, outcome: "folded"}
```
- The script runs `git rebase` and `git reset` itself, so the run guard, which reads the lead's command line, sees only
  `hawthorne fold <slug>`. That is why the verb holds every invariant (AGENTS.md: the script owns what must hold).
- The held-ref check uses the oldest commit in the range: any ref containing it holds part of the range, since the
  range is linear (no merges).
- Nothing the fold does writes outside the repo's own refs and reflog.

## 3. The forbidden entry (R12-R14)
- In `HW_FORBIDDEN` (`lib/hawthorne/policy.sh:58-73`), after "amending a commit":
  `"rewriting history (use hawthorne fold)|${HW_C}${HW_GIT}rebase${HW_E}"`
  Under brief 1 B the entry is added only when `ka_val RUN_FOLD_FIXUPS` is `on`.
- `HW_C` keeps it to command position, so `git commit -m "… git rebase …"` passes (R13). `hw_touches_base`'s rebase
  case stays: it still names the base in its message.
- `hawthorne lint-overlay` already refuses an allow rule a forbidden entry matches, so `Bash(git rebase *)` is refused
  with no new code. The contract test pins it.

## 4. The overlay (R3)
`hw_needed` (`lib/hawthorne/overlay.sh:125`) adds, only with `on`:
`'hawthorne fold *' 'hawthorne fold x' "fold the night's fixup commits"`.

## 5. The report (R10, R11)
- `hw_render` shows the spec's `folds` (and refusals) under its tasks.
- `report.sh`: per spec, a "Folded" block:
  - one line each: `<repo: >ship <before7> → <after7>, <n> fixups`;
  - a step that undoes it, as `hw_cmd_step` builds: `git -C <repo> branch -f <ship> <before>` when the ship branch
    isn't checked out, or `git -C <repo> reset --hard <before>` from that checkout. The planner picks one, and the
    step says to run it only before pushing.
  - a refusal: `fold refused: <reason>; the fixups are still on <ship>`.
  - No folds and no refusals: the block isn't printed (R11, byte-identical).

## 6. The skill and the derived name (R15)
- `bin/kit-info` `is_derived` and `render_value`: `FOLD_FIXUPS) [[ "$(ka_get RUN_FOLD_FIXUPS)" != on ]] || echo yes`.
- `skills/hawthorne/SKILL.md`, the wrap-up's `complete: true` lines (`:151-154`): `{{?FOLD_FIXUPS}}` lines saying R15's
  three things. `skills/hawthorne/SKILL.md` is not one of the files the locked forward-only key checks read
  (`tests/test-pipeline.sh:23-24`, `test-pipeline-ship.sh:28`, `test-pipeline-agents.sh:27`), so no locked edit.

## 7. Interface (R16, R17)
- `KA_KEYS`: `"RUN_FOLD_FIXUPS|s|off|on: the lead may fold a run's own fixup! commits with hawthorne fold"`.
- `bin/hawthorne` header: one line under "/hawthorne run (the lead, unattended)", `hawthorne fold <slug> [--repo <r>]`.

## Authorization: who may do what
- The lead may fold only with the kit's `on`, only the night's own unpushed, unshared, linear commits on its own ship
  branch, and only to a tree-identical result. The script checks all of it; the skill only says when.
- The user undoes a fold with the step the report prints. Pushing stays the user's.

## State machine
A fold attempt, per repo:
```text
checked ──refused──▶ unchanged (recorded)
   │
   └─▶ rebasing ──stopped──▶ aborted → reset to pre ──▶ unchanged (recorded)
           │
           └─▶ done ──tree differs──▶ reset to pre ──▶ unchanged (recorded)
                 │
                 └─▶ folded (recorded, before → after)
```

## Failure modes
| failure | effect |
|---|---|
| a conflict mid-rebase | abort, reset to the pre-fold sha, exit 3; the fixups stay (R8) |
| a different tree after the rebase | reset to the pre-fold sha, exit 3, the diffstat reported (R7) |
| a task branch or worktree still holds a commit | refused (R4); worktree-mode runs, until the morning cleanup |
| `git rebase --abort` itself fails | the reset to the pre-fold sha still runs; if HEAD or the tree still differ, `hawthorne halt other` with the shas |
| a pushed commit in the range | refused (R4: a remote-tracking ref holds it) |
| the lead calls a raw `git rebase` | refused by the run guard (R12) |

## Security and privacy
- This is the plan's one relaxation of a run rule (F-1): a history rewrite the script performs. Its review gets one more
  round (repo D-3 A, campaign S6), and the fix round's own review (AGENTS.md: a fix round that touches a guard).
- R12 tightens: raw rebase was allowed off the base until now.

## Formal model
Not needed: the states above are few and the invariant (tree-identical, or back at the pre-fold sha) is checked
directly by R7's property test.
