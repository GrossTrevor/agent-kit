# Campaign: v0.10.0, agent quality measured, mode entry, second opinions, in ten nights

<!-- Written with the user by /moab plan, then approved by them: moab approve core-0-10-0. Moab reads the headings and
     the bullet labels below, so keep them; everything else is prose for people. -->
<!-- Planned 2026-12-25 to core-0-10-0 D-1 A (IA-11.2 moves to 0.11.0), D-2 A (ten stages), D-3 A (how a change is
     proved), D-4 A (extra entries) and D-5 A (14 days, target 2027-01-08), the user's answers. -->

## Goal
Every v0.10.0 row of `docs/specs/roadmap-1-0/plan.md` ships as release 0.10.0: a context meter and an eval harness
(`core-0-10-0-measure`), the context diet (`core-0-10-0-context`), an owner record per spec (`core-0-10-0-owner`), one
brief structure for agents (`core-0-10-0-briefs`), one front door per run mode (`core-0-10-0-modes`), a judge that can
only refuse overnight decisions (`core-0-10-0-judge`), heads-up to a live run (`core-0-10-0-headsup`), ideation and
triage (`core-0-10-0-ideas`), the change spec type and the hook guard (`core-0-10-0-change`), and the release
(`release-0-10-0`). The two changes to what agents read are kept only if the harness shows they hold up (D-3 A).

One stage a night from Saturday 2026-12-26 (S1) to Monday 2027-01-04 (S10), so 0.10.0 lands 2027-01-05 at the earliest.
The target is 2027-01-08, the fourteenth day.

## Definition of done
- `tests/run.sh` passes on main with every stage merged, and shellcheck ran (no "NOT RUN" line).
- `tests/test-clean.sh` passes: nothing kit-specific or personal in the tracked files.
- `kit-status <slug> --line` shows every task done for each of the ten specs named in Goal, and `kit-status --check` reports no mismatch for any of them.
- Three sweep results are recorded (baseline, after S2, after S4), and every change they fail under D-3 A's rules was dropped before its stage merged.
- Every new adapter key has a default, a row in `lib/adapter.sh`, ADAPTER.md and MIGRATION.md's "New adapter keys", a test case and a value in at least one mock kit; every new `AGENT_*` or `SKILL_*` key has its "Renamed commands" row.
- With every new key at its default, both mock kits behave as on 0.9.1: every locked test passes unchanged, apart from locked edits the user made and the stage's spec names.
- Every guard, hook, overlay, run-loop or decision-floor change had a review of its fix round before its stage merged (S6, S7, S9, and any other a spec marks "+1 review").
- `VERSION` on main is 0.10.0, CHANGELOG.md's first heading is `## 0.10.0 (<date>)`, and MIGRATION.md has a 0.9.1 to 0.10.0 section.
- `tools/release-check.sh` passed on the release commit, and `tools/make-release.sh` built the 0.10.0 tarball once, after the last review round.
- The roadmap's v0.10.0 rows (IA-2, IB-13, IB-1, IB-11, IA-5.2, IB-8, IB-2, REL-0.10.0) are ticked, each naming where it landed, and B-25, B-26, B-29 to B-33, B-35, B-52, B-76, B-91, B-126, B-179, B-202, B-230, B-269 and B-273 are `done` in the backlog.

## Scope limits
- Write only in this repo. Read `~/kits/INBOX.md` and `~/kits/INBOX-2.md`; never write there.
- Never sync a release into a kit, never run `tools/kit-install.sh` for real, and never tag, push or publish. Slow checks (`agent-verify`, `tools/release-check.sh`) run in the background.
- Every new key's default keeps 0.9.1's behaviour. Guards stay fail-closed and kits only add to what's forbidden (AGENTS.md).
- Test-suite files stay locked: new cases go in new test files, and mocks take additions only. A locked-test, fixture or render-sum edit is the user's, made at the check-in before its stage, as the stage's spec names it.
- No night task edits an `agents/*.md` or `skills/*/SKILL.md` source that is pinned in `tests/fixtures/render-0.4.0.sha256`: the spec quotes the text, and the user applies it with its sums at the check-in before the stage.
- No night starts an eval sweep or any other Claude session. The user starts sweeps by day. Eval tasks are synthetic, and results committed to the repo hold numbers and task names only.
- No `## Unreleased` heading in CHANGELOG.md: each spec keeps its lines in its own `release-notes.md`, and S10 writes them in.
- Out of scope unless a check-in re-plans it: IA-11.2 and B-272 (0.11.0); B-55, B-56, B-105 and B-124 (no target, D-4 A); every other backlog entry not named here.

