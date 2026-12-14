# release-0-8-0: plan

Release 0.8.0 (roadmap row REL-0.8.0, backlog B-14), stage S7 of Moab campaign core-0-8-0, the campaign's last: one
unattended Hawthorne night from main after the user merges S6, 10 h budget, one foreground task at a time (campaign
D-9 A). Inputs: requirements.md (R1-R17, milestones M1 and M2), design.md, tasks.md (T1-T6), decisions.md (D-1 A),
campaign.md (S7's exit criteria), the six release-notes files (`docs/specs/core-0-8-0-{verify,install,ratchet,review,
lean,guard}/release-notes.md`), and release-0-7-0's plan, which this one follows. `kit-status decision list repo` has
D-1 to D-9, all decided; repo D-8 A (a minor release adds keys and commands, each defaulting to the release before's
behaviour) applies. Campaign D-4 A, D-8 A and D-9 A, and roadmap-1-0 D-4 A and D-6 A, are the spec's "Already decided".

Facts below were read on 2026-12-14 from main at `d91d944` and from S6's stage branch
`ship/core-0-8-0-s6-core-0-8-0-guard` at `8e04173` (main at `c4730e0` plus S6 up to its review r2 fix round). S6 merges
after its review r3 (D-9 A), so T2 and T3 recount everything below on the ship branch; a number that differs is
a fact for the evidence, not a failure.

**By day, in this order (the 2026-12-14 check-in):**
1. The lead commits the spec and this plan on main (B-107: Hawthorne reads plan.md from main or `ship/<slug>`, never a
   stage branch), and files D-2 (Open questions) for the user.
2. The user merges S6 (after its review r3).
3. The user runs `.agent/actions/15-s7-b78-locked.sh` on main (T1). It refuses until plan.md is committed on main.
4. The lead, on main: the three `kit-status backlog set` lines of T1, then `kit-status set release-0-8-0 task T1 done`
   (Needs attention 2).
5. The lead edits S7's `Covers:` line and exit criterion 1 in campaign.md (Needs attention 1); the user approves
   campaign.md again (its sha already differs from the approved one since `d91d944`), then prepares and starts S7.

**The night runs T2, T3, T4 and T5,** with the review and its fix round inside T5, before release-check. T6 is the
lead's at the check-in after S7 (D-1 A), never in the night.

## Open questions

1. **D-2 (to be filed; brief in `release-0-8-0-questions.md`): where a ticked v0.8.0 row names where it landed.**
   design.md ("The roadmap") puts `: core 0.8.0, <spec>` at the end of the row, after `(B-<n>)`. The locked
   `tests/test-backlog-seed.sh` reads a row's B-id only from a trailing ` (B-<n>)` (main's `:185`, one line lower after
   T1) and needs every roadmap-sourced seed line named by its row (`:235-237`). Checked on scratch copies of main with
   T1's patch applied: the 14 rows ticked with the note at the end give 47/48 (B-1 to B-14 "the row names 'nothing'");
   with the note before ` (B-<n>)`, 48/48, and `tests/test-clean.sh` 3/3. R10 doesn't fix the order. Recommended: A,
   the note before the B-id. T4 below is written for A, and blocks on D-2 until it is answered.

Nothing in the spec needs a production action: syncing, installing, tagging, pushing and the PR are the user's (R16).

## Needs attention

1. **Keep T6 out of the night with campaign.md's `Covers:` line, not by blocking it.** S7 covers `release-0-8-0`
   with no task list, so `moab prep` runs `hawthorne init` without `--only` (`lib/moab/stage.sh:138`) and the run would
   import T6. Blocking T6 by hand instead parks it at init, so the spec ends `complete: false`, and the skill then runs
   `fast` and `spec done --partial`, with no `full`, review or verifier (`skills/hawthorne/SKILL.md`, the `spec`
   action). With `- Covers: release-0-8-0: T2, T3, T4, T5`, init passes `--only release-0-8-0=T2,T3,T4,T5`, and the
   spec is complete when those four are done (`lib/hawthorne/run.sh:425,485`). campaign.md already changed since its
   approval (`d91d944`, D-1 A), so the user approves it once, with this line in.
   Exit criterion 1 ("every release-0-8-0 task is done") then can't be true at the end of the night: T6 waits for the
   check-in by D-1 A. Reword it in the same edit ("every release-0-8-0 task the stage covers is done"), as D-1 A did for
   exit 4, so the user approves both at once. Left as it is, the lead records it `fail`, noting T1-T5 done and T6 the
   check-in's.
2. **T1 must be `done` in the status file before prep.** Hawthorne subtracts done tasks from deps
   (`lib/hawthorne/run.sh:426`); T2 depends on T1, and T1 is outside `--only`, so a T1 still `pending` leaves T2 and
   everything after it waiting all night. After the user's `test(T1)` commit and the three backlog sets, the lead runs
   `kit-status set release-0-8-0 task T1 done --owner user --branch main`.
3. **Every task here commits no test and gets no test-writer.** R17 forbids adding or editing a test file. Hawthorne
   runs the test-writer "unless the plan says its tests are already committed" (`skills/hawthorne/SKILL.md`, step 3):
   each task below says so, and names the committed tests that check it. T2 and T5 commit nothing and run in place, in
   the main checkout on the ship branch (`hawthorne task release-0-8-0 <id> done --branch <ship>`), as release-0-7-0's
   T1 and T4 did; T5 must, because `tools/make-release.sh` writes `dist/` in the checkout it runs in, and a worktree's
   `dist/` goes when the worktree does. T3 and T4 are an implementer's each (a worktree is fine). No e2e task:
   `kit-info slots e2e` is Playwright (UI journeys and HTTP endpoints), and this release changes neither.
4. **R7, recounted on S6's head:** `KA_KEYS` has 108 entries against `0082910`'s 102. Six new names
   (`INSTALL_EXTRA_RULES`, `SCAN_EXCLUDES_UNTRACKED`, `SECOND_OPINION_NAME`, `SECOND_OPINION_CMD`,
   `SECOND_OPINION_ASK_CMD`, `TASK_SIZE_NOTE`), none removed, no changed default, type or description;
   `KA_FUNCTIONS` equal (8 names). S6's `lib/adapter.sh` equals main's. MIGRATION.md's "New adapter keys" already has
   the six `(0.8.0)` rows (`:89`, `:136-140`). Compare whole `NAME|type|default|description` entries split on `|`,
   from a child bash that sources each `lib/adapter.sh` with no adapter, as `tests/test-migration.sh` does; a `join` on
   the description field misreads descriptions holding `|` as changed (it reported seven false changes here).
5. **R5, recounted:** 35 bold spans in the six notes' "CHANGELOG lines" and "Known limits" (verify 7, install 6,
   ratchet 4, review 6, lean 5, guard 7), all distinct. Count them line by line: ratchet's Known limits holds
   `eslint 'src/**'`, a `**` inside a code span, which a whole-file regex pairs with the next bold marker. Guard's
   notes may change in review r3: recount on the branch.
6. **The Tests bullet (R4), recounted:** `git diff --name-only --diff-filter=A 0082910 HEAD -- tests/` lists 36 added
   files at S6's head (35 test files and `tests/fixtures/guard-main-config.sh`), every one named in some spec's notes;
   `--diff-filter=M` lists 8 (three fixtures, the web mock's `adapter.conf`, four `tests/test-pipeline*.sh`), and T1
   makes `tests/test-backlog-seed.sh` the ninth. Diff against `0082910`, the last release commit, never main (core-0-7-0
   journal, S4). The user's locked or pinned edits come from commit subjects, not the diff, because three were made to
   files added since 0.7.0: `2400b07` (verify T5), `ff3d01c` (install T3), `d791f2c` (review T1), `81b67c9` (lean T1),
   `05919fe` (guard T1), `748b5f3` (guard, review r2 N3, B-113, by the user at the 2026-12-13 check-in) and this spec's
   T1 (B-78). **Guard's notes don't name `748b5f3` yet** (their N3 bullet still says the r1 and structural files pass
   with the end-to-end half skipped): the entry names it, and describes N3 as fixed by it, unless r3's notes already do.
   Review r3 may add files: recount.
7. **Known limits that a later spec of the same release fixed.** Carried as written, some would be false for 0.8.0:
   verify's guard limits name the 4,096-byte cap and the exit 139 under it (core-0-8-0-guard made the cap 1,024 bytes
   and added the depth limit); review's "Review r2 ..." limits were fixed in core-0-8-0-lean (R17-R20); review's B-102
   bullet says lean "adds that guidance and a health warning", but lean deferred the warning (D-2 B, B-105). Carry each
   one with what the later spec did (fixed in 0.8.0 by <spec>, or still open), so no behaviour is dropped and none reads
   wrong (R4). Review's notes also list the B-102 limit twice: once in the entry is enough.
8. **Guard's "Fixed: B-90 and B-96" bullet gives B-96 the wrong finding.** It calls B-96 "a line just under the old
   cap taking 15 to 30 s". `docs/specs/backlog.md`: B-90 is the stack overflow *and* the cost just under the cap; B-96
   is review r3's four bypasses (split key, brace, quoted backquote, `=`), which R1's structural rule closes. The entry
   keeps the bold span verbatim (R5) and describes each B-id by the backlog's title. (Optional, by day: fix the bullet
   in guard's notes before S6 merges.)
9. **The new false refusals stay in.** Guard's notes name four, plus one past the depth limit; verify's name its own
   R5 list. R6 wants the guard's in MIGRATION's behaviour changes; the entry keeps both lists (R4).
10. **MIGRATION must not name a kit.** Review's MIGRATION text says "as the web kit does for `codex review *`";
    `tests/test-migration.sh:211` refuses `web kit` anywhere in MIGRATION.md (and R9 forbids it). Write it for any kit:
    "a kit whose second opinion needs a login the sandbox hides".
11. **MIGRATION is lists and step blocks only (R6),** and must not hold a line containing
    ``| `SECOND_OPINION_CMD` (0.8.0) |`` a second time: `tests/test-lean-keys-0-8-0.sh:207-219` counts that string
    anywhere in a line (`grep -cF`) and wants exactly one. "New adapter keys" isn't touched; six other tests read it.
12. **The re-approval line (R6), as read on S6's head:** since `0082910`, `lib/hawthorne/` changed only in
    `overlay.sh`, 17 added lines: `hw_dry_run_second_opinion` and its call and closing sentence in `cmd_dry_run`.
    `hw_approval_hash` (`overlay.sh:364-367`), `cmd_lint_overlay`, `hw_needed`, `policy.sh`, `session.sh`, `templates/`
    and `hooks/` are unchanged. So a run prepared and approved under 0.7.0 should stay approved; its dry run, if
    repeated, may show a REFUSED second-opinion row. T3 re-reads this on the branch (R6: checked, not assumed), and
    says what it read, as 0.7.0's line did. `skills/hawthorne/SKILL.md` changed (3 lines), which the reinstall renders.
13. **R8: one README line is expected, not none.** README's Layout block lists `lib/`'s directories (`README.md:33`)
    and has no `result/`, which core-0-8-0-review added (`lib/result/schema.json`, `check.jq`) and no spec put there.
    T3 adds it to that row. (`lib/tidy.sh` is missing too, but that is 0.7.0's, not this release's: leave it, or list it
    for the backlog.) AGENTS.md: nothing found (its `kit-info` range `3,39` is already 0.8.0's).
14. **Size of T3: L, not tasks.md's M.** The six notes hold 331 lines of "CHANGELOG lines", 159 of "Known limits" and
    83 of MIGRATION text; 0.7.0's entry is 347 lines (`CHANGELOG.md:3-349`) and its MIGRATION section 78
    (`MIGRATION.md:547-624`). Expect 380-480 lines of CHANGELOG and 100-130 of MIGRATION. It can't be split: design.md
    makes it one release commit, `release: 0.8.0 (VERSION, CHANGELOG, MIGRATION 0.7.0 to 0.8.0)`.
15. **R13's list: 117 files, run all of them.** `grep -l 'docs/specs' tests/*.sh` lists 115 on main and 117 on S6's
    head (S6's `tests/test-verify-guard-r1-0-8-0.sh` and `-r2-0-8-0.sh` name it in a comment); with the trailing slash,
    44. As in 0.7.0, T2 runs every `tests/test-*.sh` that names `docs/specs` (116 at S6's head) and notes
    `tests/slot-fixtures.sh` (a helper) separately. The three files new since 0.7.0 that name it pass in a `git archive`
    copy of S6's head (the planner ran them: 174, 516 and 345 checks, no failure).
16. **The vendored copy goes under `$TMPDIR/vendored-check/`,** outside any git checkout, so `git rev-parse
    --show-toplevel` fails there and the tests take the vendored path (release-0-6-2 plan, Needs attention 2).
17. **Scratch files of T3 go under `$TMPDIR`, never `.agent/tmp/` in the worktree.** In a linked worktree
    `tests/test-clean.sh` scans untracked files too (CLAUDE.local.md), and R9's pattern file holds the very words it
    refuses. Write the pattern file with the Write tool and use `grep -f`: the run's guard refused 0.7.0's R9 grep,
    which had the words on the command line (that night's report, "Denied during the run").
18. **Long runs go in the background, one at a time.** `agent-verify fast` (about 15-20 minutes when it runs
    `tests/run.sh`; 0.7.0's docs-only tasks reported 2 steps), `agent-verify full`, `tools/release-check.sh` (its sync
    runs the release's whole `tests/run.sh`, about 30 minutes) and T2's loop (about 45 minutes) all exceed the 600 s
    foreground limit. Never two at once in one checkout, and never `full` beside release-check: the timing tests slow
    under load (CLAUDE.local.md, core-0-7-0's preflight). The `agent-verify` on PATH is the installed release's, so the
    release's own driver is exercised by `tests/run.sh` and release-check (core-0-8-0 journal, S4).
19. **The review comes inside T5, before release-check (R14, R15).** Order: T3 merged, T4 merged, `agent-verify full`
    on the ship branch, the reviewer with the Codex second opinion on `main...HEAD`, one fix round
    (`fix(release-0-8-0): ...`), a short round 2 on the fix diff alone, `full` again, then release-check and
    make-release. Round 2 isn't required for docs (AGENTS.md asks it for guards, hooks and the installer), but without
    it the review file's line 1 stays `fix-needed` and `kit-status --check` reports a mismatch, as on 0.7.0's night.
    Brief the reviewer to write to the main checkout's absolute `.agent/review/` path, or run it without isolation
    (core-0-8-0 journal, 2026-12-12). If Codex prints only "Reading additional input from stdin..." for 5 minutes, stop
    it and write `Codex second opinion: NOT RUN` with the reason (journal, 2026-12-11). Findings that aren't the
    release's go in the evidence and release-notes' style "for the backlog" list; the check-in files them (a run can't
    run `kit-status backlog`, `lib/hawthorne/overlay.sh:136-141`).
20. **At `spec complete`, the review and `full` are T5's.** No commit lands after the tarball, so the `full` summary
    from T5 is the one for `hawthorne spec release-0-8-0 done --verify-line`, and T5's review is the spec's review.
    The verifier is told not to run `full` itself (core-0-8-0 journal, S4 and S5). A third review after the tarball
    would only move HEAD past it: its findings go to the evidence. If anything is committed after the tarball (a
    `decisions.md` from `hawthorne decide` included), the journal and the evidence name it and the user rebuilds (R15).
21. **The CHANGELOG date** is `date -u +%F` when T3 commits (R2); the night starts 2026-12-14 and likely commits on
    2026-12-15 UTC. A fix round on a later day keeps it.
22. **Words the run's guard refuses on a command line** (CLAUDE.local.md; `lib/hawthorne/policy.sh:109-125`): an env
    file's name, a path into the kit config directory, git's hook-skipping flag, the user's Moab and Hawthorne commands,
    a cloud provider's name, the Claude CLI's bare name as an argument, `git remote` and `git config`, and `gh`. No
    verify line below holds any of them. A 0.7.0 verifier call combining the tarball check with `git remote -v` was
    refused.
23. **`agent-verify paths` wasn't run for this plan:** agent-verify is running in the main checkout, and the lead asked
    for no second run. The release touches no package code; T3's and T4's files are docs at the repo root and under
    `docs/specs/`.

## Locked-file pre-scan (campaign core-0-7-0 D-7 A, recounted for this stage)

`PROTECTED_TESTS` locks every `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh`; the run's
test guard locks `tests/*`. No night task owns a test file, a fixture, a mock line, a render sum or an `agents/*.md` or
`skills/*/SKILL.md` source. T1 is the only test edit (the user's, by day). The locked files that read what the night
writes, each run by the task that writes it:
- VERSION and CHANGELOG.md: `tests/test-release-files.sh` (44 checks on main; first `## ` heading
  `## <VERSION> (YYYY-MM-DD)`, no `## Unreleased`), `tests/test-kit-info.sh` (`kit-info --version` reads VERSION; 183
  checks), and the `## Unreleased` checks in `test-kit-info-config-trust.sh`, `-stamp-trust.sh` and `-verify-kit.sh`.
