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

Known limits (0.6.0):

- The raw-rebase refusal misses the spellings `HW_GIT` shares with the push entry: a quoted `-C "a b"` path,
  `/usr/bin/git`, a quoted `"git"`, a user's own git alias, the pager flags `git -P` and `git -p`, and a
  space-separated `--git-dir <x>` or `--work-tree <x>` before the subcommand (`HW_GIT` knows only `-c`, `-C <x>` and
  `--long[=x]`). It also misses an inline alias (`git -c alias.<x>=rebase <x>`), and the wrappers the run's guard
  doesn't know (`nice`, `ionice`, `stdbuf`, a leading `! `), which skip the push entry too. None of them loosens
  anything against 0.5.0, which allowed a rebase anywhere but the base; widening `HW_GIT` would change the other
  entries too.
- The fold assumes nothing else writes the checkout while it runs. An edit made to a tracked file during the fold is
  discarded when the fold resets the branch, and a branch switch made by another process isn't guarded against.
- A worktree on an unborn branch (`git worktree add --orphan`) is refused ("whose HEAD git cannot read") until it has
  a commit.
- When the fold's repo is itself a linked worktree (possible in a workspace), its own admin dir's HEAD counts as
  holding the range, so the fold there is always refused.
- The fold reads history through git's object store and trusts it. A rewritten loose commit object (same id, a
  different parent) can hide a branch that holds the range from `for-each-ref --contains` and `merge-base`, the same
  class as replace refs; the identical-tree after-check doesn't catch it when the tree matches. Forged packs, a
  commit-graph or an alternate store do the same.
- Under `SHELLOPTS=noglob`, each glob in `WORKSPACE_REPOS` (the default `src/*`) matches nothing. When the list's last
  entry is a glob, the fold stops at "can't list the repos" (exit 2, nothing changed). Otherwise it folds only in the
  repos named by literal paths and skips the others without saying so. With `kit_list_repos`, the fold lists the repos
  and reads each one's worktrees as usual.
- The fold trusts the tools it finds on PATH and the shell's environment: a PATH entry or an exported function that
  replaces `git`, `find` or another tool it calls can make it see nothing holding the range, or see a dirty tree as
  clean, and then the rebase stops and the reset discards the uncommitted change.
- A tracked file whose whole name is newlines, with an uncommitted change, reads as a clean tree: the rebase stops, and
  the reset discards that change.
- A ship branch name or repo path holding twelve digits in a row is redacted in the morning report, so its undo step
  names `[id]` and git refuses it. Read the full shas in the run file then.
- The morning report shows short shas, so redaction can't turn the undo step into `[id]`. In a repo of more than
  about four million objects a short sha can have twelve or more characters, and one that is all digits can still be
  redacted: read the full shas in the run file then.
- A worktree-mode run never folds: its ship branch holds the tasks' `--no-ff` merges, and the fold refuses a range
  with a merge (D-2 A). The fixups stay on the branch, as in 0.5.0.
- The fold reads each worktree's admin dir under the common dir itself (not `worktree list`, and not the worktree's
  `.git` file), and a relative `gitdir` file (git's `--relative-paths`) is read against that admin dir, so such a
  worktree folds. It refuses when a worktree's `gitdir` file is missing, its directory is gone, its common dir isn't
  this repo's or its HEAD can't be read.
- The fold refuses while `GIT_DIR`, `GIT_COMMON_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`,
  `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_NAMESPACE`, `GIT_REPLACE_REF_BASE`, `GIT_GRAFT_FILE` or `GIT_SHALLOW_FILE`
  is set, and when the repo has a grafts file or is shallow. It reads what holds the range without replace refs.
- The rebase itself still sees replace refs (the fold doesn't export `GIT_NO_REPLACE_OBJECTS`), so a replace ref can
  change what the rebase replays. The after-check, which requires the tree to be identical to the pre-fold tree,
  is what catches a different result: the branch is reset and the fold refused.
- A fold in which a commit becomes empty is reset and refused: the after-check requires the range's count to drop by
  exactly the number of fixups folded.
- When the run lock is held as the fold halts with the branch left folded, the halt isn't recorded: the fold exits 3
  and prints a "halted" line with both shas, but the run file keeps only the note naming the pre-fold sha, and the
  morning report doesn't show the fold.
