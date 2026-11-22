# Campaign: The workflow moves into the core

<!-- Written with the user by /moab plan, then approved by them: moab approve core-workflow. Moab reads the headings and
     the bullet labels below, so keep them; everything else is prose for people. -->

## Goal
The generic part of the spec-to-ship workflow lives in agent-kit-core instead of in one kit: the kit hooks, the
`agent-verify` driver and its modes, the pipeline's agents and skills (as templates, with the generic names of D-18),
and the install mechanics. Whatever differs by stack is a capability slot (a contract, a default where a generic one
exists, and a required choice where none does), with e2e as the first slot. After this campaign a kit is its adapter
plus stack modules. Copy-ready steps for the user (`user-steps`) ride in the first night.

Out of this campaign, because a campaign writes only in its own repo: slimming the web kit to its adapter (a separate
Hawthorne night in `web-agent-kit` after the release), and adopting the release in the work kit (D-22, done by the user).
D-18 to D-22 are in the web kit's repo decision log and stay decided here.

## Definition of done
- `tests/run.sh` passes on main with every stage merged, and shellcheck ran (no "NOT RUN" line).
- `tests/test-clean.sh` passes: nothing kit-specific or personal in the tracked files.
- `grep -rnE '/web-(spec|ship|onboard|verify|status)\b|web-(planner|test-writer|implementer|reviewer|verifier)\b' bin lib hooks skills templates rules` prints nothing.
- Every hook that moved has a blocked case and an allowed case against both mock kits (`tests/mocks/web`, `tests/mocks/workspace`).
- In a scratch repo built from `tests/mocks/web` with `E2E_FRAMEWORK` unset, `agent-verify diff` lists "e2e: no framework chosen" under Needs attention (D-20).
- `tools/make-release.sh` builds 0.3.0 from main, and `tools/sync-core.sh` of that tarball into a scratch copy of `tests/mocks/web` passes.
- The release has `MIGRATION.md`: every new adapter key with its default, the renamed commands (D-18), and the kit files a kit deletes after syncing.
- `kit-status <slug> --line` shows every task done for user-steps, core-hooks, core-verify, core-pipeline, capability-slots and core-install.

## Scope limits
- Read `~/kits/web-agent-kit` as the source of what moves; never write there or anywhere outside this repo.
- Never run `install.sh`, or `sync-core.sh` into a real kit. The kits stay on 0.2.3 until the user syncs them.
- No behaviour change to Hawthorne, Moab or kit-status: their existing tests pass unchanged.
- Guards stay fail-closed, and a kit can only add to what is forbidden (core AGENTS.md).
- New adapter keys stay parse-once and subshell-free in anything a hook runs.
- No new runtime dependencies beyond what the moved code already uses (bash, git, jq; gitleaks and semgrep where present).
- No inbox item other than 12 and 13. Item 1's Stop-gate fix moves as it is; item 14's notifications aren't touched.

## Budget
<!-- Hours a night 6 to 8 at the 2026-11-18 check-in (core-workflow D-28: A): both S3 planners put S3a near 8 h. -->
<!-- USD total 360 to 420 at the 2026-11-20 check-in (core-workflow D-32: A): preflight needs a night's $60 left, and
     S4's third night (D-31: A) would otherwise fail it. Expected real spend about $372, an estimate. -->
- Days: 10
- Hours a night: 8
- USD a night: 60
- USD total: 420

## Options
<!-- UNATTENDED_NIGHTS=2 lets one night in two run without a check-in, after a clean night. Delete this line to keep 1. -->
- UNATTENDED_NIGHTS: 1

## Stages
<!-- One night each. Every stage ends in a branch the user reviews and merges; the next starts from the base after that. -->

### S1: Copy-ready steps, and the kit hooks
- Covers: user-steps; core-hooks
- Depends on: none
- Exit criteria:
  - every user-steps and core-hooks task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - CORE-RULES.md defines the step format, and `templates/morning-actions.txt` and the core skills use it
  - the Stop gate, test guard and shell guard each have blocked and allowed cases on both mock kits, including Stop with a background subagent (passes) and SubagentStop with one (still blocks)
  - a broken guard pattern, or a guard that can't run, refuses everything and makes `kit-info health` FAIL

