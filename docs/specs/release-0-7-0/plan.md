# release-0-7-0: plan

Inputs: requirements.md (R1-R16), design.md, tasks.md (T1-T4), the four release-notes files
(`docs/specs/core-0-7-0-{status,tidy,overstreet,backlog}/release-notes.md`), and release-0-6-2's plan, which this one
follows. Facts below were read on 2026-12-09 on `ship/core-0-7-0-s3-core-0-7-0-backlog` at `a36e5ae` (S3's head,
which holds main at `020c693` plus S3), the tree S4 starts from once the user merges S3.

Decisions applied: campaign core-0-7-0 D-1 A (FB-6 and IA-3 by hand), D-2 A (from main after S3 merges), D-14 A
(tonight); core-0-7-0-backlog D-5 B (/triage is B-52), D-7 A (S3's R2 and R3 findings fixed before it merged); repo
D-8 A (a minor release).

## Open questions

None. Nothing in the spec needs a production action (R15 leaves syncing, tagging, pushing and the PR to the user).

## Needs attention

1. **T1 runs the wider list.** `grep -l 'docs/specs' tests/*.sh` lists 114 files; with the trailing slash, 42. R12's
   rule is "every test file that reads `$CORE/docs/specs`", so T1 runs all 114, as release-0-6-2's did (90 then).
   `tests/slot-fixtures.sh` is a helper, not a test: run it and note its exit.
2. **The vendored copy goes under `$TMPDIR/vendored-check/`, not `.agent/tmp/`** (the design's path). A copy inside the
   checkout sits under this repo's git, so `git rev-parse --show-toplevel` finds the real `docs/specs/` and the copy
   isn't treated as vendored (release-0-6-2 plan, Needs attention 2).
3. **R7 compares entries, not names.** `KA_KEYS` is an indexed array of `NAME|type|default|description` strings, so
   `${!KA_KEYS[@]}` prints indices. Compare `"${KA_KEYS[@]}"` and split on `|`. Expected at `a36e5ae`: three new
   names (`FORECAST_WORKDAYS`, `REPO_CONFIG_EDIT`, `REPO_DECISIONS_FILE`), one changed default (`SKILL_SHIP`: `ship`
   to `overstreet`), one changed description (`HANDOFF_TEMPLATE`, not a migration item), `KA_FUNCTIONS` equal (11).
4. **The re-approval line (R6) has two parts.** `hw_check_approved` needs `hw_approval_hash` (`overlay.sh:347-351`) to
   match and the overlay to pass `cmd_lint_overlay`. `git diff b104cd2 -- lib/hawthorne/overlay.sh templates/
   lib/hawthorne/policy.sh` is empty, but `lib/hawthorne/session.sh` changed (32 lines; it sets `.approved.sha` at
   `:210`) and S3 added `backlog_at_start`. T2 reads those changes, and the run-file fields the hash reads, before
   MIGRATION says a prepared run stays approved. If the code doesn't settle it, a scratch overlay from 0.6.2's
   `hawthorne overlay`, linted and hashed with 0.7.0's, does.
5. **The review comes between T3 and T4** (R13). The order is T2 committed, T3 committed, then the review (reviewer
   plus Codex, on both commits), then any fix commit, then T4. 0.6.2's review found findings in its CHANGELOG, so
   plan for a fix round. Leftovers that aren't the release's go in with `kit-status backlog add`, not as briefs
   (CORE-RULES "Backlog"; the run's overlay may prompt for it, B-58: if it does, the lead writes them into the
   evidence for the check-in to file).
6. **`agent-verify full` belongs to the lead,** on S4's branch after each merge and after any fix round.
7. **No test-writer task, and no e2e task.** R16 forbids adding or editing a test file, and the release adds no
   behaviour. The locked release, migration, kit-info, clean and backlog-seed tests, plus `agent-verify full`, are
   the checks. No test checks that CHANGELOG and MIGRATION describe the code truly: only T2's read-through, R5's
   span check, R7's key check and the review do.
8. **Size.** The four notes' "CHANGELOG lines" run about 200 lines together; 0.6.2's entry is 290 lines from 295 lines
   of notes. Expect 150-250 lines of CHANGELOG and 60-90 of MIGRATION (0.6.2's section is 63): M.
9. **The date.** The heading uses `date -u +%F` at T2's commit (R2); a fix round on a later UTC day keeps it.
10. **IB-12's tick (R10).** The locked seed test allows a ticked row before `## v0.8.0` to name a B-id (its check 3:
    "a release ticks a row naming the entry that took its rest"), and forbids it on an open row. So IB-12's tick names
    B-52; FB-6's and IA-3's rows stay byte-for-byte as they are.
11. **`dist/` holds 0.1.0 to 0.6.2, no 0.7.0.** `make-release.sh` refuses to overwrite, so T4 builds once, after the
    last review round. Never `--force`.

## Tasks

### T1: The vendored-copy check (tasks.md T1)
- goal: every `tests/*.sh` that reads `docs/specs` passes in a copy of the core without `docs/specs/`, as a kit's
  vendored `core/` is; any that fails becomes a brief for the user's edit
- requirements: R12, R16
- size: S (nothing committed)
- milestones: M2
- owns: nothing committed. A failure is written up as `docs/proposals/release-0-7-0-<n>.md`, a brief that passes
  `dec_lint`, and the task parks. Scratch files only under `$TMPDIR/vendored-check/`.
- deps: none. Run it with a clean tree on S4's branch, in the main checkout.
- steps:
  1. `grep -l 'docs/specs' tests/*.sh` lists the candidates (114; Needs attention 1).
  2. `git archive --format=tar -o "$TMPDIR/vendored-check.tar" HEAD`
  3. `mkdir -p "$TMPDIR/vendored-check"` and `tar -xf "$TMPDIR/vendored-check.tar" -C "$TMPDIR/vendored-check"`
  4. Confirm `docs/specs/` is absent there.
  5. `bash "$TMPDIR/vendored-check/tests/<file>"` for each candidate, one at a time, noting each exit code.
- verify: every listed file exits 0 in `$TMPDIR/vendored-check/` (a `# SKIP` note is a pass), and
  `tests/slot-fixtures.sh`'s exit is noted. Any failure has its brief. No locked file is changed.
- test-writer: none (R16).
- risk: low. A failure parks T2 until the user decides (a locked-test edit is the user's).

### T2: VERSION, CHANGELOG and MIGRATION for 0.7.0 (tasks.md T2)
- goal: the repo describes 0.7.0, in one commit, `release: 0.7.0 (VERSION, CHANGELOG, MIGRATION 0.6.2 to 0.7.0)`
- requirements: R1-R9, R16
- size: M (Needs attention 8)
- milestones: M2
- owns: `VERSION`; `CHANGELOG.md` (only the new entry, above `## 0.6.2 (2026-12-06)` at `:3`); `MIGRATION.md` (only
  the new `## 0.6.2 to 0.7.0` section after `## 0.6.1 to 0.6.2`, the last section); `README.md` and `AGENTS.md` only
  under R8 (none expected). If R7 fails, a brief at `docs/proposals/release-0-7-0-keys.md` and no commit. Scratch
  check scripts under `.agent/tmp/` (ignored).
- deps: T1, with no unresolved failure brief
- what goes in: as design.md's CHANGELOG and MIGRATION sections. Per-kit steps are written for any kit in that
  situation, never naming a kit (R6, R9).
- before committing:
  - read every bullet of the four notes against the entry (R4); no behaviour dropped or narrowed;
  - R5: the bold-span script (33 spans expected; recount);
  - R7: the key and function comparison (Needs attention 3); stop with the brief if it fails;
  - R6: the re-approval line, checked (Needs attention 4);
  - every MIGRATION step works when followed literally, one command per fence;
  - R9: read every added line for kit, person, host and cloud names, using a pattern file, not the command line; no
    run of twelve digits; lines of 120 characters or fewer.
- verify:
  ```bash
  bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh &&
    bash tests/test-clean.sh && agent-verify fast
  ```
  The lead runs `agent-verify full` after the merge (Needs attention 6). The R5 and R7 checks pass before the commit.
- test-writer: none (R16).
- risk: low for code, high for the release. A missed or narrowed behaviour change misleads every kit that syncs;
  a wrong re-approval line strands a prepared run; a named kit fails R9. All go through the review before T4.

### T3: Tick the roadmap's v0.7.0 rows (tasks.md T3)
- goal: the 16 covered rows ticked with where each landed, in one commit,
  `docs(release-0-7-0): tick the roadmap's v0.7.0 rows`
- requirements: R10, R11, R16
- size: S
- milestones: M2
- owns: `docs/specs/roadmap-1-0/tasks.md`, the `## v0.7.0` section only
- deps: T2
- what goes in: design.md's "The roadmap": `- [x] <row text>: core 0.7.0, <spec>`; IB-12's adds
  `; /triage is B-52 (D-5 B)`. FB-6 and IA-3 unchanged.
- verify:
  ```bash
  bash tests/test-backlog-seed.sh && bash tests/test-clean.sh
  ```
  plus `awk '/^## v0.7.0/,/^## v0.8.0/' docs/specs/roadmap-1-0/tasks.md | grep -c '^- \[x\]'` prints 16, and
  `git diff HEAD~1 -- docs/specs/roadmap-1-0/tasks.md` shows no FB-6 or IA-3 line.
- test-writer: none (R16).
- risk: low. The seed test catches a B-id on an open row or a moved row.

### T4: The release check and the tarball (tasks.md T4)
- goal: `tools/release-check.sh` passes on the reviewed release, then `tools/make-release.sh` builds
  `dist/agent-kit-core-0.7.0.tar.gz` and its `.sha256` once
- requirements: R14, R15
- size: S (nothing committed; `dist/` is ignored)
- milestones: M2
- owns: nothing committed. The path, commit and sha256 go in the evidence.
- deps: T2, T3, the review and its fixes in (Needs attention 5)
- steps, in the main checkout on S4's branch with a clean tree (make-release refuses a dirty one):
  1. `tools/release-check.sh`, in the background (its sync runs the whole `tests/run.sh`)
  2. only after `release-check: PASS 0.7.0`, `tools/make-release.sh`. Never `--force`.
- verify: `tools/release-check.sh` prints `release-check: PASS 0.7.0`; `tools/make-release.sh` prints the sha256 of
  `dist/agent-kit-core-0.7.0.tar.gz`, and `sha256sum -c` in `dist/` on its `.sha256` passes.
- test-writer: none (R16).
- risk: low. A FAIL is reported with its log's tail and M2 isn't reached; it's never worked around. Never sync,
  install for real, tag, push or open the PR (R15).

## Estimate

These are estimates from measured history, not commitments: release-0-6-2 (a 3-task plan of the same shape, 90 files
in T1) is the basis; 0.7.0 adds T3 and four notes files instead of one.

| step | estimate |
|---|---|
| T1 vendored-copy check (114 files) | 35-50 min |
| T2 release files and checks | 60 min |
| T3 roadmap ticks | 10 min |
| review of T2 and T3, then its fix round | 40 min |
| T4 release-check in the background, then make-release | 20 min |
| **total** | **about 2.5-3 h**, inside the 10 h night |

## Task index

| id | size | deps | milestones | goal | tasks.md |
|---|---|---|---|---|---|
| T1 | S | - | M2 | Vendored-copy check: every test reading docs/specs passes in a core copy without docs/specs | T1 |
| T2 | M | T1 | M2 | VERSION 0.7.0, CHANGELOG's 0.7.0 entry, MIGRATION's 0.6.2 to 0.7.0, one release commit | T2 |
| T3 | S | T2 | M2 | Tick the roadmap's 16 covered v0.7.0 rows, FB-6 and IA-3 untouched | T3 |
| T4 | S | T2,T3 | M2 | release-check PASS 0.7.0 and the tarball, after the review and fixes | T4 |

Critical path: T1 → T2 → T3 → (review and fixes) → T4, which is all of it. M1 (spec approved, plan approved, S4
prepped) has no task on its path.

```mermaid
graph TD
  T1["T1 vendored-copy check (S)"] --> T2["T2 release files, one release commit (M)"]
  T2 --> T3["T3 roadmap ticks (S)"]
  T3 --> RV["review of T2 and T3 (reviewer + Codex), fix round in"]
  RV --> T4["T4 release-check PASS 0.7.0, then make-release (S)"]
  T4 --> V["verifier, evidence; the user pushes and opens the PR"]
```
