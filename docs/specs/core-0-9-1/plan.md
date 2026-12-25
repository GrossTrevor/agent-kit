# core-0-9-1: plan

Release 0.9.1, a patch: the `EXTRA_FAST_CMD` guard holes (B-112, B-115, B-119, B-120, B-121), release-check in the
sandbox (B-274), and the release. One spec, two Hawthorne nights of 10 h, one foreground task at a time.
Inputs: requirements.md (R1-R21, M1, M2, approved 2026-12-24), design.md, tasks.md (T1-T5), decisions.md (D-1 A, D-2 A,
D-3 A, D-4 A). Every decision in the `repo` log is decided. Facts were read on 2026-12-24 at `e44884f`, whose code is
`v0.9.0`'s (only docs differ).

| night | tasks | ship branch |
|---|---|---|
| 1, 2026-12-25 | T1, T2 and the guard's reviews | `ship/core-0-9-1-guard` |
| 2, 2026-12-26 | T3, T4 (review, release-check, tarball) | `ship/core-0-9-1-release` |
| by day, after the second merge | T5, by the lead on main | main |

## Open questions

None. D-4 is decided, A (2026-12-24): T2 also closes `((++${e}KEY))` and `a=([KEY $OP 5]=1)`. They are in R2 and R3,
and their false refusals in R10.

Nothing here needs a production action: pushes, PRs, merges, the tag and the GitHub release are the user's (R19).

## Needs attention

1. **Two plain Hawthorne runs, not a campaign (recommended).** `hawthorne init` takes `--only` and `--ship` without
   `--campaign`: the help says "moab adds" them, but `cmd_init` (`lib/hawthorne/run.sh:450-531`) only needs the slug to
   be in the run and the tasks to exist. A campaign would add a campaign.md to write and approve, for two nights.
   What two runs give up, and the replacement:
   - *The journal.* Night 1's lead writes its lessons in the evidence file, and night 2's prep copies what matters into
     the delegation file.
   - *The report's `mark` steps.* **After night 1 the morning report prints `kit-status mark core-0-9-1 pr-open` and
     `merged` (`lib/hawthorne/report.sh:235-241` leaves them out only for a campaign). Don't run them until night 2's
     merge:** night 2's preflight FAILs a spec that is already `pr-open` or `merged` (`run.sh:265`).
   - *The approval doesn't cover the ship branch's name* (`overlay.sh:439-443`): read it in the run file first.
2. **Neither ship branch is called `ship/core-0-9-1`.** Hawthorne and kit-status prefer that name when it exists, so a
   leftover from night 1 would give night 2 an old plan.md and give `--check` the wrong branch.
   The review and evidence files follow the branch: `.agent/review/ship/core-0-9-1-guard.md` on night 1, `-release.md`
   on night 2, always by the main checkout's absolute path.
3. **The sketch misses more than the split key after a quoted blank.** Probed on `p1.diff`; each sets the key and runs:
   - `((++$1KEY))`, `((--$1KEY))`, `((-- $1KEY))`, `let ++$1KEY`. R2 says "in every rule", but design.md names only the
     `pre` and `pre2` patterns, and the rules for `++` and `--` before a key use neither. T2 widens those rules too, for
     one or more parameters (`++$1$2KEY`). That is R2's wider prefix, which R6 allows, not a new rule.
   - `declare +x -i y; y="KEY $OP 5"`. R3 covers it ("an option word holding `i`"); the sketch reads only `-` words
     before the `-i`.
4. **The guard's review budget is five rounds** (0.8.0's took five, S7's four). R17: every fix round gets its own
   review, and every round compares the head with main as well as with the last round. T2 has the order and the
   stopping rule.
5. **Night 2 needs night 1 approved and merged.** If night 1 ends on `fix-needed`, the remaining rounds run by day on
   2026-12-26 and night 2 starts late or moves a day (target 2026-12-27). If the guard is approved by round 2, night 2's
   work can run by day instead (D-3).
6. **The lead wrote the three check scripts** ("Verify lines and checks/"). T3's two fail on today's tree and pass on a
   mock-up of the finished one. `tarball.sh` was only seen failing, with no 0.9.1 tarball to read.
