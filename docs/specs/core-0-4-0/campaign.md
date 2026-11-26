# Campaign: Tier 1 of the 0.4.0 plan, in three releases cut at the work kit's switch points

<!-- Written with the user by /moab plan, then approved by them: moab approve core-0-4-0. Moab reads the headings and
     the bullet labels below, so keep them; everything else is prose for people. -->
<!-- Planned 2026-11-26 to campaign D-1 A, D-2 A and D-3 C, the user's answers. -->

## Goal
Every capability the work kit needs to switch an area to the core without loss is a generic core capability: tier 1 of
`~/kits/core-0.4.0-plan.md` (C-1 to C-13, C-15, C-18, C-19), plus C-20 and C-22, which sit in C-1's files. It ships as
three releases, each at a switch boundary from the audit (`~/kits/core-0.4.0-audit/audit.md`, "Cut the features"):
- **0.4.0**: approved config, the trusted stamp, kit verify modes (pieces a, b, c). Unblocks the hooks deletions and
  the agent-verify switch (work kit D-6, D-7).
- **0.5.0**: in-place pipeline agents, personal specs, hand-off templates, decision labels, workspace checks, the decide
  floor (pieces d, e). Unblocks the pipeline and kit-status switches (D-8, D-10).
- **0.6.0**: the overnight fixup fold and personal enable (pieces f, g). Unblocks Hawthorne and enable (D-9, D-11).

The plan's C-14, C-16, C-17, C-25, C-29 and C-30 shipped in 0.3.1. Syncing each release into a kit is the user's, after
its stage is merged.