### S1b: core-hooks review fixes, and its wrap-up
<!-- Added at the 2026-11-15 check-in (D-16, D-18): S1 ran out of time before core-hooks' review. Stacked on S1. -->
- Covers: core-hooks: T10
- Depends on: S1
- Exit criteria:
  - core-hooks T10 is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - core-hooks has `agent-verify full` passing, a change report, a review with the Codex second opinion and a verifier's evidence file, with no confirmed finding left open
  - on both mock kits, the Stop gate blocks when `kit_changed_source` fails, and a run's guard refuses `bash -x` on a file under `ACTIONS_DIR`

### S2a: agent-verify's driver and the stack modules
<!-- S2 runs as three stages since the 2026-11-15 check-in (D-17: A): S1's 12 tasks only just fit one night. -->
<!-- Re-cut at the 2026-11-15 afternoon check-in (core-verify D-3: A): T1-T11 was about 6.8h with its wrap-up. -->
- Covers: core-verify: T1 T2 T3 T4 T5 T6 T7 T11
- Depends on: S1b
- Exit criteria:
  - core-verify T1 to T7 and T11 are done, and `tests/run.sh` passes on the stage branch
  - in a scratch repo built from `tests/mocks/web`, the core's `agent-verify fast` and `full` run, and the verify stamp they write is the one S1's Stop gate reads
  - JS is an opt-in stack module (`VERIFY_STACKS=js`), and a package with no tests is reported untested
  - the affected-package graph is a slot with the web kit's behaviour as a module, not core code

### S2b: agent-verify's formatter, scanners, diff, paths and the other modes
<!-- core-verify T24 added on 2026-11-16 (core-workflow D-21: A): the S2a review's follow-ups, core-verify D-4: A and D-6: A. -->
- Covers: core-verify: T24 T8 T12 T13 T14 T15 T16 T17 T18 T19
- Depends on: S2a
- Exit criteria:
  - core-verify T24, T8 and T12 to T19 are done, and `tests/run.sh` passes on the stage branch
  - the S2a review's finding 3 and D-4 repros (`r6-js-fast-cmd-skipped-by-test.sh`, `r3-plan-exit3-covers.sh`) now pass: `SKIP=test` still runs `JS_FAST_CMD`, and a plan that exits 3 leaves its files untested
  - in a scratch repo built from `tests/mocks/web`, the core's `agent-verify diff` and `paths` run
  - the formatter is a slot with the web kit's behaviour as a module, not core code, and its hook has a blocked and an allowed case on both mock kits
  - `agent-verify audit`, `formal` and `e2e` run against stubs, and e2e with nothing to run says "no e2e tests ran"

### S2c: agent-verify in multi-repo workspaces
<!-- core-hooks T13 added on 2026-11-15 (core-hooks D-6: A): the round-2 review's N1-N4 on the action-script rule. -->
<!-- core-verify T24 and T8 moved here from S2b on 2026-11-16 (core-workflow D-22: A): T24 parked on core-verify D-7, and T8 waits on it. -->
- Covers: core-verify: T24 T8 T9 T10 T20 T21 T22 T23; core-hooks: T13
- Depends on: S2b
- Exit criteria:
  - core-verify T24, T8, T9, T10 and T20 to T23 are done, and `tests/run.sh` passes on the stage branch
  - the S2a review's finding 3 and D-4 repros (`r6-js-fast-cmd-skipped-by-test.sh`, `r3-plan-exit3-covers.sh`) now pass: `SKIP=test` still runs `JS_FAST_CMD`, and a plan that exits 3 leaves its files untested (carried from S2b)
  - the web kit's formatter is the js module's format verb (`FORMATTERS=js`), not core code (carried from S2b)
  - core-hooks T13 is done: `.agent/review/ship/core-hooks/repro-round2.sh` prints `# fails 0`, and every core-hooks test passes unchanged
  - core-hooks T13 also has `cfg_get` read `export KEY=value` lines and trim trailing space as the driver does (core-verify D-5: A, added 2026-11-16): the S2a review's `r5-export-line-disagrees.sh` prints the same values for both
  - Python is an opt-in stack module (`VERIFY_STACKS=py`), with its own format verb, and unmanaged Python code is reported untested
  - on `tests/mocks/workspace`, agent-verify runs per repo and writes one stamp at the workspace root, and a linked worktree is verified alone with its own stamp (D-8)
  - `tests/test-clean.sh` passes, and the new files name no kit, host, person or employer

