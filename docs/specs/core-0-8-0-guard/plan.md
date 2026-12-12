# core-0-8-0-guard: plan

The `EXTRA_FAST_CMD` guard's structural rule, depth limit and 1 KiB cap (backlog B-90 and B-96, review r3 of
core-0-8-0-verify), for Moab campaign core-0-8-0's stage S6: one unattended Hawthorne night on 2026-12-12, from main,
10 h budget, one foreground task at a time (roadmap-1-0 D-5 A). Inputs: requirements.md (R1-R11, milestones M1 and M2),
design.md (§1-§9), tasks.md (T1-T5), campaign.md (S6's exit criteria). `kit-status decision list core-0-8-0-guard` has
none; the repo log's D-1 to D-9 (all decided) don't bear on this spec. Campaign core-0-8-0 D-6 A (the three parts, and
the fix round's own review before the merge) and D-8 A (S6 tonight from main, the release moves to S7) are its inputs,
with core-0-7-0 D-7 A (no night task owns a locked test).

**By day, in this order:** the lead commits the spec and this plan on main (B-107: Hawthorne reads plan.md from main or
`ship/<slug>`, never a stage branch). Then the user runs `.agent/actions/13-s6-t1-locked.sh`, which refuses to run
until plan.md is committed, applies `.agent/actions/13-s6/t1-locked.patch` and commits `test(T1)`. Then the stage is
prepared. **The night runs T4, then T5.** T4 folds tasks.md's two test tasks (T2, T3) into the guard task (Needs
attention 1), so its test-writer commits `test(T4)` and its implementer `feat(T4)`.

Line references are to main at `5c05e6a`. `lib/verify/config.sh` hasn't changed since `58390be` (S1's review r2
round), so main's guard is S1's.

## Open questions

None. Every point below has a reading inside the approved spec; the ones the lead should know about are under Needs
attention (3, 4, 5 and 6).

## Needs attention

1. **Test tasks are folded into the guard task.** Hawthorne runs the test-writer and then the implementer for every plan
   task, merges it, and runs the task's verify line plus `agent-verify fast` on the ship branch
   (`skills/hawthorne/SKILL.md:120-140`). tasks.md's T2 and T3 add tests that fail until T4 lands (main's guard lets every
   review r3 line through, and its cap is 4096), so alone each would fail, retry and park. As in S4's and S5's plans,
   they fold: T4 = tasks.md T2 + T3 + T4. Splitting the guard change instead isn't open: tasks.md gives
   `lib/verify/config.sh` and ADAPTER.md to T4 alone, and the "+1 review" is about that one change. The index's
   `tasks.md` column maps it.
2. **"+1 review" (AGENTS.md, D-6 A).** T4 changes a guard. After `hawthorne next` says the spec is complete, the lead runs
   `agent-verify full`, the reviewer (with the Codex second opinion), sends confirmed findings to an implementer once,
   then runs the reviewer again on the fix round alone (`<sha before the fix round>..HEAD`) before `hawthorne spec
   core-0-8-0-guard done`. Fix rounds on guards have loosened what they fixed more than once: the second review checks
   R7 above all (nothing the old guard refuses gets through). If the night ends before that second review, it runs by
   day before the merge, as S1's did (tasks.md). Its findings aren't fixed at night; they go to the morning report and
   the backlog.
3. **The S6 exit criterion's 2 s against R6's 5 s.** campaign.md S6: "a line at the guard's new size cap finishes in
   under 2 s"; R6 asserts 5 s (room for a loaded machine). Both can hold: the sketch measured 0.80 s for the worst shape
   alone, and the planner's probe of it 0.33-0.58 s for the three `$KEY` shapes. So T4's cost file prints each measured time
   (`# cost <shape>: <seconds> s`, from `EPOCHREALTIME`), and the lead quotes those lines for `moab exit`. A time between
   2 and 5 s passes the test and fails the exit criterion: record it as `fail` with the number; don't loosen or tighten
   the test.
