# Campaign: v0.8.0, verify and review: any reviewer, structured output, in six nights

<!-- Written with the user by /moab plan, then approved by them: moab approve core-0-8-0. Moab reads the headings and
     the bullet labels below, so keep them; everything else is prose for people. -->
<!-- Planned 2026-12-09 to roadmap-1-0 D-4 A (which extra entries are in), D-5 A (six one-night stages, one spec each),
     D-6 A (rows ticked at the release) and D-7 A (IA-6.1 is review and verify results only), the user's answers. -->

## Goal
Every v0.8.0 row of `docs/specs/roadmap-1-0/plan.md` ships as release 0.8.0, with B-68 and B-54 (roadmap-1-0 D-4 A):
agent-verify's tier 2 rows and B-68's guard fixes (`core-0-8-0-verify`), the installer's extra rules targets and
pending copies (`core-0-8-0-install`), the lint ratchet (`core-0-8-0-ratchet`), one output schema for review and
verify results with any reviewer in any review role and Codex optional (`core-0-8-0-review`), lean code, the task-size
note and the backlog in the pinned texts (`core-0-8-0-lean`), the `EXTRA_FAST_CMD` guard's structural rule that
D-6 A promised before the release (`core-0-8-0-guard`, B-90 and B-96), and the release (`release-0-8-0`).

Nights only, one stage a night from Thursday 2026-12-10 (S1) to Tuesday 2026-12-15 (S6), so 0.8.0 lands Wednesday
2026-12-16 at the earliest, two days after the roadmap's 2026-12-14 estimate (roadmap-1-0 D-5 A). Re-planned
2026-12-12 (D-8 A): the guard stage runs as S6 on 2026-12-13 and the release moves to S7 on 2026-12-14, inside the
eight days.

## Definition of done
- `tests/run.sh` passes on main with every stage merged, and shellcheck ran (no "NOT RUN" line).
- `tests/test-clean.sh` passes: nothing kit-specific or personal in the tracked files.
- `kit-status <slug> --line` shows every task done for core-0-8-0-verify, core-0-8-0-install, core-0-8-0-ratchet, core-0-8-0-review, core-0-8-0-lean, core-0-8-0-guard and release-0-8-0, and `kit-status --check` reports no mismatch for any of them.
- Every new adapter key has a default, a row in `lib/adapter.sh`, ADAPTER.md and MIGRATION.md's "New adapter keys", a `tests/test-kit-info-*` case and a value in at least one mock kit; every new `AGENT_*` or `SKILL_*` key has its "Renamed commands" row (roadmap R2).
- With every new key at its default, both mock kits behave as on 0.7.0: every locked test passes unchanged, apart from locked edits the user made at a check-in and named in the stage's spec.
- Every row marked "+1 review" (the B-68 guard task, C-28, C-42, and any other guard, hook or installer change a spec names) had a review of its fix round before its stage merged.
- `VERSION` on main is 0.8.0, CHANGELOG.md's first heading is `## 0.8.0 (<date>)` and names every behaviour change, and MIGRATION.md has a 0.7.0 to 0.8.0 section.
- `tools/release-check.sh` passed on the release commit, and `tools/make-release.sh` built the 0.8.0 tarball once, after the last review round.
- The roadmap's v0.8.0 rows are ticked in `docs/specs/roadmap-1-0/tasks.md`, each naming where it landed, and B-1 to B-14, B-54 and B-68 are `done` in the backlog (roadmap-1-0 D-6 A), as are B-90 and B-96 (D-6 A, D-8 A).

## Scope limits
- Write only in this repo. Read `~/kits/core-0.4.0-plan.md`, `~/kits/INBOX.md` and `~/kits/INBOX-2.md`; never write there.
- Never sync a release into a kit, never run `tools/kit-install.sh` for real, and never tag, push or publish. `tools/release-check.sh` and `agent-verify fast` (about 15 minutes) run in the background.
- Every new key's default keeps 0.7.0's behaviour. Guards stay fail-closed and kits only add to what's forbidden (AGENTS.md). A guard, hook or installer change happens only in a task its spec marks "+1 review".
- Test-suite files under `tests/` stay locked: new cases go in new test files, and mocks take additions only. A locked-test, fixture or render-sum edit is the user's, made at the check-in before the stage that needs it, as the stage's spec names it.
- No night task edits an `agents/*.md` or `skills/*/SKILL.md` source (pinned in `tests/fixtures/render-0.4.0.sha256`): the review and lean specs quote that text, and the user applies it with its sums at the check-in before S4 and S5 (roadmap-1-0 D-5 A; core-0-7-0 D-7 A).
- No `## Unreleased` heading in CHANGELOG.md. Each spec keeps its lines in its own `release-notes.md`, and S7 (the release) writes them in. The stage that adds an adapter key adds its MIGRATION.md "New adapter keys" row the same night.
- Out of scope unless a check-in re-plans it: every v0.9.0 and later roadmap row, B-51, B-52, B-57, B-58, B-67, B-73 and B-74 (roadmap-1-0 D-4 A, D-6 A, D-7 A), and the Hawthorne lead's structured output.

