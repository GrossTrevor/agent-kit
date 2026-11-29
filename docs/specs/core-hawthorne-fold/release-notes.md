# core-hawthorne-fold: release notes

CHANGELOG lines for 0.6.0.

- New adapter key `RUN_FOLD_FIXUPS` (C-9; 0.6.0; default `off`, as 0.5.0) and the verb
  `hawthorne fold <slug> [--repo <r>]`: the fold is opt-in. With `on`, a run's lead folds the night's own `fixup!`
  commits into the commits they fix, in place only, after the last review fix round and before the verifier. It
  refuses (exit 3, nothing changed) a range that holds a merge, a commit another ref or worktree holds, a `squash!` or
  `amend!` commit, or a fixup without exactly one target; it keeps the tree byte-identical or resets the branch. The
  morning report lists each fold with a step that undoes it. `kit-info health` FAILs anything but `off` or `on`.
- The start record (C-9; 0.6.0): every run now records, at each spec's first `hawthorne task … start`, where its ship
  branch started in each repo, whatever `RUN_FOLD_FIXUPS` says. Only the fold reads it.
- Raw `git rebase` refused in a run (C-9; D-1 A; 0.6.0): a tightening for every kit. A run's forbidden list now refuses
  raw `git rebase` in command position, in any repo and on any branch, as "rewriting history (use hawthorne fold)".
  0.5.0 refused it only on the base. A commit message that only mentions it still passes.
