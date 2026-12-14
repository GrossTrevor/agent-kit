# release-0-8-0: cut 0.8.0

Roadmap row REL-0.8.0 (`docs/specs/roadmap-1-0/tasks.md`, backlog B-14): VERSION 0.8.0, CHANGELOG, MIGRATION,
release-check, tarball. Stage S7 of campaign core-0-8-0, the campaign's last. It releases the six specs the campaign
shipped: core-0-8-0-verify (S1), core-0-8-0-install (S2), core-0-8-0-ratchet (S3), core-0-8-0-review (S4),
core-0-8-0-lean (S5) and core-0-8-0-guard (S6). Modelled on release-0-7-0, the last minor release.

**Status:** approved by the user, 2026-12-14.

**Open decisions:** none. D-1 A (2026-12-14): the backlog's `done` sets (R12) are made by the lead at the check-in
after S7, because a run can't write the backlog. D-2 A (2026-12-14): a ticked row's note goes just before its
` (B-<n>)` (design "The roadmap").

**Already decided:**
- campaign core-0-8-0 D-8 A: the guard stage is S6, the release S7, and B-78's locked seed-test edit is made at S7's
  check-in. D-9 A: S6 merges after its review r3; S7 runs the night after (finish 2026-12-15).
- roadmap-1-0 D-4 A (B-68 and B-54 join v0.8.0; B-51 to v0.9.0, B-52 to v0.10.0) and D-6 A (the release ticks the
  rows and sets the entries `done`); campaign D-6 A and D-8 A add B-90 and B-96.
- campaign D-4 A: B-51 and B-52 stay at v0.8.0 until B-78's locked edit, then move as roadmap D-4 A says.
- repo D-8 A, roadmap R2: a minor release adds keys and commands, each key defaulting to the release before's behaviour.
- The campaign's Scope limits: no `## Unreleased` heading; each spec's CHANGELOG lines are in its own
  `release-notes.md`, and S7 writes them in.
- From release-0-6-0 and release-0-7-0: the tarball is built once, after the release's last review round.

## Context
**The problem.** After S6 merges, main has every v0.8.0 change the campaign planned, each spec's CHANGELOG lines in its
own `release-notes.md`, and the `(0.8.0)` rows in MIGRATION.md's key tables. But VERSION is 0.7.0, CHANGELOG has no
0.8.0 entry, and no tarball exists, so no kit gets any of it. The backlog still shows B-1 to B-14, B-54, B-68, B-90
and B-96 as `specced` or `open`, and B-51 and B-52 at v0.8.0 because the locked seed test pins them (B-78).

**Who it's for:** every kit's maintainer (the user), who syncs the tarball into each kit and reinstalls, and reads
CHANGELOG and MIGRATION to learn what is new, what now behaves differently, and what to do per kit.

**The inputs**, on main after S6 merges:
- `docs/specs/core-0-8-0-{verify,install,ratchet,review,lean,guard}/release-notes.md`. Each has "CHANGELOG lines",
  "Test files" and "Known limits"; verify and install have "The user's locked edits"; verify, ratchet, review, lean and
  guard have "MIGRATION text", install a "MIGRATION note"; verify has "The user's steps" (none).
- `KA_KEYS` against 0.7.0's release commit (`0082910`): six new keys (`INSTALL_EXTRA_RULES`,
  `SCAN_EXCLUDES_UNTRACKED`, `SECOND_OPINION_NAME`, `SECOND_OPINION_CMD`, `SECOND_OPINION_ASK_CMD`, `TASK_SIZE_NOTE`),
  no changed default, `KA_FUNCTIONS` unchanged. MIGRATION.md already has the six "New adapter keys" rows (checked
  2026-12-14 on main; S6 adds no key).

## Requirements

### Release files
- R1. VERSION SHALL be `0.8.0`.
- R2. CHANGELOG.md's first `## ` heading SHALL be `## 0.8.0 (<date>)`, the release commit's UTC date, with no
  `## Unreleased` heading. The locked `tests/test-release-files.sh` passes unchanged.
- R3. THE 0.8.0 entry SHALL open with a short paragraph listing the interface, and linking
  [MIGRATION.md](MIGRATION.md)'s `## 0.7.0 to 0.8.0`:
  - the six keys, each defaulting to 0.7.0's behaviour (the `SECOND_OPINION_*` defaults are the Codex commands 0.7.0
    ran);
  - the new commands, verbs and flags the six release-notes files name;
  - that no adapter.sh function was added.
- R4. THE entry SHALL then carry each spec's "CHANGELOG lines", one block per spec under a bold lead-in naming it and
  no `###` heading, in campaign order (verify, install, ratchet, review, lean, guard), with every bullet's behaviour
  kept. Then a "Tests:" bullet naming the new test files of all six specs and every locked or pinned edit the user made
  (each spec's notes name them, with their decisions, and this spec's T1, B-78); every other 0.7.0 test file passes
  unchanged. Then `**Known limits** (accepted for 0.8.0)`, the six specs' Known limits. Wording may be shortened. No
  behaviour is dropped, and no change reads narrower than its release-notes.md says.
- R5. [PROPERTY] Every bold span (`**…**`) in the six release-notes files' "CHANGELOG lines" and "Known limits"
  sections SHALL appear verbatim in the 0.8.0 entry (T3 counts them on the release branch).
