# Campaign: v0.9.0, runs: Hawthorne tier 2, metrics and estimates, notifications, in nine nights

<!-- Written with the user by /moab plan, then approved by them: moab approve core-0-9-0. Moab reads the headings and
     the bullet labels below, so keep them; everything else is prose for people. -->
<!-- Planned 2026-12-17 to core-0-9-0 D-1 A (IB-8 and IB-2 move to v0.10.0), D-2 B (B-136 to B-139 and the Stop gate
     follow-ups in; the guard holes to 0.9.1), D-3 A (which other v0.9.0 entries stay) and D-4 B (nine stages, 12 days,
     target 2026-12-29), the user's answers. -->

## Goal
Every v0.9.0 row of `docs/specs/roadmap-1-0/plan.md` ships as release 0.9.0, with the backlog entries core-0-9-0 D-2 B
and D-3 A put in: the run overlay's guards (`core-0-9-0-overlay`), the approved overlay copy and per-session
checkpoints (`core-0-9-0-approve`), locked test edits a plan pins (`core-0-9-0-locked`), the morning report's run
notes and review units (`core-0-9-0-report`), the metrics report and run estimate (`core-0-9-0-metrics`),
action-notify, `Stack:` bullets and spec approval as the user's (`core-0-9-0-notify`), the Stop gate follow-ups
(`core-0-9-0-gate`), the small fixes (`core-0-9-0-fixes`), and the release (`release-0-9-0`).

One stage a night from Friday 2026-12-18 (S1) to Saturday 2026-12-26 (S9), so 0.9.0 lands Sunday 2026-12-27 at the
earliest. Re-planned 2026-12-18 (campaign D-5 A): S1 ran a night early, on 2026-12-17, and S1b takes 2026-12-18, so S9
still falls on 2026-12-26 at the earliest. The target is 2026-12-29, the twelfth day, ten days after the roadmap's 2026-12-19 (core-0-9-0 D-4 B).

## Definition of done
- `tests/run.sh` passes on main with every stage merged, and shellcheck ran (no "NOT RUN" line).
- `tests/test-clean.sh` passes: nothing kit-specific or personal in the tracked files.
- `kit-status <slug> --line` shows every task done for core-0-9-0-overlay, core-0-9-0-approve, core-0-9-0-locked, core-0-9-0-report, core-0-9-0-metrics, core-0-9-0-notify, core-0-9-0-gate, core-0-9-0-fixes and release-0-9-0, and `kit-status --check` reports no mismatch for any of them.
- Every new adapter key has a default, a row in `lib/adapter.sh`, ADAPTER.md and MIGRATION.md's "New adapter keys", a `tests/test-kit-info-*` case and a value in at least one mock kit; every new `AGENT_*` or `SKILL_*` key has its "Renamed commands" row (roadmap R2).
- With every new key at its default, both mock kits behave as on 0.8.3: every locked test passes unchanged, apart from locked edits the user made at a check-in and named in the stage's spec.
- Every row and entry marked "+1 review" (C-31, C-32, C-33, C-44, B-71, B-58, B-136, the Stop gate entries, B-139, and any other guard, hook or installer change a spec names) had a review of its fix round before its stage merged.
- `VERSION` on main is 0.9.0, CHANGELOG.md's first heading is `## 0.9.0 (<date>)` and names every behaviour change, and MIGRATION.md has a 0.8.3 to 0.9.0 section, including what an existing approved overlay needs (C-32, B-71).
- `tools/release-check.sh` passed on the release commit, and `tools/make-release.sh` built the 0.9.0 tarball once, after the last review round.
- The roadmap's v0.9.0 rows (C-31, C-32, C-33, C-34, C-39, C-44, IA-7, IB-10, K-11, FB-5, IA-14, REL-0.9.0) are ticked in `docs/specs/roadmap-1-0/tasks.md`, each naming where it landed, and their entries B-15 to B-24, B-27 and B-28 are `done` in the backlog, as are B-50, B-51, B-57, B-58, B-67, B-71, B-73, B-74, B-136 to B-139, B-145, B-146, B-159 and B-161 to B-163.