7. **R16 can't hold for REL-0.9.1:** its row has no backlog entry, so it has no `(B-<n>)`. It ends with
   `: core 0.9.1, core-0-9-1`, as REL-0.8.3's does. The other three rows follow R16 as written.
8. **T5's list and the roadmap agree, by text.** K-24 ends with `(B-119)` and names B-112, B-120 and B-121 in its text,
   because `tests/test-backlog-seed.sh` allows one B-id at the end.
9. **No e2e task.** `kit-info slots e2e` is the kit's Playwright slot, for UI journeys and HTTP endpoints. Neither
   changes here; the new tests drive the guard and `agent-verify fast --all` on both mocks.
10. **The CHANGELOG date is UTC** (R13): `date -u +%F` at T3's commit, likely 2026-12-27 on a Pacific night.

## By day: what happens before each night

The lead turns the user's commands into numbered steps (CORE-RULES, Copy-ready steps).

**Before night 1 (2026-12-25)**
1. Done 2026-12-24: D-4 answered, and R2, R3, R9 and R10 edited.
2. Lead: commit the check scripts, the spec, `decisions.md` and this plan on main.
3. User: push main.
4. Lead, in the main checkout on main: `/hawthorne prep core-0-9-1`, with nothing else running (preflight runs `fast`,
   about 30 minutes). The init line needs two flags the skill doesn't show:
   `--only core-0-9-1=T1,T2 --ship core-0-9-1=ship/core-0-9-1-guard`, with `--budget 10h --retries 3`.
   The delegation file is S9's text (`.agent/moab/archive/core-0-9-0/delegation-S9.md`) with this spec's limits:
   no adapter key, command or flag; no change outside the `owns` lists; anything that loosens the guard parks.
5. User: read the dry run (0 refused rows expected), approve the overlay, then start the run from their own terminal.

**Between the nights (2026-12-26, by day)**
1. Lead: read the review. If line 1 isn't `approve`, finish the rounds first.
2. User: push the guard branch, open the PR, merge it, and pull main. Skip the report's two `mark` steps.
3. Lead, on main: `tools/release-check.sh` once, in the background and sandboxed, output to
   `.agent/tmp/release-check-0.9.1-base.log` (about 40 minutes, nothing else running). It prints `PASS 0.9.0`, because
   VERSION hasn't moved. This is T1's first full proof in the sandbox. If it fails there, the user runs it in their
   own terminal, and a fix is agreed before night 2.
4. Lead: prep again, after that check has ended: `--only core-0-9-1=T3,T4 --ship core-0-9-1=ship/core-0-9-1-release`.
   Init drops the done T1 and T2 from T3's deps, and refuses if their branches aren't in main.
5. User: approve and start.

**After night 2**
1. User: push the release branch, open the PR, merge, tag the commit release-check passed on, push the tag, create the
   GitHub release from the notes file, and sync kits. Then the `mark` steps.
2. Lead: T5 on main.

## Verify lines and checks/

Every verify line is plain `bash <file>` commands joined by `&&`, because the overlay allows only plain commands. In
release-0-9-0, loops and `$(...)` in the plan got 20 lines refused. The three checks that need shell logic go in
`docs/specs/core-0-9-1/checks/`. They are modelled on `docs/specs/release-0-9-0/checks/`, mode 100755, clean under
`shellcheck -x -S style`, print `ok` or `not ok` lines and exit 1 on any failure. No task edits them: one that looks
wrong is a brief, and the task parks.

| script | used by | it checks |
|---|---|---|
| `release-files.sh` | T3 | VERSION is `0.9.1`; CHANGELOG's first `## ` heading is `## 0.9.1 (<date>)`; MIGRATION.md has one `## 0.9.0 to 0.9.1`; every file in `git diff --name-only v0.9.0 HEAD -- tests/` is named in the 0.9.1 entry; `KA_KEYS` and `KA_FUNCTIONS`, whole entries, are the same from `lib/adapter.sh` and `git show v0.9.0:lib/adapter.sh`, each sourced in a child bash with no adapter, and neither list is empty |
| `roadmap.sh` | T3 | `## v0.9.1` holds four ticked rows and no open one: K-24 (B-119), K-25 (B-115) and K-26 (B-274), each with `: core 0.9.1, core-0-9-1` before its B-id, and REL-0.9.1 ending with it |
| `tarball.sh` | T4 | release-0-9-0's, for 0.9.1: `.agent/tmp/release-check-0.9.1.log` has `release-check: PASS 0.9.1` with the sum in `dist/agent-kit-core-0.9.1.tar.gz.sha256`, the tarball matches it, and its VERSION is `0.9.1` |