## Budget
<!-- D-5 A, the user's: ten nights and three spare days after the earliest finish, no dollar caps. -->
- Days: 14
- Hours a night: 10

## Options
<!-- D-5 A: a check-in every morning. -->
- UNATTENDED_NIGHTS: 1

## Stages
<!-- One night each, one spec each. S1's spec is written on 2026-12-25; S2's waits for the baseline sweep; each other is
     written and approved by the user during the day before its night. A stage without an approved, planned spec doesn't
     start. -->

### S1: The context meter and the eval harness (IA-2 and IB-13, first parts)
- Covers: core-0-10-0-measure
- Depends on: none
- Exit criteria:
  - every core-0-10-0-measure task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `kit-metrics context` reports start, peak and tool-result tokens per session and per agent type from synthetic fixtures, and prints no transcript text
  - the harness runs its ten tasks against a stub, grades them without a model, and its `compare` applies D-3 A's drop rules, with cases on both sides of each limit
  - no test and no night task starts a real Claude session
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it
  - core-0-10-0-measure has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or listed to file in the backlog

### S2: The context diet (IA-2)
<!-- The baseline sweep runs by day on S1's merged harness, before this stage changes any text. -->
- Covers: core-0-10-0-context
- Depends on: S1
- Exit criteria:
  - every core-0-10-0-context task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - the kit's own always-loaded text, as the harness measures it, is at least 30% smaller than at the baseline
  - each change to the text is its own commit, so one can be dropped after the sweep
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-10-0-context has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or listed to file in the backlog

### S3: The owner record and hand-offs between modes (IB-8 phase 1, B-126, B-179)
<!-- S2's "after" sweep runs by day around this stage, on S2's branch, before S2 merges. -->
- Covers: core-0-10-0-owner
- Depends on: none
- Exit criteria:
  - every core-0-10-0-owner task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - each run mode writes which mode, run or stage and branch owns a spec, and `kit-status` names that owner's next step instead of always the attended one
  - a done task whose branch isn't merged, or a task in progress with a live worktree, is refused with its reason before another mode takes the spec
  - `kit-status --check` reads a stage's spec files from its stage branch (B-126), and a stage's review is found or its absence is loud (B-179)
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-10-0-owner has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or listed to file in the backlog

### S4: One brief structure for agents (IB-13, B-202, B-273)
<!-- Its "after" sweep runs by day on this stage's branch, before it merges. -->
- Covers: core-0-10-0-briefs
- Depends on: S1, S2
- Exit criteria:
  - every core-0-10-0-briefs task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - a check refuses a brief that lacks its objective, reading list, owned files, verify commands, stop rules or report format, with cases for each
  - the planner's text writes the pinned table (B-202), and a task that owns a pinned source is flagged (B-273)
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-10-0-briefs has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or listed to file in the backlog

### S5: One front door per run mode (IB-8 phase 2, B-230, B-91, B-269)
- Covers: core-0-10-0-modes
- Depends on: S3, S4
- Exit criteria:
  - every core-0-10-0-modes task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - each mode's command takes an ask or a slug and names the next step from the owner record, and the old commands keep working
  - spec approval stays the user's in every path
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-10-0-modes has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or listed to file in the backlog

### S6: A judge for overnight decisions (IB-1)
- Covers: core-0-10-0-judge
- Depends on: S4
- Exit criteria:
  - every core-0-10-0-judge task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - with the judge on, a decision is refused when it disagrees, isn't confident, can't run or gives no readable answer, and no answer of the judge's allows a decision the floor refuses
  - with the new keys unset, `hawthorne decide` behaves as on 0.9.1
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-10-0-judge has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or listed to file in the backlog, and the floor's fix round has its own review before the merge

### S7: Heads-up to a live run (IB-2)
- Covers: core-0-10-0-headsup
- Depends on: S3, S6
- Exit criteria:
  - every core-0-10-0-headsup task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - a heads-up never changes the approved scope, plan, overlay or delegation, and a run's own lead can't send one; a hold only makes the run skip work
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-10-0-headsup has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or listed to file in the backlog, and the run loop's fix round has its own review before the merge

### S8: Ideation and triage (IB-11, B-52)
- Covers: core-0-10-0-ideas
- Depends on: S5
- Exit criteria:
  - every core-0-10-0-ideas task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - both skills render on both mock kits, carry their caps, and write only to the backlog, never to a spec or a decision log
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-10-0-ideas has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or listed to file in the backlog