## Scope limits
- Write only in this repo. Read `~/kits/core-0.4.0-plan.md`, `~/kits/INBOX.md` and `~/kits/INBOX-2.md`; never write there.
- Never sync a release into a kit, never run `tools/kit-install.sh` for real, and never tag, push or publish. `tools/release-check.sh` and `agent-verify fast` (about 15 to 20 minutes) run in the background.
- Every new key's default keeps 0.8.3's behaviour, except a default a spec names as changing in this minor release (B-137's second-opinion ask default), with its MIGRATION.md line. Guards stay fail-closed and kits only add to what's forbidden (AGENTS.md). A guard, hook, overlay or installer change happens only in a task its spec marks "+1 review".
- Test-suite files under `tests/` stay locked: new cases go in new test files, and mocks take additions only. A locked-test, fixture or render-sum edit is the user's, made at the check-in before the stage that needs it, as the stage's spec names it.
- No night task edits an `agents/*.md` or `skills/*/SKILL.md` source (pinned in `tests/fixtures/render-0.4.0.sha256`): a spec that changes one (FB-5's spec skill, B-50's planner, any other a spec names) quotes the text, and the user applies it with its sums at the check-in before the stage.
- IA-7's transcript and token readers run on synthetic fixtures only; no real transcript, or text from one, is committed. IA-14 never sends a real notification from a test or a night: every sender is stubbed.
- No `## Unreleased` heading in CHANGELOG.md. Each spec keeps its lines in its own `release-notes.md`, and S9 (the release) writes them in. The stage that adds an adapter key adds its MIGRATION.md "New adapter keys" row the same night.
- Out of scope unless a check-in re-plans it: IB-8 and IB-2 (v0.10.0, D-1 A); the guard holes B-112, B-119, B-120, B-121 and B-115 (v0.9.1, D-2 B); B-55, B-56, B-76 and B-105 (v0.10.0, D-3 A); every v0.10.0 and later roadmap row.

## Budget
<!-- core-0-9-0 D-4 B, the user's: 12 days (nine nights, two spare after the earliest finish), 10 hours a night, no dollar caps. -->
- Days: 12
- Hours a night: 10

## Options
<!-- core-0-9-0 D-4 B: a check-in every morning. -->
- UNATTENDED_NIGHTS: 1

## Stages
<!-- One night each, one spec each. No spec exists yet: each is written with /spec and approved by the user during the
     day before its night (S1's on 2026-12-18); a campaign never approves its own specs, and a stage without an
     approved, planned spec doesn't start. -->

### S1: The run overlay's guards (C-31, C-33, C-44, B-71, B-58)
- Covers: core-0-9-0-overlay
- Depends on: none
- Exit criteria:
  - every core-0-9-0-overlay task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - the overlay lint refuses an overlay without `onFailure: block` on the run guard (B-71), and the narrowing of C-31 and the ask-rule listing of C-33 each have cases on both sides in a new test file
  - B-58's allow rule lets a run's lead run `kit-status backlog add` and nothing wider, with refusal cases for its neighbours
  - with the new keys unset, every locked test passes unchanged, apart from locked edits the user made at the check-in
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-9-0-overlay has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog, and every guard task's fix round has its own review before the merge

### S1b: The rest of the run overlay's guards (C-31, C-33, B-71)
<!-- Re-planned at the 2026-12-18 check-in (campaign D-5 A, by the user): S1 ran on the night of 2026-12-17 and parked
     T2 on a locked-test conflict (core-0-9-0-overlay D-6). The user landed D-6 A's edit and T2 on S1's branch at the
     check-in. S1b stacks on S1's unmerged branch (moab prep --stack), runs T3 to T5 and the spec's review, and takes
     over S1's exit criteria. -->
- Covers: core-0-9-0-overlay: T3 T4 T5
- Depends on: S1
- Exit criteria:
  - every core-0-9-0-overlay task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - the overlay lint refuses an overlay without `onFailure: block` on the run guard (B-71), and the narrowing of C-31 and the ask-rule listing of C-33 each have cases on both sides in a new test file
  - B-58's allow rule lets a run's lead run `kit-status backlog add` and nothing wider, with refusal cases for its neighbours
  - with the new keys unset, every locked test passes unchanged, apart from locked edits the user made at the check-in
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-9-0-overlay has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog, and every guard task's fix round has its own review before the merge

### S2: The approved overlay copy and per-session checkpoints (C-32, C-39)
- Covers: core-0-9-0-approve
- Depends on: S1, S1b
- Exit criteria:
  - every core-0-9-0-approve task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `hawthorne start` and `resume` refuse when the approved overlay copy and the live overlay differ, and the run file records whether `hawthorne approve` ran inside Claude Code, which doesn't refuse it (roadmap-1-0 D-9 A)
  - `hawthorne start --per-session N` checkpoints as core-0-9-0-approve defines N, tested on both mock kits
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-9-0-approve has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog, and C-32's fix round has its own review before the merge

### S3: Locked test edits a plan pins (B-136, B-50)
<!-- Re-planned at the 2026-12-19 check-in (core-0-9-0-locked D-1 B, by the user): B-51 moves to S8, where it builds on
     the pinned table S3 merges, so S3's night holds B-136, a test-guard change with its extra review, and B-50. -->
- Covers: core-0-9-0-locked
- Depends on: S2
- Exit criteria:
  - every core-0-9-0-locked task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `hawthorne start` no longer accepts the blanket allow-test-edits flag; a plan's pinned table is shown at prep, covered by the approval hash, and unlocks only its files for that run, with refusal cases for an unpinned file and for a table edited after approval
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-9-0-locked has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog, and the test guard's fix round has its own review before the merge

### S4: The morning report: run notes, wip branches, review units, the lead's structured output (C-34, B-138, B-74)
<!-- Re-planned at the 2026-12-19 check-in, by the user: S2 left report.sh's run-file arithmetic (B-180) to S4, the
     last known way around C-32's approved copy, so S4 has an exit criterion for it. -->
- Covers: core-0-9-0-report
- Depends on: S2
- Exit criteria:
  - every core-0-9-0-report task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - with B-138's adapter function undefined, the morning report is byte-identical to 0.8.3's on both mock kits; defined, a step repeats once per planned review unit, once per spec in a workspace
  - `lib/hawthorne/report.sh` puts no run-file value into bash arithmetic without `hw_int` (B-180), with cases for a command substitution and for epoch-sized values
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-9-0-report has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog

### S5: The metrics report and run estimate (IA-7, IB-10)
- Covers: core-0-9-0-metrics
- Depends on: none
- Exit criteria:
  - every core-0-9-0-metrics task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `kit-metrics report` and the run estimate read only synthetic fixture transcripts in tests, and the estimate labels its basis and says when there is too little history
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-9-0-metrics has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog

### S6: Action-notify, `Stack:` bullets and spec approval as the user's (IA-14, K-11, FB-5)
- Covers: core-0-9-0-notify
- Depends on: S4
- Exit criteria:
  - every core-0-9-0-notify task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - with the notify keys unset nothing is sent, and every sender in the tests is a stub
  - `moab prep` passes a stage's `- Stack:` bullets as `--from` (repo D-1 A), and the `approved` phase is reserved for the user like the other human phases (FB-5)
  - no night commit changes an `agents/*.md` or `skills/*/SKILL.md` source or its render sums: the user applied FB-5's text at the check-in
  - core-0-9-0-notify has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog

### S7: The Stop gate follow-ups (B-159, B-161, B-162, B-163, B-145, B-146)
- Covers: core-0-9-0-gate
- Depends on: none
- Exit criteria:
  - every core-0-9-0-gate task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - a new test file reproduces each entry's case and shows it closed: no fingerprint for an empty or failed repo list (B-159) or a killed filter (B-163), the change list and fingerprint agree on a newline-matching pattern (B-161), and a repo name like `a|;d;#` stays in the fingerprint (B-162)
  - for ordinary names the fingerprint is byte-identical to 0.8.3's on both mock kits, so no existing stamp moves
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-9-0-gate has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog, and the gate's fix round has its own review before the merge

### S8: The small fixes (B-137, B-124, B-139, B-57, B-67, B-73, B-51, B-229)
<!-- B-51 joined at the 2026-12-19 check-in (core-0-9-0-locked D-1 B): it bounds a pinned row of S3's table to
     recomputed sum lines, so S8 now depends on S3. -->
<!-- B-124 left S8 at the 2026-12-23 check-in (core-0-9-0-fixes D-1 A): a redirect in the default takes codex out of
     a kit's sandbox exclusion, so its stdin fix waits for a later minor. Exit criterion 2 now covers B-137 only. -->
<!-- B-229 joined at the 2026-12-21 check-in, by the user: S4's open review r3 finding in lib/steps.sh, so S8 now
     also depends on S4. -->
- Covers: core-0-9-0-fixes
- Depends on: S3, S4
- Exit criteria:
  - every core-0-9-0-fixes task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - the default `SECOND_OPINION_ASK_CMD` runs at a workspace root that isn't a git repo and still matches a kit's `codex exec *` sandbox exclusion, with its MIGRATION.md line (B-137; B-124 back to the backlog, core-0-9-0-fixes D-1 A)
  - a second install after a local edit inside INSTALL_HOME keeps the edited copy and a diff under the pending directory and lists it (B-139)
  - a pinned row bounded to recomputed sum lines lets the run change only those lines, for the sources the row names, with refusal cases for another line and another source (B-51)
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-9-0-fixes has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog, and the installer's fix round has its own review before the merge

### S9: Release 0.9.0
- Covers: release-0-9-0: T1 T2 T3 T4
- Depends on: S1, S1b, S2, S3, S4, S5, S6, S7, S8
- Exit criteria:
  - every release-0-9-0 night task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `VERSION` is 0.9.0, CHANGELOG.md's first heading is `## 0.9.0 (<date>)` with every spec's release notes, and MIGRATION.md's 0.8.3 to 0.9.0 section lists every new key with its default and every changed default
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.9.0 tarball
  - every v0.9.0 roadmap row is ticked with where it landed (the backlog's `done` sets are made at the check-in after S9, as a run can't write the backlog until B-58 ships)

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| A "+1 review" stage spills past its night: five of nine stages change a guard, hook, overlay or the installer, and 0.8.0's needed rounds by day | high | medium | Each fix round's brief forbids changes beyond its findings (AGENTS.md); rounds by day while the next night runs; two spare days, and the check-in splits what's left into its own stage |
| A locked or pinned edit parks a night | high | high | Each spec names its locked edits after a recount against every test file on HEAD; the user makes them at the check-in before the stage; FB-5's and B-50's pinned text is applied attended, with its sums |
| The specs aren't written and approved the day before their night | medium | medium | Write each during the day before its night; a stage without an approved, planned spec doesn't start, and the campaign moves a night |
| Holiday mornings (2026-12-24, 2026-12-25) without a check-in | medium | medium | A missed check-in means no stage that night; the two spare days cover two missed mornings, and a third is a re-plan |
| C-32 and B-71 change what an approved overlay must hold, so existing overlays need approving again | high | low | MIGRATION.md says so; the nights run the installed 0.8.3 tooling, not the stage branch's, so a stage can't break its own run |
| B-136 (L) is too big for one night with S3's other two entries | medium | medium | S3's spec splits B-50 out to a later stage if its plan runs past about 5 hours; the check-in decides |
| IA-7 reads Claude transcripts, which hold real conversation text | medium | high | Synthetic fixtures only (Scope limits); the reviewer checks the stage's diff for transcript text |
| A timing test flakes, or two `agent-verify` runs share a checkout | medium | low | Machine-sensitive files run alone; one agent-verify per checkout at a time (CLAUDE.local.md) |
| Sandbox quirks: bwrap BROKEN, semgrep times out offline, codex exec may fail to start | high | low | Tests stub bwrap and semgrep; a Codex run that can't start is reported NOT RUN, never skipped silently |

## Rollback
Every stage is additive, and every new key defaults to 0.8.3's behaviour apart from the second-opinion default
MIGRATION.md names. To undo, revert the stage merges on main newest first (S8 back to S1) with
`git revert -m 1 <merge>`, and delete the 0.9.0 tarball from `dist/`. A kit that synced 0.9.0 goes back by syncing the
0.8.3 tarball its `core.lock` named before; its runs' overlays then need `hawthorne overlay` and approving again. No
data to restore.

## Delegation
### May decide
- Where new code sits inside the core, and splitting a script into smaller files, as long as each spec's keys, verbs and functions stay as written.
- Names of private functions and helpers, test file layout and fixtures, and message wording.
- How a review finding that only tightens is fixed.
### Must park
- Any adapter key, function, verb, command or skill name that isn't in a spec.
- Any guard, hook, overlay or installer change beyond its spec's "+1 review" tasks, and anything that loosens what a run may never do.
- An edit to a locked test, a fixture, a render sum, a pinned source or an existing mock line; new dependencies; anything outside this repo; and pulling in a row or entry outside this campaign's scope.

## Decisions up front
- core-0-9-0 D-1 (decided, A): IB-8 and IB-2 move to v0.10.0; K-11, FB-5 and IB-10 stay; REL-0.9.0's deps lose IB-2.
- core-0-9-0 D-2 (decided, B): B-136 to B-139 and the Stop gate follow-ups join, with B-50, B-51, B-124, B-145 and B-146; the guard holes go to 0.9.1 with B-115.
- core-0-9-0 D-3 (decided, A): B-57, B-58, B-67, B-71, B-73 and B-74 stay; B-55, B-56, B-76 and B-105 move to v0.10.0.
- core-0-9-0 D-4 (decided, B): nine stages from 2026-12-18, 12 days, 10 hours a night, no dollar caps, a check-in every morning; target 2026-12-29.
- roadmap-1-0 D-9 (decided, A): C-32 keeps the overlay copy and re-checks and records where `hawthorne approve` ran, with no refusal inside Claude Code.
- Repo D-1 (decided, A): `moab prep` passes `--from` between specs in a stage (K-11).
