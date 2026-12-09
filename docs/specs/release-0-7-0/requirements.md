# release-0-7-0: cut 0.7.0

Roadmap row REL-0.7.0 (`docs/specs/roadmap-1-0/tasks.md`): VERSION 0.7.0, CHANGELOG, MIGRATION, release-check,
tarball. Stage S4 of campaign core-0-7-0, the campaign's last. It releases the four specs the campaign shipped:
core-0-7-0-status (S1, S1b, S1c), core-0-7-0-tidy (S2, S2c), core-0-7-0-overstreet (S2b) and core-0-7-0-backlog (S3).
Modelled on release-0-6-2 (a patch release) and release-0-6-0 (the last minor one), as approved.

**Status:** draft, 2026-12-09, written at the campaign's check-in for the user's approval before S4's prep.

**Open decisions:** none.

**Already decided:**
- campaign core-0-7-0 D-1 A: four stages, S4 the release; FB-6 and IA-3 by hand, not in 0.7.0. D-2 A: one stage a
  night, from main after the user merges the stage before. D-14 A: this spec is written, planned and prepped on
  2026-12-09, and S4 runs that night.
- core-0-7-0-backlog D-7 A: R2-1 and R2-2 were fixed on S3's branch before it merged (B-64, B-65 done), so S4 carries
  no fix from S3.
- core-0-7-0-backlog D-5 B: /triage is backlog entry B-52, target v0.8.0; the roadmap's IB-12 row is ticked naming it.
- repo D-8 A, roadmap R2: a minor release adds keys and commands, each key defaulting to the release before's
  behaviour.
- The campaign's Scope limits: no `## Unreleased` heading; each spec's CHANGELOG lines are in its own
  `release-notes.md`, and S4 writes them in.
- From release-0-6-0 and release-0-6-2: the tarball is built once, after the release's last review round.

## Context
**The problem.** After S3 merges, main has every v0.7.0 change the campaign planned, each spec's CHANGELOG lines in
its own `release-notes.md`, and the `(0.7.0)` rows in MIGRATION.md's key tables. But VERSION is 0.6.2, CHANGELOG has
no 0.7.0 entry, and no tarball exists, so no kit gets any of it. Claude Code's built-in `/ship` (which pushes)
shadows the kits' `/ship` until 0.7.0's `overstreet` default reaches them.

**Who it's for:** every kit's maintainer (the user), who syncs the tarball into each kit and reinstalls, and reads
CHANGELOG and MIGRATION to learn what is new, what now behaves differently, and what to do per kit.

**The inputs**, on main after S3 merges:
- `docs/specs/core-0-7-0-status/release-notes.md` (131 lines), `core-0-7-0-tidy/` (128), `core-0-7-0-overstreet/`
  (101) and `core-0-7-0-backlog/` (99, as fixed under D-7 A). Each has "CHANGELOG lines", "Test files", the user's
  locked edits (status, tidy and overstreet; backlog has none), "The user's steps" and "Known limits"; overstreet and
  backlog have "MIGRATION text".
- `KA_KEYS` against 0.6.2's release commit (`b104cd2`): three new keys (`FORECAST_WORKDAYS`, `REPO_CONFIG_EDIT`,
  `REPO_DECISIONS_FILE`), `SKILL_SHIP`'s default changed from `ship` to `overstreet`, and `HANDOFF_TEMPLATE`'s
  description reworded. `KA_FUNCTIONS` unchanged. MIGRATION.md already has the three keys' "New adapter keys" rows,
  `SKILL_SHIP`'s "(changed in 0.7.0)" row and its "Renamed commands" row (checked 2026-12-09).
- `lib/hawthorne/overlay.sh` and `templates/` are unchanged since `b104cd2` (checked 2026-12-09).

## Requirements

### Release files
- R1. VERSION SHALL be `0.7.0`.
- R2. CHANGELOG.md's first `## ` heading SHALL be `## 0.7.0 (<date>)`, the release commit's UTC date, with no
  `## Unreleased` heading. The locked `tests/test-release-files.sh` passes unchanged.
- R3. THE 0.7.0 entry SHALL open with a short paragraph listing the interface, and linking
  [MIGRATION.md](MIGRATION.md)'s `## 0.6.2 to 0.7.0`:
  - the keys `FORECAST_WORKDAYS`, `REPO_CONFIG_EDIT` and `REPO_DECISIONS_FILE`, each defaulting to 0.6.2's behaviour;
  - `SKILL_SHIP`'s new default, `overstreet`, the release's one changed default, and why (Claude Code's `/ship`);
  - the new commands and flags the four release-notes files name: `kit-status --all`, `kit-status backlog`
    (`add`, `set`, `list`, `show`, `export`), `kit-info tidy`, `kit-info bug-report` and `kit-info notify-test`;
  - that no adapter.sh function was added.
- R4. THE entry SHALL then carry each spec's "CHANGELOG lines", one block per spec under a bold lead-in naming it
  and no `###` heading (no entry has one) (status, tidy, overstreet, backlog, in campaign order), with every bullet's behaviour kept. Then a
  "Tests:" bullet naming the new test files of all four specs and every locked edit the user made (status: the render
  sums under D-5 A and campaign D-7 A, and the bug-report corpus line under D-7 A; tidy: D-5 A and D-6 A; overstreet:
  `tests/fixtures/kit-info-defaults.tsv` under its T1), each with its decision; every other 0.6.2 test file passes
  unchanged. Then `**Known limits** (accepted for 0.7.0)`, the four specs' Known limits. Wording may be shortened. No
  behaviour is dropped, and no change reads narrower than its release-notes.md says.
- R5. [PROPERTY] Every bold span (`**…**`) in the four release-notes files' "CHANGELOG lines" and "Known limits"
  sections SHALL appear verbatim in the 0.7.0 entry (33 spans as of 2026-12-09: status 18, tidy 6, overstreet 3,
  backlog 6; T2 recounts on the release branch).
- R6. MIGRATION.md SHALL gain `## 0.6.2 to 0.7.0` after `## 0.6.1 to 0.6.2`, in that section's shape:
  - the sync step, with the 0.7.0 tarball, and the reinstall step;
  - each new key with its default, and `SKILL_SHIP`'s new default with what a kit that overrides it does (from
    overstreet's MIGRATION text);
  - the backlog's MIGRATION text (no key; the file appears with the first add);
  - each spec's "The user's steps", per kit, as lists, written for any kit in that situation (a kit that overrides
    `SKILL_SHIP`, a kit with its own project-level `ship` skill, a kit whose decision log chose generic skill names):
    overstreet's notes name particular kits, and MIGRATION.md never does (R9);
  - whether a Hawthorne run prepared and approved under 0.6.2 must be approved again, checked against
    `hw_approval_hash` (`lib/hawthorne/overlay.sh`) at T2, not assumed;
  - the behaviour changes in brief, ending with a pointer to 0.7.0's Known limits.
  Lists and step blocks only, so the locked `tests/test-migration.sh` reads no new key rows.