## Definition of done
- `tests/run.sh` passes on main with every stage merged, and shellcheck ran (no "NOT RUN" line).
- `tests/test-clean.sh` passes: nothing kit-specific or personal in the tracked files (no kit, build tool, review tool, host or person from the plan's "Unblocks" columns).
- `kit-status <slug> --line` shows every task done for core-config-trust, core-stamp-trust, core-verify-kit, core-pipeline-places, core-status-people, core-hawthorne-fold, core-enable-personal, release-0-4-0, release-0-5-0 and release-0-6-0.
- `kit-status --check` reports no mismatch for any of those specs, and each spec that touches a guard, a hook or the installer has a review with the Codex second opinion and one more round, with no confirmed finding left open.
- Every new adapter key and function has a default, a row in `lib/adapter.sh` and ADAPTER.md, a line in `tests/fixtures/kit-info-*.tsv` and a value in at least one mock kit, and `tests/test-kit-info.sh` passes.
- With every new key at its default, both mock kits behave as on 0.3.2: every test file that existed at 0.3.2 passes unchanged. The one stated exception is C-19's decide floor (it only tightens), named in CHANGELOG.
- `tools/release-check.sh` passed on the release commit of 0.4.0, 0.5.0 and 0.6.0, and `tools/make-release.sh` built each one's tarball. `VERSION` on main is 0.6.0.
- CHANGELOG.md has `## 0.4.0`, `## 0.5.0` and `## 0.6.0` entries naming every behaviour change, and MIGRATION.md has a section per release listing each new key and function with its default.

## Scope limits
- Write only in this repo. Read the plan and the audit in `~/kits/`; never write there.
- Never sync a release into a kit: not `~/kits/web-agent-kit`, not `~/.local/share/web-agent-kit`, not the work kit. This campaign runs on the web kit's vendored core 0.3.2, which stays on 0.3.2 until the campaign closes unless a check-in says otherwise.
- Never run `tools/kit-install.sh` for real. `tools/release-check.sh` runs in the background.
- Every new key's default is 0.3.2's behaviour. Guards stay fail-closed, kits only add to what's forbidden, and anything a hook reads stays parse-once and subshell-free (AGENTS.md).
- Test-suite files under `tests/` stay locked (`PROTECTED_TESTS`): new cases go in new test files, and mocks take additions only. A locked-test edit is the user's, made at the check-in before the stage that needs it.
- No `## Unreleased` heading in CHANGELOG.md (`tests/test-release-files.sh`, R54). Each spec keeps its CHANGELOG lines in its own `release-notes.md`, and the release stage writes them in.
- The stage that adds an adapter key or function adds its row to MIGRATION.md's `## New adapter keys` table or `## New adapter.sh functions` list the same night, marked "(0.4.0)" or the release it ships in: the locked `tests/test-migration.sh` fails `tests/run.sh` on any key or function without one. The release stage writes the `## 0.3.2 to 0.4.0` (and later) sections.
- Out of scope unless a check-in re-plans it: tier 2 and 3 (C-21, C-23, C-24, C-26 to C-28, C-31 to C-47), repo D-1 (`- Stack:` bullets for `moab prep`), and every proposal the plan lists as "Not proposed".

## Budget
<!-- D-3 C: days and hours only, no dollar caps. Days and hours are D-3 A's: 10 stages and room for about 5 more. -->
- Days: 16
- Hours a night: 8

## Options
<!-- UNATTENDED_NIGHTS=2 lets one night in two run without a check-in, after a clean night. Delete this line to keep 1. -->
- UNATTENDED_NIGHTS: 1

## Stages
<!-- One night each. Every stage ends in a branch the user reviews and merges; the next starts from the base after that.
     Every piece touches lib/adapter.sh, ADAPTER.md and the kit-info fixtures, so the stages run in order, each from main. -->

### S1: Approved config and base reads (piece a: C-1, C-20, C-22)
- Covers: core-config-trust
- Depends on: none
- Exit criteria:
  - every core-config-trust task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - on both mock kits, agent-verify, the hooks and `cfg_get` read the copy `kit_config_file` prints; exit 2 refuses with no stamp; exit 1 reads nothing; a crash or an unknown exit refuses the call and makes `kit-info health` FAIL
  - a deny list is the live file and the approved copy together, and the cached answer doesn't carry from one workspace root to another
  - `BASE_BRANCH_FALLBACKS` is tried after BASE_BRANCH and origin/HEAD; `kit_test_globs` only adds to the protected-test globs, and a crashing one refuses the edit
  - with `kit_config_file` and `kit_test_globs` undefined and `BASE_BRANCH_FALLBACKS` unset, every 0.3.2 test passes unchanged
  - core-config-trust has a review with the Codex second opinion and one more round; every confirmed finding is fixed with a test, or filed as a brief

### S2: A stamp agents can't forge, and preflight from it (piece b: C-15, C-10)
- Covers: core-stamp-trust
- Depends on: S1
- Exit criteria:
  - every core-stamp-trust task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - only a bare `<VERIFY_CMD> fast|full` pass records the trusted stamp: piped, `cd … &&`, `; true`, `|| true`, failing and `paths` runs don't, and a Write or Edit into the trusted directory is refused
  - with `VERIFY_STAMP_TRUSTED` set, a stamp an agent wrote in the checkout doesn't satisfy the Stop gate; unset, the gate is as in 0.3.2
  - `PREFLIGHT_VERIFY=stamp` passes on a matching trusted stamp without running verify, FAILs on a stale or missing one with a numbered step, and is a `kit-info health` FAIL without `VERIFY_STAMP_TRUSTED`
  - core-stamp-trust has a review with the Codex second opinion and one more round; every confirmed finding is fixed with a test, or filed as a brief

### S3: Kit verify modes, the workspace-root plan, and evidence (piece c: C-2, C-3, C-4, C-5, C-18)
<!-- The fullest night of cut 1 (8 points). If the planner puts it over 8 h, the check-in splits it, C-18 first out. -->
- Covers: core-verify-kit
- Depends on: S2
- Exit criteria:
  - every core-verify-kit task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - a kit mode named like a core mode is a `kit-info health` FAIL; a `user` mode refuses under `CLAUDECODE` and without a terminal; `before-config` without `user` is refused; a kit mode writes no stamp
  - on `tests/mocks/workspace`, `plan-root` runs once, before the per-repo steps, and its logs count as evidence; a module without the verb behaves as in 0.3.2
  - exit 127 on a lint step marked `may-be-missing` is SKIPPED with a summary warning, and every other exit, or the field on another kind, fails
  - ANSI-coloured test output counts as evidence; `TEST_EVIDENCE_EXTRA` only adds; `VALUE_EXCLUDE` never exempts a path from the core's `.env` or client-prefix checks; with `AUDIT_VALUES=on`, `audit` value rows are redacted, and with `off` audit is byte-identical to 0.3.2's
  - core-verify-kit has a review with the Codex second opinion, and C-2's user-only refusal one more round; every confirmed finding is fixed with a test, or filed as a brief

### S4: Cut 1's follow-ups, and release 0.4.0
<!-- Also cut 1's buffer: review follow-ups filed at the S4 check-in become release-0-4-0 tasks ahead of the release. -->
- Covers: release-0-4-0
- Depends on: S3
- Exit criteria:
  - every release-0-4-0 task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `VERSION` is 0.4.0, CHANGELOG.md's first heading is `## 0.4.0 (<date>)` and names every behaviour change, and MIGRATION.md's 0.4.0 section lists each key and function S1 to S3 added, with its default
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.4.0 tarball

### S5: In-place agents, personal specs and hand-off templates (piece d: C-6, C-7, C-8)
- Covers: core-pipeline-places
- Depends on: S4
- Exit criteria:
  - every core-pipeline-places task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - for both mock kits, `AGENT_ISOLATION=worktree`, `SPECS_TRACKED=yes` and an empty `HANDOFF_TEMPLATE` render byte-identical to 0.3.2, and `none` and `caller` render with no unknown `{{KEY}}`
  - the test guard's HEAD lock holds for an implementer running in the main checkout, and `kit-info isolation` prints worktree or none, with and without `kit_isolation`
  - `kit-status handoff <slug>` prints numbered, copy-ready steps from a template, per repo in a workspace
  - core-pipeline-places has a review with the Codex second opinion, and C-6 one more round; every confirmed finding is fixed with a test, or filed as a brief

### S6: Decision labels, workspace checks and the decide floor (piece e: C-11, C-12, C-19)
<!-- C-19's floor is on for every kit (a tightening). core-status-people's spec asks whether that's right. -->
- Covers: core-status-people
- Depends on: S5
- Exit criteria:
  - every core-status-people task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - with `USER_LABEL` unset, decision output is byte-identical to 0.3.2, and legacy `**Answer (<name>, <date>):**` and `**Status:** decided <date> (<opt>)` entries pass `--check` and show in the report
  - with `CHECK_WORKSPACE_REPOS=on`, `--check` on `tests/mocks/workspace` finds task commits per repo and reports a branch missing in one repo as a MISMATCH; `off` is as in 0.3.2
  - `hawthorne decide` refuses low confidence, an option other than the recommendation, the deferral option and an `[ask: <someone else>]`, on both mock kits
  - core-status-people has a review with the Codex second opinion, and C-19 one more round; every confirmed finding is fixed with a test, or filed as a brief

### S7: Cut 2's follow-ups, and release 0.5.0
- Covers: release-0-5-0
- Depends on: S6
- Exit criteria:
  - every release-0-5-0 task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `VERSION` is 0.5.0, CHANGELOG.md's first heading is `## 0.5.0 (<date>)` and names every behaviour change (C-19's floor among them), and MIGRATION.md's 0.5.0 section lists each key and function S5 and S6 added, with its default
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.5.0 tarball

