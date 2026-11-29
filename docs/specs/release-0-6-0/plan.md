# release-0-6-0: plan

The last tasks of campaign core-0-4-0's stage S7, after every core-enable-personal task and that spec's review rounds.
S6 (core-hawthorne-fold) is merged to main before S7's prep (campaign.md, S7: "Depends on: S6"). Inputs:
requirements.md (R1-R12), design.md, tasks.md (T1-T3), campaign.md (S7's section, Definition of done, Scope limits,
Delegation), `moab journal core-0-4-0`, both cut 3 specs (core-hawthorne-fold, core-enable-personal: requirements.md,
tasks.md, decisions.md), and 0.5.0's review, docs/proposals/release-0-5-0-review-s5b-t2.md. Modelled on
release-0-5-0's plan.

Decisions applied: core-hawthorne-fold D-1 A (raw `git rebase` refused in a run for every kit: the CHANGELOG names it a
tightening) and D-2 A (the fold refuses a range with a merge, so it works in place only); core-enable-personal D-1 A
(the user's `ADDED_060` edit to three locked tests before S7's prep, named in the "Tests:" bullet); release-0-4-0 D-4 A
(the release branch stacks on the spec it releases). Line numbers are from main at `060f3d2` (0.5.0 merged).

## Open questions

None. **D-1** (filed in `release-0-6-0`'s decisions.md) is decided A by the user at S5b's check-in, 2026-11-29: if
core-enable-personal ends S7 with a task parked, or a confirmed review finding that fails open against main, T2 and T3
park; any other open finding is a 0.6.0 known limit and the release runs.

## Needs attention

1. **This spec's branch is stacked** (release-0-4-0 D-4 A, as S5 and S5b did, journal 2026-11-29T05:17 and
   2026-11-29T14:21): the lead cuts the release ship branch (by S5b's pattern, `ship/core-0-4-0-s7-release-0-6-0`; use
   the name the run file gives) from core-enable-personal's (`ship/core-0-4-0-s7-core-enable-personal`). main already
   holds S6, so the release holds all of cut 3, and release-check builds that. repo D-1's `- Stack:` bullets are out of
   scope (campaign Scope limits), so the stacking is by hand.
   - `--check`'s subject evidence can't tell this spec's `feat(T2)` from core-enable-personal's on a stacked branch
     (`lib/status/check.sh:21-26`). The lead checks the release's T2 commit by hand.
2. **T3 runs only after the last review round** (R9). In Hawthorne's order this spec's own wrap-up (review and
   verifier) comes after T3. So, as in 0.5.0:
   - the lead reviews T2's commit (reviewer and Codex, docs only) before `hawthorne task release-0-6-0 T3 start`, and
     any fix goes in before T3. 0.5.0's review of T2 found 11 findings, all fixed in one round (about 20 min, `959fa41`
     to `ee6cba5`): budget the fix round, don't hope for none;
   - the wrap-up after T3 is the verifier, plus a re-read of that review. T3 commits nothing, so there's no new diff;
   - a fix that still lands after the tarball goes in the journal and the evidence: the tarball is stale, and the user
     rebuilds it. Never `--force`.