- MIGRATION.md: `tests/test-migration.sh` (238 checks; sections, key rows, `/web-` and kit names anywhere),
  `tests/test-lean-keys-0-8-0.sh` (Needs attention 11), and six tests reading "New adapter keys", which T3 leaves alone.
- `docs/specs/roadmap-1-0/tasks.md`: `tests/test-backlog-seed.sh` (48 checks after T1) and
  `tests/test-status-backlog.sh`.
- Every tracked file: `tests/test-clean.sh` (3 checks).
All of them pass on main with T1's patch applied (the planner's run on a scratch copy: 1-41 s each, the lean-keys file
126 s for 214 checks, so T3's verify line takes about 3 minutes). `agent-verify full` runs every one.

## Every task

- Git: one git command per Bash call; commit named paths only, never `-A` or `.` (bind-mounted placeholders at the
  repo root). Commit before reporting. Never resume a subagent with `SendMessage`.
- R9 for every added line: no kit name, person's name, host, account or cloud provider; no run of twelve digits; email
  addresses only at the reserved example domains; lines of 120 characters or fewer, as the files' own style.
- Nothing kit-specific is fixed by guessing: a fact the notes and the code don't settle becomes a brief in
  `docs/proposals/release-0-8-0-<n>.md` that passes `dec_lint` (labels in full), and the task parks.