### S8: The overnight fixup fold (piece f: C-9, as repo D-3 A)
- Covers: core-hawthorne-fold
- Depends on: S7
- Exit criteria:
  - every core-hawthorne-fold task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - on both mock kits, `hawthorne fold` folds `fixup!` commits and the tree is byte-identical before and after; it refuses the base, a dirty tree, a commit on a remote-tracking ref or another local ref, and a commit older than the branch's recorded start; a conflict or a tree difference aborts and resets to the recorded pre-fold sha; it's off by default
  - in a run, raw `git rebase` is refused, and `commit --amend` and `core.hooksPath` still are, with a case on both sides in a new contract test file
  - the fold works on git 2.43 (`rebase -i` with a no-op sequence editor), and the before and after shas are in the run JSON and the morning report
  - core-hawthorne-fold has a review with the Codex second opinion and one more round; every confirmed finding is fixed with a test, or filed as a brief

### S9: Personal enable mode (piece g: C-13)
- Covers: core-enable-personal
- Depends on: S8
- Exit criteria:
  - every core-enable-personal task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - on scratch repos, `ENABLE_CORE_FILES=off` writes no root AGENTS.md or CLAUDE.md, and `ENABLE_PRECOMMIT=gitdir` writes no worktree file and leaves the git config unchanged
  - an existing pre-commit hook is never moved or overwritten, and `kit-info health` FAILs for that repo until the core's check is wired in
  - with the defaults, enable writes what 0.3.2 writes
  - core-enable-personal has a review with the Codex second opinion and one more round; every confirmed finding is fixed with a test, or filed as a brief

