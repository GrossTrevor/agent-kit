# Campaign: Tier 1 of the 0.4.0 plan, in three releases cut at the work kit's switch points

<!-- Written with the user by /moab plan, then approved by them: moab approve core-0-4-0. Moab reads the headings and
     the bullet labels below, so keep them; everything else is prose for people. -->
<!-- Planned 2026-11-26 to campaign D-1 A, D-2 A and D-3 C, the user's answers. Re-cut the same day to D-4 A (seven
     runs, day and night, by Sunday 2026-11-29 night PT; supersedes D-2), D-5 A (parallel tests/run.sh) and D-6 A.
     Re-planned 2026-11-27 at S2's check-in to D-10 A: S2's open review findings get their own day run, S2b, which
     takes Sunday night's spare; S3 to S7 each move one run later. Re-planned again 2026-11-27 at S2b's check-in to
     D-11 A and D-12 A: S2b's leftovers run as S2c, a second Friday day run, after S2b merges; S3 stays Friday night.
     Re-planned again 2026-11-27 at S2c's check-in to D-13 A: S2c's fix-round review findings (core-stamp-trust D-6 B,
     core-config-trust D-10 A) run as S2d, a third Friday day run, after S2c merges; S3 stays Friday night, later.
     Re-planned again 2026-11-29 at S5's check-in to D-14 A and D-15 A: S5's leftovers (core-status-people D-4 A, and
     release-0-5-0 T2 and T3 under its D-1 A) run as S5b, a short Sunday day run, after S5 merges NOT READY; S6 runs
     Sunday day after S5b's merge, and S7 Sunday night. -->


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

