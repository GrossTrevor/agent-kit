# release-0-4-0: cut 1's release, and the verify config that leaks into the suite

The last tasks of campaign core-0-4-0's stage S3, after core-verify-kit's. They release cut 1 (pieces a, b and c:
core-config-trust, core-stamp-trust, core-verify-kit) as 0.4.0, and carry campaign D-7 C. Modelled on core-0.3.1's
release task (its R25-R28) and the 0.3.2 release commit (`140b7f9`).

**Status:** draft, waiting on the user's approval.

**Open decisions** (briefs in `docs/proposals/`, written in a linked worktree while S2b ran; the user files them at
S3's check-in):
- `docs/proposals/release-0-4-0-1.md`: which config keys stop reaching the commands agent-verify runs? (blocks T2.)
  The spec is written to its recommendation, A: the four keys the kit hooks read from repo config.
- `docs/proposals/release-0-4-0-2.md`: does the `EXTRA_FAST_CMD` workaround come out at S3's check-in, or after S3
  merges? (blocks S3 preflight's command line, not a task.) The spec is written to A: at the check-in.
- `docs/proposals/release-0-4-0-3.md`: release-check fails on main today, because two locked S1/S2 tests read
  `docs/specs/`, which a release doesn't ship. Does the user apply `docs/proposals/release-0-4-0-3.patch` at the
  check-in? (blocks T4.) **There's no safe default:** without it, R15 can't pass. The spec is written to A.

**Already decided:** campaign D-7 C (the user's `tests/lib.sh` edit, plus an agent-verify fix in this release), D-5 A
(parallel `tests/run.sh`), D-6 A (shellcheck 0.11 directives), D-10 A (S2b before S3), core-config-trust D-2 A (R41's
allowed list). Checked with `kit-status decision list core-0-4-0`; release-0-4-0 has no log yet.

## Context

**The problem.** Cut 1's three specs are built (S1, S2, S2b) or building tonight (S3), and each kept its CHANGELOG lines
in its own `release-notes.md`, because `tests/test-release-files.sh` (R54) allows no `## Unreleased` heading. Nothing
yet turns them into a release: VERSION is `0.3.2`, CHANGELOG.md's first heading is `## 0.3.2 (2026-11-26)`, and
MIGRATION.md has no 0.4.0 section. Some changes since 0.3.2 belong to no spec, so no `release-notes.md` holds them:
- `tests/run.sh` runs files in parallel (D-5 A, `fd8a132`);
- the shellcheck 0.11 directives (D-6 A, `fd8a132` and `2e49571`).

**The verify-config leak (D-7).** The agent-verify that checks this repo is the web kit's vendored 0.3.2
(`~/.local/share/web-agent-kit/core`). The campaign keeps it on 0.3.2 until the campaign closes (Scope limits).
- Its loader exports every repo config key to the commands it runs (`lib/verify/config.sh:80-84`).
- `EXTRA_FAST_CMD` runs through `run_in`, which is `bash -c` (`lib/verify/run.sh:75`).
- `cfg_get` lets an environment value win over a repo's own file (`lib/common.sh:128`), and so does `av_load_config`.
- So this repo's `PROTECTED_TESTS` reaches every scratch kit the suite builds, and 17 test files fail (D-7's context).
- The user's local `EXTRA_FAST_CMD="env -u PROTECTED_TESTS tests/run.sh"` works around it today.

Two things follow:
- **The `tests/lib.sh` line fixes this repo.** The fix in this repo's `bin/agent-verify` reaches a kit only once the
  kit syncs 0.4.0. The suite is still run by 0.3.2's driver until then, so the `tests/lib.sh` unset line is what lets
  the workaround come out.
- **Not every key can stop reaching a step.** The locked `tests/test-verify-core.sh` R6/R8 block (from line 276)
  pins that an `EXTRA_FAST_CMD` step sees `FAKE_IDS`, `IDENTIFIER_PATTERNS`, `VENDORED_PATHS`, `DIFF_CMD` and
  `E2E_CMD`. The locked `tests/test-verify-scan.sh` ENV_FALLBACK case (from line 466) pins `DEMO_FB_CFG`. So "config
  doesn't leak into the suite" can't mean every key without locked-test edits. Brief 1 asks which.

**Who uses it:** the user, who syncs 0.4.0 into a kit after the campaign; kit authors reading CHANGELOG and MIGRATION;
any kit whose own test suite runs the core's hooks on scratch repos.

**Why now:** the work kit's hooks and agent-verify switches (its D-6, D-7) wait on 0.4.0 (campaign Goal), and S3 is
cut 1's last stage.

## Requirements

### The user's locked edit (D-7 C), at S3's check-in
- R1. `tests/lib.sh` line 10 SHALL read exactly
  `unset KIT_ADAPTER CLAUDECODE HERDR_ENV SPECS_DIR BASE_BRANCH CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_NOTIFY TMUX PROTECTED_TESTS`
  (today's line with ` PROTECTED_TESTS` appended). It is the user's edit, on main, before S3's preflight. No other line
  of `tests/lib.sh` changes, and no agent makes it.
- R1b. `tests/test-kit-info-config-trust.sh` (its R26 block, lines 249-252) and `tests/test-kit-info-stamp-trust.sh`
  (lines 202-208) SHALL check their spec's `release-notes.md` only when `$CORE/docs/specs` exists. Otherwise each
  prints `# SKIP` with the reason. The CHANGELOG `## Unreleased` check stays unconditional. It is the user's edit at
  the check-in, exactly `docs/proposals/release-0-4-0-3.patch` (brief 3), because a vendored copy has no
  `docs/specs/` (export-ignore, R55).
- R2. WHEN R1 is on main THE user SHALL take the workaround out of their local `.kit/verify.env`: `EXTRA_FAST_CMD`
  goes back to `tests/run.sh`. `agent-verify fast` on main SHALL then pass, still on the vendored 0.3.2 driver
  (brief 2 says when).

### agent-verify stops leaking guard keys (D-7 C)
- R3. THE driver SHALL hold a fixed list of guard keys: `PROTECTED_TESTS`, `BASE_BRANCH`, `SPECS_DIR` and
  `LOCAL_DB_HOSTS`. These are the repo config keys a kit hook reads with `cfg_get`, where an environment value wins
  (`lib/kit-common.sh:320`, `hooks/kit-guard-bash.sh:133`, `lib/common.sh`'s `base_branch`; brief 1, A).
- R4. WHEN agent-verify runs a repo command through `run_in` THE command's environment SHALL NOT hold a guard key that
  agent-verify's own environment didn't hold when it started. That covers `EXTRA_FAST_CMD`, every plan-line step, the
  e2e command and core-verify-kit's `plan-root` steps.
- R5. [PROPERTY] THE driver's own shell SHALL keep every loaded key. Module verbs run through `av_call` SHALL still get
  the exported repo config (ADAPTER.md, "Stack modules"). A kit mode's script SHALL get it too (core-verify-kit R2).
  Every key that isn't a guard key SHALL reach a step as in 0.3.2. A guard key that was in agent-verify's environment
  when it started SHALL reach the step as in 0.3.2.
- R6. [PROPERTY] The fix SHALL change no hook and no `cfg_get`, so a hook Claude Code runs decides as in 0.3.2. Only
  the commands agent-verify starts stop inheriting the outer repo's guard keys. A hook one of them runs on another
  repo then reads that repo's own files, which is the D-7 repro's fix.
- R7. ADAPTER.md's "Repo config keys" section SHALL say which keys a step's command doesn't inherit, and why. CHANGELOG
  SHALL name it as a behaviour change (R10).

### Release files
- R8. VERSION SHALL be `0.4.0`.
- R9. CHANGELOG.md's first `## ` heading SHALL be `## 0.4.0 (<date>)`, where the date is the release commit's UTC date
  (`date -u +%F`), with no `## Unreleased` heading anywhere. The locked `tests/test-release-files.sh` SHALL pass
  unchanged.
- R10. THE 0.4.0 entry SHALL name every behaviour change of S1, S2, S2b and S3. It is built from:
  - `docs/specs/core-config-trust/release-notes.md`, `docs/specs/core-stamp-trust/release-notes.md` and
    `docs/specs/core-verify-kit/release-notes.md`, every bullet's behaviour kept, S2b's lines included. Wording may be
    tightened.
  - the changes no spec holds: parallel `tests/run.sh` and `TEST_JOBS` (D-5 A), the shellcheck 0.11 directives
    (D-6 A), and R3-R5.
  - a closing "Tests:" bullet naming the new test files by spec, and every locked-test edit made with the user's
    approval, each with its decision: `tests/run.sh` (D-5 A), the three SC2329 directives (D-6 A),
    `tests/test-kit-hooks-health.sh`'s R41 line (core-config-trust D-2 A), `tests/lib.sh` (D-7 C), and any S3's
    check-in approves.
- R11. THE entry SHALL open with a short paragraph, as 0.3.2's does: what cut 1 adds, that every new key and function
  defaults to 0.3.2's behaviour, and a link to MIGRATION.md. Its first lines SHALL list the interface:
  - the keys `BASE_BRANCH_FALLBACKS`, `VERIFY_STAMP_TRUSTED`, `PREFLIGHT_VERIFY`, `VERIFY_KIT_MODES`,
    `TEST_EVIDENCE_EXTRA`, `VALUE_EXCLUDE` and `AUDIT_VALUES`;
  - the functions `kit_config_file` and `kit_test_globs`;
  - the hook `hooks/kit-record-verify.sh`;
  - the module verb `plan-root` and the plan-line field `may-be-missing`.
- R12. MIGRATION.md SHALL gain a `## 0.3.2 to 0.4.0` section after `## 0.3.1 to 0.3.2`, holding:
  - one line per key above with its default exactly as `KA_KEYS` holds it (`(none)` for empty), and one line per
    function, verb and field, with what it does when undefined or absent;
  - the sync command as a copy-ready step, as 0.3.2's section has it;
  - when a kit re-runs its installer: the record-verify hook is registered only by an install with `VERIFY_STAMP` set
    (`hooks/kit-hooks.json`), so a kit installs again before it sets `VERIFY_STAMP_TRUSTED`;
  - the behaviour changes in brief, CHANGELOG having each in full.
  Lists, not tables, so the locked `tests/test-migration.sh` reads no new key rows. That test SHALL pass unchanged.
  The `(0.4.0)` rows S1 to S3 added to `## New adapter keys` and `## New adapter.sh functions` stay as they are.
- R13. [PROPERTY] Every `KA_KEYS` key and `KA_FUNCTIONS` name that 0.3.2's `lib/adapter.sh` (`5107c87`) lacks SHALL
  appear in R12's section. One that S3 adds beyond R11's list goes in too.
- R14. Nothing kit-specific (AGENTS.md): no kit, person, employer, host or cloud-provider name in any line this
  release adds. The plan's item ids (C-1 …) may appear, as 0.3.1's entry has them. `tests/test-clean.sh` SHALL pass.

### Release check and tarball
- R15. WHEN the release commit is on the stage branch THE lead SHALL run `tools/release-check.sh` in the background,
  and it SHALL print `release-check: PASS 0.4.0 (<n> files, sha256 <sum>)`.
- R16. THEN `tools/make-release.sh` SHALL build `dist/agent-kit-core-0.4.0.tar.gz` and its `.sha256` from that commit,
  in the stage's checkout. `dist/` is ignored (`.gitignore:1`), so nothing is committed, and the sha256 goes in the
  morning report.
- R17. [PROPERTY] Nothing SHALL sync the release into a kit, run `tools/kit-install.sh` for real, tag, push or publish.
  Nothing is written under `~/kits/web-agent-kit`, `~/.local/share/web-agent-kit` or any other kit (campaign Scope
  limits).

### Every task
- R18. As core-config-trust R27 to R29: new test files only, mode 100755, `shellcheck -x -S style` clean from the repo
  root, no run of twelve digits, calling the core by path (`$CORE/bin/agent-verify`), on both mocks where the code
  reads the adapter.
- R19. Locked files this spec touches, all listed here:
  - **Edited, by the user only:** `tests/lib.sh` (R1); `tests/test-kit-info-config-trust.sh` and
    `tests/test-kit-info-stamp-trust.sh` (R1b, brief 3).
  - **Must pass unchanged:** `tests/test-release-files.sh`, `tests/test-migration.sh`, `tests/test-kit-info.sh`,
    `tests/test-clean.sh`, `tests/test-verify-core.sh` (its R6/R8 env block pins R5), `tests/test-verify-scan.sh` (its
    ENV_FALLBACK case), `tests/test-verify-stacks.sh`, `tests/test-verify-modes.sh`, `tests/test-verify-graph.sh`,
    `tests/test-slots.sh` and every other existing `tests/test-verify-*.sh`.

## What changes, and what must not

Changes:
- `lib/verify/config.sh` and `lib/verify/run.sh` (`run_in`), after core-verify-kit T8 has changed `run.sh`;
- `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, ADAPTER.md's "Repo config keys";
- one new test file;
- `tests/lib.sh` line 10, and the two release-notes blocks of R1b, by the user.

Must not change:
- the hooks and `lib/common.sh`'s `cfg_get`, so a hook's decision doesn't change (R6);
- `lib/adapter.sh`'s `KA_KEYS` and `KA_FUNCTIONS`: this release adds no key or function;
- any locked test other than R1's and R1b's, and the mocks;
- every kit, and the vendored core in `~/.local/share/web-agent-kit` (R17).

## Out of scope
- Syncing 0.4.0 into the web kit or the work kit, tagging, pushing and publishing: the user's, after the campaign
  (campaign Scope limits).
- Stopping the remaining keys from reaching a step (brief 1, B), and making `cfg_get` ignore the environment for a
  guard key. That one would change a hook's decision.
- MIGRATION.md's title (`# Moving a kit to agent-kit-core 0.3.0`), which names the release a kit adopts first.
- 0.5.0's and 0.6.0's release files (release-0-5-0, release-0-6-0).

## Milestones

The dates are the campaign's own schedule (D-4 A, re-planned by D-10 A: S3 is Friday night), not new ones.

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, briefs 1-3 answered, R1 and R1b on main, and release-0-4-0's plan.md written (S3's check-in) | 2026-11-27 |
| M2 | Every release-0-4-0 task done on S3's stage branch; release-check PASS 0.4.0 and the tarball built (S3's morning report) | 2026-11-28 |
| M3 | The user has merged S3, and 0.4.0's tarball is rebuilt or kept from the release commit | none |
| M4 | The user has synced 0.4.0 into a kit (after the campaign closes) | none |