3. **The 0.5.0 baseline for R6 is `060f3d2`** (main with 0.5.0 merged, S6's start). Its `lib/adapter.sh` is the same
   as at 0.5.0's release commit `959fa41` (`git diff --stat 959fa41 060f3d2 -- lib/adapter.sh` prints nothing). The
   diff is `git diff 060f3d2 HEAD -- lib/adapter.sh` on the release branch. Expected: four `KA_KEYS` entries
   (`RUN_FOLD_FIXUPS` `off`, `ENABLE_CORE_FILES` `on`, `ENABLE_PRECOMMIT` `hookspath`, `PROJECT_NOTES_FILE`
   `AGENTS.md`) and no `KA_FUNCTIONS` name. Anything else the diff shows is a surprise: it goes in MIGRATION and the
   evidence, and the lead says which spec added it.
4. **The CHANGELOG has two sources, each with its own Known limits**, as they stand when T2 starts:
   - `docs/specs/core-hawthorne-fold/release-notes.md` (C-9; S6's T2 and T8 wrote it, and S6's review rounds may have
     added limits);
   - `docs/specs/core-enable-personal/release-notes.md` (C-13; S7's T2 and T8).

   R3 says the entry "closes with a Tests: bullet". 0.4.0 and 0.5.0 put a **Known limits** block after it
   (`CHANGELOG.md:71` today), and 0.6.0 does the same: the Tests bullet ends the bullets, and the block follows. This is
   layout (Delegation, "May decide": message wording), not a change to R3.
5. **Behaviour changes with every key at its default.** The specs imply these; each must be in the entry, whether or
   not the release notes name it. T2 checks each against the code before writing it (0.5.0 finding 8 was a "renders as
   before" claim that wasn't true):
   - raw `git rebase` refused in command position in every run, and `hawthorne lint-overlay` refusing an overlay that
     allows it (core-hawthorne-fold R12, R13, D-1 A): a tightening for every kit. A kit whose overlay has a
     `Bash(git rebase *)` rule must drop it, so MIGRATION says so;
   - the start record (core-hawthorne-fold R5): `hawthorne task <slug> <id> start` records the ship branch's start in
     the run file, whatever `RUN_FOLD_FIXUPS` says (guess, from R5's wording: T2 confirms it in `cmd_task`, and checks
     whether the run's Markdown shows it);
   - enable's staging (core-enable-personal R9): a created path git ignores is no longer passed to `git add`, so it no
     longer makes the whole `git add` fail; the rest is staged;
   - `kit-info health` FAILs a bad value of each of the four keys (both specs' R1, R3, R5);
   - `hawthorne --help` gains the fold line (core-hawthorne-fold R17).
6. **The date.** S7 runs Sunday night PT, which is Monday 2026-11-30 in UTC. The heading's date is `date -u +%F` when
   T2 is committed (R2), and a fix round on a later UTC day leaves it as it is (0.5.0 did the same; the locked test
   checks only that it is a real date).
7. **The `agent-verify` on PATH is the web kit's vendored 0.3.2** (Scope limits). T2's `agent-verify full` checks this
   repo with it, as every stage has. The lead runs `full` on the ship branch after merging T2; the implementer's
   worktree runs `fast` and the three locked tests.
8. **No test-writer and no e2e task.** R12 allows no test edit and the release adds no behaviour: the locked
   `tests/test-release-files.sh`, `tests/test-migration.sh`, `tests/test-kit-info.sh` and `tests/test-clean.sh` are its
   checks. `kit-info slots e2e` says playwright (the kit's slot), but nothing here changes a user journey: the release
   writes three text files. What no test checks: that the CHANGELOG and MIGRATION describe the code truly. Only T2's
   read-through and its review do.

## Tasks

### T1: The vendored-copy check (tasks.md T1)
- verify: `agent-verify fast`
- goal: every `tests/*.sh` that reads `docs/specs/` passes in a copy of the core without `docs/specs/`, as a kit's
  vendored `core/` is, or each one that fails is a brief for the user's edit
- requirements: R8, R11, R12
- size: S (nothing committed, unless a failure needs a proposal)
- milestones: M2
- owns: nothing committed. A failure is written up as `docs/proposals/release-0-6-0-<n>.md` (a decision brief, for the
  user's locked-test edit), which the lead files.
- steps, one plain command each (journal 2026-11-27T00:07: a run's gate refuses compound commands), on the stacked
  ship branch with a clean tree, after core-enable-personal's wrap-up, so S6's and S7's new tests are in it:
  1. `grep -l 'docs/specs/' tests/*.sh` lists the candidates (30 on `060f3d2`; S6 and S7 add up to nine test files,
     and their release-notes tests read `docs/specs/`). Many only name `docs/specs/` in a scratch repo; each is still
     run. `tests/slot-fixtures.sh` is a helper, not a test: run it too, as 0.5.0 did, and note its exit.
  2. `git archive --format=tar -o "$TMPDIR/vendored-check.tar" HEAD`.
  3. `mkdir -p "$TMPDIR/vendored-check"`, then `tar -xf "$TMPDIR/vendored-check.tar" -C "$TMPDIR/vendored-check"`.
  4. `rm -r "$TMPDIR/vendored-check/docs/specs"`. (`.gitattributes` export-ignores `docs/specs/`, so the archive may
     already lack it; then this step reports nothing to remove, which is fine.)
  5. `bash "$TMPDIR/vendored-check/tests/<file>"` for each candidate, noting each exit.

  This differs from design's `cp -R` into `.agent/tmp/vendored-check/` on purpose, as release-0-5-0's T1 did
  (Delegation, "May decide": where things sit): a `cp -R` of the checkout into its own `.agent/tmp/` copies the copy
  into itself; a copy inside the checkout sits under its git repo, which a vendored `core/` doesn't; `git archive`
  gives exactly the committed tree, as the release tarball does.
- deps: none in this spec. It runs after core-enable-personal's T8 and its review rounds (spec order, and the stacked
  branch).
- before committing: nothing to commit. A locked file that fails is never changed in the run (R12); T2 waits on the
  brief. A new S6 or S7 test that fails is not locked to the user the same way, but this run can't edit it either (the
  test guard locks every test on HEAD, AGENTS.md "Tests"): it is a brief too, naming the spec that added it.
- risk: low. It writes only under `$TMPDIR`.

### T2: VERSION, CHANGELOG and MIGRATION for 0.6.0 (tasks.md T2)
- verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-clean.sh && agent-verify full`
  (in a run, four plain commands, one per call; `full` by the lead on the ship branch after the merge, Needs
  attention 7)
- goal: the repo describes 0.6.0: VERSION, a `## 0.6.0 (<date>)` entry naming every behaviour change of S6 and S7, and
  MIGRATION's `## 0.5.0 to 0.6.0`
- requirements: R1-R7, R11, R12. Decisions: core-hawthorne-fold D-1 A and D-2 A, core-enable-personal D-1 A
- size: M (about 110 lines of docs: about 65 in the CHANGELOG, 45 in MIGRATION)
- milestones: M2
- owns: `VERSION`, `CHANGELOG.md`, `MIGRATION.md` (only the new section: the `(0.6.0)` rows in `## New adapter keys`
  are S6's and S7's, pinned by their tests, and stay as they are).
- what goes in:
  - `VERSION`: `0.6.0`;
  - `CHANGELOG.md`: `## 0.6.0 (<date -u +%F on the commit>)` above `## 0.5.0 (2026-11-29)` (`:3`), with no
    `## Unreleased` (R2). Then:
    - R4's paragraph: 4 adapter keys (`RUN_FOLD_FIXUPS`, `ENABLE_CORE_FILES`, `ENABLE_PRECOMMIT`,
      `PROJECT_NOTES_FILE`), no new adapter.sh function, 1 verb (`hawthorne fold <slug> [--repo <r>]`). Each defaults
      to 0.5.0's behaviour, apart from the raw-rebase refusal, which tightens every kit (D-1 A). It links MIGRATION.md;
    - **Overnight fold** (piece f, C-9): the raw-rebase refusal first, named a tightening for every kit, with
      `lint-overlay`'s refusal; then the fold, named the one opt-in relaxation of a run rule: what it refuses (R4,
      merges included, so in place only, D-2 A), how it folds (R6), the tree proof and the reset (R7, R8), the record
      and the morning report's undo step (R10, R11), the skill lines (R15), and the start record (Needs attention 5);
    - **Personal enable** (piece g, C-13): `ENABLE_CORE_FILES`, `ENABLE_PRECOMMIT` (where the hook goes, the
      `<KIT_NAME>-pre-commit` file beside an existing hook, the step, health's per-repo FAIL), `PROJECT_NOTES_FILE`,
      and the staging change (R9);
    - one bullet for the two derived template names, `FOLD_FIXUPS` and `NOTES_IN_AGENTS`, which `kit-info render`
      knows and which aren't adapter keys (as 0.5.0's entry did for its four, `CHANGELOG.md:25`);
    - "Tests:": every new test file of S6 and S7 by name, the fixtures and mock additions by file and key, and the
      user's locked-test edit before S7 (core-enable-personal D-1 A: `ADDED_060=(PROJECT_NOTES_FILE NOTES_IN_AGENTS)`
      in `tests/test-pipeline.sh`, `tests/test-pipeline-ship.sh` and `tests/test-pipeline-agents.sh`). S6 made no
      locked edit (core-hawthorne-fold R20), unless T1 or a review found one;
    - **Known limits**, from both release notes' Known limits, each still-open review finding naming its review file
      and decision (Needs attention 4);
  - `MIGRATION.md`: `## 0.5.0 to 0.6.0` after `## 0.4.0 to 0.5.0` (`:313`, the last section today), lists only (R5),
    in 0.5.0's shape:
    - the sync step (0.5.0's, `:314-317`, with `agent-kit-core-0.6.0.tar.gz`), and the line that every key has a
      default keeping 0.5.0's behaviour apart from the raw-rebase refusal, and that `## New adapter keys` holds the same
      rows marked 0.6.0;
    - "New keys", each with its default (R6), and "New commands": `hawthorne fold <slug> [--repo <r>]`, and "no new
      adapter.sh function" said in so many words;
    - "What a kit does to use them": `RUN_FOLD_FIXUPS=on` with in-place tasks (`AGENT_ISOLATION=none`, or `caller`'s
      in-place repos), since a worktree run's merges are refused; for team-owned repos `ENABLE_CORE_FILES=off` (and a
      kit item that writes `ENABLE_MARKER`), `ENABLE_PRECOMMIT=gitdir` and `PROJECT_NOTES_FILE`; the one line to add
      to an existing pre-commit hook, exactly as enable prints it; moving an enabled repo from `hookspath` to `gitdir`
      by hand (ADAPTER.md has it); dropping any overlay rule that allows `git rebase`; `kit-info health` after syncing;
    - "What behaves differently", in brief: Needs attention 5's list, the raw-rebase refusal first.
- before committing (each one is a 0.5.0 review finding not to repeat, `release-0-5-0-review-s5b-t2.md`):
  - read every release-notes bullet against the entry, and keep each one's behaviour, every part of it (R3; finding
    10 dropped two parts of a bullet);
  - `git diff 060f3d2 HEAD -- lib/adapter.sh`, and find each new key with its `KA_KEYS` default in MIGRATION's section
    (R6, Needs attention 3);
  - every step MIGRATION gives works when followed literally (finding 1: an exclude step that appended the wrong
    text). The hook line is copied from `tools/kit-enable.sh`'s output as built, and checked against `bin/kit-info`'s
    `health_precommit`, which matches it as a whole line (`grep -qxF`); say what `<KIT_NAME>` stands for;
  - every exit code and "changes nothing" claim is checked in the code (finding 3): a fold refusal leaves the branch,
    tree and reflog as they were, but is recorded in the run file (R10), so say that, not "changes nothing";
  - every new health FAIL is listed (finding 5): the four keys' values (`RUN_FOLD_FIXUPS` off or on;
    `ENABLE_CORE_FILES` on or off; `ENABLE_PRECOMMIT` hookspath or gitdir; `PROJECT_NOTES_FILE` empty, absolute or with
    a `..` segment), and under `gitdir` each repo whose hook is neither the core's nor runs it;
  - every "as 0.5.0" claim is checked against the fixtures (finding 8): `git diff 060f3d2 HEAD --
    tests/fixtures/render-0.4.0.sha256 tests/fixtures/morning-actions-0.4.0.txt` shows whether a default render or
    report changed, and the entry names any that did;
  - the Tests bullet is checked with `git diff --diff-filter=A --name-only 060f3d2 HEAD -- tests/` (new files) and
    `--diff-filter=M` (changed ones: only the three `ADDED_060` files, the fixtures' and mocks' additions), and names
    exactly which mock gained which key (finding 9);
  - a limit that is still open says "still open in 0.6.0", never "open before the fixes" (finding 2);
  - every line at most 120 characters (`c02884c` rewrapped one);
  - read every added line for kit, person, host and cloud names (R7), with a pattern file, not on the command line
    (the run guard refuses those words there; 0.5.0's review did the same);
  - the date is `date -u +%F` on the commit (Needs attention 6).
- deps: T1. It starts only when every core-enable-personal task is done and that spec's review rounds are closed, with
  each confirmed finding fixed or filed (S7's exit criterion 5), and under D-1 (Open questions).
- risk: low for code, high for the release: a missed key fails `tests/test-migration.sh`, and a missed or wrong
  behaviour change misleads every kit that syncs 0.6.0, the work kit's Hawthorne and enable switches first.

### T3: The release check and the tarball (tasks.md T3)
- verify: `tools/release-check.sh` prints `release-check: PASS 0.6.0`, then `tools/make-release.sh` prints the sha256
  of `dist/agent-kit-core-0.6.0.tar.gz`
- goal: 0.6.0 builds, syncs into a scratch mock kit, installs under a scratch HOME and enables a scratch repo, all from a
  scratch clone of the release commit; then the tarball is built once, after the last review round
- requirements: R9, R10, R11
- size: S (no committed files; `dist/` is ignored)
- milestones: M2
- owns: nothing committed. The tarball's path, file count, commit and sha256 go in the journal (`moab journal
  core-0-4-0 add lesson`, as 2026-11-29T14:21 did for 0.5.0) and in the evidence.
- deps: T2, committed, and T2's review done with its fixes in (Needs attention 2).
- before committing: nothing to commit.
  - Start `tools/release-check.sh` in the background (AGENTS.md: its sync runs the release's whole `tests/run.sh`; S3
    measured about 5.5 min wall, and 0.5.0's T3 took about 15 min with make-release).
  - Only on PASS, run `tools/make-release.sh`. It refuses a dirty tree, so the ship branch is clean first.
  - Never `--force`. Never sync, install, tag or push (R10).
  - `hawthorne task … done` takes `agent-verify fast`'s summary line from the ship branch, unchanged by T3.
- risk: low. It writes only in scratch directories and `dist/`. A FAIL is reported with its log's tail, and the stage
  is NOT READY. It's never worked around.

## S7's exit criteria for release-0-6-0, and what proves each

| # | criterion (campaign.md, S7) | proved by |
|---|---|---|
| 1 | every core-enable-personal and release-0-6-0 task done; `tests/run.sh` passes on the stage branch with shellcheck run | each task's verify; T2's `agent-verify full` on the stacked branch |
| 6 | VERSION 0.6.0; CHANGELOG's first heading `## 0.6.0 (<date>)` naming every behaviour change; MIGRATION's 0.6.0 section lists each key and function S6 and S7 added, with its default | T2, `tests/test-release-files.sh` and `tests/test-migration.sh`; the `060f3d2` diff (R6) |
| 7 | `tools/release-check.sh` passes on the stage branch, and `tools/make-release.sh` builds the 0.6.0 tarball | T3 |

The numbers are the order of S7's exit criteria in campaign.md; rows 2-5 are core-enable-personal's.

## Night

The figures are measured where they can be: 0.5.0's T2 review and fix round took about 20 min (`959fa41` at 13:45Z to
`ee6cba5` at 14:06Z), and its T3 about 15 min (journal, 14:21); S3's release tasks took 24, 15 and 12 min. They are part
of S7's night, after core-enable-personal's tasks and rounds:

| step | estimate |
|---|---|
| T1 vendored-copy check (S; about 35-39 files, each under a minute, one call each) | 20 min |
| T2 release files and `agent-verify full` (M) | 30 min |
| the review of T2, before T3 (docs only, reviewer and Codex) | 15 min |
| T2's fix round, if the review finds any (0.5.0's found 11) | 15 min |
| T3 release-check in the background, then make-release (S) | 20 min |
| the wrap-up: the verifier | 15 min |
| **total** | **about 1.9 h** |

They run last, so an overrun cuts T3 first, which the user can run in the morning (two commands from their own shell).
T1 and T2 come before it. The budget protects core-enable-personal's extra review round, never the release.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | M2 | Vendored-copy check: every test reading docs/specs passes in a core copy without docs/specs |
| T2 | M | T1 | M2 | VERSION 0.6.0, CHANGELOG's 0.6.0 entry, MIGRATION's 0.5.0 to 0.6.0 section |
| T3 | S | T2 | M2 | release-check PASS 0.6.0 and the tarball, after the last review round, in scratch directories only |

Critical path: T1 → T2 → T3, all of it. The spec as a whole waits on every core-hawthorne-fold task (merged to main
with S6) and every core-enable-personal task and review round: S7's spec order, and the stacked branch (Needs
attention 1). `kit-status` can't hold a dependency on another spec's task, so the index shows none.

```mermaid
graph TD
  F["S6: core-hawthorne-fold T1-T8 + review rounds, merged to main"] -.-> E["S7: core-enable-personal T1-T8 + review + extra round"]
  E -.-> T1["T1 vendored-copy check (S)"]
  T1 --> T2["T2 release files (M)"]
  T2 --> RV["review of T2, fix round in"]
  RV --> T3["T3 release-check and tarball (S)"]
  T3 --> V["wrap-up: verifier"]
```