### S2d: the py module, and core-verify's wrap-up
<!-- Added at the 2026-11-17 check-in (core-workflow D-23: A): S2c left T9 parked on core-verify D-8, and T10, T22 and T23 waiting on it. -->
- Covers: core-verify: T9 T10 T22 T23
- Depends on: S2c
- Exit criteria:
  - core-verify T9, T10, T22 and T23 are done, and `tests/run.sh` passes on the stage branch
  - Python is an opt-in stack module (`VERIFY_STACKS=py`), with its own format verb, and unmanaged Python code is reported untested (carried from S2c)
  - the web mock's `VERIFY_STACKS` lines are `js` then `py`, and `tests/test-verify-js.sh` checks only the first (core-verify D-8: A)
  - core-verify has `agent-verify full` passing, a change report, a review with the Codex second opinion and a verifier's evidence file, with no confirmed finding left open
  - core-hooks' round-3 fix 9ac1151 is re-reviewed, and `kit-status --check core-hooks` no longer reports the review verdict as fix-needed
  - `tests/test-clean.sh` passes, and the new files name no kit, host, person or employer (carried from S2c)

### S2e: the py module and core-verify's wrap-up, again, and core-hooks T14
<!-- Added at the 2026-11-17 check-in (core-workflow D-24: A, core-hooks D-7: A): S2d stopped after 0.8h with T9 parked,
     because the test guard refuses agents the D-8 edit. The user applies that edit on S2d's branch before S2e. Stacked on S2d. -->
- Covers: core-verify: T9 T10 T22 T23; core-hooks: T14
- Depends on: S2d
- Exit criteria:
  - core-verify T9, T10, T22 and T23 and core-hooks T14 are done, and `tests/run.sh` passes on each stage branch
  - Python is an opt-in stack module (`VERIFY_STACKS=py`), with its own format verb, and unmanaged Python code is reported untested (carried from S2d)
  - the web mock's `VERIFY_STACKS` lines are `js` then `py`, and `tests/test-verify-js.sh` checks only the first (core-verify D-8: A, carried from S2d)
  - core-verify has `agent-verify full` passing, a change report, a review with the Codex second opinion and a verifier's evidence file, with no confirmed finding left open (carried from S2d)
  - `.agent/review/ship/core-workflow-s2c-core-hooks/repro-rereview.sh`, `repro-round3.sh` and `.agent/review/ship/core-hooks/repro-round2.sh` print `# fails 0` against core-hooks' stage branch, and against main before T13 only the 44 N4 rows loosen
  - core-hooks T13 and T14 are re-reviewed with the Codex second opinion, and `kit-status --check core-hooks` no longer reports the review verdict as fix-needed
  - `tests/test-clean.sh` passes, and the new files name no kit, host, person or employer (carried from S2d)

### S2f: core-verify's and core-hooks' S2e review follow-ups, and their re-reviews
<!-- Added at the 2026-11-17 check-in (core-workflow D-25: A): S2e left core-verify D-9 to D-12 and core-hooks D-9 for the
     user, and its review fixes un-re-reviewed. S2d and S2e are merged into main, so S2f starts from main. Before prep, the
     user amends the locked tests/test-verify-py.sh:16 and 208 (core-verify D-9: A) on S2f's core-verify branch, created from main;
     the test guard refuses agents it, and on main it would fail preflight. -->