- R6. MIGRATION.md SHALL gain `## 0.7.0 to 0.8.0` after `## 0.6.2 to 0.7.0`, in that section's shape:
  - the sync step, with the 0.8.0 tarball, and the reinstall step;
  - each new key with its default, and what a kit that set it does (from each spec's MIGRATION text or note);
  - each spec's MIGRATION text, written for any kit in that situation, never naming a kit (R9);
  - whether a Hawthorne run prepared and approved under 0.7.0 must be approved again, checked against
    `hw_approval_hash` (`lib/hawthorne/overlay.sh`) and `git diff 0082910 -- lib/hawthorne/overlay.sh templates/` at T3,
    not assumed;
  - the behaviour changes in brief, the guard's new false refusals among them (core-0-8-0-guard R9), ending with a
    pointer to 0.8.0's Known limits.
  Lists and step blocks only, so the locked `tests/test-migration.sh` reads no new key rows.
- R7. [PROPERTY] Every `KA_KEYS` entry at the release commit that `0082910` lacks, and every key whose default differs
  from `0082910`'s, SHALL be named in R6's section. `KA_FUNCTIONS` SHALL equal `0082910`'s. IF either check fails THEN
  T3 stops and writes a brief: a key or function landed outside its spec's MIGRATION rows, and that isn't this spec's
  to fix.
- R8. README.md and AGENTS.md SHALL change only where a line describes something 0.8.0 changed and its spec left as it
  was. None is expected.
- R9. Nothing kit-specific, and no person's name. `tests/test-clean.sh` passes. No run of twelve digits.

### The roadmap and the backlog
- R10. THE fourteen v0.8.0 rows SHALL be ticked in `docs/specs/roadmap-1-0/tasks.md`, each keeping its text and its
  `(B-<n>)` and naming where it landed (`: core 0.8.0, <spec>`): C-21, C-23, C-24, C-40, C-41 (core-0-8-0-verify),
  C-27, IA-6.1, IA-11.1 (core-0-8-0-review), IA-8, C-43 (core-0-8-0-lean), IA-5.1 (core-0-8-0-ratchet), C-28, C-42
  (core-0-8-0-install), REL-0.8.0 (release-0-8-0). `tests/test-backlog-seed.sh` passes (as edited by T1).
- R11. WHEN B-78's locked edit (T1) is on main THEN B-51's target SHALL be v0.9.0 and B-52's v0.10.0 (roadmap-1-0
  D-4 A), and B-78 SHALL be `done`, through `kit-status backlog set` only.
- R12. B-1 to B-14, B-54, B-68, B-90 and B-96 SHALL each be `done`, naming where it landed (`core 0.8.0, <spec>`),
  through `kit-status backlog set` only, by the lead on main at the check-in after S7 (D-1 A).

### Review, release check and tarball
- R13. Before the release commit, every test file that reads `$CORE/docs/specs` SHALL skip without it, checked as in
  release-0-7-0 R12. IF a locked file fails there THEN it becomes a brief for the user's edit; it is not changed here.
- R14. The release files and the roadmap ticks SHALL get a review with the Codex second opinion before release-check.
  A confirmed finding is fixed with the files' own correction, or, when it isn't the release's to fix, listed for the
  backlog (the night can't file it; the check-in does).
- R15. Only after R14's review and its fixes, `tools/release-check.sh` SHALL print `release-check: PASS 0.8.0` on the
  release branch's head, run in the background, and `tools/make-release.sh` SHALL build
  `dist/agent-kit-core-0.8.0.tar.gz` and its `.sha256` from it. IF a commit lands after the tarball THEN the journal and
  the evidence name it and the user rebuilds (`--force` is the user's).
- R16. [PROPERTY] Nothing syncs the release into a kit, runs `tools/kit-install.sh` for real, tags, pushes, opens a PR
  or publishes.

### Every task
- R17. No test file is added, and none is edited apart from T1, the user's. Locked files pass unchanged:
  `tests/test-release-files.sh`, `tests/test-migration.sh`, `tests/test-kit-info.sh`, `tests/test-clean.sh`, and
  `tests/test-backlog-seed.sh` as T1 leaves it. `agent-verify full` PASSes on the release branch's head.

## What changes, and what must not
Changes: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, `docs/specs/roadmap-1-0/tasks.md` (ticks only),
`tests/test-backlog-seed.sh` (T1, the user's), `docs/specs/backlog.md` (through `kit-status backlog set` only); README.md
and AGENTS.md only under R8. Must not change: any code, any other test, any mock, any fixture, any kit, and the six
specs' directories (their release notes are the input).

## Out of scope
- Syncing 0.8.0 into a kit, reinstalling, tagging, pushing and opening the PR: the user's.
- Closing the campaign (`moab close core-0-8-0`): the user's, after S7 merges.
- Every v0.9.0 and later row, and every backlog entry not named in R11 and R12 (B-112 and B-113 among them).

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, B-78's edit made, S7 prepped (the 2026-12-14 check-in) | 2026-12-14 |
| M2 | release-check PASS 0.8.0 and the tarball built (S7's morning report) | 2026-12-15 |

The dates are the campaign's own schedule (D-9 A), not new ones.
