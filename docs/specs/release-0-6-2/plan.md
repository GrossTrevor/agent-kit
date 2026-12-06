# release-0-6-2: plan

Inputs: requirements.md (R1-R13), design.md, tasks.md (T1-T3), decisions.md (D-1 A, D-2 A, both decided by the
user), `docs/specs/core-0-6-2/release-notes.md` (the CHANGELOG's source, 295 lines), and release-0-6-0's plan, which
this one follows. Facts below were read on `ship/release-0-6-2` at `2ee474a`, which holds `b62a6ed`
(`git merge-base --is-ancestor b62a6ed HEAD`) and equals `origin/main`'s code plus this spec's docs. That satisfies
D-1 A's "from `origin/main`, after core-0-6-2 merges" (PR #29 merged; `origin/main` is `d35f8f6`).

Decisions applied: D-1 A (the release commit lands on `ship/release-0-6-2`, its own small PR), D-2 A (no target
dates), core-0-6-2 D-14 A and D-15 A (known limits, not fixed here), repo D-8 A (no key, function or command).

## Open questions

None. Nothing in the spec needs a production action (R12 leaves syncing, tagging, pushing and the PR to the user), and
the one mismatch found (Needs attention 1) is decidable from the spec's own words.

## Needs attention

1. **R10's file count and design's grep disagree.** R10 says "90 files match `docs/specs/`". `grep -l 'docs/specs/'
   tests/*.sh` lists 39; `grep -l 'docs/specs' tests/*.sh` (no trailing slash) lists 90, so R10's count came from the
   wider pattern. R10's rule is "every test file that reads `$CORE/docs/specs`", and the wider list holds the narrower
   one, so T1 runs all 90. That costs time, not correctness. One of the 90, `tests/slot-fixtures.sh`, is a helper,
   not a test: run it as well and note its exit, as 0.5.0 and 0.6.0 did.
2. **Where the vendored copy goes.** The design says `.agent/tmp/vendored-check/`. T1 uses `$TMPDIR/vendored-check/`
   instead, as release-0-6-0's T1 did. A copy inside the checkout sits under this repo's git, so
   `git rev-parse --show-toplevel` would find the real `docs/specs/` and the copy wouldn't be treated as vendored
   (`tests/test-release-files.sh:30-32` is one test that checks this). `git archive HEAD` gives exactly the committed
   tree, which is what the tarball holds.
3. **R7 looks clean, but T2 still runs the check.** `git diff --stat a653147 HEAD -- lib/adapter.sh` shows 33
   insertions and 5 deletions, all in `KA_CHILD_PRE`, `KA_CALL_BODY`, `ka_call` and comments (core-0-6-2 R18, D-12 A).
   No `KA_KEYS` or `KA_FUNCTIONS` line changed. The design's sourced comparison (99 keys and 11 functions on both
   sides) is the proof. Don't rely on reading the diff.
4. **The re-approval line (R6) has two parts, not one.** `hw_check_approved` (`lib/hawthorne/overlay.sh:371-376`)
   needs both of these:
   - `hw_approval_hash` (`:347-351`), a hash of the overlay file and the run file's tasks, budget, retries, cost cap,
     delegation and campaign branches. `git diff a653147 HEAD -- lib/hawthorne/overlay.sh templates/` is empty, so a
     sync alone doesn't change that hash;
   - `cmd_lint_overlay` passing on the existing overlay. `lib/hawthorne/policy.sh` has changed by about 1,000 lines
     since `a653147`, and `session.sh:208` rewrites `.approved.sha`.

   T2 checks whether a 0.6.1 overlay still passes 0.6.2's `lint-overlay`, and what `session.sh:208` does, before
   MIGRATION says a prepared run stays approved. If it can't tell from the code, T2 writes an overlay with 0.6.1's
   `hawthorne overlay` into a scratch copy and lints it with 0.6.2's. The design only names the hash.
5. **T3 runs only after T2's review and its fix round** (R11). The order is T2 committed, then the review (reviewer
   plus Codex, docs only), then any fix commit, then T3. 0.5.0's T2 review found 11 findings, so plan for a fix round.
   A commit that lands after the tarball is named in the hand-off and the user rebuilds. Never pass `--force`.
6. **`agent-verify full` belongs to the lead.** If T2 runs in a worktree, the worktree runs `agent-verify fast` plus
   the four locked tests. The lead runs `agent-verify full` on `ship/release-0-6-2` after merging T2, and again after
   any fix round. If T2 runs in the main checkout on the ship branch, `full` runs there directly.
7. **No test-writer task, and no e2e task.** R13 forbids adding or editing a test file, and the release adds no
   behaviour. The locked `tests/test-release-files.sh`, `tests/test-migration.sh`, `tests/test-kit-info.sh` and
   `tests/test-clean.sh`, plus `agent-verify full`, are the checks. `kit-info slots e2e` reports
   `filled playwright (kit)`, but this spec changes no user journey (it writes three text files), so the e2e rule
   creates no task. No test checks that CHANGELOG and MIGRATION describe the code truly. Only T2's read-through, the
   R5 bold-span check and the review do.