Deadline (D-4 A): every area switched on the work machine by Sunday 2026-11-29, night, Pacific time. The campaign runs
seven stages, by day and by night, with a check-in and a merge between each: Thursday afternoon S1, Thursday night S2,
Friday day S3 (with 0.4.0), Friday night S4, Saturday day S5 (with 0.5.0), Saturday night S6, Sunday day S7 (with 0.6.0).
Sunday night is the one spare run. Since D-10 A it is S2b's: Friday day S2b (S2's review fixes), Friday night S3 (with
0.4.0), Saturday day S4, Saturday night S5 (with 0.5.0), Sunday day S6, Sunday night S7 (with 0.6.0), and no spare run.
Since D-11 A, Friday day holds two runs, S2b and then S2c (S2b's leftovers); the rest is unchanged. Since D-13 A, a
third, S2d (S2c's review leftovers, about 2.5-3 h), runs Friday afternoon, and S3 starts Friday night after its merge.
Since D-14 A, Sunday day holds two runs, S5b (S5's leftovers and 0.5.0, about 3.5 h) and then S6; S7 stays Sunday night.
Since D-18 A, S7's leftovers (core-enable-personal T8 and its review, and cutting 0.6.0) run as S7b, Monday, from main
after S7 merges NOT READY. 0.6.0 is a day past the deadline.

## Definition of done
- `tests/run.sh` passes on main with every stage merged, and shellcheck ran (no "NOT RUN" line).
- `tests/test-clean.sh` passes: nothing kit-specific or personal in the tracked files (no kit, build tool, review tool, host or person from the plan's "Unblocks" columns).
- `kit-status <slug> --line` shows every task done for core-config-trust, core-stamp-trust, core-verify-kit, core-pipeline-places, core-status-people, core-hawthorne-fold, core-enable-personal, release-0-4-0, release-0-5-0 and release-0-6-0.
- `kit-status --check` reports no mismatch for any of those specs, and each spec that touches a guard, a hook or the installer has a review with the Codex second opinion and one more round, with no confirmed finding left open.
- Every new adapter key and function has a default, a row in `lib/adapter.sh` and ADAPTER.md, a line in `tests/fixtures/kit-info-*.tsv` and a value in at least one mock kit, and `tests/test-kit-info.sh` passes.
- With every new key at its default, both mock kits behave as on 0.3.2: every test file that existed at 0.3.2 passes unchanged. The stated exceptions are C-19's decide floor (it only tightens), named in CHANGELOG, C-9's refusal of raw `git rebase` in a run for every kit (it only tightens; core-hawthorne-fold brief 1 A), named in CHANGELOG, and the user's approved locked-test edits: `tests/run.sh` runs in parallel (D-5 A), three tests carry a shellcheck SC2329 directive (D-6 A), and R41's allowed list names the two new functions (core-config-trust D-2 A).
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
<!-- D-3 C: days and hours only, no dollar caps. Days and hours are D-3 A's. Under D-4 A, "a night" is one run, by day
     or by night, and the deadline (Goal) is the real limit; Days stays 16 so a spill past Sunday can still run.
     Re-planned 2026-11-30 at S6c's check-in, by the user: 10 hours a night (was 8), for S7, the last and largest stage
     (seven tasks, two reviews and release-check). -->
- Days: 16
- Hours a night: 10

## Options
<!-- UNATTENDED_NIGHTS=2 lets one night in two run without a check-in, after a clean night. Delete this line to keep 1. -->
- UNATTENDED_NIGHTS: 1

## Stages
<!-- One run each, by day or by night (D-4 A). Every stage ends in a branch the user reviews and merges; the next starts
     from the base after that. Every piece touches lib/adapter.sh, ADAPTER.md and the kit-info fixtures, so the stages
     run in order, each from main. A cut's last stage also releases it: its release spec's tasks run after the feature
     tasks, and its exit criteria are the old release stage's. Specs still to write: cut 2's (core-pipeline-places,
     core-status-people, release-0-5-0) and release-0-4-0 on Friday morning, cut 3's (core-hawthorne-fold,
     core-enable-personal, release-0-6-0) on Saturday morning, each in a worktree while a run builds. Under D-10 A,
     release-0-4-0 and core-verify-kit's plan are written while S2b runs, before S3's prep; cut 2's specs by S4's. -->

### S1: Approved config and base reads (piece a: C-1, C-20, C-22)
- Covers: core-config-trust
- Depends on: none
- Exit criteria:
  - every core-config-trust task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - on both mock kits, agent-verify, the hooks and `cfg_get` read the copy `kit_config_file` prints; exit 2 refuses with no stamp; exit 1 reads nothing; a crash or an unknown exit refuses the call and makes `kit-info health` FAIL
  - a deny list is the live file and the approved copy together, and the cached answer doesn't carry from one workspace root to another
  - `BASE_BRANCH_FALLBACKS` is tried after BASE_BRANCH and origin/HEAD; `kit_test_globs` only adds to the protected-test globs, and a crashing one refuses the edit
  - with `kit_config_file` and `kit_test_globs` undefined and `BASE_BRANCH_FALLBACKS` unset, every 0.3.2 test passes unchanged, apart from the approved R41 line in `tests/test-kit-hooks-health.sh` (core-config-trust D-2 A)
  - core-config-trust has a review with the Codex second opinion and one more round; every confirmed finding is fixed with a test, or filed as a brief

### S2: A stamp agents can't forge, and preflight from it (piece b: C-15, C-10)
<!-- D-9 A: core-config-trust T12 (S1's review round 2 fixes, D-5 B and D-6 A) runs first. S1 was planned at 7.3 h and
     measured 2.7 h; S2's plan is 6-6.6 h before T12. If the night runs long, core-stamp-trust's second review round is
     filed as a brief (core-stamp-trust plan.md, "Night"). -->
- Covers: core-config-trust: T12; core-stamp-trust
- Depends on: S1
- Exit criteria:
  - core-config-trust T12 is done (campaign D-9 A): an adapter.sh that exits or stops loading refuses the call and makes `kit-info health` FAIL (review r2 items 1 and 4); health from a linked worktree, and in a workspace, FAILs where the guards refuse (items 2 and 3); each with a new test file and a guard review round
  - every core-stamp-trust task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - only a bare `<VERIFY_CMD> fast|full` pass records the trusted stamp: piped, `cd … &&`, `; true`, `|| true`, failing and `paths` runs don't, and a Write or Edit into the trusted directory is refused
  - with `VERIFY_STAMP_TRUSTED` set, a stamp an agent wrote in the checkout doesn't satisfy the Stop gate; unset, the gate is as in 0.3.2
  - `PREFLIGHT_VERIFY=stamp` passes on a matching trusted stamp without running verify, FAILs on a stale or missing one with a numbered step, and is a `kit-info health` FAIL without `VERIFY_STAMP_TRUSTED`
  - core-stamp-trust has a review with the Codex second opinion and one more round; every confirmed finding is fixed with a test, or filed as a brief

### S2b: S2's review fixes: the trusted-stamp race, and the adapter.sh probe (pieces a and b, D-10 A)
<!-- D-10 A. Two fix tasks, one per spec, each with its own guard review (AGENTS.md: a fix round that touches a guard
     or a hook). core-config-trust T13 is that spec's D-1 A (docs/proposals/core-config-trust-review-s2-r2.md);
     core-stamp-trust T10 is that spec's D-1 A plus G1-G4 (docs/proposals/core-stamp-trust-review-s2.md). B's check
     during verify is not in it. -->
- Covers: core-config-trust: T13; core-stamp-trust: T10
- Depends on: S2
- Exit criteria:
  - core-config-trust T13 is done, with a new test file: a clean adapter.sh that defines its own `echo`, `declare` or `trap` loads and answers as on 0.3.2; a kit's EXIT trap plus a late load failure refuses, as main does; `kit-info health` in a workspace repo's linked worktree outside the workspace FAILs where the bash guard refuses
  - core-stamp-trust T10 is done, with a new test file: with `VERIFY_STAMP_TRUSTED` set, a tree swapped after verify, with the in-checkout stamp rewritten to match, records nothing and the Stop gate refuses (review finding 1's repro); with it unset, agent-verify's output is byte-identical to 0.3.2's
  - G1-G3 refuse the shapes their repros name; G4's commit messages that only mention the record hook pass, and running the hook by hand is still refused, with a case on both sides
  - `tests/run.sh` passes on both stage branches with shellcheck run
  - each fix has a guard review with the Codex second opinion; every confirmed finding is fixed with a test, or filed as a brief; the verifier calls core-config-trust and core-stamp-trust READY, or names what's left

### S2c: S2b's leftovers: the trusted-stamp race, and the probe that detects a lost race (pieces a and b, D-11 A)
<!-- D-11 A, a second day run on Friday, before S3. core-stamp-trust T10 as specced (its D-5 A: the user's locked edit
     to the pass stubs is on main first; T10's tests are commit 5c18cb7 on worktree-agent-a2ab34bd12b84138b).
     core-config-trust T14 is that spec's D-9 A (docs/proposals/core-config-trust-review-s2b-r2.md): detect a lost race
     instead of trying to win it. Campaign "Risks": once nothing fails open against main, a new spelling is a recorded
     known limit, not another round. Starts from main after S2b's merge (D-12 A). -->
- Covers: core-stamp-trust: T10; core-config-trust: T14
- Depends on: S2b
- Exit criteria:
  - core-stamp-trust T10 is done, with its new test file: with `VERIFY_STAMP_TRUSTED` set, a tree swapped after verify, with the in-checkout stamp rewritten to match, records nothing and the Stop gate refuses (review finding 1's repro); with it unset, agent-verify's output is byte-identical to 0.3.2's
  - G1-G3 refuse the shapes their repros name; G4's commit messages that only mention the record hook pass, and running the hook by hand is still refused, with a case on both sides
  - core-config-trust T14 is done, with a new test file: a kit `builtin` (function, alias, `enable -n`, `readonly -f`, a kit `unset()`) before a failed or a clean load makes `ka_call` return 99 or the answer, never 127, and the guards refuse where main refuses; a kit function that uses its own `builtin` answers as on 0.3.2; health below a nested ENABLE_MARKER in a workspace repo's linked worktree FAILs where the Hawthorne guard's kit.conf is refused
  - `tests/run.sh` passes on both stage branches with shellcheck run
  - each fix has a guard review with the Codex second opinion; every finding that fails open against main is fixed with a test, and any other is fixed or filed as a known limit; the verifier calls core-config-trust and core-stamp-trust READY, or names what's left

### S2d: S2c's review leftovers: the record-hook rule's `)`, and a pre-set KA__OK (pieces a and b, D-13 A)
<!-- D-13 A, a third day run on Friday, before S3. core-stamp-trust T11 is that spec's D-6 B and core-config-trust T15
     its D-10 A (docs/proposals/core-stamp-trust-review-s2c-r2.md, core-config-trust-review-s2c-r2.md). Each gets one
     guard review with Codex. A finding that fails open against main gets one tightening fix with a test; anything else
     is a recorded known limit for 0.4.1, not another round (D-13's "if it turns out wrong"). Starts from main after
     S2c's merge, NOT READY, as S2b's did (D-12 A). -->
- Covers: core-stamp-trust: T11; core-config-trust: T15
- Depends on: S2c
- Exit criteria:
  - core-stamp-trust T11 is done, with a new test file: the S2c fix-round review's three commit-message and echo texts that only mention the record hook after a `)` pass, a case-arm `)` and a `;;` before the hook are still refused, and every refusal on S2c's branch still holds
  - ADAPTER.md names the record-hook rule's known gaps: the 16 wrapper spellings of review finding 2, the run guard's `HW_C` wrappers (finding 3, already on main) and the ancestor rule's `rm`-only verbs (S2c's first review, finding 5)
  - core-config-trust T15 is done, with a new test file: an exported or kit-set `KA__OK` (E1, K2, K4-K6) gives 99, every other row of the review's p1-p5 and g2 tables answers as on S2c's branch, and the guards refuse where main refuses
  - ADAPTER.md and release-notes.md claim no more than the code does (review findings 2 and 3), and name the residual D2, D4 and D5 shapes
  - `tests/run.sh` passes on both stage branches with shellcheck run
  - each fix has a guard review with the Codex second opinion; every finding that fails open against main is fixed with a test, and any other is filed as a known limit; the verifier calls core-config-trust and core-stamp-trust READY, or names what's left


### S3: Kit verify modes, the workspace-root plan, evidence, and release 0.4.0 (piece c: C-2, C-3, C-4, C-5, C-18)
<!-- The fullest run of cut 1. If the planner puts it over 8 h, the check-in moves C-18 to S4 and the release still lands. -->
<!-- release-0-4-0 also carries campaign D-7 C: PROTECTED_TESTS joins tests/lib.sh's unset list (the user's locked edit at
     the check-in), and agent-verify stops leaking .kit/verify.env keys into the suite; then EXTRA_FAST_CMD goes back. -->
- Covers: core-verify-kit; release-0-4-0
- Depends on: S2d
- Exit criteria:
  - every core-verify-kit and release-0-4-0 task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - a kit mode named like a core mode is a `kit-info health` FAIL; a `user` mode refuses under `CLAUDECODE` and without a terminal; `before-config` without `user` is refused; a kit mode writes no stamp
  - on `tests/mocks/workspace`, `plan-root` runs once, before the per-repo steps, and its logs count as evidence; a module without the verb behaves as in 0.3.2
  - exit 127 on a lint step marked `may-be-missing` is SKIPPED with a summary warning, and every other exit, or the field on another kind, fails
  - ANSI-coloured test output counts as evidence; `TEST_EVIDENCE_EXTRA` only adds; `VALUE_EXCLUDE` never exempts a path from the core's `.env` or client-prefix checks; with `AUDIT_VALUES=on`, `audit` value rows are redacted, and with `off` audit is byte-identical to 0.3.2's
  - core-verify-kit has a review with the Codex second opinion, and C-2's user-only refusal one more round; every confirmed finding is fixed with a test, or filed as a brief
  - `VERSION` is 0.4.0, CHANGELOG.md's first heading is `## 0.4.0 (<date>)` and names every behaviour change, and MIGRATION.md's 0.4.0 section lists each key and function S1 to S3 added, with its default
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.4.0 tarball

### S4: In-place agents, personal specs and hand-off templates (piece d: C-6, C-7, C-8)
- Covers: core-pipeline-places
- Depends on: S3
- Exit criteria:
  - every core-pipeline-places task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - for both mock kits, `AGENT_ISOLATION=worktree`, `SPECS_TRACKED=yes` and an empty `HANDOFF_TEMPLATE` render byte-identical to 0.3.2, and `none` and `caller` render with no unknown `{{KEY}}`
  - the test guard's HEAD lock holds for an implementer running in the main checkout, and `kit-info isolation` prints worktree or none, with and without `kit_isolation`
  - `kit-status handoff <slug>` prints numbered, copy-ready steps from a template, per repo in a workspace
  - core-pipeline-places has a review with the Codex second opinion, and C-6 one more round; every confirmed finding is fixed with a test, or filed as a brief

### S5: Decision labels, workspace checks, the decide floor, and release 0.5.0 (piece e: C-11, C-12, C-19)
<!-- C-19's floor is on for every kit (a tightening): core-status-people D-1 A. core-pipeline-places T11 is S4's
     round-2 fixes (that spec's D-10 A, added at S4's check-in), and runs first, before the release. -->
- Covers: core-pipeline-places: T11; core-status-people; release-0-5-0
- Depends on: S4
- Exit criteria:
  - core-pipeline-places T11 is done, with a new test file: with `SPECS_TRACKED=no`, `kit-info specs-ignored` exits 0 only when git ignores every file under SPECS_DIR, for round 2's repros (an in-repo symlink and `link/../specs`, an absolute SPECS_DIR through a symlinked repo path, a `.gitignore` inside, `:specs`); the in-place HEAD check allows an already-committed and a resumed task; `SPECS_TRACKED=yes` is unchanged; and the fix has a guard review with the Codex second opinion, every confirmed finding fixed with a test or filed as a brief
  - every core-status-people and release-0-5-0 task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - with `USER_LABEL` unset, decision output is byte-identical to 0.3.2, and legacy `**Answer (<name>, <date>):**` and `**Status:** decided <date> (<opt>)` entries pass `--check` and show in the report
  - with `CHECK_WORKSPACE_REPOS=on`, `--check` on `tests/mocks/workspace` finds task commits per repo and reports a branch missing in one repo as a MISMATCH; `off` is as in 0.3.2
  - `hawthorne decide` refuses low confidence, an option other than the recommendation, the deferral option and an `[ask: <someone else>]`, on both mock kits
  - core-status-people has a review with the Codex second opinion, and C-19 one more round; every confirmed finding is fixed with a test, or filed as a brief
  - `VERSION` is 0.5.0, CHANGELOG.md's first heading is `## 0.5.0 (<date>)` and names every behaviour change (C-19's floor among them), and MIGRATION.md's 0.5.0 section lists each key and function S4 and S5 added, with its default
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.5.0 tarball

### S5b: S5's leftovers: the decide floor's last fixes, and release 0.5.0 (piece e, D-14 A)
<!-- core-status-people D-4 A (T10: fix round 3 as built; T12: round 2's finding 2; one guard review, round 4) and
     release-0-5-0 D-1 A (T2 and T3 after it). Runs from main after S5 merges NOT READY (D-15 A, as D-12 A did). Under
     D-13 A, only a finding that fails open against main gets a fix; anything else is a 0.5.0 known limit. -->
- Covers: core-status-people: T10 T12; release-0-5-0: T2 T3
- Depends on: S5
- Exit criteria:
  - core-status-people T10 and T12 are done, each with its new test file, and `tests/run.sh` passes on the stage branch with shellcheck run
  - `hawthorne decide` refuses round 3's R3-1 forms (`Over-confidence: high`, `over_confidence: high`, `2confidence: high`, an accented letter before the key, each with no real Confidence field) on both mock kits, and decides round 2's finding 2 forms (`A because B needs a migration`, `C-19`, `plan B`, `B-tree`) while still refusing `A or B`, `A/B` and `A, B`
  - core-status-people has round 4, a guard review of T10 and T12 with the Codex second opinion; every finding that fails open against main is fixed with a test, and any other is a known limit in release-notes.md; the verifier calls core-status-people READY, or names what's left
  - `VERSION` is 0.5.0, CHANGELOG.md's first heading is `## 0.5.0 (<date>)` and names every behaviour change (C-19's floor among them), and MIGRATION.md's 0.5.0 section lists each key and function S4 and S5 added, with its default
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.5.0 tarball

### S6: The overnight fixup fold (piece f: C-9, as repo D-3 A)
- Covers: core-hawthorne-fold
- Depends on: S5b
- Exit criteria:
  - every core-hawthorne-fold task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - on both mock kits, `hawthorne fold` folds `fixup!` commits and the tree is byte-identical before and after; it refuses the base, a dirty tree, a commit on a remote-tracking ref or another local ref, and a commit older than the branch's recorded start; a conflict or a tree difference aborts and resets to the recorded pre-fold sha; it's off by default
  - in a run, raw `git rebase` is refused, and `commit --amend` and `core.hooksPath` still are, with a case on both sides in a new contract test file
  - the fold works on git 2.43 (`rebase -i` with a no-op sequence editor), and the before and after shas are in the run JSON and the morning report
  - core-hawthorne-fold has a review with the Codex second opinion and one more round; every confirmed finding is fixed with a test, or filed as a brief

### S6b: S6's leftovers: the fold reads only a worktree's own refs (piece f, D-16 A)
<!-- core-hawthorne-fold D-3 A (T10: fix round 3 for H1 and H3, the git-dir back-pointer check, with its new test
     file; one guard review, round 4). A day run from main after S6 merges NOT READY (D-16 A, as D-15 A did). Under
     D-13 A, only a finding that fails open against main gets a fix; anything else is a 0.6.0 known limit. -->
- Covers: core-hawthorne-fold: T10
- Depends on: S6
- Exit criteria:
  - core-hawthorne-fold T10 is done with its new test file, and `tests/run.sh` passes on the stage branch with shellcheck run
  - on both mock kits, `hawthorne fold` refuses H1's layouts (a linked worktree whose `.git` file points at another worktree's git dir, or the main one) and H3's (the fold run with `GIT_DIR` set), and still folds when every worktree is intact
  - core-hawthorne-fold has round 4, a guard review of T10 with the Codex second opinion; every finding that fails open against main is fixed with a test, and any other is a known limit in release-notes.md; the verifier calls core-hawthorne-fold READY, or names what's left

### S6c: S6b's leftovers: the fold's two listings read nothing another process can unlink (piece f, D-17 A)
<!-- core-hawthorne-fold D-5 A (T12, with T11's new test file: R6-1 and R6-2's sentinel read, R6-3's and R6-4's
     release-notes lines; one narrow review, round 7). The user's locked edit to the r4 suite (R5-7's gate) is on S6b
     before it merges. A day run from main after S6b merges NOT READY (D-17 A, as D-16 A did). Under D-13 A, only a
     finding that fails open against main gets a fix; anything else is a 0.6.0 known limit. -->
- Covers: core-hawthorne-fold: T12
- Depends on: S6b
- Exit criteria:
  - core-hawthorne-fold T12 is done with its new test file, and `tests/run.sh` passes on the stage branch with shellcheck run
  - on both mock kits, `hawthorne fold` refuses R6-1's race (a concurrent deleter in the fold's `TMPDIR` while a linked worktree's ref holds the range) and R6-2's (the same deleter with an uncommitted tracked edit, which is still there afterwards), and still folds under the deleter when every worktree is intact and the tree is clean
  - core-hawthorne-fold has round 7, a narrow review of T12 with the Codex second opinion; every finding that fails open against main is fixed with a test, and any other is a known limit in release-notes.md; the verifier calls core-hawthorne-fold READY, or names what's left

### S7: Personal enable mode, and release 0.6.0 (piece g: C-13)
- Covers: core-enable-personal; release-0-6-0
- Depends on: S6c
- Exit criteria:
  - every core-enable-personal and release-0-6-0 task is done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - on scratch repos, `ENABLE_CORE_FILES=off` writes no root AGENTS.md or CLAUDE.md, and `ENABLE_PRECOMMIT=gitdir` writes no worktree file and leaves the git config unchanged
  - an existing pre-commit hook is never moved or overwritten, and `kit-info health` FAILs for that repo until the core's check is wired in
  - with the defaults, enable writes what 0.3.2 writes
  - core-enable-personal has a review with the Codex second opinion and one more round; every confirmed finding is fixed with a test, or filed as a brief
  - `VERSION` is 0.6.0, CHANGELOG.md's first heading is `## 0.6.0 (<date>)` and names every behaviour change, and MIGRATION.md's 0.6.0 section lists each key and function S6 and S7 added, with its default
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.6.0 tarball

### S7b: S7's leftovers: the notes-file task, core-enable-personal's review, and release 0.6.0 (piece g, D-18 A)
<!-- D-18 A: S7 merges NOT READY (no review yet), and the user's locked edit to tests/test-pipeline-skills.sh
     (core-enable-personal D-3 A) is on main before the prep. T8's test is already written: worktree-agent-a50cf0ef077c6e130
     (cd3cbfe, tests/test-pipeline-notes-file.sh). The reviewer reads the journal's S7 note on T4 and T6 first. Under
     release-0-6-0 D-1 A and D-2 A, a parked task or a fail-open finding parks T2 and T3; any other open finding is a
     0.6.0 known limit. -->
- Covers: core-enable-personal: T8; release-0-6-0: T2 T3
- Depends on: S7
- Exit criteria:
  - core-enable-personal T8 and release-0-6-0 T2 and T3 are done, and `tests/run.sh` passes on the stage branch with shellcheck run
  - with the default `PROJECT_NOTES_FILE`, the onboard, spec and implementer renders are byte-identical to 0.5.0's, and with the defaults enable writes what 0.3.2 writes (a one-off default enable with the v0.3.2 script, both mocks)
  - core-enable-personal has a review of T2-T8 with the Codex second opinion and one more round; every confirmed finding is fixed with a test, or filed as a brief; the verifier calls core-enable-personal READY, or names what's left
  - `VERSION` is 0.6.0, CHANGELOG.md's first heading is `## 0.6.0 (<date>)` and names every behaviour change, and MIGRATION.md's 0.6.0 section lists each key and function S6 and S7 added, with its default
  - `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.6.0 tarball

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| A stage is too big for one run: `agent-verify fast` grows with every test file | high | medium | Parallel `tests/run.sh` (D-5 A: ~4 min measured, not ~30); one piece a run; the planner's estimate at prep; the check-in splits what's left into a new stage, never a longer run. Run the next task's test-writer while fast runs (S4a lesson) |
| A stage spills past its run, and the deadline slips (D-4 A has one spare run, Sunday night) | medium | high | The first spill takes Sunday night: S2's did, as S2b (D-10 A). S2b's own spill ran the same day, as S2c (D-11 A), and S2c's as S2d (D-13 A), and S5's as S5b (D-14 A). The next one merges 0.5.0 into 0.6.0 (D-4 option C) or moves S7 to Monday and, if needed, moves C-18 out of S3; both are re-plans at a check-in |
| R40 (`tests/test-kit-rules.sh`) or a timing test flakes under parallel load | medium | low | Both machine-sensitive files run alone after the parallel batch; `TEST_JOBS=1` restores the serial run |
| Guard review rounds keep finding new spellings (core-workflow: every guard review needed another round) | high | medium | One more round is budgeted for a, b, C-2, C-6, C-19, f and g; once nothing loosens against main, spellings become recorded known limits; at most one capped round more, as S2g |
| A new key's default changes 0.3.2 behaviour on a mock kit | medium | high | Each stage has a "behaves as 0.3.2" exit check; every 0.3.2 test file is locked and must pass unchanged |
| A hook gets slower (C-1, C-15 and C-22 are read on every tool call) | medium | high | The function check runs once at adapter load, one answer is cached per file per process, and review checks for a subshell per key |
| A guard stops being fail-closed (C-1's exit table, C-15's bare-command rule, C-22's function) | low | high | Crash and unknown-exit cases refuse and FAIL health, with cases on both mock kits |
| The fold rewrites history wrongly (C-9) | low | high | Off by default; the identical-tree check; the pre-fold sha recorded, and a reset to it on any difference; refused when another ref holds a commit |
| A locked test blocks a change a spec needs | medium | medium | Specs name every locked file they would touch; the user makes the edit at the check-in before the stage (S2d lesson) |
| The work kit's needs moved since the 2026-11-23 plan | medium | medium | Cut 2's specs are written Friday morning and cut 3's Saturday morning (D-4 A), with the user, after reading what the cut 1 switch needed |
| Sandbox quirks: bwrap BROKEN, semgrep times out offline | high | low | Tests stub both (CLAUDE.local.md) |

## Rollback
Every stage is additive and every new key defaults to 0.3.2's behaviour. To undo, revert the stage merges on main newest
first (S7b back to S1) with `git revert -m 1 <merge>`, and delete the `dist/` tarballs built from them. A kit that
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
- Campaign D-2 (decided, A), superseded by D-4: cut 1's three specs were written before S1.
- Campaign D-4 (decided, A): seven runs, day and night, releases folded into S3, S5 and S7, done by Sunday 2026-11-29 night PT; cut 2's specs on Friday morning, cut 3's on Saturday morning.
- Campaign D-5 (decided, A): `tests/run.sh` runs test files in parallel (`TEST_JOBS`), the machine-sensitive ones alone.
- Campaign D-6 (decided, A): shellcheck 0.11's SC2329 and SC2154 get targeted directives.
- Campaign D-10 (decided, A): S2's open review findings run as their own stage, S2b, on Sunday night's spare run.
- Campaign D-11 (decided, A): S2b's leftovers (core-stamp-trust T10, core-config-trust T14) run as S2c, by day, before S3.
- Campaign D-12 (decided, A): S2b's two branches merge into main before S2c, NOT READY, as S2's did.
- Campaign D-13 (decided, A): S2c's fix-round review leftovers (core-stamp-trust D-6 B as T11, core-config-trust D-10 A as T15) run as S2d, by day, before S3; S2c merges first, NOT READY.
- Campaign D-14 (decided, A): S5's leftovers (core-status-people D-4 A as T10 and T12, release-0-5-0 T2 and T3 under its D-1 A) run as S5b, a short Sunday day run, then S6 the same day and S7 Sunday night.
- Campaign D-15 (decided, A): S5's three branches merge into main before S5b, core-status-people NOT READY, as D-12 A did.
- Campaign D-18 (decided, A): S7 merges into main NOT READY after its run parked T8 and the release; S7b runs T8, core-enable-personal's review and release 0.6.0 from main, after the user's locked edit (core-enable-personal D-3 A).
- Campaign D-3 (decided, C): 16 days and 8 h a night, with no dollar caps.
- Repo D-3 (decided, A): `hawthorne fold` overnight, opt-in by `RUN_FOLD_FIXUPS`, with the plan's checks and the audit's four additions. S6 follows it.
- Repo D-2 (decided, A) shipped in 0.3.1 as C-25. Repo D-1 (decided, A: `- Stack:` bullets) is out of scope here.
- Taken as the plan's defaults, and not asked again unless a spec finds a reason: C-18 and C-19 stay in tier 1, and F-9 stays a note.
  Whether C-19's floor applies to every kit is asked in core-status-people's spec, before S5.
