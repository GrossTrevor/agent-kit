# core-pipeline-places: tasks

Order: the interface first, then C-6's guard probe, so a hook change, if one is needed, is known early. Then a test task
and its implementation for each item. The review, with C-6's extra round (the test guard's HEAD lock), is the stage's,
after T10.

- Test files are new, mode 100755, `shellcheck -x -S style` clean from the repo root, with no run of twelve digits
  (R25). Tests call the core by path and use `tests/lib.sh`'s `HOME` and both mocks.
- A test that reads `docs/specs/` skips without it (R24).
- `agent-verify fast` takes about 4-5 minutes (D-5 A): run the next test task while it runs.

- [ ] T1: Tests for the interface (R20-R22). They check:
  - `kit-info` lists the three keys with their defaults, and the mocks' values;
  - MIGRATION.md has a row or line for each, marked `(0.5.0)`;
  - `kit-info render` knows the four derived names, and an unknown one is still an error.

  Files: `tests/test-kit-info-pipeline-places.sh` (new). Verify: it fails until T2.
- [ ] T2: The interface (design §4): `KA_KEYS`, `KA_FUNCTIONS`, the derived names in `bin/kit-info`, ADAPTER.md,
  MIGRATION.md, the fixtures, the mocks' additions and `release-notes.md`. Before committing, run every locked
  `tests/test-kit-info*.sh`, `tests/test-migration.sh` and `tests/test-install-*.sh` unchanged. R20-R24. Files:
  - `lib/adapter.sh`, `bin/kit-info`, `ADAPTER.md`, `MIGRATION.md`;
  - `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv`;
  - `tests/mocks/web/kit/adapter.conf`, `tests/mocks/web/kit/handoff.txt`, `tests/mocks/workspace/kit/adapter.conf`,
    `tests/mocks/workspace/kit/adapter.sh` (additions);
  - `docs/specs/core-pipeline-places/release-notes.md`.

  Verify: `bash tests/test-kit-info-pipeline-places.sh && agent-verify fast`.
- [ ] T3: The probe (R7, design §1), as cases on both mocks, in the main checkout and in a worktree. Files:
  `tests/test-kit-guard-tests-inplace.sh` (new). Verify: it passes on the current hook. If it doesn't, T4 holds the
  hook fix, which only tightens, and gets the extra guard review round.
- [ ] T4: Render and isolation tests (R1-R6, R8). They check:
  - every agent and skill renders byte-identical to 0.4.0 at the defaults, on both mocks, from a reference rendered at
    the stage's base;
  - `none` and `caller` render with no `isolation:` line and no unknown key;
  - `kit-info isolation` with no function, with exit 0 `none`, exit 3, a crash and garbage output;
  - health with a bad value, and with `caller` and no function.

  Files: `tests/test-pipeline-isolation.sh` (new). Verify: it fails until T5.
- [ ] T5: C-6 (design §1). R1-R6, R8. Files: `agents/test-writer.md`, `agents/implementer.md`,
  `skills/ship/SKILL.md` (steps 4-6 and the cleanup step), `skills/hawthorne/SKILL.md`, and `bin/kit-info` (`isolation`,
  health, the `--help` range with AGENTS.md). Verify: `bash tests/test-pipeline-isolation.sh && bash
  tests/test-kit-guard-tests-inplace.sh && agent-verify fast`.
- [ ] T6: Personal-spec tests (R9-R14). They check:
  - the rendered text under both values, `yes` byte-identical;
  - `kit-info specs-ignored` on an ignored, an unignored and an outside `SPECS_DIR`;
  - `hawthorne init` on a workspace whose root isn't a repo, with the spec only on disk;
  - init stops with the exclude step when it's needed.

  Files: `tests/test-pipeline-specs-untracked.sh`, `tests/test-hawthorne-specs-untracked.sh` (new). Verify: both fail
  until T7.
- [ ] T7: C-7 (design §2). R9-R14. Files: every `agents/*.md` (the spec-path line), `skills/ship/SKILL.md` (steps 1,
  3 and 10), `skills/hawthorne/SKILL.md`, `lib/hawthorne/run.sh` (init), `lib/common.sh` (`kc_specs_ignored`) and
  `bin/kit-info` (`specs-ignored`, health). Verify: `bash tests/test-pipeline-specs-untracked.sh && bash
  tests/test-hawthorne-specs-untracked.sh && agent-verify fast`.
- [ ] T8: Hand-off tests (R15-R19). They check:
  - `kit-status handoff` steps, variables, a `note:`, a by-hand step, the workspace per-repo form, an empty key
    (exit 2) and a missing file;
  - `steps_lint --generated` passes on the output;
  - the morning report is byte-identical before and after the renderer moves;
  - the ship skill's text in both states.

  Files: `tests/test-status-handoff.sh`, `tests/test-pipeline-ship-handoff.sh` (new). Verify: both fail until T9.
- [ ] T9: C-8 (design §3). R15-R19. Files: `lib/steps.sh` (`steps_from_template`), `lib/hawthorne/report.sh` (calls
  it), `lib/status/handoff.sh` (new), `bin/kit-status` (the verb, and the `--help` range with AGENTS.md),
  `skills/ship/SKILL.md` (step 10 and "Hand-off steps"). Before committing, run every locked
  `tests/test-hawthorne-report*.sh` and `tests/test-steps*.sh` unchanged. Verify: `bash tests/test-status-handoff.sh
  && bash tests/test-pipeline-ship-handoff.sh && agent-verify fast`.
- [ ] T10: The release notes' last lines, and a final read of every rendered file against R2, R10 and R18 on both
  mocks. Files: `docs/specs/core-pipeline-places/release-notes.md`. Verify: `agent-verify full`.
- [ ] T11: Round 2's fixes (R27-R31, D-10 A), run first in stage S5. The test-writer commits
  `tests/test-pipeline-places-review-s4-r2.sh` (new) first, copying the cases rather than calling the repro scripts:
  `repro-specs-links.sh` D-G, `repro-gitignore-inside.sh` I1-I2, `repro-specs-edges.sh` P, the none and caller renders
  for R30 on both mocks, and `SPECS_TRACKED=yes` unchanged. It fails until the fix. Then the fix. Before committing,
  run every locked `tests/test-pipeline-*.sh`, `tests/test-hawthorne-specs-untracked.sh` and
  `tests/test-kit-info-pipeline-places.sh` unchanged. Files: `lib/common.sh` (`kc_specs_exclude`, `kc_specs_ignored`),
  `bin/kit-info` if needed, `skills/hawthorne/SKILL.md`, `skills/ship/SKILL.md`,
  `docs/specs/core-pipeline-places/release-notes.md`. Verify: `bash tests/test-pipeline-places-review-s4-r2.sh &&
  agent-verify fast`. Then one guard review round with the Codex second opinion.
