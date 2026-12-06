# release-0-6-2: cut 0.6.2

Roadmap row REL-0.6.2 (`docs/specs/roadmap-1-0/plan.md`): VERSION 0.6.2, CHANGELOG, MIGRATION, release-check, tarball.
It releases core-0-6-2, the patch release's fixes, which core-0-6-2 R34 and its plan leave to this spec ("Cutting the
release is release-0-6-2's"). Modelled on release-0-6-0 as approved, and on 0.6.1's release commit (`a653147`).

**Status:** draft, 2026-12-06, for the user's approval.

**Open decisions** (briefs filed by the hand-off's action script; answer with `/decide release-0-6-2`):
- **D-1:** which branch the release commit lands on, and when it can start. Blocks T1, T2, T3.
- **D-2:** target dates for M1 and M2, or none. Blocks the Milestones table.

The spec is written to each recommendation (D-1 A, D-2 A).

**Already decided:**
- core-0-6-2 D-15 A: 0.6.2 ships with review round 7's two stale test comments as a known limit; 0.6.3 corrects them
  in new files.
- core-0-6-2 D-14 A: the guard spellings found after round 5 are named as known limits for 0.6.3, not chased.
- repo D-8 A: no adapter key, function or command in 0.6.2 (roadmap R2: a patch release only fixes or tightens).
- release-0-6-0's rule, from S3's journal: the tarball is built once, after the last review round.

## Context
**The problem.** core-0-6-2 is done on `ship/core-0-6-2` (16/16 tasks, review rounds closed by D-14 A and D-15 A), but
nothing releases it: VERSION is 0.6.1, and kits get the hardened guards only from a tarball. The work kit is waiting
on the notifier fixes (repo D-5, D-7). Roadmap's critical path runs REL-0.6.2 → IA-7, so 0.7.0 waits on this too.

**Who it's for:** every kit's maintainer (the user), who syncs the tarball into each kit and reinstalls, and reads
CHANGELOG and MIGRATION to learn what now refuses what 0.6.1 allowed.

**The inputs.** `docs/specs/core-0-6-2/release-notes.md` holds the CHANGELOG lines, the new test files, the user's
locked edits, the user's steps and the known limits. As of `b62a6ed`, `lib/adapter.sh` has the same 99 `KA_KEYS` and
11 `KA_FUNCTIONS` as 0.6.1's release commit, and `lib/hawthorne/overlay.sh` and `templates/` are unchanged since it.

## Requirements

### Release files
- R1. VERSION SHALL be `0.6.2`.
- R2. CHANGELOG.md's first `## ` heading SHALL be `## 0.6.2 (<date>)`, the release commit's UTC date, with no
  `## Unreleased` heading. The locked `tests/test-release-files.sh` passes unchanged.
- R3. THE 0.6.2 entry SHALL open with a short paragraph, as 0.6.1's does: a patch release that fixes and tightens
  0.6.1 (core-0-6-2); no adapter key, adapter.sh function, command or verb; each kit reinstalls so its guards get
  `onFailure`; and a link to [MIGRATION.md](MIGRATION.md)'s `## 0.6.1 to 0.6.2`. It SHALL name, as things that now
  refuse or change what 0.6.1 accepted: `git -C "$dir"` refused in a run, an `EXTRA_FAST_CMD` naming a guard key's
  `NAME=` exiting 2, the four slot keys reading the adapter only, and a notifier that exits 0 on failure counting as
  sent.
- R4. THE entry SHALL carry release-notes.md's "CHANGELOG lines" (Behaviour changes, then Other fixes) with every
  bullet's behaviour kept, then the "Tests:" bullets (the new test files, and the user's locked edits U1, U2 and U3
  with their decisions, as 0.6.1's names its), then `**Known limits** (accepted for 0.6.2)` from release-notes.md's
  Known limits, D-15 A's stale comments included. Wording may be shortened. No behaviour is dropped, and no refusal
  reads narrower than release-notes.md says.
- R5. [PROPERTY] Every bold span (`**…**`) in release-notes.md's "CHANGELOG lines" and "Known limits" sections SHALL
  appear verbatim in the 0.6.2 entry. They mark what refuses what 0.6.1 allowed, or what a kit must act on.
- R6. MIGRATION.md SHALL gain `## 0.6.1 to 0.6.2` after `## 0.6.0 to 0.6.1`, in that section's shape:
  - the sync step, with the 0.6.2 tarball;
  - "A patch release: no new adapter key, no new adapter.sh function and no new command";
  - what a kit does after syncing: reinstall (`tools/kit-install.sh`) so `shell-guard` and `test-guard` get
    `"onFailure": "block"` (Claude Code v2.1.295 or later; `kit-info health` WARNs until then); move any
    `VERIFY_GRAPHS`, `FORMATTERS`, `SCAN_RULE_PACKS` or `CLIENT_EXPOSED_PREFIXES` set in repo config, local config or
    the environment into the adapter; rewrite an `EXTRA_FAST_CMD` that names a guard key's `NAME=`; make the notifier
    exit non-zero when nothing was delivered; give a user verify mode's script a distinctive file name;
  - whether a Hawthorne run prepared and approved under 0.6.1 must be approved again, as checked against
    `hw_approval_hash` (`lib/hawthorne/overlay.sh`) at T2, not assumed;
  - the behaviour changes in brief, ending with the pointer to 0.6.2's Known limits.
  Lists only, so the locked `tests/test-migration.sh` reads no new key rows.
- R7. [PROPERTY] `KA_KEYS` and `KA_FUNCTIONS` at the release commit SHALL equal those at 0.6.1's release commit
  (`a653147`). IF they differ THEN T2 SHALL stop and write a brief: the patch-release rule (roadmap R2, repo D-8 A)
  is broken, and that isn't this spec's to fix.
- R8. README.md and AGENTS.md SHALL change only where a line describes something 0.6.2 changed and core-0-6-2 left
  as it was. None is expected: README.md names no version, and core-0-6-2 T26 updated the docs.
- R9. Nothing kit-specific, and no person's name. `tests/test-clean.sh` passes. No run of twelve digits.

### Release check and tarball
- R10. Before the release commit, every test file that reads `$CORE/docs/specs` SHALL skip without it, checked as in
  release-0-5-0 R8 (90 files match `docs/specs/` as of `b62a6ed`). IF a locked file fails there THEN it becomes a
  brief for the user's edit; it is not changed here.
- R11. Only after the release's own review and its fixes, `tools/release-check.sh` SHALL print
  `release-check: PASS 0.6.2` on the release commit, run in the background, and `tools/make-release.sh` SHALL build
  `dist/agent-kit-core-0.6.2.tar.gz` and its `.sha256` from it, on the branch D-1 names. IF a commit lands after the
  tarball THEN the hand-off names it and the user rebuilds (`--force` is the user's).
- R12. [PROPERTY] Nothing syncs the release into a kit, runs `tools/kit-install.sh` for real, tags, pushes, opens a
  PR or publishes.

### Every task
- R13. No test file is added or edited. Locked files pass unchanged: `tests/test-release-files.sh`,
  `tests/test-migration.sh`, `tests/test-kit-info.sh`, `tests/test-clean.sh`. `agent-verify full` PASSes on the
  release commit.

## What changes, and what must not
Changes: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`; README.md and AGENTS.md only under R8. Must not change: any code,
any test, any mock, any fixture, any kit, and `docs/specs/core-0-6-2/` (its release notes are the input, not edited).

## Out of scope
- Syncing 0.6.2 into a kit, reinstalling, tagging, pushing and opening the PR: the user's.
- core-0-6-2's own user step 1 (removing the run-guard lesson from CLAUDE.local.md): the user's, listed in the
  hand-off as a reminder.
- Correcting the two stale test comments (D-15 A) and the guard spellings named for 0.6.3 (D-14 A): 0.6.3's.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, D-1 and D-2 answered | none |
| M2 | release-check PASS 0.6.2 and the tarball built, the release branch ready for the user's PR | none |

No dates were given; D-2 asks. Under D-1 A, M2 can't start before the user merges core-0-6-2's PR.