- Covers: core-verify: T25; core-hooks: T15
- Depends on: S2e
- Exit criteria:
  - core-verify T25 and core-hooks T15 are done, and `tests/run.sh` passes on each stage branch
  - Python with no pyproject.toml anywhere but a `requirements*.txt` or `setup.py` is reported untested and py's rules load (core-verify D-9: A; the S2e review's f6 and f6b repros pass)
  - a VENDORED_PATHS entry matches the raw or the repo-relative path everywhere it is read (D-10: C), a RISK_PATHS label wins over a default rule's (D-11: A), and R2 names only the PASS and FAIL lines (D-12: A)
  - core-verify has `agent-verify full` passing, a change report, a whole-spec re-review with the Codex second opinion that covers the S2e review fixes (e814056) and T25, and a verifier's evidence file, with no confirmed finding left open; Codex's two py.sh P2s (py.sh:31-32, 158-159) are confirmed and fixed, or dismissed with a reason
  - core-hooks' four repros (`repro-round2.sh`, `repro-rereview.sh`, `repro-round3.sh`, `repro-round4.sh`) print `# fails 0` against the stage branch; the BASH_ENV residual is a recorded known limit and T14's risk line is reworded (core-hooks D-9: A)
  - core-hooks T13, T14 and the round-4 fix (08189b7) are re-reviewed with the Codex second opinion, and `kit-status --check core-hooks` no longer reports the review verdict as fix-needed
  - `tests/test-clean.sh` passes, and the new files name no kit, host, person or employer

### S2g: The last S2 round: core-hooks D-10, core-verify D-14, and one capped re-review of each
<!-- Added at the 2026-11-18 check-in (core-workflow D-26: A): S2f left core-hooks T15 parked on D-10 and both specs'
     review fixes (core-verify 2c252a3, core-hooks 4bafc2d) un-re-reviewed. The user merges both S2f branches before
     prep, so S2g starts from main. This is the last S2 round: a confirmed re-review finding that only tightens, or a
     bug with a test, is fixed in the round; anything else is filed as a brief for after the campaign. No re-review of
     the round's own fixes. S3's specs are planned at the 2026-11-19 check-in, because a run needs plans at prep. -->
- Covers: core-verify: T26; core-hooks: T15
- Depends on: S2f
- Exit criteria:
  - core-verify T26 and core-hooks T15 are done, and `tests/run.sh` passes on each stage branch
  - R31a's known limit names what N4's bare word reaches through the environment or files (BASH_ENV/ENV, PATH, exported functions, build files), a new test pins the R5-4 rows as that limit, and T14's risk line names N4 and that limit and nothing else (core-hooks D-10: A); `repro-round2.sh`, `repro-rereview.sh`, `repro-round3.sh`, `repro-round4.sh` and `repro-round5.sh` print `# fails 0` against the stage branch
  - when VENDORED_PATHS covers a whole workspace repo, `agent-verify full` prints a warning naming the repo and the scanners it skips, and still passes (core-verify D-14: A)
  - each spec has one re-review with the Codex second opinion covering its unreviewed fixes (core-verify 2c252a3 and T26; core-hooks 4bafc2d and the D-10 change), `agent-verify full` passing and a verifier's evidence file; every confirmed finding is fixed in the round with a test, or filed as a brief for after the campaign (D-26: A)
  - `tests/test-clean.sh` passes, and the new files name no kit, host, person or employer

### S3a: The e2e slot's registry, and the pipeline's agents and skills
<!-- Added at the 2026-11-18 check-in (core-workflow D-27: A): S3 held 15 tasks, more than any night has finished, so
     it splits at the order the specs already fix (core-pipeline tasks.md): capability-slots T1-T3, then core-pipeline
     T1-T7 tonight; capability-slots T4-T8 in S3b. The user merged both S2g branches, so S3a starts from main. -->
- Covers: capability-slots: T1 T2 T3; core-pipeline
- Depends on: S2g
- Exit criteria:
  - capability-slots T1 to T3 and every core-pipeline task are done, and `tests/run.sh` passes on each stage branch
  - the agent and skill templates render for both mock kits with no unknown `{{KEY}}`
  - the D-18 grep in the definition of done prints nothing
  - `E2E_FRAMEWORK=none` without `E2E_NONE_REASON`, or `custom` without `E2E_CMD`, is an error in `kit-info health`, and `kit-info slots` lists the e2e slot

### S3b: The e2e slot in agent-verify, onboarding and the templates
- Covers: capability-slots: T4 T5 T6 T7 T8
- Depends on: S3a
- Exit criteria:
  - capability-slots T4 to T8 are done, and `tests/run.sh` passes on the stage branch
  - `E2E_FRAMEWORK` unset shows "e2e: no framework chosen" under Needs attention
  - the planner, test-writer, verifier and onboard templates take e2e from the slot and render for both mock kits with no unknown `{{KEY}}`