## Budget
<!-- D-1 A, the user's: 8 days (six nights, two spare), 10 hours a night, no dollar caps. -->
- Days: 8
- Hours a night: 10

## Options
<!-- D-2 A, the user's: a check-in every morning. -->
- UNATTENDED_NIGHTS: 1

## Stages
<!-- One night each (roadmap-1-0 D-5 A). S1 and S2 have approved specs (core-0-8-0-verify, core-0-8-0-install). The
     specs for S3 to S7 are written with /spec and approved by the user during the day before their night; a campaign
     never approves its own specs, and a stage without an approved, planned spec doesn't start. -->

### S1: agent-verify's tier 2 rows and B-68's guard fixes
- Covers: core-0-8-0-verify
- Depends on: none
- Exit criteria:
  - every core-0-8-0-verify task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `tests/test-verify-guard-keys-b68-0-8-0.sh` passes, refusing every spelling core-0-8-0-verify's R1 to R3 name, with its property case count at 200 or more
  - `SCAN_EXCLUDES_UNTRACKED` has a default, ADAPTER.md and MIGRATION.md rows, and a web-mock value, and `kit-info health` FAILs an invalid item
  - with the key unset, no module answering `attention` and at most one failing scanner, every locked test passes unchanged (R22)
  - no commit on the stage branch changes a locked test, a fixture, `tests/fixtures/render-0.4.0.sha256` or an `agents/*.md` or `skills/*/SKILL.md` source, apart from the user's two fixture lines
  - core-0-8-0-verify has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog, and T2's fix round has its own review before the merge

### S2: The installer: extra rules targets and pending copies
- Covers: core-0-8-0-install
- Depends on: none
- Exit criteria:
  - every core-0-8-0-install task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `INSTALL_EXTRA_RULES` has a default, ADAPTER.md and MIGRATION.md rows, and a web-mock value
  - a second install with nothing changed is byte-identical under `$HOME`, with kept files, pending copies and both kinds of item present (R11)
  - no commit on the stage branch changes a locked test, a fixture or a pinned source, apart from the user's two fixture lines
  - core-0-8-0-install has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog, and T2's and T4's fix rounds each have their own review before the merge

### S3: The lint ratchet (IA-5.1)
- Covers: core-0-8-0-ratchet
- Depends on: S1
- Exit criteria:
  - every core-0-8-0-ratchet task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - with no baseline recorded, both mock kits' `fast` and `full` behave as on 0.7.0
  - no commit on the stage branch changes a locked test, a fixture or a pinned source, unless the user made it at the check-in
  - core-0-8-0-ratchet has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog, and any guard task's fix round has its own review before the merge

### S4: Any reviewer, one output schema (C-27, IA-6.1, IA-11.1)
- Covers: core-0-8-0-review
- Depends on: S1
- Exit criteria:
  - every core-0-8-0-review task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - with the new keys at their defaults, the reviewer still renders `codex review --base <base>` and every locked test passes unchanged, apart from the user's edits at the check-in
  - no night commit changes an `agents/*.md` or `skills/*/SKILL.md` source or its render sums: the user applied that text at the check-in
  - core-0-8-0-review has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog

### S5: Lean code, the task-size note, the backlog in the pinned texts (IA-8, C-43, B-54)
- Covers: core-0-8-0-lean
- Depends on: S1, S4
- Exit criteria:
  - every core-0-8-0-lean task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - with the new keys at their defaults, every locked test passes unchanged, apart from the user's edits at the check-in
  - no night commit changes an `agents/*.md` or `skills/*/SKILL.md` source or its render sums: the user applied that text at the check-in
  - core-0-8-0-lean has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog

