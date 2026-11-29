# release-0-5-0: cut 2's release

The last tasks of campaign core-0-4-0's stage S5, after core-status-people's. They release cut 2 (pieces d and e:
core-pipeline-places, core-status-people) as 0.5.0. Modelled on release-0-4-0, which is written first, and on S5's exit
criteria.

**Status:** approved by the user at S4's check-in, 2026-11-29 (written in a linked worktree on 2026-11-27). With one change from S3's journal: T3 builds
the tarball only after the stage's last review round.

**Open decisions:** none of its own. Its CHANGELOG wording for C-19 follows core-status-people D-1 A (on for every
kit). Folded in at S5's check-in from S3's run: `tools/make-release.sh` refuses to overwrite a tarball without
`--force`, so a tarball built before a review fix round goes stale (T3). The 0.5.0 entry also carries
core-pipeline-places T11 (D-10 A, round 2's fixes), from that spec's release-notes.md.

**Already decided:** campaign D-1 A (0.5.0 is cut 2), D-4 A and D-10 A (S5 is Saturday night).

## Context
After S4 and S5, main has pieces d and e, each with its CHANGELOG lines in `release-notes.md`, and the `(0.5.0)` rows in
MIGRATION.md's key tables. VERSION is 0.4.0. 0.4.0's release found that a test reading `docs/specs/` fails in the
vendored copy that release-check syncs (release-0-4-0 brief 3), so this release checks for that first.

## Requirements

### Release files
- R1. VERSION SHALL be `0.5.0`.
- R2. CHANGELOG.md's first `## ` heading SHALL be `## 0.5.0 (<date>)`, the release commit's UTC date, with no
  `## Unreleased` heading. The locked `tests/test-release-files.sh` passes unchanged.
- R3. THE 0.5.0 entry SHALL name every behaviour change of S4 and S5, built from
  `docs/specs/core-pipeline-places/release-notes.md` and `docs/specs/core-status-people/release-notes.md`, every
  bullet's behaviour kept. It SHALL name C-19's decide floor as a tightening that applies to every kit (or as its
  opt-out, under core-status-people brief 1 B). It closes with a "Tests:" bullet naming the new test files and any
  locked-test edit made with the user's approval in S4 or S5, each with its decision.
- R4. THE entry SHALL open with a short paragraph listing the interface:
  - the keys `AGENT_ISOLATION`, `SPECS_TRACKED`, `HANDOFF_TEMPLATE`, `USER_LABEL` and `CHECK_WORKSPACE_REPOS`;
  - the function `kit_isolation`;
  - the commands `kit-info isolation`, `kit-info specs-ignored` and `kit-status handoff`;
  - the `[ask: <who>]` header tag.
  Every new key and function defaults to 0.4.0's behaviour, apart from C-19's floor, and the paragraph links
  MIGRATION.md.
- R5. MIGRATION.md SHALL gain a `## 0.4.0 to 0.5.0` section after `## 0.3.2 to 0.4.0`, in release-0-4-0 R12's shape:
  - each key with its default, and the function, the commands and the tag;
  - the sync step;
  - what a kit does to use them: a `HANDOFF_TEMPLATE` file, `.git/info/exclude` for personal specs;
  - the behaviour changes in brief.
  Lists only, so the locked `tests/test-migration.sh` reads no new key rows.
- R6. [PROPERTY] Every `KA_KEYS` key and `KA_FUNCTIONS` name that 0.4.0's release commit lacks SHALL appear in R5's
  section.
- R7. Nothing kit-specific, and no person's name: `USER_LABEL`'s example is synthetic. `tests/test-clean.sh` passes.

### Release check and tarball
- R8. Before the release commit, every test file that reads `$CORE/docs/specs` SHALL skip without it. The task
  greps `tests/*.sh` for `docs/specs/`, and runs each file that matches on a copy of the core without `docs/specs/`. A
  locked file that fails there is a brief for the user's edit; it is not changed in the run.
- R9. `tools/release-check.sh` SHALL print `release-check: PASS 0.5.0` on the release commit, run in the background, and
  `tools/make-release.sh` SHALL build `dist/agent-kit-core-0.5.0.tar.gz` and its `.sha256` from it.
- R10. [PROPERTY] Nothing syncs the release into a kit, runs `tools/kit-install.sh` for real, tags, pushes or
  publishes (campaign Scope limits).

### Every task
- R11. As release-0-4-0 R18.
- R12. Locked files: none edited, unless R8 finds one, and that edit is the user's. Must pass unchanged:
  `tests/test-release-files.sh`, `tests/test-migration.sh`, `tests/test-kit-info.sh`, `tests/test-clean.sh`.

## What changes, and what must not
Changes: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`. Must not change: any code, any test, any mock, any kit.

## Out of scope
Syncing 0.5.0 into a kit, tagging, pushing and publishing, which are the user's. 0.6.0's release (release-0-6-0).

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved (before S5's prep) | 2026-11-28 |
| M2 | release-check PASS 0.5.0 and the tarball built (S5's morning report) | 2026-11-29 |

The dates are the campaign's own schedule (D-4 A, as re-planned by D-10 A), not new ones.
