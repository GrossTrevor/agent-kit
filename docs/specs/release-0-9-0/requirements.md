# release-0-9-0: cut 0.9.0

Roadmap row REL-0.9.0 (`docs/specs/roadmap-1-0/tasks.md`, backlog B-28): VERSION 0.9.0, CHANGELOG, MIGRATION,
release-check, tarball. Stage S9 of campaign core-0-9-0, the campaign's last. It releases the eight specs the campaign
shipped: core-0-9-0-overlay (S1, S1b), core-0-9-0-approve (S2), core-0-9-0-locked (S3), core-0-9-0-report (S4),
core-0-9-0-metrics (S5), core-0-9-0-notify (S6), core-0-9-0-gate (S7) and core-0-9-0-fixes (S8). Modelled on
release-0-8-0, the last minor release.

**Status:** draft, for the user's approval at the 2026-12-24 check-in.

**Open decisions:** none.

**Already decided:**
- The 2026-12-24 check-in: S8 is merged into main before S9 is prepared, and S9 starts from main (not stacked).
- campaign core-0-9-0 D-1 A, D-2 B, D-3 A: what v0.9.0 holds; D-4 B: nine stages, 12 days, target 2026-12-29.
- campaign S9 exit 4: the backlog's `done` sets are made at the check-in after S9, as a run can't write the backlog
  (B-58's allow rule ships in 0.9.0, but a night runs the installed 0.8.3).
- core-0-9-0-fixes D-1 A: B-124 stays open, at v0.10.0; the release names it as not in 0.9.0.
- repo D-8 A, roadmap R2: a minor release adds keys and commands, each key defaulting to the release before's behaviour,
  except a default a spec names as changing (B-137's `SECOND_OPINION_ASK_CMD`, the campaign's Scope limits).
- The campaign's Scope limits: no `## Unreleased` heading; each spec's CHANGELOG lines are in its own
  `release-notes.md`, and S9 writes them in. The stage that added a key added its MIGRATION.md row the same night.
- From release-0-8-0: the tarball is built once, after the release's last review round; a ticked row's note goes just
  before its ` (B-<n>)` (release-0-8-0 D-2 A).

## Context
**The problem.** After S8 merges, main has every v0.9.0 change the campaign planned, each spec's CHANGELOG lines in its
own `release-notes.md`, the four new key rows and the `GUARD_HOOK` changed-kind row in MIGRATION.md's "New adapter
keys", and a `## 0.8.3 to 0.9.0` section that S1 to S3 and S8 started and that ends "Stage S9 completes this section."
But VERSION is 0.8.3, CHANGELOG has no 0.9.0 entry, and no tarball exists, so no kit gets any of it. The twelve v0.9.0
roadmap rows are open, and the 32 backlog entries at v0.9.0 are `open`.

**Who it's for:** every kit's maintainer (the user), who syncs the tarball into each kit and reinstalls, and reads
CHANGELOG and MIGRATION to learn what is new, what now behaves differently, and what to do per kit.

**The inputs**, on main after S8 merges:
- `docs/specs/core-0-9-0-{overlay,approve,locked,report,metrics,notify,gate,fixes}/release-notes.md`. Each has
  "CHANGELOG lines", "MIGRATION text", "Test files" and "Known limits". Some have more: overlay, approve and locked
  "New keys"; report "R32 and R33" and "Backlog for the check-in to file"; metrics "What a user sees" and "R19"; notify
  "Behaviour changes (R23)" and "R22"; gate "R14 to R16"; fixes "R24 to R26" and "Settled during the night". Each
  spec's MIGRATION text says what is already in MIGRATION.md and what S9 adds.
- `KA_KEYS` against 0.8.3's release commit (`f9e8a73`): four new keys (`NOTIFY_ACTIONS`, `OVERLAY_ASK_RULES`,
  `OVERLAY_RULE_REFUSE`, `OVERLAY_STAR_PREFIXES`), `GUARD_HOOK`'s changed kind, `SECOND_OPINION_ASK_CMD`'s changed
  default, and one new function, `kit_review_units` (checked 2026-12-24 on main; S8 adds no key). MIGRATION.md already
  has their rows.

