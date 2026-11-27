# release-0-4-0: plan

The last tasks of campaign core-0-4-0's stage S3, after every core-verify-kit task and its review rounds. It runs
Friday night, from main after S2c is merged (campaign D-11 A). Inputs: requirements.md (R1-R19, approved 2026-11-27),
design.md, tasks.md (T1-T4), core-verify-kit's plan.md ("Night", "S2b's overlap"), campaign.md (S3's section, Scope
limits, Delegation) and `moab journal core-0-4-0`.

Decisions applied: this spec's D-1 A (the four guard keys), D-2 A (the workaround comes out at S3's check-in), D-3 A
(the user's R1b patch); core-config-trust D-1 A (the test-only T1 folds into T2); campaign D-7 C. Written at S2b's
check-in, while S2c ran, so line numbers are from main at `1d0e334`; re-read `lib/verify/` after S2c merges, because
core-stamp-trust T10 changes `lib/verify/modes.sh` or `bin/agent-verify`.

Since campaign D-13 A (S2c's check-in), S3 starts from main after S2d is merged as well. S2d (core-stamp-trust T11,
core-config-trust T15) changes `lib/kit-rules.sh`, `lib/adapter.sh`, ADAPTER.md and both specs' `release-notes.md`;
T3 takes S2d's release-notes lines like S2c's (R10's sources), and re-reads ADAPTER.md's limits before MIGRATION.

## Open questions

None.

## Needs attention

1. **The user's edits are on main before S3's preflight, and no task makes them** (tasks.md, top):
   - R1: `tests/lib.sh` line 10 gains ` PROTECTED_TESTS` (D-7 C);
   - R1b: `docs/proposals/release-0-4-0-3.patch`, the release-notes checks skipped without `docs/specs/` (D-3 A);
   - R2: `.kit/verify.env`'s `EXTRA_FAST_CMD` back to `tests/run.sh`, proven with one `agent-verify fast` (D-2 A).

   If any of them is missing, T4's release-check fails `sync-core` and T2's D-7 repro may pass for the wrong reason.
   The lead checks `git log main -- tests/lib.sh` before T2.
2. **The `agent-verify` on PATH is the web kit's vendored 0.3.2** (Scope limits), so T2's driver fix never verifies
   this repo during the campaign. T2's own test calls `$CORE/bin/agent-verify` by path (AGENTS.md).
3. **T3 writes the CHANGELOG from five sources, S2c's included**: the three cut-1 specs' `release-notes.md`, this
   spec's, and R10's changes no spec holds. A `release-notes.md` line S2c adds after this plan is written still goes
   in.

## Tasks

### T2: The guard keys stop reaching repo commands (tasks.md T1 + T2)
- verify: `bash tests/test-verify-config-guard-keys.sh && agent-verify fast`
- goal: `PROTECTED_TESTS`, `BASE_BRANCH`, `SPECS_DIR` and `LOCAL_DB_HOSTS` from a repo's config never reach a command
  `run_in` starts, unless agent-verify's own environment held them; the driver and module verbs keep every key
- requirements: R3-R7. Decisions: D-1 A, campaign D-7 C
- size: M (about 140 lines: a test of about 100, about 25 in `lib/verify/`, 1 in `bin/agent-verify`, docs)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-verify-config-guard-keys.sh` (new), tasks.md T1's cases, on both mocks: the four
    keys don't reach `EXTRA_FAST_CMD` or a plan step; a sentinel key and the module's `plan` verb still see the
    config; a key from agent-verify's own environment passes through; D-7's repro (a scratch repo's built-in
    protected test is still refused from inside a step). Calls `$CORE/bin/agent-verify` by path.
  - code (implementer): `lib/verify/config.sh` (`AV_GUARD_KEYS`, `av_guard_env_init`), `lib/verify/run.sh`
    (`av_guard_unexport` in `run_in`, design §1), `bin/agent-verify` (one call line), ADAPTER.md ("Repo config keys",
    R7), `docs/specs/release-0-4-0/release-notes.md` (new: its CHANGELOG lines).
- deps: core-verify-kit T4 (`bin/agent-verify`) and T8 (`lib/verify/run.sh`), merged earlier the same night.
- before committing: `tests/test-verify-core.sh` and `tests/test-verify-scan.sh` (they pin R5),
  `tests/test-verify-stacks.sh`, `tests/test-verify-modes.sh`, `tests/test-verify-graph.sh`, `tests/test-slots.sh`,
  and core-verify-kit's `tests/test-verify-plan-root.sh` and `tests/test-verify-kit-modes.sh`, all unchanged.
- risk: medium. It's the driver's step environment, not a hook (R6: no hook and no `cfg_get` changes). The stage's
  wrap-up reviews it with the Codex second opinion. A finding that only tightens is fixed with a test.

### T3: VERSION, CHANGELOG and MIGRATION for 0.4.0 (tasks.md T3)
- verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-clean.sh && agent-verify full`
- goal: the repo describes 0.4.0: VERSION, a `## 0.4.0 (<date>)` entry naming every behaviour change of S1 to S3
  (S2b and S2c included), and MIGRATION's `## 0.3.2 to 0.4.0`
- requirements: R8-R14. Decisions: campaign D-5 A, D-6 A, D-7 C; core-config-trust D-2 A; core-stamp-trust D-5 A;
  D-3 A (each locked-test edit is named in the "Tests:" bullet)
- size: M (about 120 lines of docs)
- milestones: none
- owns: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`.
- deps: T2, and every core-config-trust, core-stamp-trust and core-verify-kit task (all merged by then).
- before committing: read each `release-notes.md` bullet against the entry; diff `KA_KEYS` and `KA_FUNCTIONS`
  against `git show 5107c87:lib/adapter.sh` and find each in MIGRATION's section (R13); read every added line for
  kit, person, host and cloud names (R14). The date is `date -u +%F` on the commit.
- risk: low for code, high for the release: a missed key fails `tests/test-migration.sh`, and a missed behaviour
  change misleads every kit that syncs 0.4.0.

### T4: The release check and the tarball (tasks.md T4)
- verify: `tools/release-check.sh` prints `release-check: PASS 0.4.0`, then `tools/make-release.sh` prints the sha256 of
  `dist/agent-kit-core-0.4.0.tar.gz`
- goal: 0.4.0 builds, syncs into a scratch mock kit, installs under a scratch HOME and enables a scratch repo, all from a
  scratch clone of the release commit
- requirements: R15-R17. Decisions: D-3 A (R1b is what lets `sync-core` pass)
- size: S (no committed files; `dist/` is ignored)
- milestones: none
- owns: nothing committed. The tarball's path and sha256 go in the journal: `moab journal core-0-4-0 add lesson`.
- deps: T3, committed.
- before committing: nothing to commit. Start `tools/release-check.sh` in the background (AGENTS.md: its sync runs the
  release's whole `tests/run.sh`, measured at 5.5 min wall). Never `--force`; never sync, install, tag or push (R17).
- risk: low. It writes only in scratch directories. A FAIL is reported with its log, not worked around.

## S3 exit criteria for release-0-4-0, and what proves each

| # | criterion (campaign.md, S3) | proved by |
|---|---|---|
| 1 | every task done; tests/run.sh passes with shellcheck run | each task's verify; T3's `agent-verify full` |
| 7 | VERSION 0.4.0; CHANGELOG's first heading `## 0.4.0 (<date>)` naming every behaviour change; MIGRATION's 0.4.0 section lists each key and function S1-S3 added, with its default | T3, `tests/test-release-files.sh` and `tests/test-migration.sh` |
| 8 | `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the tarball | T4 |

## Night

The estimates are core-verify-kit's plan.md "Night" rows for release-0-4-0 (S1 and S2's measured figures): T2 with
T1's tests 30 min, T3 40 min, T4 30 min, the wrap-up 45 min, about 2.4 h of S3's 7.3 h. They run last, so an overrun
cuts T4 first (core-verify-kit D-2 A); the morning can pick it up.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | M | - | - | The four guard keys stop reaching run_in commands; module verbs keep every key (tasks.md T1 + T2) |
| T3 | M | T2 | - | VERSION 0.4.0, CHANGELOG's 0.4.0 entry, MIGRATION's 0.3.2 to 0.4.0 section |
| T4 | S | T3 | - | release-check PASS 0.4.0 and the tarball, in scratch directories only |

Critical path: T2 → T3 → T4, all of it. T2 also waits on core-verify-kit's T4 and T8, which run earlier the same night.

```mermaid
graph TD
  V["core-verify-kit T4, T8 (S3)"] --> T2["T2 guard keys (M)"]
  T2 --> T3["T3 release files (M)"]
  T3 --> T4["T4 release-check and tarball (S)"]
```