## Locked edits needed

**None.** `PROTECTED_TESTS` locks `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh`; a run's
guard locks all of `tests/`. Recounted at `e44884f` (418 test files):

- **The guard's code.** The 15 guard files pass on the spec's sketch. They also pass on the planner's extension of it,
  with Needs attention 3's forms and D-4 A's (run 2026-12-24).
- **ADAPTER.md's `EXTRA_FAST_CMD` bullet and the guard's comment** have one reader,
  `tests/test-verify-guard-structural-0-8-0.sh:541-579`. The other tests that open ADAPTER.md read table rows, named
  sections or phrases elsewhere. That reader needs, and T2 must keep:
  - the bullet's first words (``- A repo's own `EXTRA_FAST_CMD` that sets a guard key``) and its last line
    (`- A kit mode's script gets no guard key.`);
  - in both texts, `1024`, `32`, `script file` and 0.8.0's four false-refusal examples, character for character;
  - no `4096` in the bullet;
  - the comment as one unbroken block of `#` lines, starting on the `av_extra_fast_guard() {` line.
- **The `LIMIT:` comment** in `av_guard_strip_raw`: no test reads it.
- **`tools/release-check.sh` line 15:** three locked files read the script, and none reads that line
  (`tests/test-install-review-s4c-round2.sh:104-110`, `-round3.sh:111-114`, `tests/test-release-files.sh:123`).
- **The roadmap:** `tests/test-backlog-seed.sh` checks rows against seed lines only under the headings in its `LATER`
  list (`:75`), and v0.9.1 isn't one. Under v0.9.1 it only refuses a B-id that two rows name.
- **VERSION, CHANGELOG.md, MIGRATION.md:** the readers compare VERSION with the first heading or pick sections by exact
  heading (`## 0.8.3 to 0.9.0`, "New adapter keys"), so a new last section moves none of them.
- **Tried:** a scratch clone with the sketch, text added to the bullet and the comment, line 15, VERSION `0.9.1`, a
  CHANGELOG entry, a new last MIGRATION section and the four ticks. All 84 test files that name ADAPTER.md, MIGRATION,
  CHANGELOG, VERSION, the roadmap or release-check pass on it (2026-12-24).
- **Still not run on it:** the rest of `tests/`. By grep, none of those files names the changed text. `fast` after T2's
  merge is the first full proof.

A fix round's tests are new files, so they lock too: the next round never edits them.

## Every task

- **One shared rules file for all agents:** the lead writes this section and the task's own into each brief.
- Nobody but the lead runs `agent-verify`. It takes 27 to 35 minutes (`fast` and `full` alike), so it runs in the
  background, one at a time, never beside another test run or release-check.
- Edit with the file tools only, never through a heredoc or `sed -i`. The run's guard reads the whole command line, so
  a line naming an env file or a path into the kit's config directory is refused even as text.
- Commit named paths only, never `-A` or `.`; one git command per call; commit before reporting. Subjects are
  `test(Tn): …`, `feat(Tn): …`, `fix(Tn): …`: `kit-status --check` reads them.
- Test-writer first. The implementer then runs `git merge --ff-only <the test-writer's branch>`, and only its branch
  merges into ship. The lead never changes directory into a worktree, and never resumes a subagent with `SendMessage`.
