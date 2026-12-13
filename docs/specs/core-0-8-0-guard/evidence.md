NOT READY: review r2 (the guard fix round's own review, D-6 A) has three open confirmed findings: N2 medium (new false refusals where R2 and R5 say the line runs, undocumented), N1 low (R7 broken past depth 32), N3 low (a locked test passes with its end-to-end half skipped); the fix and its own review (r3) come before the merge. Also: D-1 A (decided by Hawthorne) for the user's review; risk path `ADAPTER.md`; N3 asks the user for a locked-test edit; S6 exit 5 fails until N1-N3 are fixed or filed

# Evidence: core-0-8-0-guard (campaign core-0-8-0, stage S6)

Branch `ship/core-0-8-0-s6-core-0-8-0-guard`, HEAD 5ba7770, base `main` (merge-base c4730e0, which is main's tip). Spec
`docs/specs/core-0-8-0-guard/` (requirements.md R1-R11, design.md §1-§9, plan.md, tasks.md, decisions D-1 A,
release-notes.md, review.md = r1, review-r2.md = r2). Tasks covered: T1 (the user's locked edit on main, 05919fe, before
the merge-base), T4 (test f0848e8, feat 0d85990, merged 22584c6) and T5 (24a1670, merged ec22f8c) at night, then the
review r1 fix round (test a530294, fix 6006c1b, merged ddb36ce) and review r2 (5ba7770). `kit-status core-0-8-0-guard
--line`: `tasks in progress · 3/3 tasks · M1 2026-12-12 missed · next: agent — /overstreet core-0-8-0-guard (integrate,
then review)`.

Affected: `lib/verify/config.sh` (the `EXTRA_FAST_CMD` guard: `av_guard_struct`, the depth wrappers, `AV_GUARD_MAX`,
`av_guard_strip_raw`'s brace trigger, `av_extra_fast_guard` and its comment) and ADAPTER.md's `EXTRA_FAST_CMD` bullet,
plus one new fixture and three new test files (10 files, 1832 insertions, 9 deletions). Nothing under `bin/`, `hooks/`,
`agents/`, `skills/`, `lib/hawthorne/`, `lib/install/` or `lib/verify/run.sh` changes.

The verifier put this file together from the lead's `agent-verify full` run on HEAD 5ba7770 and its `agent-verify diff`.
It didn't rerun `fast`, `full` or `e2e`. On HEAD it reran: both reviews' end-to-end repros, r2's three-way comparison
(`cmp3.sh`) on its four candidate files, `tests/test-verify-guard-cost-0-8-0.sh`,
`tests/test-verify-guard-structural-0-8-0.sh` and `tests/test-verify-guard-r1-0-8-0.sh`.

## Needs attention

1. **Review r2 has three open confirmed findings, so this isn't ready to merge.** Review r2 is the fix round's own review
   (AGENTS.md, campaign D-6 A). It's `fix-needed`, and plan.md Needs attention 2 left its findings for the day. The
   verifier reproduced N1 and N2 on HEAD (details under "Review rounds"):
   - **N2 (medium):** r1's F2 brace trigger fires on any scan with no confident end, not only at the depth limit.
     Lines main's guard runs now exit 2 and the step never runs, for example `grep -q '^BASE_BRANCH$' f || echo {a,b}`
     and `echo $SPECS_DIR$(case x in x) echo y;; esac); cp f{,.bak}`. R2 says that with no confident end the guard
     decides "as today", and R5 says such a line "runs otherwise". R9 asks for every new false refusal to be documented
     with an example. The guard comment, ADAPTER.md and the release notes' four-item list don't name these lines.
   - **N1 (low):** past depth 32, `$${a,b}` and `{1.\.3}`-style brace groups run where main's guard refuses them. That
     breaks R7, a [PROPERTY] requirement ("for every line"). No guard key is set. release-notes.md now says so in its
     CHANGELOG lead and Known limits, so it no longer claims R7 holds without exception.
   - **N3 (low):** `tests/test-verify-guard-r1-0-8-0.sh` exits 0 with its end-to-end half skipped when the scratch
     repo's setup fails. The file is locked (item 4).

   r2 prototyped a fix for N1 and N2 together (`.agent/review/s6-r2/proto2-r2.sh`). It changes the guard again, so it
   needs its own review (r3) before the merge, with `fuzz-r2.sh` and `cmp3.sh` rerun.
2. **D-1 A was decided by Hawthorne, for the user's morning review** (`decisions.md`). R2's `$'..'` clause also covers
   the split key (`export PROTECTED_"TESTS"$'\075'=x`). It only tightens, and r1's F2 widened it to keys split by
   `$'..'`/`$".."`. The decision text says how to reverse it. `kit-status decision list core-0-8-0-guard --open`: no
   decisions here (none open).
3. **Change report: RISK** (`agent-verify diff` on HEAD, 10 files). Its one risk path is **adapter**: `ADAPTER.md`. The
   spec explains it: R9 rewrites the `EXTRA_FAST_CMD` bullet (the rule, 1024, 32, the four false refusals, the script
   file). No adapter key is added (`AV_GUARD_MAX` and the depth stay internal). There are no dependency changes and no
   deleted tests. The "untested: file" lines (5) are the usual accounting (item 6).
4. **N3 asks the user for a locked-test edit.** `tests/test-verify-guard-r1-0-8-0.sh:215-216` should read
   `run_mock web || bad "web: the end-to-end half ran"` (the same for workspace), or put `bad` before each `return 2` at
   `:167` and `:172`. r2's backlog names the same shape in the locked `tests/test-verify-guard-structural-0-8-0.sh`
   (`:169`, `:174`, `:209-210`, read but not run). Both are the user's edits at a check-in (AGENTS.md D-1/R45). It
   isn't broken today: the structural file ran 368 checks and the r1 file 516, the same counts as in `full`, so their
   end-to-end halves ran.
5. **The r2 JSON twin fails `result-check`.** The checkout's `bin/kit-info result-check
   .agent/review/core-0-8-0-guard-r2.json` exits 1 with `.backlog: is not an allowed field`, `.subject.range: is not an
   allowed field` and `.subject.round: is not an allowed field`. The r1 twin exits 0. The markdown review is complete,
   so this is reviewer practice, not a product defect. The installed `kit-info` (0.7.0) has no `result-check` yet.
6. **"untested: 5 files"** is the core's usual accounting. No stack module maps `lib/` or `tests/` files to tests. Four
   of the five are the new fixture and test files. `lib/verify/config.sh` is tested by the three new files and the ten
   locked guard files, all run by `tests/run.sh`.
7. **`kit-status --check core-0-8-0-guard`: 0 mismatches, 3 notes.** T1, T4 and T5 are done but unticked in tasks.md
   (normal for pipeline tasks). M1's target (2026-12-12) has passed with 0 tasks left. The last passing agent-verify is
   on this exact tree. The verifier ran no `kit-status set`, `sync` or `init` (the check-in reconciles status).

## Verify

- `VERIFY full: PASS (7 steps; untested: 5 files)`, run by the lead on HEAD 5ba7770. The logs date from 23:33, and HEAD
  was committed at 23:13. `tests/run.sh` (1208 s) gave `# tests 339`, `# pass 339`, `# fail 0` and
  `ok - shellcheck (424 files)`.
- The other steps: test evidence was found in every test step, the semgrep step passed, gitleaks scanned 8 commits and
  found no leaks, and there was nothing risky in the added lines.
- Its one warning: `no stack module checks this repo: nothing was typechecked, linted or tested`. That's the core's
  usual state: `tests/run.sh` (`EXTRA_FULL_CMD`) is the test step.
- The new files, in `full`: `test-verify-guard-structural-0-8-0.sh` (368), `test-verify-guard-cost-0-8-0.sh` (54) and
  `test-verify-guard-r1-0-8-0.sh` (516). All three are mode 100755. The fixture `tests/fixtures/guard-main-config.sh`
  is byte-for-byte main's `lib/verify/config.sh` (`cmp` against c4730e0).
- The locked guard tests (R8) in `full`, all passing unchanged: `test-verify-guard-keys-0-6-2.sh` (113),
  `-d13-0-6-2.sh` (120), `-d13-r7-0-6-2.sh` (66), `-d13-r8-0-6-2.sh` (38), `-b68-0-8-0.sh` (132), `-b68-r9-0-8-0.sh`
  (188), `-b68-r10-0-8-0.sh` (186, with the user's T1 edit), `test-verify-config-guard-keys.sh` (323) and
  `test-verify-config-guard-keys-review-s3.sh` (3).
- Rerun by the verifier on HEAD: structural `# tests 368 / # pass 368 / # fail 0` (19.5 s), r1 `# tests 516 / # pass
  516 / # fail 0` (29.7 s) and cost `# tests 54 / # pass 54 / # fail 0` (2.5 s).
- `agent-verify diff`: `Change report: RISK`, 10 changed files (Needs attention 3).
- **e2e:** not run. The slot is `e2e: filled playwright (kit)` (`agent-verify e2e`, `npx playwright test`, "page for UI
  journeys, request for HTTP endpoints"). plan.md Needs attention 8: "This spec changes one function family in
  `lib/verify/config.sh` and ADAPTER.md's prose (design §1: no API, no data model). No UI journey or HTTP endpoint
  changes." The guard's own end-to-end path, `$CORE/bin/agent-verify fast --all` on scratch copies of both mocks, is
  covered by the structural, cost and r1 files.
- formal: nothing under `formal/` is touched. Mutation score: not available, because the core has no mutation step.

## Review rounds

**Review r1** (`review.md`, against main at ec22f8c; Codex second opinion **run**: `codex review --base main` and `codex
exec`). The verdict was `fix-needed`: 3 confirmed, 4 dropped. Its JSON twin passes `result-check`. One fix round
followed: test a530294, fix 6006c1b, merged ddb36ce. The verifier reran `.agent/review/s6-r1/e2e-repro.sh` with
`REPRO_CORE` set to the checkout on HEAD. It gave `# tests 20 / # pass 16 / # fail 4`, and the 4 failures are r1's two
backlog cases, as expected:
- **F2 (medium), fixed:** a key split by `$'..'` or `$".."` before `$'\075'x` (`env PROTECTED_$'TESTS'$'\075'x`,
  `env PROTECTED_$"TESTS"$'\075'x`) now exits 2 and the step never runs. The `"`-split control is refused too.
- **F1 (low), fixed as r1 wrote it:** `echo $SPECS_DIR` + 33 nested `${e:-` + `'{'` + `}`s + `{a,b}` exits 2, and the
  depth-31 control too. r2 found the fix incomplete (N1).
- **F3 (low), fixed:** with `AV_GD=32` inherited, `env PROTECTED_TESTS$'\075x'` is refused. With `AV_GD=bogus`, the
  anchor control runs (exit 0, no crash).
- Still failing, as expected: `env {PROTECTED_TESTS,X}=x` and `env $1PROTECTED_TESTS=x` exit 0 and the step sees
  `PROTECTED_TESTS=x`. Both are pre-existing on main and are r1's backlog lines.

`tests/test-verify-guard-r1-0-8-0.sh` pins F1-F3 (516/516). r2's revert check found 70, 36 and 57 failures when
reverting F1, F2 and F3 alone.

**Review r2** (`review-r2.md`, the fix round alone, c223d73..ddb36ce; Codex second opinion **run**: `codex review --base
c223d73` and `codex exec`). The verdict was `fix-needed`: 3 confirmed, 3 dropped. Its JSON twin fails `result-check`
(Needs attention 5). It was left for the day (plan.md Needs attention 2), and the verifier reproduced it on HEAD:
- `.agent/review/s6-r2/e2e-r2.sh` (`REPRO_CORE` = the checkout) gave `# tests 14 / # pass 6 / # fail 8`. All 8 failures
  are r2's finding lines, and every control passes:
  - **N1:** `echo $SPECS_DIR<33 deep>'{'<close>$${a,b}` and `…$${1..2}` exit 0 through `fast --all`, and the step runs.
    The depth-31 control and r1's F1 line are refused.
  - **N2:** `echo $SPECS_DIR$(case x in x) echo y;; esac); cp f{,.bak}` and `echo $SPECS_DIR<33 deep>'x'<close>; ls
    {a,b}` exit 2, and the step never runs. The control without a brace group runs.
- `cmp3.sh` (main's frozen guard, c223d73's, and HEAD's) on r2's candidate files:
  - **N1:** 11 lines give `main=2 r1=0 new=0`: 7 in `cand-dollar-brace.txt` (`$${a,b}`, `$${1..2}` past depth 32) and 4
    in `cand-codex-exec.txt` (`{1.\.3}`, `{1'.'.3}`, `{1".".3}` after 33 nested `$(`/`${`). Each was already open at
    c223d73, so it's r1's F1 left open, not something the fix round made worse.
  - **N2:** 9 lines give `main=0 r1=0 new=2`: the three R2 anchor lines (`grep -q '^BASE_BRANCH$' f || echo {a,b}`,
    its `"` form, and `grep -q '^SPECS_DIR$' list && cp x{,.bak}; step`), the two `case` lines (`cp f{,.bak}`, `awk
    '{print $1, $2}'`), and four past-depth lines with a later brace group, quoted or not (one in `cand-docs.txt`,
    three in `cand-codex-quoted.txt`).
  - No line exits anything but 0 or 2.
- **N3** was not rerun (`p3-setup-fail.sh` puts a failing `git` first on PATH). The file's lines `:167`, `:172` and
  `:215-216` read as r2 says.

## Cost (R6 and the S6 exit criterion)

`bash tests/test-verify-guard-cost-0-8-0.sh` on HEAD, run by the verifier (54/54):

```
# cost SPECS_DIR"$( repeated, 1024 bytes: 0.000 s
# cost $SPECS_DIR"$( repeated, 1024 bytes: 0.431 s
# cost $SPECS_DIR${ repeated, 1024 bytes: 0.591 s
# cost $PROTECTED_TESTS"$( repeated, 1024 bytes: 0.367 s
# cost 500 nested ${ after $SPECS_DIR, 1015 bytes: 0.012 s
# cost 500 nested $( after $SPECS_DIR, 1015 bytes: 0.013 s
# cost 336 nested "$( after $SPECS_DIR, 1023 bytes: 0.009 s
# cost 500 nested "$( after $SPECS_DIR, 1515 bytes (over the cap): 0.000 s
# cost B-90: echo SPECS_DIR and 2000 ${, 4014 bytes (over the cap): 0.000 s
```

- The worst shape is 0.591 s, under both the 2 s in plan.md Needs attention 3 and R6's 5 s.
- B-90's line passes the file's assertions: exit 2 with `EXTRA_FAST_CMD is over 1024 bytes (4014)`, never 139.
- r2's `cost-r2.sh` found no 1,024-byte shape aimed at the new regexes over 0.52 s.

## S6 exit criteria (`moab status core-0-8-0`)

1. **Every task done, and `tests/run.sh` passes on the stage branch with shellcheck run: pass.** T1 (05919fe, the
   user's, on main), T4 and T5 are done (`kit-status`: 3/3). `full` on 5ba7770 gave tests/run.sh 339/339 and
   `ok - shellcheck (424 files)`.
2. **A new test file refuses every line review r3 lists, with the step never running, and B-90's deep nesting exits
   2, never 139: pass.** `test-verify-guard-structural-0-8-0.sh` (368/368, rerun on HEAD) holds R11's 26 review r3
   lines. Each is refused directly and through `fast --all` on both mocks, the config-value lines with `SUFFIX==x` in
   the repo config. `test-verify-guard-cost-0-8-0.sh` refuses B-90's 4,014-byte line with exit 2 and the cap's message
   (54/54).
3. **Every review r3 worst shape at the new cap is decided within 5 s, and every locked guard test passes unchanged
   apart from the user's check-in edits: pass.** The worst shape is 0.591 s (also under 2 s). All nine locked
   `test-verify-guard-keys*` and `test-verify-config-guard-keys*` files pass in `full`. The only locked edit is the
   user's T1 (05919fe), on main.
4. **No commit on the stage branch changes a locked test, a fixture or a pinned source, unless the user made it at the
   check-in: pass.** `git log --diff-filter=MDR main..HEAD` over `tests/`, `agents/`, `skills/`, `hooks/`, `bin/`,
   `lib/verify/run.sh`, `lib/hawthorne/` and `lib/install/` is empty. `git diff --name-status main...HEAD` shows only
   added files under `tests/`: one new fixture and three new test files.
5. **core-0-8-0-guard has `release-notes.md` and a review with the Codex second opinion; every confirmed finding is
   fixed with a test or filed in the backlog; and the guard task's fix round has its own review before the merge:
   fail (for now).**
   - Done: release-notes.md is present. r1 ran with Codex, and F1-F3 are fixed with `test-verify-guard-r1-0-8-0.sh`
     (516/516). The fix round got its own review: r2, with Codex.
   - Open: r2's N1, N2 and N3 are confirmed, but neither fixed nor filed in the backlog (kit-status is outside the
     run's overlay). The fix for N1 and N2 needs an r3 review before the merge.
   - This passes once N1 and N2 are fixed with a new test file and reviewed (r3), and N3 is either made by the user as
     a locked edit or filed.

## Known limits and backlog lines for the check-in

release-notes.md's Known limits: a name built by an expansion, a key set without `=` on the line, and B-89's and
B-96's forms reached through `$KEY`/`${KEY...}`. Review r3's findings 2 and 3 are left to R1. The four false
refusals, the 1,024-byte cap, and the hook and Hawthorne guards are unchanged. Review r2's open N1-N3 are listed as
well.

The reviewers' `## Backlog` lines are **not filed yet**, because `kit-status backlog add` isn't available to the run.
The check-in files them:
- **follow-up** (r1): brace alternation sets a guard key. `env {PROTECTED_TESTS,X}=x <step>` and `export
  {PROTECTED_TESTS,X}=x` exit 0 on main and on this branch, and the step sees `PROTECTED_TESTS=x` (rechecked on HEAD).
- **follow-up** (r1): an empty positional parameter glued before a key. `env $1PROTECTED_TESTS=x <step>` (also `$9`,
  and `(($1PROTECTED_TESTS=3))`) exits 0 on main and on this branch, and the step sees the key (rechecked on HEAD).
- **limit** (r1): arithmetic the guard doesn't recognise, with the operator taken from a config value: `: ${a[PROTECTED_TESTS
  $OP 5]}` and `: ${x: PROTECTED_TESTS $OP 1}`, with `OP==` in the repo config. Both are under "a key set without `=`".
- **follow-up** (r2): the fail-closed rule ("no confident end, then `=`, `++` or `--`") reads only the contiguous key,
  not D-1 A's split spellings. `: BASE_$'BRANCH'$"x$(case x in x) :;; esac)" =` runs on main and on the branch. No
  setting form was found (R1 refuses it on t).
- **follow-up** (r2): `tests/test-verify-guard-structural-0-8-0.sh:169`, `:174` and `:209-210` have N3's silent-skip
  shape. It's locked: a user edit at a check-in.
- **limit** (r2, once N2 is fixed as r2 suggests): past 32 levels after a key, any later brace group with `,` or `..`
  refuses the line, quoted or not. It needs R9's example.
- **Also, unless fixed by day:** N1, N2 and N3 themselves (r2's text). And the verifier's note: the r2 JSON twin fails
  `result-check` on three extra fields (Needs attention 5).

## What the user must do

Nothing to deploy, migrate or configure. Before the PR, at the check-in:
1. Choose how N1 and N2 get fixed. r2's prototype is `.agent/review/s6-r2/proto2-r2.sh`: an `AV_DEEP` flag so the
   brace trigger fires only at the depth limit, and the trigger reading the line as u2t does, after `$$` too. N2's one
   remaining false refusal then goes into the guard comment, ADAPTER.md and the release notes. A day fix round (new
   test file, since the r1 file is locked) and its own review r3 with Codex follow, before the merge.
2. Make N3's locked edit to `tests/test-verify-guard-r1-0-8-0.sh` (Needs attention 4), and optionally the same edit to
   `tests/test-verify-guard-structural-0-8-0.sh`. Or have the check-in file it as a follow-up.
3. Review D-1 A in `docs/specs/core-0-8-0-guard/decisions.md`. If you disagree, say so at the check-in, and the lead
   files a superseding brief.
4. Have the check-in file the backlog lines above, link this evidence and the latest review in the status file, and
   record S6's exit criteria. The lead writes the steps.
5. Once r3 approves and the evidence is redone, the Hawthorne morning report writes the push, PR and `kit-status mark`
   steps. Pushing, opening the PR and merging are yours.

## What could go wrong after merge

The guard only decides whether a repo's own `EXTRA_FAST_CMD` runs on `agent-verify fast`. It never runs the line and
holds no state.

The likely failure is a false refusal: a kit whose `EXTRA_FAST_CMD` is over 1,024 bytes, puts a guard key right before
an expansion, or (as HEAD stands, N2) has a brace group after an unterminated `$'`/`$"` or a `case` inside `$( )`. Its
`fast` then exits 2 with `agent-verify: EXTRA_FAST_CMD sets <key>` or `EXTRA_FAST_CMD is over 1024 bytes (<n>)`, and
the step never runs. That shows on the first `fast` in that repo, and in every Hawthorne task's verify. The kit's way
out is a script file, as MIGRATION's text says. The core's way back is to revert `lib/verify/config.sh` and ADAPTER.md
to main (a two-file revert, no migration).

The opposite failure, a line that sets a guard key and still runs, is what R1-R3 close. The known gaps that remain
(r1's brace-alternation and `$1` prefix lines, a name built by an expansion) are on main too, so the merge makes none of
them worse. N1's lines set no key.

Open decisions (`kit-status decision list core-0-8-0-guard --open`): none. D-1 is decided by Hawthorne, for review in
the morning.
