# Campaign: v0.7.0, start work safely and track what's left, in four nights

<!-- Written with the user by /moab plan, then approved by them: moab approve core-0-7-0. Moab reads the headings and
     the bullet labels below, so keep them; everything else is prose for people. -->
<!-- Planned 2026-12-06 to campaign D-1 A (four stages; FB-6 and IA-3 by hand), D-2 A (nights only), D-3 A (7 days,
     8 h a night, no dollar caps) and D-4 A (a check-in every morning), the user's answers. -->

## Goal
Every v0.7.0 row of `docs/specs/roadmap-1-0/plan.md` that can run unattended in this repo ships as release 0.7.0:
kit-status's tier 2 and 3 rows and RD-4, RD-6 and RD-7.2 (`core-0-7-0-status`, repo D-9 A), `/overstreet` as the
default ship skill (IB-7), tidy and background hygiene (IB-5), and the backlog (IB-12, IB-12.1). FB-6 and IA-3 are done
by hand at a check-in (campaign D-1 A): FB-6 reads two project repos outside this one, and IA-3 is setup on the user's
machine.

Nights only (D-2 A): S1 Sunday 2026-12-06, S2 Monday, S3 Tuesday, S4 Wednesday, so 0.7.0 lands Thursday 2026-12-10 at
the earliest, a day after the roadmap's 2026-12-09 estimate. core-0-7-0-status' own milestone (M1, 2026-12-09) is S1.
Re-planned 2026-12-07 (D-6 A): S1b on Monday, S2 to S4 Tuesday to Thursday, so 0.7.0 lands Friday 2026-12-11 at the
earliest. S1b ran the morning of 2026-12-07 and parked T6 (D-7 A): S1c takes Monday night, the dates hold.
Re-planned 2026-12-07 evening (D-8 B): S1c ran during Monday, and S2's specs weren't written, so S2 is tidy alone on
Tuesday, the IB-7 rename is S2b on Wednesday, S3 Thursday and S4 Friday: 0.7.0 lands Saturday 2026-12-12 at the
earliest, the budget's last day, with no spare night.

## Definition of done
- `tests/run.sh` passes on main with every stage merged, and shellcheck ran (no "NOT RUN" line).
- `tests/test-clean.sh` passes: nothing kit-specific or personal in the tracked files.
- `kit-status <slug> --line` shows every task done for core-0-7-0-status, core-0-7-0-overstreet, core-0-7-0-tidy, core-0-7-0-backlog and release-0-7-0, and `kit-status --check` reports no mismatch for any of them.
- Every new adapter key has a default, a row in `lib/adapter.sh`, ADAPTER.md and MIGRATION.md's "New adapter keys", and a value in at least one mock kit; `SKILL_SHIP`'s new default has its "Renamed commands" row (roadmap R2).
- With every new key at its default, both mock kits behave as on 0.6.2: every locked test passes unchanged, apart from locked edits the user made at a check-in and named in the stage's spec.
- `VERSION` on main is 0.7.0, CHANGELOG.md's first heading is `## 0.7.0 (<date>)` and names every behaviour change, and MIGRATION.md has a 0.6.2 to 0.7.0 section.
- `tools/release-check.sh` passed on the release commit, and `tools/make-release.sh` built the 0.7.0 tarball.
- The roadmap's v0.7.0 rows this campaign covers are ticked in `docs/specs/roadmap-1-0/tasks.md`, each naming where it landed (roadmap R7).

## Scope limits
- Write only in this repo. Read `~/kits/core-0.4.0-plan.md`, `~/kits/INBOX.md` and `~/kits/INBOX-2.md`; never write there.
- Never sync a release into a kit, never run `tools/kit-install.sh` for real, and never tag, push or publish. `tools/release-check.sh` runs in the background.
- Every new key's default keeps 0.6.2's behaviour; the one exception is IB-7's `SKILL_SHIP` default, with its MIGRATION row. Guards stay fail-closed and kits only add to what's forbidden (AGENTS.md). No row here changes a guard, a hook or the installer; a spec that finds it must, says so and gets the "+1 review".
- Test-suite files under `tests/` stay locked (`PROTECTED_TESTS`): new cases go in new test files, and mocks take additions only. A locked-test edit is the user's, made at the check-in before the stage that needs it.
- No `## Unreleased` heading in CHANGELOG.md (`tests/test-release-files.sh`, R54). Each spec keeps its CHANGELOG lines in its own `release-notes.md`, written by its stage's lead, and S4 writes them in.
- The stage that adds an adapter key adds its MIGRATION.md "New adapter keys" row the same night (`tests/test-migration.sh`, R52).
- Out of scope unless a check-in re-plans it: FB-6 and IA-3 (by hand), every v0.8.0 and later roadmap row, and every IB-12 follow-up the backlog turns up.