- **A new test file, before its first commit** (it is locked afterwards):
  - proven red against 0.9.0's code, then green against a real fix, each exit check seen failing once;
  - mode 100755; `shellcheck -x -S style` clean from the repo root; `bash tests/test-clean.sh` passes;
  - no run of twelve digits; no kit's or person's name; synthetic data only;
  - sources `tests/lib.sh`, calls the core by path, needs no git history (it also runs in a kit's vendored copy);
  - `code <name> <want>` takes two arguments: it reads `$rc` itself.
- A broken committed test is redone from a fresh worktree with its assertions in a new file. The old branch isn't
  merged.
- The `agent-verify` on PATH is the installed 0.9.0, so only the tests exercise the new guard.

## Tasks

### T1: The scratch name without a dot (K-26, B-274)
- verify: `bash tests/test-release-check-scratch-0-9-1.sh && bash tests/test-install-review-s4c-round2.sh && bash tests/test-install-review-s4c-round3.sh && bash tests/test-release-files.sh`
- goal: release-check's scratch directory has no dot of its own, so it can pass in the sandbox
- requirements: R11, R21
- size: S
- milestones: M2
- deps: none
- owns: `tests/test-release-check-scratch-0-9-1.sh` (new, test-writer); `tools/release-check.sh`, line 15 only
  (implementer)
- risk: low. One line in a tool that kits don't run. The proof that matters is the day run between the nights.
- test: take the script's own `S=$(mktemp …)` line (exactly one, or fail), run it in a child bash with `TMPDIR` set to a
  scratch directory, and check that the directory exists, sits in `TMPDIR`, and has a basename matching
  `^release-check-[A-Za-z0-9]+$`. Check only the basename: `$WORK` has a dot itself. With a dot in `TMPDIR` it
  still succeeds (R11's IF). Never run the whole script.

### T2: The guard holes (K-24, K-25: B-119, B-120, B-121, B-112, B-115), "+1 review"
- verify: `bash tests/test-verify-guard-holes-0-9-1.sh && bash tests/test-verify-guard-property-0-9-1.sh && bash tests/test-verify-guard-keys-0-6-2.sh && bash tests/test-verify-guard-keys-d13-0-6-2.sh && bash tests/test-verify-guard-keys-d13-r7-0-6-2.sh && bash tests/test-verify-guard-keys-d13-r8-0-6-2.sh && bash tests/test-verify-guard-keys-b68-0-8-0.sh && bash tests/test-verify-guard-keys-b68-r9-0-8-0.sh && bash tests/test-verify-guard-keys-b68-r10-0-8-0.sh && bash tests/test-verify-guard-structural-0-8-0.sh && bash tests/test-verify-guard-cost-0-8-0.sh && bash tests/test-verify-guard-r1-0-8-0.sh && bash tests/test-verify-guard-r2-0-8-0.sh && bash tests/test-verify-guard-r3-0-8-0.sh && bash tests/test-verify-guard-r4-0-8-0.sh && bash tests/test-verify-config-guard-keys.sh && bash tests/test-verify-config-guard-keys-review-s3.sh`
- goal: every line in requirements.md's table that sets a guard key is refused, nothing 0.9.0 refuses now runs, and the
  comment says where a new rule goes
- requirements: R1, R2, R3, R4, R5, R6, R7, R8, R9, R10, R17, R21
- size: L (about 40 changed lines of code, 30 of comment and docs, 450 of tests, and a verbatim fixture). It can't be
  split: `config.sh` belongs to one task, and the tests stay red until all of it lands.
- milestones: M2
- deps: none. T1 runs first because it is short and shares no file.
- owns:
  - test-writer: `tests/test-verify-guard-holes-0-9-1.sh`, `tests/test-verify-guard-property-0-9-1.sh`,
    `tests/fixtures/guard-0-9-0-config.sh` (all new)
  - implementer: `lib/verify/config.sh`, `ADAPTER.md` (the `EXTRA_FAST_CMD` bullet only)
  - fix round n: a new `tests/test-verify-guard-r<n>-0-9-1.sh`, and the implementer's two files
- risk: high. It protects a repo's own test and branch settings from its config line, and past guard fix rounds loosened
  what they fixed. R7's frozen copy and the 15 locked files are the check.

**The material for both agents,** in the main checkout's `.agent/tmp/core-0-9-1-proto/`: `p1.diff` (the sketch),
`probe.sh <core dir>` (the table's lines), `fuzz.sh` and `fuzzdeep.sh <core dir> <seed> <seconds>`. They're scratch
files: read and run them by absolute path, and commit none. The sketch isn't the implementation: Needs attention 3, plus
the split key after a quoted blank (`export {"a b",PROTECTED_TEST\S,X}=x`), are what it is known to miss.

**The test-writer:**
- Copy the fixture with `git show v0.9.0:lib/verify/config.sh`, `cmp` the two, and name its origin in the property
  file's header. No test compares it with the tag: a vendored copy has no history.
- Copy the harness shape from `tests/test-verify-guard-structural-0-8-0.sh`: `mkkit`, the child bash that sources
  `run.sh` and `config.sh`, `env -i`, `timeout`, stubs first on PATH, a scratch core holding the frozen guard.
- Holes file: every line of requirements.md's table, Needs attention 3's forms and D-4 A's two, for plain and
  split keys. Each is first shown to set the key in a child bash, then refused directly for all six guard keys, and
  through `agent-verify fast --all` on both mocks with the step never running. B-112's line and R10's false refusals set
  nothing, and the file says so. Then R9's controls, both ways, with the step running; R6's lines with 33 levels after
  the key; R8's at the cap; and R10's texts in ADAPTER.md and the comment.
- Property file: seed and line count from the environment, the seed printed on a failure, and a failure if zero lines
  set the key or if 0.9.0's guard lets none of them run (R5). R7 runs the same lines, and the locked files' refused
  lines, through both guards.
- **Trap: nested filler must expand to nothing** (`${e:-${e:-}}`, with `e` unset). Filler that leaves one character
  makes another name, no line sets the key, and the test passes while proving nothing. Count the key-setting lines among
  the deep ones separately, and require some.
- **Trap: an unset key marked for export isn't in the environment,** so the step sees nothing until the line sets it.
  An arithmetic case needs `export KEY` or `set -a` first, or the harness reads a working hole as harmless.
- To prove the files green, finish the sketch in a scratch copy of the core under `$TMPDIR`. Save that diff as the main
  checkout's `.agent/tmp/core-0-9-1-proto/p2.diff` and report its path; don't commit it.

**The implementer:**
- Start from `p2.diff` as a reference, not as the answer: read R1 to R10 against it.
- New checks go in `av_guard_struct` or the arithmetic test. `av_guard_strip_raw`, `av_guard_brace`, `av_guard_ops` and
  the u2/u2t loop get no new rule (R6). The `LIMIT:` comment says a new rule goes in the structural check, citing D-1.
- For R1, look for the split key in s with `ksp`. In t a quoted blank looks unquoted.
- Capture before testing, and end any here-string loop with `|| return 1`: a check that can't run refuses.
- Prefix new locals. An unprefixed name in a sourced file trips shellcheck in locked tests; run `tests/run.sh`'s whole
  shellcheck list, not only this file.
- Keep what the locked structural test reads ("Locked edits needed").
- Before reporting: the verify line, then `fuzz.sh` and `fuzzdeep.sh` with two new seeds, 40 s each, 0 misses.

**The review rounds, by the lead** (they come before `hawthorne spec … done`, which refuses an unapproved review only
once and then finishes the spec as not ready):
1. After T2's merge: the verify line, then `fast`. Then `agent-verify full` in the background, with review r1 beside it.
2. Reviewer brief: the review file's absolute path; the Codex second opinion on `main...HEAD`; R1 to R10; the fuzz
   scripts with new seeds, short runs only while `full` is going; line 1 is `approve`, `fix-needed` or `spec-question`.
   A refused command ends that line of work, with no retry in another form: the committed tests exercise the guard.
3. A fix round's brief names the findings and forbids any other change. Its tests are a new file, red first. The lead
   reads the diff before the review and asks of each line whether it lets anything through.
4. Each further round reviews the fix diff **and** main against the head. Copy the last round to
   `…-guard-r<n>.md` first; the latest verdict stays in the plain file.
5. `full` once on each reviewed head, not after every commit.
- **What must be fixed:** a line in R1 to R5's forms that sets a key and runs; anything 0.9.0 refuses that now runs;
  R8 or R9 broken; a doc that is wrong. **What goes to the backlog and Known limits:** a hole 0.9.0 has too and no
  requirement names. A name built by an expansion, and a key set by `read`, `printf -v`, a nameref, `exec {KEY}<f` and
  the like, are out of scope already.
- **The cutoff (D-7 A, 2026-12-25):** fix round 6 is the last. From its review on, a line in R1 to R5's forms that sets a
  key and that 0.9.0 lets through too goes to the backlog and the documented limits, and doesn't block. Anything 0.9.0
  refuses that now runs, R8 or R9 broken, and a wrong doc still do.
- **A key-setting line past 32 levels that no R1-to-R4 opening explains** reopens D-1: write the brief, park.
- **Stop starting rounds** when under 90 minutes of budget are left, or after r5. Leave `fix-needed` in the file, say so
  first in the evidence, and don't merge: the rounds go on by day.

### T6: The lead's result schema (B-287, D-6 A)
- verify: `bash tests/test-hawthorne-lead-schema-0-9-1.sh && bash tests/test-hawthorne-lead-result.sh`
- goal: a lead session starts on a CLI that refuses the 2020-12 `$schema` line
- requirements: R22, R21
- size: S
- milestones: M2
- deps: none
- owns: `lib/hawthorne/lead-result.schema.json`, `tests/test-hawthorne-lead-schema-0-9-1.sh` (new)
- risk: low. By day, on `ship/core-0-9-1-fixes`, with T2's fix round 5 (B-280). The installed 0.9.0 keeps the old
  schema, so night 2 still needs the wrapper first on PATH.

### T3: The release files and the roadmap ticks (REL-0.9.1)
- verify: `bash docs/specs/core-0-9-1/checks/release-files.sh && bash docs/specs/core-0-9-1/checks/roadmap.sh && bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh && bash tests/test-backlog-seed.sh && bash tests/test-clean.sh`
- goal: the repo describes 0.9.1, in one release commit and one commit for the ticks
- requirements: R13, R14, R15, R16, R21
- size: S (about 100 lines of prose)
- milestones: M2
- deps: T1, T2, T6, merged into main
- owns: `VERSION`, `CHANGELOG.md` (the new entry only), `MIGRATION.md` (the new last section only),
  `docs/specs/roadmap-1-0/tasks.md` (the `## v0.9.1` rows only)
- tests: already committed (the verify line). No test-writer.
- risk: low for code, medium for readers: MIGRATION is where a kit learns that its step can now exit 2.
- Commits: `release: 0.9.1 (VERSION, CHANGELOG, MIGRATION 0.9.0 to 0.9.1)`, then
  `docs(T3): tick the roadmap's v0.9.1 rows`.
- CHANGELOG:
  - the Tests list comes from the diff, never from memory, fix rounds' files included;
  - Known limits start from 0.9.0's, dropping B-115 and the closed holes, and add the review's open findings;
  - take the false refusals from the shipped comment, not from the spec, in case a fix round added one.
- MIGRATION: no kit's name (`tests/test-migration.sh` refuses one). For approvals, read `git diff v0.9.0 --
  lib/hawthorne templates` and `hw_approval_hash_of`. Today the diff is empty, so a run approved under 0.9.0 stays
  approved; write what the branch shows.
- If R15's comparison fails, write a brief and park. Nothing in this spec should add a key.

### T4: The review, release-check and the tarball
- verify: `bash docs/specs/core-0-9-1/checks/tarball.sh`
- goal: the release text is reviewed and fixed, then release-check passes on that head and the tarball is built once
- requirements: R17, R18, R19, R21
- size: S (nothing committed but the fix round)
- milestones: M2
- deps: T3
- owns: nothing committed. The fix round owns T3's files. Untracked: `.agent/review/ship/core-0-9-1-release.md`,
  `.agent/tmp/release-check-0.9.1.log`, `.agent/tmp/release-notes-0.9.1.md`, `dist/`, `.agent/evidence/`
- tests: already committed. No test-writer.
- in place: the lead, in the main checkout on `ship/core-0-9-1-release`, because make-release writes `dist/` in the
  checkout it runs in. `hawthorne task core-0-9-1 T4 done --branch ship/core-0-9-1-release`.
- risk: medium. The order is what matters:
  1. `agent-verify full` in the background, with the reviewer and Codex beside it: R13 to R16, every MIGRATION step
     followed literally, each false refusal checked against the guard's tests.
  2. One fix round if needed (named findings only), a short second review of that diff and of main against the head, and
     `full` again if anything was committed.
  3. File backlog entries and commit everything else now. **Nothing is committed after this step:** the tarball's
     sum depends on the commit.
  4. `tools/release-check.sh`, output to `.agent/tmp/release-check-0.9.1.log`, in the background, alone (about 40
     minutes).
  5. Only after `release-check: PASS 0.9.1`: `tools/make-release.sh`, once, never `--force`. `dist/` has no 0.9.1 yet.
  6. The verify line. Write the GitHub release's notes file from the CHANGELOG entry, and put the commit and the sum in
     the evidence.
- A release-check FAIL parks T4 with the log's tail. If the cause is the sandbox again, the user runs steps 4 and 5 in
  their own terminal, as for 0.9.0.

### T5: The backlog (by the lead on main, after the user merges the release)
- verify: `kit-status backlog list --status all --json`
- goal: B-112, B-115, B-119, B-120, B-121, B-274, B-280 and B-287 are `done "core 0.9.1, core-0-9-1"`, and open findings are filed
- requirements: R12 (checked), R20
- size: S
- milestones: none
- deps: T4
- owns: `docs/specs/backlog.md`, through `kit-status backlog` only
- risk: low
- The JSON must show those eight `done` and B-272 open at v0.10.0, which it is already (R12 needs no work). Never run at
  night: both `--only` lists leave T5 out.

## Estimate

Estimates, not commitments. The basis: `fast` and `full` at 27 to 35 minutes and release-check at about 40 (core-0-9-0's
journal); 0.8.0's guard night (tests 15 minutes, code 4, r1 10, fix round 35; 3.2 h with two rounds, when `fast` took
20);
0.8.3's release at 1.8 h in all; S9's release text and ticks at 2 h.

| night | step | estimate |
|---|---|---|
| 1 | T1: test, line, `fast` | 45-60 min |
| 1 | T2: test-writer and sketch 40-60, implementer 20-30, verify line 10-15, `fast` 30 | 1.7-2.3 h |
| 1 | review r1 beside `full` | 35-45 min |
| 1 | each fix round with its review and `full` | 60-75 min |
| 1 | verifier and evidence | 20-30 min |
| 1 | **total with 2, 3 or 5 review rounds** | **about 5, 6 or 8.5 h** of 10 |
| 2 | T3 and `fast` | 1.2-1.5 h |
| 2 | T4: `full` with review, fix round, short review, `full` | 1.5-2 h |
| 2 | T4: release-check, tarball, notes; verifier and evidence | 1-1.3 h |
| 2 | **total** | **about 4-5 h** of 10 |

Both nights fit. The likely slip is night 1's review going past five rounds, which moves M2 by a day.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | M2 | release-check's scratch directory has no dot, so it can pass in the sandbox (B-274) |
| T2 | L | - | M2 | The guard holes closed, tests first, with every fix round reviewed (B-112, B-115, B-119, B-120, B-121) |
| T6 | S | - | M2 | The lead's result schema has no `$schema` line, which the installed CLI refuses (B-287) |
| T3 | S | T1,T2,T6 | M2 | VERSION, CHANGELOG and MIGRATION for 0.9.1, and the roadmap ticks |
| T4 | S | T3 | M2 | Release review with Codex, release-check PASS 0.9.1, the tarball once, the GitHub notes file |
| T5 | S | T4 | - | The backlog's six done sets and any open findings, by the lead on main after the merge |

M2's critical path is T2 → T3 → T4. M1 is the by-day step (spec approved, decisions answered), so no task is on it.

```mermaid
graph TD
  T1["T1 scratch name (S)"] --> M(["user merges; release-check on main, by day"])
  T2["T2 guard holes (L; +1 review)"] --> M
  T6["T6 result schema (S)"] --> M
  M --> T3["T3 release files and ticks (S)"]
  T3 --> T4["T4 review, release-check, tarball (S)"]
  T4 --> T5["T5 backlog (S; lead, after the merge)"]
```