- R7. [PROPERTY] Every `KA_KEYS` entry at the release commit that 0.6.2's release commit (`b104cd2`) lacks, and every
  key whose default differs from `b104cd2`'s, SHALL be named in R6's section. `KA_FUNCTIONS` SHALL equal `b104cd2`'s.
  IF either check fails THEN T2 stops and writes a brief: a key or function landed outside its spec's MIGRATION rows,
  and that isn't this spec's to fix.
- R8. README.md and AGENTS.md SHALL change only where a line describes something 0.7.0 changed and its spec left as it
  was. None is expected: each spec updated its own docs, and README.md names no version.
- R9. Nothing kit-specific, and no person's name. `tests/test-clean.sh` passes. No run of twelve digits.

### The roadmap
- R10. THE v0.7.0 rows this campaign covers SHALL be ticked in `docs/specs/roadmap-1-0/tasks.md`, each naming where it
  landed, in the shape of the ticked rows above (`core 0.7.0, <spec>`): IB-7 (core-0-7-0-overstreet), IB-5
  (core-0-7-0-tidy), IB-12 and IB-12.1 (core-0-7-0-backlog; IB-12 also names B-52, /triage, D-5 B), C-26, C-35 to
  C-38, C-45 to C-47, RD-4, RD-6 and RD-7.2 (core-0-7-0-status), and REL-0.7.0 (release-0-7-0).
- R11. FB-6 and IA-3 SHALL stay open and unchanged (campaign D-1 A: by hand). No open row before `## v0.8.0` names a
  B-id, and `tests/test-backlog-seed.sh` passes unchanged.

### Review, release check and tarball
- R12. Before the release commit, every test file that reads `$CORE/docs/specs` SHALL skip without it, checked as in
  release-0-6-2 R10. IF a locked file fails there THEN it becomes a brief for the user's edit; it is not changed here.
- R13. The release files and the roadmap ticks SHALL get a review with the Codex second opinion before release-check.
  A confirmed finding is fixed with the files' own correction, or, when it isn't the release's to fix, filed with
  `kit-status backlog add` (CORE-RULES, review follow-ups are backlog entries), not as a brief.
- R14. Only after R13's review and its fixes, `tools/release-check.sh` SHALL print `release-check: PASS 0.7.0` on the
  release branch's head, run in the background, and `tools/make-release.sh` SHALL build
  `dist/agent-kit-core-0.7.0.tar.gz` and its `.sha256` from it. IF a commit lands after the tarball THEN the journal
  and the evidence name it and the user rebuilds (`--force` is the user's).
- R15. [PROPERTY] Nothing syncs the release into a kit, runs `tools/kit-install.sh` for real, tags, pushes, opens a
  PR or publishes.

### Every task
- R16. No test file is added or edited. Locked files pass unchanged: `tests/test-release-files.sh`,
  `tests/test-migration.sh`, `tests/test-kit-info.sh`, `tests/test-clean.sh`, `tests/test-backlog-seed.sh`.
  `agent-verify full` PASSes on the release branch's head.

## What changes, and what must not
Changes: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, `docs/specs/roadmap-1-0/tasks.md` (ticks only); README.md and
AGENTS.md only under R8; `docs/specs/backlog.md` only through `kit-status backlog add` under R13. Must not change: any
code, any test, any mock, any fixture, any kit, and the four specs' directories (their release notes are the input).

## Out of scope
- Syncing 0.7.0 into a kit, reinstalling, tagging, pushing and opening the PR: the user's. So are the kits' own steps
  overstreet's notes list (an override to delete, a decision to supersede, a project skill to rename); S4's hand-off
  names them as reminders.
- FB-6 and IA-3 (campaign D-1 A, by hand).
- Closing the campaign (`moab close core-0-7-0`): the user's, after S4 merges.
- Every v0.8.0 and later row, and every backlog entry.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, S4 prepped (the 2026-12-09 check-in) | 2026-12-09 |
| M2 | release-check PASS 0.7.0 and the tarball built (S4's morning report) | 2026-12-10 |

The dates are the campaign's own schedule (D-14 A), not new ones.