## Budget
<!-- D-3 A: 7 days and no dollar caps. Re-planned 2026-12-06 at S1's prep to D-5 B, by the user: 10 hours a night
     (was 8), so S1 runs whole; the planner estimated it at 9 to 10 h. -->
- Days: 7
- Hours a night: 10

## Options
- UNATTENDED_NIGHTS: 1

## Stages
<!-- One night each, from main after the user merges the stage before (D-2 A). S2's and S3's specs, and S4's release
     spec, are written with /spec and approved by the user at the check-in before their night (or the day before);
     a campaign never approves its own specs. IB-12 shares kit-status files with S1 (roadmap plan.md, 0.7.0), so S3
     waits for S1's merge. -->

### S1: kit-status tier 2 and 3, and three kit-info additions
- Covers: core-0-7-0-status
- Depends on: none
- Exit criteria:
  - every core-0-7-0-status task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `REPO_CONFIG_EDIT`, `REPO_DECISIONS_FILE` and `FORECAST_WORKDAYS` each have a default, ADAPTER.md and MIGRATION.md rows, and a web-mock value, and `kit-info health` FAILs an invalid value
  - the property tests R21, R31 and R32 pass with their stated case counts
  - with the new keys unset and no new columns, every locked test passes unchanged (R33)
  - `kit-info bug-report` never runs `--cmd`, and `kit-info notify-test` sends the pinned heartbeat line
  - core-0-7-0-status has `release-notes.md` naming every behaviour change and each new key
  - core-0-7-0-status has a review with the Codex second opinion; every confirmed finding is fixed with a test, or filed as a brief

### S1b: the rest of kit-status tier 2 and 3, and the kit-info additions
<!-- Re-planned at the 2026-12-07 check-in (campaign D-6 A, by the user): S1 halted after T2 parked on a denied commit,
     with T4-T24 unstarted. S1b stacks on S1's unmerged branch (moab prep --stack) after the user lands T2 there, and
     takes over S1's exit criteria. -->
- Covers: core-0-7-0-status
- Depends on: S1
- Exit criteria:
  - every core-0-7-0-status task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `REPO_CONFIG_EDIT`, `REPO_DECISIONS_FILE` and `FORECAST_WORKDAYS` each have a default, ADAPTER.md and MIGRATION.md rows, and a web-mock value, and `kit-info health` FAILs an invalid value
  - the property tests R21, R31 and R32 pass with their stated case counts
  - with the new keys unset and no new columns, every locked test passes unchanged (R33)
  - `kit-info bug-report` never runs `--cmd`, and `kit-info notify-test` sends the pinned heartbeat line
  - core-0-7-0-status has `release-notes.md` naming every behaviour change and each new key
  - core-0-7-0-status has a review with the Codex second opinion; every confirmed finding is fixed with a test, or filed as a brief

### S1c: kit-status tier 2 and 3, the tasks that need no locked edit
<!-- Re-planned at the 2026-12-07 morning check-in (campaign D-7 A, by the user): S1b parked T6 on the locked
     render-0.4.0.sha256 sums (core-0-7-0-status D-5), the third run in a row to stop on a locked-file edit. T6 lands
     at the check-in with D-5 A's sums, and S1b is merged into main. S1c runs only T8-T22, which own no pinned source
     and no locked test. T23 (three pinned skills), T24 and the spec's review (against 9c2686f, so it covers S1 to S1c)
     are done attended at the 2026-12-08 check-in, before S2's night; S1b's exit criteria 6 and 7 are checked there. -->
- Covers: core-0-7-0-status: T8 T10 T12 T14 T16 T18 T20 T22
- Depends on: S1, S1b
- Exit criteria:
  - T8, T10, T12, T14, T16, T18, T20 and T22 are done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - the property tests R21, R31 and R32 pass with their stated case counts
  - with the new keys unset and no new columns, every locked test passes unchanged (R33)
  - `kit-info bug-report` never runs `--cmd`, and `kit-info notify-test` sends the pinned heartbeat line
  - no commit on the stage branch changes `tests/fixtures/render-0.4.0.sha256`, an `agents/*.md` or `skills/*/SKILL.md` source, or a locked test