## Requirements

### Release files
- R1. VERSION SHALL be `0.9.0`.
- R2. CHANGELOG.md's first `## ` heading SHALL be `## 0.9.0 (<date>)`, the release commit's UTC date, with no
  `## Unreleased` heading. The locked `tests/test-release-files.sh` passes unchanged.
- R3. THE 0.9.0 entry SHALL open with a short paragraph listing the interface, and linking
  [MIGRATION.md](MIGRATION.md)'s `## 0.8.3 to 0.9.0`:
  - the four new keys, each defaulting to 0.8.3's behaviour, and `GUARD_HOOK`'s changed kind;
  - the one changed default (`SECOND_OPINION_ASK_CMD`, B-137), and that a kit setting its own value keeps it;
  - the new adapter.sh function `kit_review_units`;
  - the new commands, verbs and flags the eight release-notes files name;
  - that an overlay written by 0.8.3 must be prepared and approved again.
- R4. THE entry SHALL then carry each spec's "CHANGELOG lines", one block per spec under a bold lead-in naming it and
  no `###` heading, in campaign order (overlay, approve, locked, report, metrics, notify, gate, fixes), with every
  bullet's behaviour kept. Then a "Tests:" bullet naming the new test files of all eight specs and every locked or
  pinned edit the user made (each spec's notes name them, with their decisions); every other 0.8.3 test file passes
  unchanged. Then `**Known limits** (accepted for 0.9.0)`, the eight specs' Known limits, ending with B-124 (not in
  0.9.0). Wording may be shortened. No behaviour is dropped, and no change reads narrower than its release-notes.md
  says.
- R5. [PROPERTY] Every bold span (`**…**`) in the eight release-notes files' "CHANGELOG lines" and "Known limits"
  sections SHALL appear verbatim in the 0.9.0 entry (T3 counts them on the release branch).
- R6. MIGRATION.md's `## 0.8.3 to 0.9.0` SHALL be completed in the shape of `## 0.7.0 to 0.8.0`, keeping every line
  already there and removing only its last line, "Stage S9 completes this section.":
  - the sync step, with the 0.9.0 tarball, and the reinstall step, first in the section;
  - each new key with its default, and what a kit that set it does, and the changed default (already there for
    `SECOND_OPINION_ASK_CMD`);
  - each spec's MIGRATION text not yet in the section (what each release-notes.md lists for S9 to add), written for any
    kit in that situation, never naming a kit (R9);
  - the overlay re-approval, checked against `hw_approval_hash` (`lib/hawthorne/overlay.sh`) and
    `git diff f9e8a73 -- lib/hawthorne/overlay.sh templates/` at T3, not assumed (the section already says an overlay
    written by 0.8.3 is refused; T3 checks that it is the whole story);
  - the behaviour changes in brief, ending with a pointer to 0.9.0's Known limits.
  Lists and step blocks only, so the locked `tests/test-migration.sh` reads no new key rows.
- R7. [PROPERTY] Every `KA_KEYS` entry at the release commit that `f9e8a73` lacks, and every key whose default or kind
  differs from `f9e8a73`'s, SHALL be named in R6's section. Every `KA_FUNCTIONS` entry `f9e8a73` lacks SHALL be named
  there too, and none SHALL be removed. IF either check finds a key or function the eight specs' notes don't name THEN
  T3 stops and writes a brief: that isn't this spec's to fix.
- R8. README.md and AGENTS.md SHALL change only where a line describes something 0.9.0 changed and its spec left as it
  was. None is expected.
- R9. Nothing kit-specific, and no person's name. `tests/test-clean.sh` passes. No run of twelve digits.

