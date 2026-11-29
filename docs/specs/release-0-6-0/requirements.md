# release-0-6-0: cut 3's release

The last tasks of campaign core-0-4-0's stage S7, after core-enable-personal's. They release cut 3 (pieces f and g:
core-hawthorne-fold, core-enable-personal) as 0.6.0, the campaign's last release. Modelled on release-0-5-0 as
approved, and on S7's exit criteria.

**Status:** draft, written in a linked worktree on 2026-11-29 while S5 ran, for the user's approval before S7's prep.

**Open decisions:** none of its own. Its CHANGELOG wording follows core-hawthorne-fold brief 1 (the raw-rebase refusal
for every kit, or only with the fold on) and core-enable-personal brief 1 (the locked edit it names, if approved).
Anything S5's release teaches is folded in at S6's check-in.

**Already decided:** campaign D-1 A (0.6.0 is cut 3), D-4 A. From S3's journal, as release-0-5-0 took it: the tarball
is built only after the stage's last review round.

## Context
After S6 and S7, main has pieces f and g, each with its CHANGELOG lines in `release-notes.md`, and the `(0.6.0)` rows
in MIGRATION.md's key tables. VERSION is 0.5.0. The campaign's Definition of done ends here: `VERSION` on main 0.6.0,
and a `## 0.6.0` CHANGELOG entry and MIGRATION.md section.

## Requirements

### Release files
- R1. VERSION SHALL be `0.6.0`.
- R2. CHANGELOG.md's first `## ` heading SHALL be `## 0.6.0 (<date>)`, the release commit's UTC date, with no
  `## Unreleased` heading. The locked `tests/test-release-files.sh` passes unchanged.
- R3. THE 0.6.0 entry SHALL name every behaviour change of S6 and S7, built from
  `docs/specs/core-hawthorne-fold/release-notes.md` and `docs/specs/core-enable-personal/release-notes.md`, every
  bullet's behaviour kept. It SHALL name the raw-rebase refusal in runs as a tightening, for every kit (or only with
  `RUN_FOLD_FIXUPS=on`, under core-hawthorne-fold brief 1 B), and the fold as the one opt-in relaxation of a run rule.
  It closes with a "Tests:" bullet naming the new test files and any locked-test edit made with the user's approval in
  S6 or S7, each with its decision.
- R4. THE entry SHALL open with a short paragraph listing the interface:
  - the keys `RUN_FOLD_FIXUPS`, `ENABLE_CORE_FILES`, `ENABLE_PRECOMMIT` and `PROJECT_NOTES_FILE`;
  - the verb `hawthorne fold`.
  Every new key defaults to 0.5.0's behaviour, apart from brief 1 A's refusal, and the paragraph links MIGRATION.md.
- R5. MIGRATION.md SHALL gain a `## 0.5.0 to 0.6.0` section after `## 0.4.0 to 0.5.0`, in the same shape:
  - each key with its default, and the verb;
  - the sync step;
  - what a kit does to use them: `RUN_FOLD_FIXUPS=on` with in-place tasks; the three enable keys for team-owned repos,
    and the one line to add to an existing pre-commit hook;
  - the behaviour changes in brief.
  Lists only, so the locked `tests/test-migration.sh` reads no new key rows.
- R6. [PROPERTY] Every `KA_KEYS` key and `KA_FUNCTIONS` name that 0.5.0's release commit lacks SHALL appear in R5's
  section.
- R7. Nothing kit-specific, and no person's name. `tests/test-clean.sh` passes.

### Release check and tarball
- R8. Before the release commit, every test file that reads `$CORE/docs/specs` SHALL skip without it, checked as in
  release-0-5-0 R8. A locked file that fails there is a brief for the user's edit; it is not changed in the run.
- R9. Only after the stage's last review round and its fixes, `tools/release-check.sh` SHALL print
  `release-check: PASS 0.6.0` on the release commit, run in the background, and `tools/make-release.sh` SHALL build
  `dist/agent-kit-core-0.6.0.tar.gz` and its `.sha256` from it. A fix that lands after the tarball is named in the
  journal and the evidence: the user rebuilds it.
- R10. [PROPERTY] Nothing syncs the release into a kit, runs `tools/kit-install.sh` for real, tags, pushes or
  publishes (campaign Scope limits).

### Every task
- R11. As release-0-4-0 R18.
- R12. Locked files: none edited, unless R8 finds one, and that edit is the user's. Must pass unchanged:
  `tests/test-release-files.sh`, `tests/test-migration.sh`, `tests/test-kit-info.sh`, `tests/test-clean.sh`.

## What changes, and what must not
Changes: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`. Must not change: any code, any test, any mock, any kit.

## Out of scope
Syncing 0.6.0 into a kit, tagging, pushing and publishing, which are the user's. Closing the campaign (`moab close`),
which is the user's, after S7 merges.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved (before S7's prep) | 2026-11-29 |
| M2 | release-check PASS 0.6.0 and the tarball built (S7's morning report) | 2026-11-30 |

The dates are the campaign's own schedule (D-4 A, as re-planned), not new ones.