### S6: The EXTRA_FAST_CMD guard's structural rule (B-90, B-96)
<!-- Added 2026-12-12 by D-8 A, to keep D-6 A's promise: a small guard spec with its own review before the release. -->
- Covers: core-0-8-0-guard
- Depends on: S1
- Exit criteria:
  - every core-0-8-0-guard task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - a new test file refuses (exit 2, the step doesn't run) every line review r3 of core-0-8-0-verify lists (B-96), and B-90's deep nesting exits 2, never 139
  - every review r3 worst shape at the guard's new size cap is decided within 5 s, as core-0-8-0-guard R6 tests it, and every locked guard test passes unchanged, apart from locked edits the user made at the check-in
  - no commit on the stage branch changes a locked test, a fixture or a pinned source, unless the user made it at the check-in
  - core-0-8-0-guard has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or filed in the backlog, and the guard task's fix round has its own review before the merge

### S7: Release 0.8.0
- Covers: release-0-8-0: T2 T3 T4 T5
- Depends on: S1, S2, S3, S4, S5, S6
- Exit criteria:
  - every release-0-8-0 night task (T2-T5) is done, and `tests/run.sh` passes on the stage branch with shellcheck run (T1 is the user's by day; T6 the check-in's after S7, release-0-8-0 D-1 A)
  - `VERSION` is 0.8.0, CHANGELOG.md's first heading is `## 0.8.0 (<date>)` with every spec's release notes, and MIGRATION.md's 0.7.0 to 0.8.0 section lists every new key with its default
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.8.0 tarball
  - every v0.8.0 roadmap row is ticked with where it landed (the backlog's `done` sets are made at the check-in after S7, as a run can't write the backlog: release-0-8-0 D-1 A)

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| A stage spills past its night (0.7.0 needed eight runs for four planned stages) | high | medium | Small stages, one spec each (D-5 A); the check-in splits what's left into its own stage, and Days 8 leaves two spare nights. Write the next test task while `agent-verify fast` runs |
| A locked or pinned edit parks a night (0.7.0 parked three) | high | high | Each spec names its locked edits after a recount against every test file on HEAD; the user makes them at the check-in before the stage; S4's and S5's pinned text is applied attended, with its sums, before their nights |
| The specs for S3 to S7 aren't written and approved before their night | medium | medium | Write each during the day before its night; a stage without an approved, planned spec doesn't start, and the campaign moves a night |
| A "+1 review" fix round loosens what it fixes (AGENTS.md: it has happened more than once) | medium | high | Every guard and installer fix round gets its own review before the merge (Definition of done); S2's two rounds run by day while S3 and S4 run |
| IA-11.1 with Claude as the reviewer inside a Hawthorne run: the run's guard refuses a nested `claude` session | medium | medium | core-0-8-0-review keeps the run policy as it is and refuses that combination at the dry run; nothing is loosened |
| Structured review output vs `codex review`, which takes no schema, while `tests/test-pipeline-agents.sh:280` pins its text | high | medium | core-0-8-0-review resolves it in its spec (the default keeps rendering that text); a locked edit, if any, is named there |
| The ratchet's parsers (eslint JSON, tsc, ruff) differ by version; its baseline must be out of agents' reach (a guard change) | medium | medium | core-0-8-0-ratchet uses fixture outputs and stubs, falls back to counts per package (INBOX.md 5), and marks the guard task "+1 review" |
| A timing test flakes, or two `agent-verify` runs share a checkout | medium | low | Machine-sensitive files run alone; one agent-verify per checkout at a time (CLAUDE.local.md) |
| Sandbox quirks: bwrap BROKEN, semgrep times out offline, codex exec may fail to start | high | low | Tests stub bwrap and semgrep; a Codex run that can't start is reported NOT RUN, never skipped silently |

## Rollback
Every stage is additive, and every new key defaults to 0.7.0's behaviour. To undo, revert the stage merges on main
newest first (S6 back to S1) with `git revert -m 1 <merge>`, and delete the 0.8.0 tarball from `dist/`. A kit that
synced 0.8.0 goes back by syncing the 0.7.0 tarball its `core.lock` named before. A user who installed a 0.8.0 kit may
have `~/.config/<kit>/pending/` and the extra rules files it wrote; the 0.7.0 installer leaves both alone, and the user
removes them by hand. No data to restore.

## Delegation
### May decide
- Where new code sits inside the core, and splitting a script into smaller files, as long as each spec's keys, verbs and functions stay as written.
- Names of private functions and helpers, test file layout and fixtures, and message wording.
- How a review finding that only tightens is fixed.
### Must park
- Any adapter key, function, verb, command or skill name that isn't in a spec.
- Any guard, hook or installer change beyond its spec's "+1 review" tasks, and anything that loosens what a run may never do.
- An edit to a locked test, a fixture, a render sum, a pinned source or an existing mock line; new dependencies; anything outside this repo; and pulling in a row outside v0.8.0.

## Decisions up front
- Roadmap D-4 (decided, A): B-68 and B-54 join v0.8.0; B-51, B-57, B-58, B-67 to v0.9.0; B-52 to v0.10.0.
- Roadmap D-5 (decided, A): six one-night stages, one spec each, in the order above; pinned text applied attended before S4 and S5.
- Roadmap D-6 (decided, A): each /spec sets its entries `specced`; S6 ticks the rows and sets the entries `done`.
- Roadmap D-7 (decided, A): IA-6.1 covers review and verify results only; the Hawthorne lead's `--json-schema` is B-74 (v0.9.0).
- core-0-8-0-verify D-1 (decided, A) and D-2 (decided, A): M2 2026-12-12; no excludes in `full`'s gitleaks commit scan.
- core-0-8-0-install D-1 (decided, A): M2 2026-12-13.
- Campaign D-1 (decided, A): 8 days, 10 hours a night, no dollar caps.
- Campaign D-2 (decided, A): a check-in every morning.
- Campaign D-8 (decided, A): the guard stage (core-0-8-0-guard, B-90 and B-96) runs as S6 before the release, with its own review; the release moves to S7, and B-78's locked seed-test edit is made at S7's check-in.