4. **"Run alone" (design §4) can't mean `tests/run.sh`'s alone list.** `tests/run.sh:12` runs every file in parallel
   except its `alone` list, which is locked and which T1 doesn't touch. So the cost file runs beside the others there,
   as the r10 file's cost checks already do at the same 5 s bound (`tests/test-verify-guard-keys-b68-r10-0-8-0.sh:359-374`).
   What the plan can hold: Hawthorne runs one task at a time, and no two agent-verify runs share a checkout. If the cost
   file fails only under `tests/run.sh`'s load and passes alone, that is a fact for the morning report, not a reason to
   change its bound.
5. **One more new false refusal than requirements.md lists.** Its "new false refusals are accepted" names three
   (`grep "PROTECTED_TESTS$x" f`, `PROTECTED_TESTS"$x-tail"=value` as an argument, `echo SPECS_DIR$1`). Design §2 adds a
   fourth, R2's: a regex anchor before a closing quote, then another quote mark later on the line
   (`grep -q '^BASE_BRANCH$' f && echo 'done'`), which the sketch refuses and main runs (the planner's probe of both).
   R9 asks for "the new false refusals with one example each", so T4's comment, ADAPTER.md and T5's notes
   name all four, and T4's tests pin them as refused.
6. **R6's "500 nested `"$(`" is over the cap.** `echo $SPECS_DIR` plus 500 `"$(` is 1,515 bytes, so the cap refuses it
   before any scan. T4's cost file keeps it (exit 2, quickly, never 139) and adds the deepest `"$(` that fits under the
   cap (336 levels, 1,023 bytes). 500 `${` and 500 `$(` after `$SPECS_DIR` are 1,015 bytes and fit.
7. **`agent-verify fast` takes about 15 minutes here** (AGENTS.md; 1,300-1,350 s a task last night), past the 600 s
   foreground limit: start it with `run_in_background` and wait for the notification. The verify lines below leave it
   out: Hawthorne's step 5 runs `fast` after each verify line. Two agent-verify runs never share a checkout.
8. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`agent-verify e2e`, `npx playwright
   test`: UI journeys and HTTP endpoints). This spec changes one function family in `lib/verify/config.sh` and
   ADAPTER.md's prose (design §1: no API, no data model). No UI journey or HTTP endpoint changes. T4's tests drive the
   guard directly and `$CORE/bin/agent-verify fast --all` end to end on scratch copies of both mocks.