<!-- Re-planned at the 2026-12-07 evening check-in (campaign D-8 B, by the user): neither S2 spec was written by
     Monday, and IB-7's rename touches about 23 locked test files plus skills/ship's render sums. S2 runs tidy alone
     (Tuesday night); the rename gets its own stage, S2b (Wednesday night), after an attended pass over its locked
     edits. S3 and S4 each move a night: 0.7.0 on 2026-12-12 at the earliest, the budget's last day. -->
### S2: tidy (IB-5)
- Covers: core-0-7-0-tidy
- Depends on: S1, S1b, S1c
- Exit criteria:
  - every core-0-7-0-tidy task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `kit-info tidy` lists stale worktrees, branches and sessions and changes nothing, on both mock kits
  - no commit on the stage branch changes `tests/fixtures/render-0.4.0.sha256` or a locked test, unless the user made it at the check-in
  - core-0-7-0-tidy has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test, or filed as a brief

### S2c: the rest of tidy (IB-5)
<!-- Re-planned at the 2026-12-07 late check-in (campaign D-9 A, by the user): S2 ran on Monday night and parked T2 on
     a contradiction in its locked test (core-0-7-0-tidy D-5). The user landed D-5 A's edit and T2 on S2's branch at
     the check-in. S2c stacks on S2's unmerged branch (moab prep --stack) and runs the rest of core-0-7-0-tidy (T4, T6,
     T8, T11) and its review on Tuesday night, the night D-8 gave S2, so S2b, S3 and S4 keep their nights. It takes
     over S2's exit criteria. -->
- Covers: core-0-7-0-tidy
- Depends on: S1, S1b, S1c, S2
- Exit criteria:
  - every core-0-7-0-tidy task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `kit-info tidy` lists stale worktrees, branches and sessions and changes nothing, on both mock kits
  - no commit on the stage branch changes `tests/fixtures/render-0.4.0.sha256` or a locked test, unless the user made it at the check-in
  - core-0-7-0-tidy has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test, or filed as a brief

### S2b: /overstreet by default (IB-7)
- Covers: core-0-7-0-overstreet
- Depends on: S1, S1b, S1c, S2, S2c
- Exit criteria:
  - every core-0-7-0-overstreet task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `SKILL_SHIP` defaults to `overstreet`, MIGRATION.md's "Renamed commands" row and "New adapter keys" row say so, and the `ship/` prefix and `--ship` still work
  - every locked-test and render-sum edit the rename needs was made by the user at the check-in before the night, and the spec names each one
  - core-0-7-0-overstreet has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test, or filed as a brief

### S3: The backlog (IB-12, IB-12.1)
<!-- D-7 A adds two entries the backlog must hold: (1) the planner and `kit-status --check` flag a task whose owned
     files are a locked test or a source pinned in tests/fixtures/render-0.4.0.sha256, so plans say so up front;
     (2) v0.8.0: a user-approved locked edit bounded to recomputed sum lines for named sources, so a run can finish
     such a task. -->
- Covers: core-0-7-0-backlog
- Depends on: S1, S1b, S1c, S2, S2c, S2b
- Exit criteria:
  - every core-0-7-0-backlog task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - the backlog holds the roadmap's open rows and the follow-ups files' open items (IB-12.1), and review follow-ups are filed as backlog entries rather than decision briefs
  - its export is redacted through the report scrubber
  - core-0-7-0-backlog has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test, or filed as a brief