### S9: The change spec type, and the hook guard outside runs (IA-5.2, B-76)
- Covers: core-0-10-0-change
- Depends on: S4, S5
- Exit criteria:
  - every core-0-10-0-change task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - a change spec has a first task whose tests pass on the base branch, and names the tests it changes through the pinned table
  - outside a run, a commit that skips the repo's hooks is refused, and a commit message that only mentions it passes
  - no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user made it at the check-in
  - core-0-10-0-change has `release-notes.md`, and a review with the Codex second opinion; every confirmed finding is fixed with a test or listed to file in the backlog, and the guard's fix round has its own review before the merge

### S10: Release 0.10.0
<!-- release-check runs once by day on this stage's base before the night. -->
- Covers: release-0-10-0
- Depends on: S1, S2, S3, S4, S5, S6, S7, S8, S9
- Exit criteria:
  - every release-0-10-0 night task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `VERSION` is 0.10.0, CHANGELOG.md's first heading is `## 0.10.0 (<date>)` with every spec's release notes, and MIGRATION.md's 0.9.1 to 0.10.0 section lists every new key with its default
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.10.0 tarball after the last review round
  - every v0.10.0 roadmap row is ticked with where it landed

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| A stage spills past its night, as one of nine did in 0.9.0; S5, S6, S7 and S9 look likeliest | high | medium | Fix rounds by day while the next night runs; three spare days; small backlog entries leave a stage first |
| A pinned or locked edit parks a night: S2, S4, S5 and S9 all change pinned text | high | high | Each spec names its edits after a recount against every test on HEAD, and the user makes them at the check-in before the stage |
| 30 tries can't show a small loss, so a slightly worse text passes | medium | medium | D-3 A's rules catch a clear loss only, and the results say so; a baseline that varies by more than 2 passes moves the sweeps to 20 tasks |
| A model or CLI update between sweeps makes them incomparable | medium | medium | The harness records both; a different model refuses the comparison, and the baseline is run again |
| A sweep reads the user's own installed rules as well as the text under test | medium | high | The harness checks its isolation before any sweep and refuses when it fails |
| Specs aren't written and approved the day before their night | medium | medium | A stage without one doesn't start, and the campaign moves a night |
| Holiday mornings without a check-in (2026-12-31, 2027-01-01) | medium | medium | No check-in means no stage that night; the spare days cover three |
| B-76 repeats 0.9.1's long run of guard reviews | medium | medium | After two fix rounds, a spelling main also lets through is documented and filed, not fixed; a loosening still blocks |

## Rollback
Every stage is additive, and every new key defaults to 0.9.1's behaviour. To undo, revert the stage merges on main newest
first with `git revert -m 1 <merge>`, and delete the 0.10.0 tarball from `dist/`. A text change that proves worse later is
reverted alone, as each is its own commit (S2, S4). A kit that synced 0.10.0 goes back by syncing the 0.9.1 tarball its
`core.lock` named before. No data to restore.

## Delegation
### May decide
- Where new code sits inside the core, as long as each spec's keys, verbs and functions stay as written.
- Names of private functions and helpers, test file layout and fixtures, and message wording.
- How a review finding that only tightens is fixed.
### Must park
- Any adapter key, function, verb, command or skill name that isn't in a spec.
- Any guard, hook, overlay, installer, run-loop or decision-floor change beyond its spec's "+1 review" tasks, and anything that loosens what a run may never do.
- An edit to a locked test, a fixture, a render sum, a pinned source or an existing mock line; new dependencies; anything outside this repo; and pulling in a row or entry outside this campaign's scope.
- Anything that would start a real Claude session, or change D-3 A's rules or limits.

## Decisions up front
- core-0-10-0 D-1 (decided, A): IA-11.2 moves to 0.11.0; every other v0.10.0 row stays, with B-52.
- core-0-10-0 D-2 (decided, A): ten stages in this order, the harness first.
- core-0-10-0 D-3 (decided, A): three sweeps of 10 tasks with 3 tries, started by the user by day, with fixed drop rules.
- core-0-10-0 D-4 (decided, A): B-230, B-76, B-126, B-179, B-202, B-273, B-91 and B-269 join; B-272 goes to 0.11.0; B-55, B-56, B-105 and B-124 lose their target.
- core-0-10-0 D-5 (decided, A): 14 days, 10 hours a night, no dollar caps, a check-in every morning; target 2027-01-08.