9. **T5's test-file list:** `git diff --name-only main...HEAD -- tests/` (the merge-base), not tasks.md's
   `main HEAD`: if main moves during the night or before the merge (S5's PR), the two-dot form lists main's changes as
   well. T1's locked edit is on main, before the merge-base, so the diff won't show it; release-notes.md names it
   separately (`test(T1)`, the user's, at the check-in). Recheck after every fix round.
10. **Words the run's guard refuses on a command line** (CLAUDE.local.md): an env file's name, a path into `.kit/`, git's
    hook-skipping flag, the user's Moab commands, a cloud provider's name, and the Claude CLI's bare name as an argument.
    Tests write scratch `.kit/` and `.wskit/` configs (`SUFFIX==x` included) from inside the test script; no verify line
    below holds any of these words.
11. **The sketch.** A scratch prototype of design §2-§3 exists only on this machine, outside the repo:
    `ls -d /tmp/claude-1000/s/*/scratchpad/proto/lib/verify/config.sh` (the `av_guard_struct` part inline in the key loop,
    the depth wrappers after `av_guard_end`). It is a sketch of design §2-§3, not a source of truth, and may be gone after
    a reboot. The test-writer may run its new files against a scratch core copy holding it, to catch a test that can't
    pass; a failure there is a question about the test or the sketch, not proof either way.

## Locked-file pre-scan (campaign core-0-7-0 D-7 A, recounted for this stage)

`PROTECTED_TESTS` locks every `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh`; the run's
test guard locks `tests/*`. None of T4's three new files exists yet. No night task owns a locked test, an existing
fixture, a render sum, an existing mock line or an `agents/*.md` or `skills/*/SKILL.md` source.

- **Design §5's count:** the whole `tests/run.sh` on the sketch at `5c05e6a`: 330 of 331 files, shellcheck clean (416
  files); the one failing is `tests/test-verify-guard-keys-b68-r10-0-8-0.sh` (six checks), which T1 edits.
- **The planner's recount of T1:** a scratch `git archive` of `5c05e6a` with T1's patch applied: the r10 file passes 186
  of 186 with main's `lib/verify/config.sh` and 186 of 186 with the sketch's (the trees differ in that file only). So T1
  lands on main with nothing red.
- **The locked guard tests (R8), run by T4 before each commit:** `tests/test-verify-guard-keys-0-6-2.sh`,
  `-d13-0-6-2.sh`, `-d13-r7-0-6-2.sh`, `-d13-r8-0-6-2.sh`, `-b68-0-8-0.sh`, `-b68-r9-0-8-0.sh`, `-b68-r10-0-8-0.sh`
  (all `tests/test-verify-guard-keys*`), `tests/test-verify-config-guard-keys.sh` and
  `tests/test-verify-config-guard-keys-review-s3.sh`.
- **Docs:** no test pins ADAPTER.md's `EXTRA_FAST_CMD` paragraph (`ADAPTER.md:244-270`) or the guard's comment; the only
  test text naming 4096 for this guard is the r10 file's header comment (`:10`), which stays as it is.
- **Shellcheck:** `tests/run.sh:35` checks `lib/*/*.sh` and `tests/*.sh`, not `tests/fixtures/`; the frozen fixture is
  main's `config.sh`, clean already.

## Every task

- A new test file:
  - is mode 100755 (`git ls-files -s` after `git add`);
  - is `shellcheck -x -S style` clean from the repo root under 0.11 (SC2329 split from SC2317; SC2154 flags names set by
    `printf -v`);
  - passes `bash tests/test-clean.sh`: no run of twelve digits (write `touch -d @<epoch>`), email addresses only at
    `@example.com`, `@example.org` or `@example.invalid`;
  - needs no git history (the frozen fixture stands in for main's guard), and measures time only in the cost section.
- Tests source `tests/lib.sh`, run under its scratch `HOME`, call the core by path (`$CORE/bin/agent-verify`, a child bash
  sourcing `$CORE/lib/verify/run.sh` and `config.sh`), cover both mocks copied to `$WORK`, and put stubs first on PATH for
  semgrep, gitleaks, bwrap, codex and claude (plus node and make, the mocks' `REQUIRED_TOOLS`). Capture output first,
  then grep (`pipefail`); never read a loop from `< <(cmd)` where empty would look like success. Synthetic data only.
  Properties use a fixed seed (`GK_SEED`), print it on failure, and run at least 200 cases.
- The harness shape to copy: `tests/test-verify-guard-keys-b68-r10-0-8-0.sh` (`mkkit`, `run_mock`, the `guard.sh` child
  at `:178-198`, `env -i` and a `timeout`). Harnesses that source `lib/verify/*.sh` under `set -u` read only `MODE` and
  `LOGDIR` at top level, every other variable as `${X:-}`.
- A test file, once committed, is locked: a wrong test gets a new file, never an edit or a `git reset`.
- Before committing: the task's verify line, then its "locked tests to run".
- Git: one git command per Bash call; commit named paths only, never `-A` or `.`. Subjects `test(Tn): …`, `feat(Tn): …`,
  `docs(Tn): …`. Commit before reporting. Never resume a subagent with `SendMessage`.
- In a worktree, `tests/test-clean.sh` scans untracked files too (`.agent/` logs included).

## Tasks

### T1: The user's locked edit (by the user, today; done once `test(T1)` is committed)
- verify: `bash tests/test-verify-guard-keys-b68-r10-0-8-0.sh`
- goal: the r10 file drops the `PROTECTED_TESTS"$x-tail"=value` control (end to end on both mocks, and in the direct
  `control.txt` list) and its "at the cap" filler shrinks from 3,805 to 1,005 bytes (design §5)
- requirements: R1 (the false refusal it gives up), R4 (the filler under the cap), R8 (the lines the locked edit names)
- size: S (one file, 3 removed and 1 changed line)
- milestones: M1, M2
- owns: `tests/test-verify-guard-keys-b68-r10-0-8-0.sh`
- how: the user runs `.agent/actions/13-s6-t1-locked.sh` on main. It checks the branch, a clean tree, that this plan is
  committed and `test(T1)` isn't, applies `.agent/actions/13-s6/t1-locked.patch`, runs the file, and commits
  `test(T1): …`.
- deps: none (this plan committed on main first)
- risk: medium. A locked guard test; it only removes a control and shrinks a filler, and passes under both guards
  (recount above).

### T4: The structural rule, the depth limit and the 1 KiB cap: tests, then the guard and its docs (tasks.md T2, T3 and T4) — "+1 review"
- verify: `bash tests/test-verify-guard-structural-0-8-0.sh && bash tests/test-verify-guard-cost-0-8-0.sh && bash tests/test-verify-guard-keys-b68-r10-0-8-0.sh && bash tests/test-verify-guard-keys-b68-r9-0-8-0.sh && bash tests/test-verify-guard-keys-b68-0-8-0.sh`
- goal: design §2-§4: `av_guard_struct` refuses a guard key followed directly by an expansion start (R1-R3); the scanners
  stop at depth 32 (R5); `AV_GUARD_MAX=1024` (R4); the guard's comment and ADAPTER.md's paragraph say so (R9)
- requirements: R1, R2, R3, R4, R5, R6, R7, R8, R9, R11
- size: L (about 450 test lines in two files and a 342-line verbatim fixture; about 40 changed lines of code and 30 of
  comment and docs). It can't be split: tasks.md gives `config.sh` and ADAPTER.md to this task alone, and every new test
  fails until it lands (Needs attention 1).
- milestones: M2
- owns: `tests/test-verify-guard-structural-0-8-0.sh` (new; the test-writer), `tests/test-verify-guard-cost-0-8-0.sh`
  (new; the test-writer), `tests/fixtures/guard-main-config.sh` (new; the test-writer), `lib/verify/config.sh` (the
  implementer: `AV_GUARD_MAX` `:104`, `av_guard_dq` `:111-126`, `av_guard_end` `:128-197`, `av_extra_fast_guard`
  `:236-303` and its comment), `ADAPTER.md` (the implementer: the `EXTRA_FAST_CMD` bullet, `:244-270`)
- tests (the test-writer, first). The new files' r3 lines are written out in the file, never read from `.agent/tmp`.
  `<step>` is the harness's step, which writes the guard keys it sees.
  - **`tests/fixtures/guard-main-config.sh` (R7):** a byte-for-byte copy of `lib/verify/config.sh` as the stage starts
    (main's, unchanged since `58390be`), made before the implementer touches it; `cmp` it against
    `git show main:lib/verify/config.sh` before committing. The structural file's header names its origin. Never edited
    after.
  - **`tests/test-verify-guard-structural-0-8-0.sh`:**
    - **R11, review r3's lines** (from `review-r3.md` and its `f1-split.txt`, `f2-brace.txt`, `f3-bq-in-dq.txt`,
      `f4-op-in-exp.txt` and `f4-config-value.txt`; 26 lines). Each is checked to set its key in a child bash (`env -i`,
      a `step` that dumps its environment; `e` unset, `SUFFIX==x` set for the config-value line), refused by the guard
      called directly (exit 2, naming the key), and refused through `$CORE/bin/agent-verify fast --all` on both mocks
      with the step never running (the r10 `mkkit` harness, copied; `SUFFIX==x` written into the scratch repo config
      for the config-value lines):
      ```
      env PROTECTED_"TESTS"$e$(: ')')=x <step>
      env PROTECTED_"TESTS"$1$(: ')')=x <step>
      env PROTECTED_"TESTS""$e"$(: ')')=x <step>
      env PROTECTED_TEST\S$e${e:+'}'}=x <step>
      export PROTECTED_"TESTS"$e$(: ')')=x; <step>
      export SPEC'S_DIR'$*$(: ${x#)})${e:+$(: })}=x; <step>
      true && export LOCAL_DB_'HOSTS'$"$e"$(: ")")$!=x; <step>
      env PROTECTED_TESTS${e:+{}=x <step> }
      env PROTECTED_TESTS"${e:+{}=x}" <step>
      export PROTECTED_TESTS${e//={}+=x; <step> }
      env PROTECTED_TESTS${e#{([}=x <step> }
      env PROTECTED_TESTS$(: "`: ")"`")=x <step>; : `:`
      env PROTECTED_TESTS$(: "`echo ")"`")=x <step>; echo `:`
      env PROTECTED_TESTS${e:+"`: "}"`"}=x <step>; : `:`
      env PROTECTED_TESTS${e:-=x} <step>
      env PROTECTED_TESTS"${e:-=}"x <step>
      env PROTECTED_TESTS$(echo =x) <step>
      env PROTECTED_TESTS`echo =x` <step>
      env PROTECTED_TESTS$'\075x' <step>
      env PROTECTED_TESTS`: =/`${#+=x <step> }
      export PROTECTED_TESTS+$e=x; <step>
      export PROTECTED_TESTS+$()=x; <step>
      ((PROTECTED_TESTS $e = 1)); export PROTECTED_TESTS; <step>
      ((PROTECTED_TESTS+$e=1)); export PROTECTED_TESTS; <step>
      env PROTECTED_TESTS$SUFFIX <step>
      env PROTECTED_TESTS$(cat sfx.txt 2>/dev/null || echo =x) <step>
      ```
      A line bash doesn't set the key with in the harness is a harness bug to fix, never a line to drop.
    - **R1, each expansion start, each guard key:** for each of the six keys, the key directly followed by `${e}`,
      `$(:)`, `$e`, `$1`, `$@`, `$*`, `$#`, `$?`, `$$`, `$!`, `$-` and a backquote, plain and split (`PROTECTED_"TESTS"`,
      `PROTECTED_TEST\S`, `SPEC'S_DIR'`), with no `=` on the line: refused, naming the key.
    - **R2:** `env PROTECTED_TESTS$'\075x' <step>` and `env PROTECTED_TESTS$''=x <step>` refused; the anchor controls
      `grep -q '^BASE_BRANCH$' f || <step>` and `grep -q "^BASE_BRANCH$" f || <step>` run (exit 0, the step runs).
    - **R3:** `export PROTECTED_TESTS+$e=x`, `export PROTECTED_TESTS+$()=x`, `export PROTECTED_TESTS+"$e"=x` refused;
      `((PROTECTED_TESTS $e = 1))` refused; `echo PROTECTED_TESTS $e` (no arithmetic on the line) runs.
    - **The new false refusals (R9's four, Needs attention 5), pinned as refused:** `grep "PROTECTED_TESTS$x" f`,
      `printf '%s\n' PROTECTED_TESTS"$x-tail"=value`, `echo SPECS_DIR$1`, `grep -q '^BASE_BRANCH$' f && echo 'done'`.
    - **R8, controls that read a key and still run** (exit 0, the step runs): `echo "$SPECS_DIR/$x"`,
      `cp -r "$SPECS_DIR"/a b`, `echo SPECS_DIR/$x`, `echo BASE_BRANCH:$x`, `printf '%s\n' "${SPECS_DIR}${x}"`,
      `echo "SPECS_DIR is $SPECS_DIR"`, `: PROTECTED_TESTS; : PROTECTED_"TESTS"` (all checked on the sketch and on main).
    - **R1 property:** a seeded generator (`GK_SEED`, at least 200 lines; printed on failure) of a key, optional split
      quote marks or a backslash, 0 to 2 simple expansions (`$e`, `$1`, `"$e"`, `$"$e"`, `$*`), then any expansion
      (including ones holding a quoted delimiter, a bare `{`, or a backquote inside `"..."`) and `=x`: every line bash
      sets the key with (checked in a child bash) is refused naming it.
    - **R7 property:** the generator's lines, the 26 r3 lines, and the refuse and control lists copied from the r9 and
      r10 files run through both guards: the new one (`$CORE`) and the frozen one (a scratch core copy in `$WORK` whose
      `lib/verify/config.sh` is the fixture, sourced in its own child bash). For every line, old exit 2 ⇒ new exit 2;
      print the first lines that break it.
    - **R5:** 33 nested `${` and 33 nested `"$(` after `$SPECS_DIR`, balanced, give 0 without a trailing `=x` and 2 with
      it; 500 nested `${` and `$(` after `$SPECS_DIR` give 0 or 2, never 139. The counter isn't left raised: `echo
      $SPECS_DIR${e}x=1; echo $PROTECTED_TESTS` followed by 33 balanced nested `${` runs (exit 0). `PROTECTED_TESTS` is
      read first (`AV_GUARD_KEYS`, `lib/verify/run.sh:172`), so a counter left at the limit after its deep scan would
      make `SPECS_DIR`'s `${e}` unsure, with an `=` after it, and refuse. Also, in a child bash, after `av_guard_end` and
      `av_guard_dq` return on 40-deep input, `${AV_GD:-0}` is 0.
    - **R9 (doc checks):** read `$CORE/ADAPTER.md` from the bullet that starts "A repo's own `EXTRA_FAST_CMD` that sets a
      guard key" to the line "- A kit mode's script gets no guard key.", and `$CORE/lib/verify/config.sh`'s comment block
      under `av_extra_fast_guard() {` (the `#` lines before the first code line); flatten each (newlines, `#` and runs of
      blanks to one space). Each holds `1024`, `32`, `script file`, and the four examples above exactly; ADAPTER.md's
      bullet no longer holds `4096`.
  - **`tests/test-verify-guard-cost-0-8-0.sh`:**
    - **R4:** a 1,024-byte benign line runs; a 1,025-byte one is refused before any scan, with
      `EXTRA_FAST_CMD is over 1024 bytes (1025)`; the same with multibyte letters under `LC_ALL=C.UTF-8` (fewer than
      1,024 characters, more than 1,024 bytes: refused; exactly 1,024 bytes: runs); the 1,025-byte line through
      `fast --all` on both mocks: exit 2, the step never runs.
    - **R6:** each decided within 5 s, timed with `EPOCHREALTIME` around the call inside the child, and printed as
      `# cost <shape>: <seconds> s` (Needs attention 3): `SPECS_DIR"$(`, `$SPECS_DIR"$(`, `$SPECS_DIR${` and
      `$PROTECTED_TESTS"$(` repeated and cut to exactly 1,024 bytes; 500 nested `${` and `$(` after `$SPECS_DIR`
      (1,015 bytes, unclosed); 336 unclosed `"$(` (1,023 bytes) and 500 (1,515 bytes, refused by the cap) (Needs
      attention 6).
      Each exits 0 or 2, never 139.
    - **B-90's line:** `echo SPECS_DIR` followed by 2,000 `${` (4,014 bytes) exits 2 with the cap's message, never 139
      (S6's exit criterion).
- notes for the implementer:
  - `av_guard_struct <s> <t> <key> <arith>` exactly as design §2 lists it, called right after `:275`'s
    `[[ … ]] || continue`, before any strip, refusing through `av_guard_refuse`. Keep `xr`'s set as design §2 writes it.
  - The depth: `AV_GUARD_DEPTH=32` and a counter `AV_GD` restored on every return path, by wrapping the two scanners
    (the sketch renames them `av_guard_end_` and `av_guard_dq_` and wraps) or by threading an argument. Past the limit,
    return 1. Every top-level read is `${AV_GD:-0}` (`set -u` harnesses).
  - `AV_GUARD_MAX=1024`; the message is unchanged apart from the number.
  - Nothing else changes: the scanners keep their reading (requirements.md: r3's findings 2 and 3 aren't fixed in
    them), no strip and no existing regex is removed or narrowed (R7), and `bin/agent-verify`, `lib/verify/run.sh`, the
    kit hooks, Hawthorne's policy and every adapter key stay as they are.
  - The comment and ADAPTER.md (R9): the rule (a key, not after a name character, `$` or `{`, followed directly, after
    any quote marks or backslashes, by `${`, `$(`, `$name`, `$1`, `$@` and the like or a backquote; after `+`; after
    blanks on an arithmetic line; `$'..'` and `$".."` when they have a confident end), the cap (1024 bytes, replacing
    `4096` at `ADAPTER.md:253`), the depth (32), the four false refusals with the exact examples above, and that a step
    needing one belongs in a script file. Keep both bullet markers the doc check reads.
- locked tests to run: the ten in the pre-scan (R8), `tests/test-clean.sh`, and `shellcheck -x -S style
  lib/verify/config.sh tests/test-verify-guard-structural-0-8-0.sh tests/test-verify-guard-cost-0-8-0.sh`
- deps: T1
- risk: high. The security boundary between a repo's config and its own verify keys; it only tightens, R7 checks that
  against the frozen guard, and the fix round gets its own review (Needs attention 2).

### T5: Release notes (last)
- verify: `agent-verify full` (by the lead on the stage branch, after the merge; `full` doesn't run in a worktree, and
  runs every `fast` step too)
- goal: `release-notes.md`: "Changed:" lines for R1-R5 (the structural rule, R2's `$'`/`$"` reading, R3's `+` and
  arithmetic forms, the 1,024-byte cap, the depth limit of 32); the behaviour change for kit authors (a line over 1,024
  bytes, or a guard key directly before an expansion, now exits 2 on `fast`: move the step into a script file; S7
  carries it into MIGRATION.md); the four new false refusals with their examples; Known limits (a name built by an
  expansion, a key set without `=`, and B-89's and B-96's forms reached through `$KEY` or `${KEY...}`, left to the
  scanners); the test files from `git diff --name-only main...HEAD -- tests/` (Needs attention 9) beside T1's locked
  edit, named separately; B-90 and B-96 as fixed here (S7 marks them `done`)
- requirements: R10
- size: S (about 50 lines)
- milestones: M2
- owns: `docs/specs/core-0-8-0-guard/release-notes.md` (new)
- notes: docs under `docs/specs/` only, which releases leave out (`.gitattributes`). No test-writer step: docs only,
  and the checks that apply (`tests/test-clean.sh`, `tests/test-release-files.sh`) are already committed. The fix
  round updates the test-file list if it adds a file.
- deps: T4
- risk: low. Docs only; release-0-8-0 copies them.

## Task index

| id | size | deps | milestones | goal | tasks.md |
|---|---|---|---|---|---|
| T1 | S | - | M1,M2 | The user's locked edit: r10 drops one control, its filler fits 1,024 bytes | T1 |
| T4 | L | T1 | M2 | Structural rule, depth limit and 1 KiB cap: tests, guard and docs (+1 review) | T2, T3, T4 |
| T5 | S | T4 | M2 | Release notes | T5 |

T1 is the user's, done once its `test(T1)` commit lands on main, before the stage is prepared.

## Budget (an estimate)

Based on last night's `agent-verify fast` (1,300-1,350 s a task) and S5's pace; the agent times are guesses.
- T4: test-writer about 45 min (the two property cases and four `fast --all` passes over both mocks run a few minutes
  each), implementer about 45 min, the verify line about 5 min, `fast` about 22 min: about 2 h.
- T5: writer about 15 min, `full` about 25 min: about 45 min.
- Spec complete: `full` about 25 min, review with Codex about 40 min, the fix round about 45 min with its `fast`, the
  fix round's own review about 30 min, the verifier about 30 min: about 3 h.
- About 6 h in all, inside the 10 h budget, with room for one retry of T4. If a retry eats the margin, the second review
  is the step that moves to the day (tasks.md).

## DAG

```mermaid
graph TD
  T1["T1 locked edit (user, by day)"] --> T4["T4 structural rule, depth, cap (+1 review)"]
  T4 --> T5["T5 release notes"]
```
