# core-hawthorne-fold: tasks

Order: the interface first, then the forbidden entry (a guard change, known early), then the verb, then the report and
the skill. The review, with repo D-3 A's extra round and the fix round's own review, is the stage's, after T8.

- Test files are new, mode 100755, `shellcheck -x -S style` clean from the repo root, with no run of twelve digits
  (R19). Tests call the core by path and use `tests/lib.sh`'s `HOME` and both mocks.
- A test that reads `docs/specs/` skips without it.
- `agent-verify fast` takes about 4-5 minutes (D-5 A): run the next test task while it runs.

- [ ] T1: Tests for the interface (R1, R16, R17). They check:
  - `kit-info` lists `RUN_FOLD_FIXUPS` with its default, and the mock values;
  - health FAILs on a value other than `off` or `on`;
  - the MIGRATION.md row marked `(0.6.0)`, and the ADAPTER.md lines;
  - `kit-info render` sets `FOLD_FIXUPS` only for `on`;
  - `hawthorne --help` prints the new line, and AGENTS.md's range matches the header.

  Files: `tests/test-kit-info-fold.sh` (new). Verify: it fails until T2.
- [ ] T2: The interface (design §6-§7), with ADAPTER.md, MIGRATION.md, the fixtures, the mocks' additions, the health
  line and the derived name in `bin/kit-info`, the `bin/hawthorne` header with AGENTS.md's range, and
  `release-notes.md`. Before committing, run every locked `tests/test-kit-info*.sh`, `tests/test-migration.sh` and
  `tests/test-pipeline-isolation.sh` unchanged. Files: `lib/adapter.sh`, `bin/kit-info`, `bin/hawthorne` (header only),
  `AGENTS.md`, `ADAPTER.md`, `MIGRATION.md`, `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv`,
  `tests/mocks/web/kit/adapter.conf`, `tests/mocks/workspace/kit/adapter.conf`,
  `docs/specs/core-hawthorne-fold/release-notes.md`. Verify: `bash tests/test-kit-info-fold.sh && agent-verify fast`.
- [ ] T3: Contract tests (R12-R14), on both mocks. They check:
  - raw `git rebase` refused in command position: plain, `-i`, `--autosquash`, `git -C x rebase`, after `&&` and `;`,
    through `env`, `bash -c`, on the ship branch and off it;
  - still refused: `commit --amend`, `--no-verify`, `core.hooksPath`, push and pull;
  - passing: a commit message, an echo and a file path that mention `git rebase`, and `hawthorne fold x`;
  - `hawthorne lint-overlay` refuses an overlay holding `Bash(git rebase *)`;
  - the dry run and overlay list `hawthorne fold *` only with `on` (R3), and are byte-identical with `off`.
  Under brief 1 B, the refusal cases run with `on` and a case shows `off` passes raw rebase off the base as in 0.5.0.

  Files: `tests/test-contract-fold.sh` (new). Verify: it fails until T4.
- [ ] T4: The forbidden entry and the overlay rule (design §3, §4). Before committing, run the locked
  `tests/test-contract.sh`, every `tests/test-hawthorne-*.sh` and `tests/test-moab.sh` unchanged. Files:
  `lib/hawthorne/policy.sh`, `lib/hawthorne/overlay.sh` (`hw_needed`). Verify: `bash tests/test-contract-fold.sh &&
  agent-verify fast`.