### S3c: capability-slots D-5, and one capped re-review of S3b's fixes
<!-- Added at the 2026-11-19 check-in (core-workflow D-30: A, capability-slots D-5: A): S3b's review was NOT READY, with
     F1 and F2 parked on D-5 and the F3-F5 fixes un-re-reviewed. Stacked on S3b; the user merges S3b and S3c together.
     One round, as S2g: a confirmed re-review finding that is a bug is fixed with a test; anything else is filed as a
     brief for after the campaign. No re-review of the round's own fixes. -->
- Covers: capability-slots: T9
- Depends on: S3b
- Exit criteria:
  - capability-slots T9 is done, and `tests/run.sh` passes on the stage branch
  - the S3b review repros `repro-adapter-key-layers.sh`, `repro-additive-repo-layer.sh` and `repro-empty-override.sh` exit 0 against the stage branch, and the verifier's `deep.sh` still gives `VERIFY e2e: PASS (3 steps)`
  - capability-slots has one re-review with the Codex second opinion covering ee4617b, 5aead0d and T9, `agent-verify full` passing and a verifier's evidence file; every confirmed finding is fixed in the round with a test, or filed as a brief for after the campaign (D-30: A)
  - `tests/test-clean.sh` passes, and the new files name no kit, host, person or employer

### S4a: Install mechanics: keys, the install library and kit-info tools
<!-- Re-cut at the 2026-11-20 check-in (core-workflow D-31: A): the core-install planner put T1-T12 at about 9.2 h against
     an 8 h night (plan.md "Estimate per stage", an estimate), so S4 is three stages. S3b and S3c are merged, so S4a
     starts from main. If T10 doesn't fit, it moves to S4b ahead of T12. -->
- Covers: core-install: T1 T2 T3 T4 T5 T6 T7 T8 T9 T10
- Depends on: S3c
- Exit criteria:
  - core-install T1 to T10 are done, and `tests/run.sh` passes on the stage branch
  - `kit-info tools` reports every tool's status on both mock kits

### S4b: The installer, enable and metrics, and a review of the installer
- Covers: core-install: T11 T12 T13 T14 T15 T16
- Depends on: S4a
- Exit criteria:
  - core-install T11 to T16 are done, and `tests/run.sh` passes on the stage branch
  - the installer's end-to-end tests pass on both mock kits
  - core-install T1 to T12 have one review with the Codex second opinion; every confirmed finding is fixed in the round with a test, or filed as a brief

### S4c: Migration note and the release, and core-install's wrap-up
- Covers: core-install: T17 T18 T19 T20
- Depends on: S4b
- Exit criteria:
  - core-install T17 to T20 are done, and `tests/run.sh` passes on the stage branch
  - `MIGRATION.md`, `VERSION` 0.3.0 and its `CHANGELOG.md` entry are committed
  - `tools/make-release.sh` builds from the stage branch, and `tools/sync-core.sh` of it into a scratch copy of `tests/mocks/web` passes
  - core-install has `agent-verify full` passing, a change report, a review with the Codex second opinion covering T13 to T20 and S4b's review fixes, and a verifier's evidence file, with no confirmed finding left open

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| A hook gets slower: hooks run on every tool call | medium | high | Specs require `ka_val` (parse-once) for every key a hook reads; review checks for a subshell per key |
| A guard stops being fail-closed in the move | low | high | Blocked and allowed cases on both mock kits; broken-pattern and can't-run cases; `kit-info health` FAIL |
| The night's own guards block its work (guard fixtures naming deploy commands, existing tests locked) | high | medium | Fixtures written with the file tools; the test-edit decision (D-1) settles what may change |
| A stage is too big for one night | high | medium | S2 is split in three (D-17) and S4 in two (D-14); a stage still checkpoints, and the check-in splits what's left into a new stage, never a longer night. S1's lesson: about 12 tasks a night, with no room left for the review |
| The web kit changes while its parts are moving (items 13 and 14 are live there) | medium | medium | Freeze its hooks, verify and agents for the campaign; any fix made there goes in the journal and is ported |
| The web kit's behaviour differs from the core's copy and nobody sees it until the sync | medium | medium | Port the web kit's own tests with each part; the slimming night runs `test-hawthorne.sh` and `agent-verify fast --all` |
| The work kit has drifted in ways nobody can see from this box | medium | medium | `MIGRATION.md` lists every key and file; adoption is the user's, after the campaign |

