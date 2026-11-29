# release-0-5-0: plan

The last tasks of campaign core-0-4-0's stage S5, after core-pipeline-places T11 and every core-status-people task,
and after both specs' review rounds. Inputs: requirements.md (R1-R12, approved 2026-11-29 with T3's change),
design.md, tasks.md (T1-T3), core-status-people's plan.md ("Settled", "Night"), core-pipeline-places's plan.md (T11),
campaign.md (S5's section, Scope limits, Delegation) and `moab journal core-0-4-0`. Modelled on release-0-4-0's plan.

Decisions applied: core-status-people D-1 A (C-19's floor is on for every kit: the CHANGELOG names it a tightening);
core-pipeline-places D-10 A (T11's fixes are in 0.5.0) and D-2 A (the user's locked-test edit in S4, named in the
"Tests:" bullet); release-0-4-0 D-4 A (the release branch stacks on the specs it releases). Line numbers are from main
at `4cc7cfc`.

## Open questions

None.

## Needs attention

1. **This spec's branch is stacked** (core-status-people plan.md, Settled): the lead cuts
   `ship/core-0-4-0-s5-release-0-5-0` from `ship/core-0-4-0-s5-core-status-people`, which is itself on
   `ship/core-0-4-0-s5-core-pipeline-places`. So the release holds all of S5, and release-check builds that.
   - `--check`'s subject evidence can't tell this spec's `feat(T2)` from core-status-people's on a stacked branch
     (`lib/status/check.sh:21-26`). The lead checks the release's T2 commit by hand.
2. **T3 runs only after the last review round** (requirements.md, as changed at S4's check-in). In Hawthorne's order
   this spec's own wrap-up (review and verifier) comes after T3. So:
   - the lead reviews T2's commit (reviewer and Codex, docs only) before `hawthorne task release-0-5-0 T3 start`. Any fix
     goes in before T3;
   - the wrap-up after T3 is the verifier, plus a re-read of that review. T3 commits nothing, so there's no new diff;
   - a fix that still lands after the tarball goes in the journal and the evidence: the tarball is stale, and the user
     rebuilds it (tasks.md T3). Never `--force`.
3. **The 0.4.0 baseline for R6 is `47e2c77`** (main with 0.4.0 merged, S4's start). Its `lib/adapter.sh` is the same as
   at the release commit `4534308`. The diff is `git show 47e2c77:lib/adapter.sh` against the branch's.
4. **The CHANGELOG has two sources, and each has Known limits:**
   - `docs/specs/core-pipeline-places/release-notes.md` (C-6, C-7, C-8, T11's lines, and its Known limits, finding 5
     included);
   - `docs/specs/core-status-people/release-notes.md` (C-11, C-12, C-19).

   0.4.0's entry gathered its limits in a **Known limits** block (`CHANGELOG.md:137`), and 0.5.0 does the same.
5. **The `agent-verify` on PATH is the web kit's vendored 0.3.2** (Scope limits). T2's `agent-verify full` checks this
   repo with it, as every stage has.

## Tasks

### T1: The vendored-copy check (tasks.md T1)
- verify: `agent-verify fast`
- goal: every `tests/*.sh` that reads `docs/specs/` passes in a copy of the core without `docs/specs/`, as a kit's
  vendored `core/` is, or each one that fails is a brief for the user's edit
- requirements: R8, R11, R12
- size: S (nothing committed, unless a failure needs a proposal)
- milestones: M2
- owns: nothing committed. A failure is written up as `docs/proposals/release-0-5-0-<n>.md` (a decision brief, for the
  user's locked-test edit), which the lead files.
- steps, one plain command each (journal: a run's gate refuses compound commands), on the stacked ship branch with a
  clean tree:
  1. `grep -l 'docs/specs/' tests/*.sh` lists the candidates (17 on `4cc7cfc`, and more after S5's new tests). Many only
     name `docs/specs/` in a scratch repo; each is still run.
  2. `git archive --format=tar -o "$TMPDIR/vendored-check.tar" HEAD`.
  3. `mkdir -p "$TMPDIR/vendored-check"`, then `tar -xf "$TMPDIR/vendored-check.tar" -C "$TMPDIR/vendored-check"`.
  4. `rm -r "$TMPDIR/vendored-check/docs/specs"`.
  5. `bash "$TMPDIR/vendored-check/tests/<file>"` for each candidate, noting each exit.

  This differs from design's `cp -R` into `.agent/tmp/vendored-check/`, on purpose (Delegation, "May decide": where
  things sit):
  - `cp -R` of the checkout into its own `.agent/tmp/` copies the copy into itself;
  - a copy inside the checkout sits under its git repo, which a vendored `core/` in someone else's repo doesn't have
    in the same way (AGENTS.md: tests must not need this repo's git history);
  - `git archive` gives exactly the committed tree, as the release tarball does.
- deps: none in this spec. It runs after core-status-people's wrap-up (spec order, and the stacked branch).
- before committing: nothing to commit. A locked file that fails is never changed in the run (R12); T2 waits on the
  brief.
- risk: low. It writes only under `$TMPDIR`.

### T2: VERSION, CHANGELOG and MIGRATION for 0.5.0 (tasks.md T2)
- verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-clean.sh && agent-verify full`
- goal: the repo describes 0.5.0: VERSION, a `## 0.5.0 (<date>)` entry naming every behaviour change of S4 and S5, and
  MIGRATION's `## 0.4.0 to 0.5.0`
- requirements: R1-R7, R11, R12. Decisions: core-status-people D-1 A, core-pipeline-places D-2 A and D-10 A
- size: M (about 130 lines of docs)
- milestones: M2
- owns: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`.
- what goes in:
  - `VERSION`: `0.5.0`;
  - `CHANGELOG.md`: `## 0.5.0 (<date -u +%F on the commit>)` above `## 0.4.0 (2026-11-28)`, with no `## Unreleased`
    (R2). Then:
    - R4's paragraph: the keys `AGENT_ISOLATION`, `SPECS_TRACKED`, `HANDOFF_TEMPLATE`, `USER_LABEL` and
      `CHECK_WORKSPACE_REPOS`; the function `kit_isolation`; the commands `kit-info isolation`, `kit-info specs-ignored`
      and `kit-status handoff`; the `[ask: <who>]` tag. Each defaults to 0.4.0's behaviour, apart from C-19's floor.
      It links MIGRATION.md;
    - piece d's bullets (C-6, C-7, C-8, then T11's R27-R30), from core-pipeline-places's release notes;
    - piece e's bullets, C-19 first and named as a tightening for every kit (D-1 A), then C-11 and C-12;
    - a **Known limits** block, from both release notes' Known limits;
    - "Tests:": every new test file of S4 and S5 by name, and the user's locked-test edit at S4's check-in
      (core-pipeline-places D-2 A: five template names added to three locked tests). S5 made no locked edit, unless T1
      found one;
  - `MIGRATION.md`: `## 0.4.0 to 0.5.0` after `## 0.3.2 to 0.4.0` (`:247`), lists only (R5): the sync step; "New keys"
    with defaults; "New functions, commands and tags"; "What a kit does to use them" (a `HANDOFF_TEMPLATE` file,
    `.git/info/exclude` for personal specs, `kit_isolation` for `caller`); "What behaves differently" (C-19's floor
    first).
- deps: T1. Since S5's check-in (release D-1 A, campaign D-14 A): it runs in S5b, after core-status-people T12 and
  its round-4 guard review, with that spec's release notes as they stand then.
- before committing:
  - read every release-notes bullet against the entry, and keep each one's behaviour (R3);
  - diff `KA_KEYS` and `KA_FUNCTIONS` against `git show 47e2c77:lib/adapter.sh`, and find each new one in MIGRATION's
    section (R6, Needs attention 3);
  - read every added line for kit, person, host and cloud names (R7). `USER_LABEL`'s example is `demo-user`;
  - the date is `date -u +%F` on the commit.
- risk: low for code, high for the release: a missed key fails `tests/test-migration.sh`, and a missed behaviour change
  misleads every kit that syncs 0.5.0.

### T3: The release check and the tarball (tasks.md T3)
- verify: `tools/release-check.sh` prints `release-check: PASS 0.5.0`, then `tools/make-release.sh` prints the sha256
  of `dist/agent-kit-core-0.5.0.tar.gz`
- goal: 0.5.0 builds, syncs into a scratch mock kit, installs under a scratch HOME and enables a scratch repo, all from a
  scratch clone of the release commit; then the tarball is built once, after the last review round
- requirements: R9, R10, R11
- size: S (no committed files; `dist/` is ignored)
- milestones: M2
- owns: nothing committed. The tarball's path and sha256 go in the journal (`moab journal core-0-4-0 add lesson`) and
  in the evidence.
- deps: T2, committed, and T2's review done with its fixes in (Needs attention 2).
- before committing: nothing to commit.
  - Start `tools/release-check.sh` in the background (AGENTS.md: its sync runs the release's whole `tests/run.sh`; S3
    measured 5.5 min wall).
  - Only on PASS, run `tools/make-release.sh`.
  - Never `--force`. Never sync, install, tag or push (R10).
  - `hawthorne task … done` takes `agent-verify fast`'s summary line from the ship branch, unchanged by T3.
- risk: low. It writes only in scratch directories and `dist/`. A FAIL is reported with its log's tail, and the stage
  is NOT READY. It's never worked around.

## S5's exit criteria for release-0-5-0, and what proves each

| # | criterion (campaign.md, S5) | proved by |
|---|---|---|
| 2 | every release-0-5-0 task done; `tests/run.sh` passes with shellcheck run | each task's verify; T2's `agent-verify full` |
| 7 | VERSION 0.5.0; CHANGELOG's first heading `## 0.5.0 (<date>)` naming every behaviour change, C-19's floor among them; MIGRATION's 0.5.0 section lists each key and function S4 and S5 added, with its default | T2, `tests/test-release-files.sh` and `tests/test-migration.sh`; the `47e2c77` diff (R6) |
| 8 | `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.5.0 tarball | T3 |

The numbers are core-status-people plan.md's table, which has the stage's other rows.

## Night

These figures are measured: S3's release-0-4-0 tasks took 24, 15 and 12 min, and release-check about 5.5 min wall
(journal). They are part of core-status-people plan.md's "Night" (the 95-min row):

| step | estimate |
|---|---|
| T1 vendored-copy check (S; about 20 files, each under a minute) | 15 min |
| T2 release files and `agent-verify full` (M) | 30 min |
| the review of T2, before T3 (docs only, reviewer and Codex) | 15 min |
| T3 release-check in the background, then make-release (S) | 20 min |
| the wrap-up: the verifier | 15 min |
| **total** | **about 1.6 h** |

They run last, so an overrun cuts T3 first, which the morning can run. T1 and T2 come before it. The
budget protects core-status-people's C-19 round, never the release.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | M2 | Vendored-copy check: every test reading docs/specs passes in a core copy without docs/specs |
| T2 | M | T1 | M2 | VERSION 0.5.0, CHANGELOG's 0.5.0 entry, MIGRATION's 0.4.0 to 0.5.0 section |
| T3 | S | T2 | M2 | release-check PASS 0.5.0 and the tarball, after the last review round, in scratch directories only |

Critical path: T1 → T2 → T3, all of it. The spec as a whole waits on core-pipeline-places T11 and every
core-status-people task, and on both specs' wrap-ups: the spec order in the run, and the stacked branch (Needs
attention 1). `kit-status` can't hold a dependency on another spec's task, so the index shows none.

```mermaid
graph TD
  P["core-pipeline-places T11 + guard round"] -.-> C["core-status-people T2-T8 + review + C-19 round"]
  C -.-> T1["T1 vendored-copy check (S)"]
  T1 --> T2["T2 release files (M)"]
  T2 --> RV["review of T2, fixes in"]
  RV --> T3["T3 release-check and tarball (S)"]
  T3 --> V["wrap-up: verifier"]
```
