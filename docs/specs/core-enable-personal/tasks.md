# core-enable-personal: tasks

Order: the interface first, then enable (the guard-bearing change, so its review findings come early), then health,
then the notes file, which waits on brief 1's locked edit. The review, with the extra round, is the stage's, after T8.

- Test files are new, mode 100755, `shellcheck -x -S style` clean from the repo root, with no run of twelve digits
  (R13). Enable runs only on scratch repos in `$WORK`, under `tests/lib.sh`'s `HOME`, on both mocks.
- A test that reads `docs/specs/` skips without it.
- `agent-verify fast` takes about 4-5 minutes (D-5 A): run the next test task while it runs.

- [ ] T1: Tests for the interface (R1, R3, R5, R10). They check:
  - `kit-info` lists the three keys with their defaults, and the mock values;
  - health FAILs on a bad value of each (R3's three bad paths among them);
  - the MIGRATION.md rows marked `(0.6.0)`, and the ADAPTER.md lines;
  - `kit-info render` sets `NOTES_IN_AGENTS` only for `AGENTS.md`.

  Files: `tests/test-kit-info-enable-personal.sh` (new). Verify: it fails until T2.
- [ ] T2: The interface (design §5-§6, without the template edits), with ADAPTER.md, MIGRATION.md, the fixtures, the
  mocks' additions, the health value checks and the derived name in `bin/kit-info`, and `release-notes.md`. Before
  committing, run every locked `tests/test-kit-info*.sh` and `tests/test-migration.sh` unchanged. Files:
  `lib/adapter.sh`, `bin/kit-info`, `ADAPTER.md`, `MIGRATION.md`, `tests/fixtures/kit-info-defaults.tsv`,
  `tests/fixtures/kit-info-full.tsv`, `tests/mocks/web/kit/adapter.conf`, `tests/mocks/workspace/kit/adapter.conf`,
  `docs/specs/core-enable-personal/release-notes.md`. Verify: `bash tests/test-kit-info-enable-personal.sh &&
  agent-verify fast`.
- [ ] T3: Tests for enable (R2, R6, R7, R9), on scratch repos and a scratch workspace:
  - `ENABLE_CORE_FILES=off`: no root AGENTS.md or CLAUDE.md, no `@AGENTS.md` note; a kit item for AGENTS.md is still
    written; no marker item and no marker → refused, nothing written;
  - `gitdir` with no hook: the hook in `<git-path hooks>/pre-commit`, 755, identical to the rendered core hook;
    `git status --porcelain` and `git config --local --list` unchanged; nothing under the worktree;
  - `gitdir` with an existing hook, and with `core.hooksPath` set: the hook's bytes, mode and inode unchanged, the
    core's hook as `<KIT_NAME>-pre-commit`, and a step that passes `steps_lint --generated`;
  - a different `<KIT_NAME>-pre-commit` already there: refused before any write;
  - [PROPERTY] R7 over a seeded set of starting states (hook or not, hooksPath or not, each mode);
  - an ignored created path is written and not staged; the rest is staged;
  - the defaults: what is written, staged and configured is as the locked `tests/test-enable.sh` pins (run it).

  Files: `tests/test-enable-personal.sh` (new). Verify: it fails until T4.
- [ ] T4: Enable (design §1-§3). Before committing, run the locked `tests/test-enable.sh`,
  `tests/test-enable-templates.sh` and every `tests/test-install*.sh` unchanged. Files: `tools/kit-enable.sh`. Verify:
  `bash tests/test-enable-personal.sh && agent-verify fast`.
- [ ] T5: Tests for health (R8): in `gitdir`, a repo whose hook is the core's passes; one whose hook holds R6's line
  passes; one without it FAILs, naming the repo and printing the step; a workspace with one of each; `hookspath`
  output byte-identical to 0.5.0's.

  Files: `tests/test-kit-health-precommit.sh` (new). Verify: it fails until T6.
- [ ] T6: Health (design §4). Before committing, run every locked `tests/test-kit-info*.sh` and
  `tests/test-kit-hooks-health.sh` unchanged. Files: `bin/kit-info` (`health_precommit`, called from `cmd_health`).
  Verify: `bash tests/test-kit-health-precommit.sh && agent-verify fast`.
- [ ] T7: Tests for the notes file (R4, R11): with the default, onboard, spec and implementer render byte-identical
  (`render-0.4.0.sha256`, as S6 left it); with `CLAUDE.local.md`, each names it where it named AGENTS.md as the facts
  file, and onboard has no `@AGENTS.md` step; on both mocks. Needs brief 1's locked edit, made by the user.

  Files: `tests/test-pipeline-notes-file.sh` (new). Verify: it fails until T8.
- [ ] T8: The notes file in the templates (design §5), and the release notes' last lines. Before committing, run every
  locked `tests/test-pipeline*.sh` unchanged (with brief 1's lines). Files: `skills/onboard/SKILL.md`,
  `skills/spec/SKILL.md`, `agents/implementer.md`, `docs/specs/core-enable-personal/release-notes.md`. Verify:
  `bash tests/test-pipeline-notes-file.sh && agent-verify fast`.