## Rollback
Every stage is additive: the kits keep their own copies until they sync a release, and the campaign never syncs one.
To undo it, revert the stage merges on main newest first (S4c, S4b, S4a, S3c, S3b, S3a, S2g back to S2a, S1b, S1) with `git revert -m 1 <merge>`, and delete
any `dist/agent-kit-core-0.3.0.*` built from them. There is no data or installed config to restore. A kit that has
already synced 0.3.0 goes back by syncing the 0.2.3 tarball, which `core.lock` names.

## Delegation
### May decide
- Where a moved file sits inside the core, and splitting a moved script into smaller files, as long as the spec's commands and keys stay as written.
- Names of private functions and helpers, test file layout and fixtures, and message wording that keeps the web kit's meaning.
- A key's default, when the spec gives it.
### Must park
- Any adapter key, command or skill name that isn't in a spec.
- Anything that loosens a guard, or changes a hook's decision on a case the web kit's tests cover.
- Any change to Hawthorne, Moab or kit-status behaviour, or to what a run may never do, apart from D-3's one
  forbidden-list entry (core-hooks R31b, T9), which is approved up front.
- New dependencies, and anything outside this repo.
- An edit to an existing test beyond what D-1 allows.

## Decisions up front
- D-1 (decided): the test-suite files under `tests/` stay locked (`PROTECTED_TESTS` in `.kit/verify.env`); the mock
  kits' files may take additions, and changing or removing an existing mock line is parked. New cases go in new test files.
- D-2 (decided): all six specs are written and approved before S1.
- D-3 (decided, A): core-hooks' shell guard and Hawthorne's forbidden list refuse running a file under ACTIONS_DIR.
  The user approved the forbidden-list entry up front, so core-hooks T9 doesn't park.
- D-5 (decided, A): before S1 the user changes `tests/test-kit-info.sh` once, so its key lists come from
  `tests/fixtures/kit-info-*.tsv`; stages add their keys' lines there.
- D-14 (decided, A): S2 and S4 run as two stages each (S2a, S2b, S4a, S4b); six nights, USD total $360.
- Re-planned at the 2026-11-15 check-in: D-16/D-18 (decided, A) add S1b, which is core-hooks T10 and then its
  wrap-up, stacked on S1; D-17 (decided, A) splits S2 into S2a (T1–T11), S2b (T12–T19) and S2c (T20–T23). Eight
  nights in all.
- Re-planned at the 2026-11-15 afternoon check-in: D-19/D-20 (decided, A and C) finish core-hooks in the daytime
  (T11, T12, then its review) before S2a. core-verify D-2 (A) makes each of its 23 ids tests-then-code, and core-verify
  D-3 (A) re-cuts S2: S2a T1–T7 and T11, S2b T8 and T12–T19, S2c T9, T10 and T20–T23. Still eight nights.
  core-hooks D-6 (A) ships core-hooks with its round-2 review's N1-N4 known, and adds core-hooks T13 to S2c to fix
  them. T13's plan entry is written on main once core-hooks is merged, before S2c's prep.
- Re-planned at the 2026-11-16 check-in: S2b parked core-verify T24 on core-verify D-7 (decided, A: amend the six
  locked js and diff assertions), and T8 waited on it. D-22 (decided, A) moves both to the front of S2c, which carries
  S2b's failed exit criteria 2 and 4. Still eight nights.
- The specs follow the other decided questions in this log: D-4 and D-6 (`/kit-status`), D-7 (as D-5), D-8
  (workspaces), D-9 (module protocol), D-10 (guard rules), D-11 (no stamp, no gate), D-12 (`kit_tool_hint`) and D-13
  (onboard writes the agreed e2e framework).
