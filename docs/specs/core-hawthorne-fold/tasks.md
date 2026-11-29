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