- Never `--force`, sync into a kit, run `tools/kit-install.sh` for real, tag, push or open a PR (R16).

## Tasks

### T1: The user's locked edit and the backlog retargets (by day; tasks.md T1)
- verify: `bash tests/test-backlog-seed.sh && kit-status backlog list --status all --json | jq -e '[.[] | select((.num == 51 and .target == "v0.9.0") or (.num == 52 and .target == "v0.10.0") or (.num == 78 and (.status | startswith("done"))))] | length == 3'`
- goal: `tests/test-backlog-seed.sh` stops pinning targets (B-78), then B-51 moves to v0.9.0, B-52 to v0.10.0, and B-78
  is `done` (R11, roadmap-1-0 D-4 A, campaign D-4 A)
- requirements: R11, R17
- size: S (one locked file: check 2 drops `target`, check 4 drops two target pins; 50 checks become 48)
- milestones: M1, M2
- owns: `tests/test-backlog-seed.sh` (the user's); `docs/specs/backlog.md` (through `kit-status backlog set` only)
- how: the user runs `.agent/actions/15-s7-b78-locked.sh` on main with a clean tree. It checks the branch, the tree and
  that this plan is committed, applies `.agent/actions/15-s7/b78-locked.patch`, runs the test and commits
  `test(T1): the backlog seed test no longer pins targets (B-78; release-0-8-0, by the user at the S7 check-in)`. Then
  the lead, on main: `kit-status backlog set B-51 target v0.9.0`, `kit-status backlog set B-52 target v0.10.0`,
  `kit-status backlog set B-78 done "core 0.8.0, release-0-8-0 T1"`, the verify line, and
  `kit-status set release-0-8-0 task T1 done --owner user --branch main` (Needs attention 2).
- tests: already committed (the edit is to a committed test; no test-writer).
- deps: none (this plan committed on main first)
- risk: medium. A locked test; it only stops comparing a field the backlog is meant to change, and passes 48/48 before
  and after the retargets (the planner's scratch run before; design.md's for both).

### T2: The vendored-copy check (tasks.md T2)
- verify: `cd "$TMPDIR/vendored-check" && test ! -e docs/specs && n=0 && fails=0 && for f in $(grep -l 'docs/specs' tests/test-*.sh); do n=$((n+1)); bash "$f" > "$TMPDIR/vendored-check-logs/${f#tests/}.log" 2>&1 || { echo "not ok $f"; fails=$((fails+1)); }; done; echo "vendored-check: $n files, $fails failed"; test "$n" -ge 116 && test "$fails" = 0`
- goal: every test file that reads `docs/specs` passes (a `# SKIP` counts) in a copy of the core without `docs/specs/`,
  as a kit's vendored `core/` is; any that fails becomes a brief for the user's edit (R13)
- requirements: R13, R17
- size: S (nothing committed)
- milestones: M2
- owns: nothing committed. Scratch only under `$TMPDIR/vendored-check/` and `$TMPDIR/vendored-check-logs/`. A failure:
  `docs/proposals/release-0-8-0-<n>.md`, a brief that passes `dec_lint`, and the task parks.
- in place: the lead (or an implementer without worktree isolation), in the main checkout on the ship branch, clean
  tree; `hawthorne task release-0-8-0 T2 done --branch <ship>`.
- steps:
  1. `grep -l 'docs/specs' tests/test-*.sh | wc -l` (116 at S6's head; Needs attention 15).
  2. `git archive --format=tar -o "$TMPDIR/vendored-check.tar" HEAD`
  3. `mkdir -p "$TMPDIR/vendored-check" "$TMPDIR/vendored-check-logs"`
  4. `tar -xf "$TMPDIR/vendored-check.tar" -C "$TMPDIR/vendored-check"`
  5. The verify line, in the background (about 45 minutes; 0.7.0's 114 files took about an hour with `fast`).
  6. `bash "$TMPDIR/vendored-check/tests/slot-fixtures.sh"`, and note its exit (a helper, not a test).
- tests: already committed (the 116 locked files are the check; R17 adds none). No test-writer.
- deps: T1
- risk: low. A failure parks T3 until the user decides; a locked-test edit is the user's.

### T3: VERSION, CHANGELOG and MIGRATION for 0.8.0, one release commit (tasks.md T3)
- verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh && bash tests/test-clean.sh && bash tests/test-lean-keys-0-8-0.sh`
- goal: the repo describes 0.8.0, in one commit, `release: 0.8.0 (VERSION, CHANGELOG, MIGRATION 0.7.0 to 0.8.0)`
- requirements: R1, R2, R3, R4, R5, R6, R7, R8, R9, R17
- size: L (Needs attention 14; one commit by design, so it can't be split)
- milestones: M2
- owns: `VERSION`; `CHANGELOG.md` (only the new entry, above `## 0.7.0 (2026-12-09)` at `:3`); `MIGRATION.md` (only
  the new `## 0.7.0 to 0.8.0` section after `## 0.6.2 to 0.7.0`, the last section, `:547`); `README.md` (the Layout
  block's `lib/` row, Needs attention 13); `AGENTS.md` only under R8 (nothing expected). If R7 fails: a brief at
  `docs/proposals/release-0-8-0-keys.md` and no commit. Scratch scripts under `$TMPDIR` (Needs attention 17).
- what goes in: design.md's "CHANGELOG.md" and "MIGRATION.md".
  - CHANGELOG `## 0.8.0 (<date -u +%F>)`: R3's paragraph (the six keys and their 0.7.0-behaviour defaults, the
    `SECOND_OPINION_*` defaults being the Codex commands 0.7.0 ran; the new commands, verbs and flags: `agent-verify
    ratchet [--accept]`, the module verbs `attention <merge-base>` and `counts <lint|typecheck> <dir>`, `AV_SECTION`,
    `kit_probe_tool` exit 4, `kit-info result-schema` and `result-check <file>`, `.agent/logs/<mode>-result.json`,
    `~/.config/<KIT_NAME>/pending/`; no adapter.sh function added; a link to MIGRATION.md's section); then the six
    bold-led blocks in campaign order with no `###` (guard's "Open after review r2" heading becomes bullets); the
    "Tests:" bullet (Needs attention 6); `**Known limits** (accepted for 0.8.0)` by spec (Needs attention 7, 8, 9).
  - MIGRATION `## 0.7.0 to 0.8.0`, in 0.7.0's shape: the sync step with the 0.8.0 tarball and the reinstall step (one
    command per fence, as design.md); each key with its default and what a kit that sets it does; each spec's
    MIGRATION text for any kit (Needs attention 10); the re-approval line (Needs attention 12); the behaviour changes in
    brief, the guard's new false refusals among them, ending with a pointer to 0.8.0's Known limits. Lists and step
    blocks only (Needs attention 11).
- before committing:
  - read every bullet of the six notes against the entry (R4): nothing dropped, nothing narrower;
  - R5: the bold-span script, line by line (35 spans at S6's head; recount);
  - R7: the key and function comparison (Needs attention 4); stop with the brief if it fails;
  - R6: the re-approval line, read from `hw_approval_hash` and `git diff 0082910 -- lib/hawthorne/ templates/ hooks/`;
  - R9: every added line through the pattern file (`grep -f`, Needs attention 17), no run of twelve digits;
  - the verify line.
- tests: already committed (the five locked files in the verify line; R17 adds none). No test-writer.
- deps: T2, with no unresolved failure brief
- risk: low for code (none changes), high for the release: a missed or narrowed behaviour misleads every kit that
  syncs, a wrong re-approval line strands a prepared run, a named kit fails R9. The review in T5 reads all of it.

### T4: Tick the roadmap's fourteen v0.8.0 rows (tasks.md T4)
- verify: `test "$(awk '/^## v0.8.0/,/^## v0.9.0/' docs/specs/roadmap-1-0/tasks.md | grep -cE '^- \[x\] .*: core 0\.8\.0, (core-0-8-0-[a-z]+|release-0-8-0) \(B-[0-9]+\)$')" = 14 && test "$(awk '/^## v0.8.0/,/^## v0.9.0/' docs/specs/roadmap-1-0/tasks.md | grep -c '^- \[ \]')" = 0 && bash tests/test-backlog-seed.sh && bash tests/test-clean.sh`
- goal: the fourteen rows ticked, each keeping its text and `(B-<n>)` and naming where it landed, in one commit,
  `docs(release-0-8-0): tick the roadmap's v0.8.0 rows`
- requirements: R10, R17
- size: S (14 changed lines)
- milestones: M2
- owns: `docs/specs/roadmap-1-0/tasks.md`, the `## v0.8.0` section only
- what goes in (D-2 A, the recommendation; Open questions 1): `- [x] <row text>: core 0.8.0, <spec> (B-<n>)`, the
  note between the row's text and its B-id. Rows: C-21 (B-1), C-23 (B-2), C-24 (B-3), C-40 (B-4), C-41 (B-5) and
  `core-0-8-0-verify`; C-27 (B-6), IA-6.1 (B-7), IA-11.1 (B-8) and `core-0-8-0-review`; IA-8 (B-9), C-43 (B-11) and
  `core-0-8-0-lean`; IA-5.1 (B-10) and `core-0-8-0-ratchet`; C-28 (B-12), C-42 (B-13) and `core-0-8-0-install`;
  REL-0.8.0 (B-14) and `release-0-8-0`. No other row moves. If D-2 is answered B, the user's widened seed test comes
  first, and the verify line's pattern moves the note after the B-id.
- tests: already committed (`tests/test-backlog-seed.sh` as T1 leaves it, and `tests/test-clean.sh`). No test-writer.
  The planner's scratch run: 48/48 and 3/3 with the D-2 A form; 47/48 with the note at the end.
- deps: T3 (the ticks name a release that exists on the branch), and D-2 answered
- risk: low. The seed test catches a wrong B-id, a moved row or a note after the B-id.

### T5: Review, release check and tarball (tasks.md T5)
- verify: `grep -q "^release-check: PASS 0\.8\.0 (.*, sha256 $(cut -d' ' -f1 dist/agent-kit-core-0.8.0.tar.gz.sha256))" .agent/tmp/release-check-0.8.0.log && (cd dist && sha256sum -c agent-kit-core-0.8.0.tar.gz.sha256) && test "$(tar -xzOf dist/agent-kit-core-0.8.0.tar.gz agent-kit-core-0.8.0/VERSION)" = 0.8.0`
- goal: the release files and ticks reviewed with the Codex second opinion and fixed, then `tools/release-check.sh`
  passes on the branch's head and `tools/make-release.sh` builds `dist/agent-kit-core-0.8.0.tar.gz` and its `.sha256`
  once, from that head (the verify line ties the two: release-check's tarball and make-release's have the same sum)
- requirements: R14, R15, R16, R17
- size: S (nothing committed apart from the review's fix round)
- milestones: M2
- owns: nothing committed by the task itself; the fix round owns `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, `README.md`
  and `docs/specs/roadmap-1-0/tasks.md`, the same lines as T3 and T4. The review file under the main checkout's
  `.agent/review/`; the release-check log at `.agent/tmp/release-check-0.8.0.log`; `dist/` (ignored).
- in place: the lead, in the main checkout on the ship branch with a clean tree (make-release refuses a dirty one);
  the reviewer and the fix round's implementer are spawned from there (Needs attention 3, 19).
- steps (Needs attention 19, 20):
  1. `agent-verify full`, in the background; a FAIL stops here.
  2. The reviewer with the Codex second opinion on `main...HEAD` (T3's and T4's commits): R1-R10 against the notes
     and the code, R9, the re-approval line, and every MIGRATION step followed literally.
  3. One fix round on the confirmed findings, by an implementer, `fix(release-0-8-0): review r1 ...`; then a short
     round 2 on the fix diff alone. A round-2 finding gets one more fix commit; the evidence says why no round 3.
  4. `agent-verify full` again, in the background, if anything was committed in 3.
  5. `tools/release-check.sh > .agent/tmp/release-check-0.8.0.log 2>&1`, in the background (about 30 minutes).
  6. Only after `release-check: PASS 0.8.0`: `tools/make-release.sh`. Never `--force`. `dist/` holds 0.6.1, 0.6.2 and
     0.7.0 tarballs, no 0.8.0, so the first build succeeds.
  7. The verify line; the path, the commit and the sha256 go in the evidence.
- tests: already committed (release-check runs the release's whole `tests/run.sh` in a scratch kit; `full` runs it
  here). No test-writer.
- deps: T3, T4
- risk: low. A FAIL is reported with its log's tail and M2 isn't reached; it's never worked around. Nothing is synced,
  installed for real, tagged, pushed or published (R16).

### T6: The backlog's `done` sets (by the lead at the check-in after S7; tasks.md T6)
- verify: `kit-status backlog list --status all --json | jq -e '[.[] | select(.num as $n | [1,2,3,4,5,6,7,8,9,10,11,12,13,14,54,68,90,96] | index($n)) | select(.status | test("^done core 0\\.8\\.0, (core-0-8-0-[a-z]+|release-0-8-0)"))] | length == 18'`
- goal: B-1 to B-14, B-54, B-68, B-90 and B-96 `done`, each naming where it landed (R12, D-1 A)
- requirements: R12
- size: S (18 `kit-status backlog set` lines)
- milestones: none
- owns: `docs/specs/backlog.md`, through `kit-status backlog set` only, on main
- what goes in: `kit-status backlog set B-<n> done "core 0.8.0, <spec>"`: B-1 to B-5 and B-68 `core-0-8-0-verify`;
  B-6, B-7 and B-8 `core-0-8-0-review`; B-9, B-11 and B-54 `core-0-8-0-lean`; B-10 `core-0-8-0-ratchet`; B-12 and B-13
  `core-0-8-0-install`; B-90 and B-96 `core-0-8-0-guard`; B-14 `release-0-8-0`. Today B-10, B-14 and B-51, B-52, B-78
  are `open`, the rest `specced` (the planner's read). Then `kit-status set release-0-8-0 task T6 done --owner lead`.
- not in the night: a run's overlay doesn't allow `kit-status backlog` (`lib/hawthorne/overlay.sh:136-141`), and the
  stage's `Covers:` line leaves T6 out (Needs attention 1).
- tests: none apply; the verify line reads the result.
- deps: T5
- risk: low. An entry left unset shows in the Definition of done's backlog check at `moab close`.

## Estimate

An estimate from measured history, not a commitment: release-0-7-0's night (4 tasks, 2 h 34 min, 114 files in its
vendored check) and the core-0-8-0 journal's timings (`fast` 1,040-1,350 s when it runs the tests; review with Codex
10-40 min; a docs fix round 20-30 min). The agents' writing times are guesses.

| step | estimate |
|---|---|
| T2 vendored-copy check (116 files, in the background) and `fast` | 50-70 min |
| T3 release files, checks and `fast` (L: twice 0.7.0's input) | 80-110 min |
| T4 roadmap ticks and `fast` | 15-30 min |
| T5: `full`, review r1 with Codex, fix round, round 2, `full` again | 100-140 min |
| T5: release-check in the background, then make-release | 35-45 min |
| verifier and evidence (the verifier doesn't run `full`) | 20-30 min |
| **total** | **about 5-7 h**, inside the 10 h night, with room for one retry of T3 |

If the night runs short, the step that waits is release-check and the tarball (M2 moves a day); nothing is built before
the review's fixes are in.

## Task index

| id | size | deps | milestones | goal | tasks.md |
|---|---|---|---|---|---|
| T1 | S | - | M1,M2 | The user's locked seed-test edit (B-78), then B-51 and B-52 retargeted and B-78 done | T1 |
| T2 | S | T1 | M2 | Vendored-copy check: every test naming docs/specs passes in a core copy without it | T2 |
| T3 | L | T2 | M2 | VERSION 0.8.0, CHANGELOG's 0.8.0 entry, MIGRATION's 0.7.0 to 0.8.0, one release commit | T3 |
| T4 | S | T3 | M2 | Tick the roadmap's fourteen v0.8.0 rows, each naming where it landed | T4 |
| T5 | S | T3,T4 | M2 | Review with Codex and fixes, then release-check PASS 0.8.0 and the tarball | T5 |
| T6 | S | T5 | - | The backlog's done sets for the 18 entries, by the lead at the check-in after S7 | T6 |

M2's critical path is T1 → T2 → T3 → T4 → T5, every night task. T1 is the only task on M1's. `kit-status` prints the
whole DAG's critical path, which ends at T6; T6 is on no milestone's path, and the campaign's Definition of done checks
it at `moab close`. (Imported on a scratch copy of main: `kit-status sync` read 2 milestones and 6 tasks, and `set
phase planned` passed.)

```mermaid
graph TD
  T1["T1 locked seed-test edit, backlog retargets (user and lead, by day)"] --> T2["T2 vendored-copy check (S)"]
  T2 --> T3["T3 release files, one release commit (L)"]
  T3 --> T4["T4 roadmap ticks (S; D-2)"]
  T3 --> T5["T5 full, review with Codex and fixes, release-check, make-release (S)"]
  T4 --> T5
  T5 --> T6["T6 backlog done sets (lead, check-in after S7)"]