### S4: Release 0.7.0
- Covers: release-0-7-0
- Depends on: S1, S1b, S1c, S2, S2c, S2b, S3
- Exit criteria:
  - every release-0-7-0 task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `VERSION` is 0.7.0, CHANGELOG.md's first heading is `## 0.7.0 (<date>)` with every spec's release notes, and MIGRATION.md's 0.6.2 to 0.7.0 section lists every new key with its default and the `SKILL_SHIP` rename
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.7.0 tarball
  - the roadmap's covered v0.7.0 rows are ticked with where each landed

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| A stage spills past its night (S1 is 23 tasks; core-0-4-0 spilled four times) | high | medium | The check-in splits what's left into its own stage (S1b) and moves the rest a night; Days 7 leaves two spare nights. Write the next test task while `agent-verify fast` runs |
| IB-7's rename breaks locked tests: 23 test files mention `SKILL_SHIP` or `/ship` | high | medium | D-8 B: the rename is its own stage (S2b). core-0-7-0-overstreet's spec lists every locked assertion and render sum it changes, and the user makes those edits at S2b's check-in, before the night |
| S2's, S2b's and S3's specs aren't written and approved before their night | high (S2's missed Monday) | medium | Write them during the day before (tidy's and overstreet's on Tuesday, S3's by Wednesday); a stage without an approved, planned spec doesn't start, and the campaign moves a night, past the 7-day budget |
| IB-12 conflicts with S1's kit-status changes | medium | medium | S3 starts from main after S1 merges; the spec names the files S1 changed |
| A locked test blocks a change a spec needs (S1's MIGRATION rows were caught at planning; S1 and S1b then each stopped on a locked edit: T2's kit-info fixtures, T6's render sums) | high | high | Every spec names the locked files it touches; `tests/test-migration.sh` and `tests/test-release-files.sh` run in each task's verify. D-7 A: before every prep, the check-in lists the stage's tasks that own a locked test or a source pinned in `tests/fixtures/render-0.4.0.sha256` (every `agents/*.md` and `skills/*/SKILL.md`), and each is either edited by the user then or kept out of the night |
| R40 or a timing test flakes under parallel load | medium | low | Machine-sensitive files run alone; `TEST_JOBS=1` restores the serial run |
| Sandbox quirks: bwrap BROKEN, semgrep times out offline | high | low | Tests stub both (CLAUDE.local.md) |

## Rollback
Every stage is additive, and every new key but `SKILL_SHIP` defaults to 0.6.2's behaviour. To undo, revert the stage
merges on main newest first (S4 back to S1) with `git revert -m 1 <merge>`, and delete the 0.7.0 tarball from `dist/`.
A kit that synced 0.7.0 goes back by syncing the 0.6.2 tarball its `core.lock` named before. The backlog (S3) is a file
in the repo; reverting S3 removes it, and the roadmap rows IB-12.1 moved are still in `docs/specs/roadmap-1-0/` history.
No data to restore.

## Delegation
### May decide
- Where new code sits inside the core, and splitting a script into smaller files, as long as each spec's keys, verbs and functions stay as written.
- Names of private functions and helpers, test file layout and fixtures, and message wording.
- How a review finding that only tightens is fixed.
### Must park
- Any adapter key, function, verb, command or skill name that isn't in a spec.
- Anything that touches a guard, a hook or the installer, or loosens what a run may never do.
- An edit to a locked test or an existing mock line, new dependencies, anything outside this repo, and pulling in a v0.8.0 or later row.

## Decisions up front
- Campaign D-1 (decided, A): four stages, S1 core-0-7-0-status, S2 IB-7 and IB-5, S3 IB-12 and IB-12.1, S4 the release; FB-6 and IA-3 by hand.
- Campaign D-2 (decided, A): nights only, one stage a night from Sunday 2026-12-06.
- Campaign D-3 (decided, A): 7 days and 8 h a night, with no dollar caps. Hours raised by D-5.
- Campaign D-5 (decided, B): S1 runs whole on 10 h a night rather than splitting into S1 and S1b; if it ends on its budget, the check-in moves T18-T24 to an S1b.
- Campaign D-4 (decided, A): a check-in every morning (`UNATTENDED_NIGHTS: 1`).
- Campaign D-6 (decided, A): S1 halted after one task, so S1b runs the rest of core-0-7-0-status on Monday 2026-12-07, stacked on S1's branch, and S2 to S4 each move a night (0.7.0 on 2026-12-11 at the earliest).
- Campaign D-7 (decided, A): S1b parked T6 on locked sums (the third run to stop on a locked edit), so S1c runs T8-T22 on the night of 2026-12-07 from main; T23, T24 and core-0-7-0-status's review are attended at the 2026-12-08 check-in; every check-in pre-scans its stage for locked or pinned edits before prep.
- Campaign D-8 (decided, B): S2's specs weren't written by Monday, so S2 runs tidy (IB-5) alone on Tuesday and the IB-7 rename gets its own stage, S2b, on Wednesday, after an attended pass over its locked edits; S3 and S4 each move a night (0.7.0 on 2026-12-12 at the earliest).
- Campaign D-9 (decided, A): S2 parked T2 on a locked-test contradiction (core-0-7-0-tidy D-5, edit landed at the check-in), so S2c runs the rest of core-0-7-0-tidy on Tuesday night, stacked on S2's branch; S2b, S3 and S4 keep their nights (0.7.0 on 2026-12-12).
- core-0-7-0-status D-1 (decided, A) and D-2 (decided, A): `bug-report` never runs the command; M1 by 2026-12-09.
- core-0-7-0-status D-3 (decided, A): R9, R10, R11, R17, R23 and R26 change outputs by design; R33 excepts them.
- Repo D-9 (decided, A) set S1's scope; repo D-8 (decided, A) put RD-4, RD-6 and RD-7.2 in 0.7.0.