### The roadmap and the backlog
- R10. THE twelve v0.9.0 rows SHALL be ticked in `docs/specs/roadmap-1-0/tasks.md`, each keeping its text and its
  `(B-<n>)` and naming where it landed (`: core 0.9.0, <spec>`): C-31, C-33, C-44 (core-0-9-0-overlay), C-32, C-39
  (core-0-9-0-approve), C-34 (core-0-9-0-report), IA-7, IB-10 (core-0-9-0-metrics), K-11, FB-5, IA-14
  (core-0-9-0-notify), REL-0.9.0 (release-0-9-0). `tests/test-backlog-seed.sh` passes unchanged.
- R11. B-15 to B-24, B-27, B-28, B-50, B-51, B-57, B-58, B-67, B-71, B-73, B-74, B-136 to B-139, B-145, B-146, B-159,
  B-161 to B-163, B-180 and B-229 SHALL each be `done`, naming where it landed (`core 0.9.0, <spec>`), through
  `kit-status backlog set` only, by the lead on main at the check-in after S9 (campaign S9 exit 4). IF an entry's
  spec says it closed only part of it THEN that entry stays open with a note, instead.

### Review, release check and tarball
- R12. Before the release commit, every test file that reads `$CORE/docs/specs` SHALL skip without it, checked as in
  release-0-8-0 R13. IF a locked file fails there THEN it becomes a brief for the user's edit; it is not changed here.
- R13. The release files and the roadmap ticks SHALL get a review with the Codex second opinion before release-check.
  The reviewer's brief SHALL say that a refused command ends that line of work, with no retry in another form, and
  point it at the committed tests to exercise any guard (S8 journal). A confirmed finding is fixed with the files' own
  correction, or, when it isn't the release's to fix, listed for the backlog (the night can't file it; the check-in
  does).
- R14. Only after R13's review and its fixes, `tools/release-check.sh` SHALL print `release-check: PASS 0.9.0` on the
  release branch's head, run in the background, and `tools/make-release.sh` SHALL build
  `dist/agent-kit-core-0.9.0.tar.gz` and its `.sha256` from it. IF a commit lands after the tarball THEN the journal
  and the evidence name it and the user rebuilds (`--force` is the user's).
- R15. [PROPERTY] Nothing syncs the release into a kit, runs `tools/kit-install.sh` for real, tags, pushes, opens a PR
  or publishes.

### Every task
- R16. No test file is added or edited. Locked files pass unchanged: `tests/test-release-files.sh`,
  `tests/test-migration.sh`, `tests/test-kit-info.sh`, `tests/test-clean.sh` and `tests/test-backlog-seed.sh`.
  `agent-verify full` PASSes on the release branch's head.

## What changes, and what must not
Changes: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, `docs/specs/roadmap-1-0/tasks.md` (ticks only),
`docs/specs/backlog.md` (through `kit-status backlog set` only, at the check-in after S9); README.md and AGENTS.md only
under R8. Must not change: any code, any test, any mock, any fixture, any `agents/*.md` or `skills/*/SKILL.md` source,
any kit, and the eight specs' directories (their release notes are the input).

## Out of scope
- Syncing 0.9.0 into a kit, reinstalling, tagging, pushing, opening the PR and the GitHub release: the user's.
- Closing the campaign (`moab close core-0-9-0`): the user's, after S9 merges.
- Filing the eight specs' Known limits in the backlog: each earlier check-in filed its stage's (S8's are B-252 to
  B-271).
- B-124, every v0.9.1 and later row, and every backlog entry not named in R11 (the guard holes B-112, B-115, B-119,
  B-120 and B-121 among them, at v0.9.1).

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, S8 merged, S9 prepped (the 2026-12-24 check-in) | 2026-12-24 |
| M2 | release-check PASS 0.9.0 and the tarball built (S9's morning report) | 2026-12-25 |

The dates are the campaign's own forecast (`moab checkin core-0-9-0`, 2026-12-24), inside its 2026-12-29 target, not new ones.