8. **Size.** tasks.md calls T2 size S. The 0.6.1 entry is 92 lines and its MIGRATION section about 35, so 0.6.2's
   will be roughly 100-150 lines of CHANGELOG plus about 35 of MIGRATION. That is M by this plan's scale (50-200
   lines), and it is planned as M.
9. **The date.** The heading uses `date -u +%F` at T2's commit (R2). If a fix round lands on a later UTC day, the
   heading keeps its date, as 0.5.0 and 0.6.0 did. The locked test only checks that the date is real.
10. **After merging, the user's reminder** (out of scope, from the spec): core-0-6-2's user step 1, removing the
    run-guard lesson from CLAUDE.local.md. It goes in the hand-off.

## Tasks

### T1: The vendored-copy check (tasks.md T1)
- goal: every `tests/*.sh` that reads `docs/specs` passes in a copy of the core without `docs/specs/`, as a kit's
  vendored `core/` is; any that fails becomes a brief for the user's edit
- requirements: R10, R12, R13
- size: S (nothing committed)
- milestones: M2
- owns: nothing committed. A failure is written up as `docs/proposals/release-0-6-2-<n>.md`, a decision brief that
  passes `dec_lint` (`lib/status/decisions.sh`), and the lead files it with `kit-status decision add release-0-6-2`.
  Scratch files go only under `$TMPDIR/vendored-check/`.
- deps: none (D-1 A is met: see the top of this plan). Run it with a clean tree on `ship/release-0-6-2`, after the lead
  commits this plan.
- steps, in the main checkout:
  1. `grep -l 'docs/specs' tests/*.sh` lists the candidates (90 at `2ee474a`; Needs attention 1).
  2. `git archive --format=tar -o "$TMPDIR/vendored-check.tar" HEAD`
  3. `mkdir -p "$TMPDIR/vendored-check"` and `tar -xf "$TMPDIR/vendored-check.tar" -C "$TMPDIR/vendored-check"`
  4. Confirm `docs/specs/` is absent there: `.gitattributes` has `docs/specs/ export-ignore`.
  5. `bash "$TMPDIR/vendored-check/tests/<file>"` for each candidate, one at a time, noting each exit code.
- verify: every listed file exits 0 in `$TMPDIR/vendored-check/` (a `# SKIP` note is a pass), and
  `tests/slot-fixtures.sh`'s exit is noted. Any file that fails has a `docs/proposals/release-0-6-2-<n>.md` brief.
  Nothing is changed in a locked file (R10, R13).