### S10: Cut 3's follow-ups, and release 0.6.0
- Covers: release-0-6-0
- Depends on: S9
- Exit criteria:
  - every release-0-6-0 task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `VERSION` is 0.6.0, CHANGELOG.md's first heading is `## 0.6.0 (<date>)` and names every behaviour change, and MIGRATION.md's 0.6.0 section lists each key and function S8 and S9 added, with its default
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.6.0 tarball

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| A stage is too big for one night: `agent-verify fast` is ~30 min and grows with every test file | high | medium | One piece a night; the planner's estimate at prep; the check-in splits what's left into a new stage, never a longer night. Run the next task's test-writer while fast runs (S4a lesson) |
| Guard review rounds keep finding new spellings (core-workflow: every guard review needed another round) | high | medium | One more round is budgeted for a, b, C-2, C-6, C-19, f and g; once nothing loosens against main, spellings become recorded known limits; at most one capped round more, as S2g |
| A new key's default changes 0.3.2 behaviour on a mock kit | medium | high | Each stage has a "behaves as 0.3.2" exit check; every 0.3.2 test file is locked and must pass unchanged |
| A hook gets slower (C-1, C-15 and C-22 are read on every tool call) | medium | high | The function check runs once at adapter load, one answer is cached per file per process, and review checks for a subshell per key |
| A guard stops being fail-closed (C-1's exit table, C-15's bare-command rule, C-22's function) | low | high | Crash and unknown-exit cases refuse and FAIL health, with cases on both mock kits |
| The fold rewrites history wrongly (C-9) | low | high | Off by default; the identical-tree check; the pre-fold sha recorded, and a reset to it on any difference; refused when another ref holds a commit |
| A locked test blocks a change a spec needs | medium | medium | Specs name every locked file they would touch; the user makes the edit at the check-in before the stage (S2d lesson) |
| The work kit's needs moved since the 2026-11-23 plan | medium | medium | Cut 2's and 3's specs are written after the previous cut's switch, at the S4 and S7 check-ins |
| Sandbox quirks: bwrap BROKEN, semgrep times out offline | high | low | Tests stub both (CLAUDE.local.md) |

## Rollback
Every stage is additive and every new key defaults to 0.3.2's behaviour. To undo, revert the stage merges on main newest
first (S10 back to S1) with `git revert -m 1 <merge>`, and delete the `dist/` tarballs built from them. A kit that
synced 0.4.0, 0.5.0 or 0.6.0 goes back by syncing the tarball its `core.lock` named before. There's no data to restore.
A run that used `hawthorne fold` recorded each branch's pre-fold sha, and a reset to it undoes the fold.

## Delegation
### May decide
- Where new code sits inside the core, and splitting a script into smaller files, as long as the spec's keys, verbs and functions stay as written.
- Names of private functions and helpers, test file layout and fixtures, and message wording.
- A key's default when the spec gives it, and how a review finding that only tightens is fixed.
### Must park
- Any adapter key, function, verb, command or skill name that isn't in a spec.
- Anything that loosens a guard or a scanner beyond the shapes the plan reshaped and the specs approve (F-1, F-3, F-4, F-6, F-8), and any change to a hook's decision on a case a 0.3.2 test covers.
- Any change to what a run may never do, apart from C-9's raw-rebase refusal and the `hawthorne fold` verb (repo D-3 A).
- An edit to a locked test or an existing mock line, new dependencies, anything outside this repo, and pulling in a tier 2 or 3 item.

## Decisions up front
- Campaign D-1 (decided, A): tier 1 plus C-20 and C-22, in three releases, 0.4.0, 0.5.0 and 0.6.0.
- Campaign D-2 (decided, A): cut 1's three specs are written before S1, cut 2's at the S4 check-in and cut 3's at S7's.
- Campaign D-3 (decided, C): 16 days and 8 h a night, with no dollar caps.
- Repo D-3 (decided, A): `hawthorne fold` overnight, opt-in by `RUN_FOLD_FIXUPS`, with the plan's checks and the audit's four additions. S8 follows it.
- Repo D-2 (decided, A) shipped in 0.3.1 as C-25. Repo D-1 (decided, A: `- Stack:` bullets) is out of scope here.
- Taken as the plan's defaults, and not asked again unless a spec finds a reason: C-18 and C-19 stay in tier 1, and F-9 stays a note.
  Whether C-19's floor applies to every kit is asked in core-status-people's spec, before S6.