- [ ] T5: Tests for the fold (R2, R4-R9), on scratch repos from both mocks, with `on` in a scratch copy:
  - a fold of two fixups onto two commits: the tree is byte-identical, no `fixup!` subject remains, the after sha
    differs;
  - each refusal of R4, one case each, with nothing changed (branch sha, tree, reflog head);
  - the start record: an earlier night's commit below the start is never rewritten;
  - a conflict (two fixups that can't reorder) aborts and resets to the pre-fold sha;
  - a tree difference, made with a git wrapper first on PATH that adds a commit after the rebase, resets and exits 3;
  - the git argv, recorded by a wrapper first on PATH: `rebase -i --autosquash` with `GIT_SEQUENCE_EDITOR=:`, never
    `--no-verify`, `core.hooksPath`, `--exec` or `--rebase-merges` (R6);
  - off: exit 2, nothing changed;
  - a workspace: two repos, one folds and one refuses, each reported (R9).

  Files: `tests/test-hawthorne-fold.sh` (new). Verify: it fails until T6.
- [ ] T6: The verb and the start record (design §1, §2). Files: `lib/hawthorne/run.sh` (`cmd_fold`, `cmd_task`'s
  start), `bin/hawthorne` (the dispatch line). Before committing, run every locked `tests/test-hawthorne-*.sh` and
  `tests/test-moab.sh` unchanged. Verify: `bash tests/test-hawthorne-fold.sh && agent-verify fast`.
- [ ] T7: Tests for the record, the report and the skill (R10, R11, R15):
  - the run JSON and Markdown carry each fold and refusal;
  - the morning report lists before and after shas and an undo step that passes `steps_lint --generated`, and a
    refusal's reason;
  - with no fold, the report is byte-identical to `tests/fixtures/morning-actions-0.4.0.txt`'s case;
  - the hawthorne skill renders R15's lines with `on`, and is byte-identical with `off` (`render-0.4.0.sha256`).

  Files: `tests/test-hawthorne-fold-report.sh` (new). Verify: it fails until T8.
- [ ] T8: The report and the skill (design §5, §6), and the release notes' last lines. Before committing, run every
  locked `tests/test-hawthorne-report*.sh`, `tests/test-steps*.sh`, `tests/test-pipeline-isolation.sh` and
  `tests/test-status-handoff.sh` unchanged. Files: `lib/hawthorne/report.sh`, `lib/hawthorne/run.sh` (`hw_render`
  only), `skills/hawthorne/SKILL.md` (the wrap-up lines), `docs/specs/core-hawthorne-fold/release-notes.md`. Verify:
  `bash tests/test-hawthorne-fold-report.sh && agent-verify fast`.

Added at S6's check-in (D-3 A), for S6b (campaign D-16 A): fix round 3, for review-s6-r2b.md's H1 and H3.

- [ ] T9: Tests for H1 and H3 (R4: a commit any worktree holds is refused). On both mocks, with `on` in a scratch
  copy, built from the main checkout's `.agent/tmp/review-s6-r2b/repro.sh` and `repro-gitdir.sh`. They check:
  - refused (exit 3, nothing moved): a linked worktree whose own `refs/worktree` ref holds the range's oldest commit,
    when its `.git` file points at another worktree's git dir (H1 `decoy`) or at the main one (H1 `main`);
  - refused: the same ref with the worktree intact, when the fold runs with `GIT_DIR=<checkout>/.git` (H3);
  - the controls still hold: the `.git` file removed is refused (G4), and with every worktree intact and no ref
    holding the range, the fold folds and the tree is byte-identical;
  - the refusal's reason names the worktree.

  Files: `tests/test-hawthorne-fold-review-r3.sh` (new, mode 100755). Verify: it fails until T10.
- [ ] T10: The fix (H1, H3): in `hw_fold_held`, after fix round 2's `--show-toplevel` check, git's own dir for that
  worktree must be an admin dir whose `gitdir` file points back at `<path>/.git`; otherwise the worktree holds the
  range ("whose git dir is not its own"). The candidate is `.agent/tmp/review-s6-r2b/candidate-fix.sh` in the main
  checkout. It fails closed: a worktree made with git's relative-paths option is refused, a known limit for
  release-notes.md. Before committing, run every `tests/test-hawthorne-fold*.sh` and `tests/test-contract-fold.sh`
  unchanged. Files: `lib/hawthorne/run.sh` (`hw_fold_held` only), `docs/specs/core-hawthorne-fold/release-notes.md`.
  Verify: `bash tests/test-hawthorne-fold-review-r3.sh && agent-verify fast`.

Added at S6b's check-in (D-5 A), for S6c (campaign D-17): fix round 6, for review-s6b-r6.md's R6-1 and R6-2, with
R6-3's and R6-4's release-notes lines. The user's locked edit to `tests/test-hawthorne-fold-review-r4.sh` (R5-7's
gate, `docs/proposals/core-hawthorne-fold-d5-locked-edit.patch`) is on the branch first; it is not a task.

- [ ] T11: Tests for R6-1 and R6-2 (R4: a commit any worktree holds is refused, and so is a tree that isn't clean, so
  the fold never discards the checkout's work). On both mocks, with `on` in a scratch copy, built from the main
  checkout's `.agent/tmp/review-s6b-r6/repro6.sh` case race (its `deleter.sh` loop, which `patch-race.py` writes into
  `$WORK`) and `repro6d.sh`. They check:
  - refused (exit 3, nothing moved): a linked worktree's `refs/worktree` ref holds the range's oldest commit while a
    concurrent loop deletes every file in the fold's `TMPDIR` (R6-1), in at least 5 runs each;
  - refused, and the edit still there: an uncommitted tracked edit, nothing holding the range, the same deleter
    (R6-2), in at least 3 runs each;
  - the controls: the same deleter with every worktree intact, nothing holding and a clean tree, and the fold folds
    with an identical tree; the deleter is stopped and waited for in every case.

  Files: `tests/test-hawthorne-fold-review-r6.sh` (new, mode 100755). Verify: it fails until T12.
- [ ] T12: The fix (R6-1, R6-2): `hw_fold_held`'s admin-dir listing and `hw_repo_dirty`'s `git status -z` read
  each go through a process substitution with the producer's exit status as a last NUL-less chunk, which must read
  `find-exit=0` (or `status-exit=0`); anything else fails, and the fold refuses. No named temp file is left in either
  function. The candidate is `.agent/tmp/review-s6b-r6/splice-candidate.py` in the main checkout (R6-1 only; R6-2's
  is the same shape). In release-notes.md, R6-3's noglob line is reworded as review-s6b-r6.md gives it, and R6-4's
  line added (the fold trusts the tools on PATH and the shell's environment). Before committing, run every
  `tests/test-hawthorne-fold*.sh` and `tests/test-contract-fold.sh` unchanged. Files: `lib/hawthorne/run.sh`
  (`hw_fold_held` and `hw_repo_dirty` only), `docs/specs/core-hawthorne-fold/release-notes.md`. Verify:
  `bash tests/test-hawthorne-fold-review-r6.sh && agent-verify fast`.