- test-writer: none. R13 forbids test edits, and this task is itself a run of the existing tests.
- risk: low. It writes only under `$TMPDIR`. A failure blocks T2 until the user decides (a locked-test edit is the
  user's).

### T2: VERSION, CHANGELOG and MIGRATION for 0.6.2 (tasks.md T2)
- goal: the repo describes 0.6.2: VERSION, a `## 0.6.2 (<date>)` entry with every core-0-6-2 behaviour change, and
  MIGRATION's `## 0.6.1 to 0.6.2`, in one commit,
  `release: 0.6.2 (VERSION, CHANGELOG, MIGRATION 0.6.1 to 0.6.2)`
- requirements: R1-R9, R13
- size: M (about 135-185 lines of docs; Needs attention 8)
- milestones: M2
- owns: `VERSION`; `CHANGELOG.md` (only the new entry, above `## 0.6.1 (2026-12-01)` at `:3`); `MIGRATION.md` (only
  the new `## 0.6.1 to 0.6.2` section after `## 0.6.0 to 0.6.1`, the last section, `:443`); `README.md` and
  `AGENTS.md` only under R8 (none expected). If R7 fails, a brief at `docs/proposals/release-0-6-2-keys.md` and no
  commit. Scratch check scripts go under `.agent/tmp/` (ignored).
- deps: T1, with no unresolved failure brief
- what goes in (as the design says; summarised here):
  - `VERSION`: `0.6.2`
  - `CHANGELOG.md`: the R3 paragraph, then `**Behaviour changes**` in the order release-notes.md gives (K-3 first),
    then `**Other fixes**`, the "Tests:" bullets (new files, then U1, U2 and U3 with their decisions), and
    `**Known limits** (accepted for 0.6.2)`, including D-15 A's two stale comments and D-14 A's guard spellings
  - `MIGRATION.md`: R6's lists only, no table rows (so `tests/test-migration.sh` reads no new key rows), in 0.6.1's
    shape: the sync step with the 0.6.2 tarball, "A patch release: …", what a kit does after syncing (reinstall for
    `onFailure`, moving the four slot keys into the adapter, `EXTRA_FAST_CMD`, the notifier's exit code, the user
    verify mode's file name), the re-approval line (Needs attention 4), and the changes in brief, ending with the
    pointer to Known limits
- before committing:
  - read every release-notes.md bullet against the entry and keep every part of each behaviour (R4). No refusal may
    read narrower than the notes say;
  - R5: a scratch script under `.agent/tmp/` collapses whitespace in the notes' "CHANGELOG lines" and "Known limits"
    sections and in the 0.6.2 entry, pulls out each `**…**` span from the notes (38 expected), and checks each one
    in the entry with `grep -F`. Any miss is a failure;
  - R7: source `lib/adapter.sh` in a child bash with no adapter, for `git archive a653147 lib` and for the working
    tree, and compare the sorted `KA_KEYS` names and `KA_FUNCTIONS` (expect 99 and 11). If they differ, stop and
    write the brief;
  - R6: the re-approval line follows from Needs attention 4, checked rather than assumed;
  - every step MIGRATION gives works when followed literally, and each command sits alone in its own fence;
  - R9: read every added line for kit, person, host and cloud names, using a pattern file rather than the command
    line, and check that no line holds a run of twelve digits;
  - keep lines to 120 characters or fewer; the heading date is `date -u +%F`.
- verify (in the T2 checkout):
  ```bash
  bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh &&
    bash tests/test-clean.sh && agent-verify fast
  ```
  After the merge onto `ship/release-0-6-2`, the lead runs `agent-verify full` (Needs attention 6). The R5 and R7
  scratch checks must also pass before the commit.
- test-writer: none. R13 forbids test edits, and the four locked tests above are the checks.
- risk: low for code (docs only), high for the release. A missed or narrowed behaviour change misleads every kit that
  syncs 0.6.2 about what now refuses what 0.6.1 allowed (guards, the notifier, the slot keys). A wrong re-approval
  line strands a prepared run. Both go through the review before T3.

### T3: The release check and the tarball (tasks.md T3)
- goal: `tools/release-check.sh` passes on the committed release, then `tools/make-release.sh` builds
  `dist/agent-kit-core-0.6.2.tar.gz` and its `.sha256` once, after the last review round
- requirements: R11, R12
- size: S (nothing committed; `dist/` is in `.gitignore`)
- milestones: M2
- owns: nothing committed. Its outputs are `dist/agent-kit-core-0.6.2.tar.gz` and `.sha256`, both ignored, plus
  release-check's scratch directory. The path, commit and sha256 go in the hand-off.
- deps: T2, committed and merged onto `ship/release-0-6-2`, with T2's review done and its fixes in (Needs attention 5)
- steps, in the main checkout on `ship/release-0-6-2` with a clean tree (make-release refuses a dirty one):
  1. `tools/release-check.sh`, run in the background (its sync runs the whole `tests/run.sh`)
  2. only after `release-check: PASS 0.6.2`, run `tools/make-release.sh`. Never `--force`. `dist/` already holds
     0.6.0 and 0.6.1 only.
- verify: `tools/release-check.sh` prints `release-check: PASS 0.6.2`; `tools/make-release.sh` prints the sha256 of
  `dist/agent-kit-core-0.6.2.tar.gz`, and `sha256sum -c` run in `dist/` on `agent-kit-core-0.6.2.tar.gz.sha256`
  passes. This task is the build, so it runs where `full`-style work runs (the main checkout), not in a worktree.
- test-writer: none. R13 forbids test edits, and release-check runs the whole existing suite on the release.
- risk: low. It writes only in scratch directories and `dist/`. A FAIL is reported with its log's tail and M2 is not
  reached; it is never worked around. Never sync, install for real, tag, push or open the PR (R12).

## Estimate

These are estimates from measured history, not commitments. 0.5.0's T2 review and fix round took about 20 min and its
T3 about 15 min (release-0-6-0 plan, Night). This T1 runs 90 files, not 0.6.0's 30-39.

| step | estimate |
|---|---|
| T1 vendored-copy check (90 files) | 30-45 min |
| T2 release files and checks | 45 min |
| review of T2, then its fix round | 35 min |
| T3 release-check in the background, then make-release | 20 min |
| **total** | **about 2-2.5 h** |

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | M2 | Vendored-copy check: every test reading docs/specs passes in a core copy without docs/specs |
| T2 | M | T1 | M2 | VERSION 0.6.2, CHANGELOG's 0.6.2 entry, MIGRATION's 0.6.1 to 0.6.2, one release commit |
| T3 | S | T2 | M2 | release-check PASS 0.6.2 and the tarball, after T2's review and fixes |

Critical path: T1 → T2 → (review and fixes) → T3, which is all of it. M1 (spec approved, D-1 and D-2 answered) is
already met, and no task is on its path.

```mermaid
graph TD
  T1["T1 vendored-copy check (S)"] --> T2["T2 release files, one release commit (M)"]
  T2 --> RV["review of T2 (reviewer + Codex), fix round in"]
  RV --> T3["T3 release-check PASS 0.6.2, then make-release (S)"]
  T3 --> V["verifier, hand-off; the user pushes and opens the PR"]
```
