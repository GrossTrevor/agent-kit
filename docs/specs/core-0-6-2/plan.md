# core-0-6-2: plan

The 0.6.2 patch release: the roadmap's G-1 to G-13, K-3 moved in from 0.6.1, K-4.1, RD-5 and RD-7.1. It only fixes or
tightens, and adds no adapter key, function, command or verb (R32). Cutting the release is release-0-6-2's.
Inputs: requirements.md (R1-R36, milestones M1-M2), design.md (§1-§8), tasks.md (T1-T26 and the user's U1),
decisions.md (D-1 A and D-2 A, decided). The code was read on `ship/core-0-6-2` at `0f37f77`. Its
`lib/hawthorne/policy.sh` is byte-identical to `v0.6.1`'s (`git diff v0.6.1 HEAD -- lib/hawthorne/policy.sh` is
empty), so T2's fixture is copied from the working tree.

## Open questions

1. **D-3: R16 contradicts R32 (G-4, T8).** R16 has the installer write `"onFailure": "block"` on the shell-guard
   and test-guard settings entries. The locked `tests/test-install-hooks.sh` pins those entries without it:
   `:142-146` compares each guard's group with exactly `{type, command}`, `:165-167` allows only the keys `command`,
   `timeout` and `type` in any hook object, and `:180` compares the whole output with a model that copies only those
   keys. R32 allows only G-12's locked edit. So T8 can't pass `agent-verify fast` as specced. Brief: D-3 in decisions.md;
   answer with `/decide core-0-6-2`. This plan is written to its recommendation (A): T17 also writes a G-4 patch,
   the user applies it with G-12's at U1's check-in, and T8 moves to after T18. With C, delete T8's row and section
   (nothing depends on it), and AGENTS.md's timeout bullet stays as it is. With B, T8 keeps only
   `hooks/kit-hooks.json`, `lib/install/hooks.sh`'s validation and the docs, with no installer write and no health
   WARN.
2. **D-4: R17's kit-mode clause contradicts R32 (G-6, T10).** Found by T10's test-writer, 2026-12-01: the locked
   `tests/test-verify-config-guard-keys.sh:230-234` (both mocks) pins "a kit mode's script gets every key", the four
   guard keys from repo config included. A prototype of R17 failed exactly those 8 cases. Brief:
   `docs/proposals/core-0-6-2-D-4.md`, filed as D-4 by the user's step (the lead's session can't put the main checkout
   on the ship branch). This plan is written to its recommendation (A): T17 writes a third patch, applied at U1's
   check-in, and T10 merges only after U1. With B or C, T10 drops the kit-mode part, and its test-writer replaces the
   kit-mode cases with a new test file (the committed one stays locked).
3. **D-5: R2 vs "Out of scope" on a workspace scratch-repo commit (T2).** Brief `docs/proposals/core-0-6-2-D-5.md`.
   T2's tests leave the case unpinned; T2 implements the recommendation (A, refuse, as 0.6.0).
4. **D-6: R18's D2, D4, D5 vs two locked config-trust files (G-7, T12).** Found by T12's test-writer:
   `tests/test-config-trusted-review-s2d.sh:258-263` and `-s2d-r1.sh:296-301` pin today's answers. Brief
   `docs/proposals/core-0-6-2-D-6.md`. T12 lands L1-L4 and ADAPTER.md's limits now (its new test accepts either answer
   for D2/D4/D5). Under D-6 A, a follow-up after U1 (a fourth patch from T17 and a new test file) closes D2, D4 and
   D5. Under B, they're named in ADAPTER.md's load-check limits instead, by T12.

**Settled by the spec, the code, a decision or a precedent (noted so nobody asks again):**
- *Folded test ids (the user's answer every time: core-install D-2, core-verify D-2, capability-slots D-2,
  core-config-trust D-1 A; core-0-6-1's plan did the same).* tasks.md's test-only T1, T3, T5, T7, T9, T11, T13, T15,
  T20, T22 and T24 can't be tasks of their own. Their verify is "fails until Tn+1". Merged alone, the red test fails
  `agent-verify fast` (`tests/run.sh:26` runs every `tests/test-*.sh`) on the ship branch, which `/ship` and
  Hawthorne both run after every merge. So each test id is the test-writer step of the id after it. The test-writer
  commits `test(Tn): …` with only the files under *tests*, and then the implementer commits `feat(Tn): …` with only the
  files under *code*. Tests still come first, inside each id. The Task index lists T2, T4, T6, T8, T10, T12, T14, T16,
  T17, T18, T19, T21, T23, T25 and T26.
- *U1 isn't a row in the Task index.* Hawthorne and `/ship` take their tasks from the index, and U1 is the user's
  step. After this plan imports, the lead marks T18 (and T8, under D-3 A) blocked, with the reason "waits on U1: the
  user's locked edits on main" (`kit-status set core-0-6-2 task T18 block --reason …`). `kit-status` then shows them
  as waiting on the user, and nothing else waits on them.
- *M1 is on T17's path.* M1 is "the user's G-12 locked edit on main", which needs T17's patch, so T17's milestones
  are M1 and M2. Every other task is on M2's path only.
- *No task needs a build.* The verify lines are each id's own new tests plus `agent-verify fast`. The lead runs
  `agent-verify full` on the ship branch after the last merge, in the background while the reviewer reads.
- *A live run isn't changed by this branch.* `hawthorne`, `kit-info`, `agent-verify` and the hooks that run in this
  session come from the installed core, not this branch. The new guards act only after release-0-6-2 syncs.

## Needs attention

1. **Conflicts found in tasks.md, and how the plan resolves each one:**
   - **T26 and T18 (blocked on U1).** T26 writes the release notes "from the merged `feat(Tn)` commits", and R34
     needs them to name G-12. T18 can't merge before U1. So T26 doesn't wait on T18: T18 adds G-12's own line to
     `release-notes.md` and depends on T26.
   - **T17's new test file would be red until T18.** `tests/test-slots-adapter-only-0-6-2.sh` asserts the four keys
     ignore the environment and config. That fails until T18's one-line change, and T18 waits for U1. If T17 merged
     it, every later merge would fail `fast`. So the file moves to T18's test-writer step, and T17 owns only the
     patch files.
   - **ADAPTER.md:162-163 says the four slot keys "still read every layer; a follow-up makes them adapter-only".**
     T18 makes that false, so T18 owns that sentence. The ADAPTER.md chain becomes T12 → T25 → T26 → T18 (→ T8).
   - **ADAPTER.md:383-387 says the length cap "counts characters … not bytes".** T6 makes that false. T26 owns that
     paragraph as well as "Known gaps (0.4.1)", because T26 already follows T6.
   - **G-11's fixes live in `lib/common.sh`, not `bin/kit-info`.** The exclude lines come from `kc_specs_exclude`
     (`lib/common.sh:154-189`), and `kc_specs_ignored` (`:190-208`) is also "its step" (Hawthorne's prep calls it,
     `lib/hawthorne/run.sh:164`). So T21 also owns those two functions.
   - **K-4.1's shared check is `kc_hooks_scope` (`lib/common.sh:349-361`).** Both enable (`tools/kit-enable.sh:172`)
     and health (`bin/kit-info:417`) call it. T23 also owns that function. T21 → T23 already serializes the two
     `lib/common.sh` owners.
   - **R21's session-start line is `cmd_repo_line` in `lib/status/render.sh:53-64`, not `render.jq`.** T16 also owns
     that function. The per-spec `--line` (`render.jq:45-52`) already routes `[ask:]` entries. The repo line counts
     only the user's and never names the other person. T16 keeps its prefix, `kit-status: <n> active spec(s) · <n>
     decision(s) waiting on you · `, which the locked `tests/test-status-people-review-s5-r1.sh:184,202` pins.
   - **R5 says HW_C and the record-hook prefix "SHALL stay alike", but T6 widens the prefix (R11).** If T4 copied
     the prefix first, it would lag behind. So T4 depends on T6 and copies `kg` as T6 leaves it.
   - **`bin/kit-info` chain.** Under D-3 A, T8 waits on U1, so it moves from the front of the chain to the end:
     T16 → T21 → T23 → T25 (→ T26 → T18) → T8. T16 had no other reason to wait on T8.
   - **No edge was needed for these:** `lib/verify/*` (T10 owns `config.sh` and `run.sh`, T19 owns `e2e.sh`);
     AGENTS.md (T8 only); `lib/slots.sh` (T18) and `lib/slots/surface.sh` (T19); `hooks/hawthorne-*.sh` (T2 only);
     `lib/hawthorne/run.sh` and `session.sh` (T25 only).
2. **T18 and T8 wait on the user (U1).** Everything else finishes without them: waves 1-5 below. At the check-in,
   the user applies both patches on main, and the lead merges main into `ship/core-0-6-2` before T18 starts. This is
   the earliest point at which M2 can complete.
3. **M2 (2026-12-05) is at risk.** There are 15 ids: 5 L, 9 M and 1 S, plus 8 review rounds with +1 (T2, T4, T6, T8,
   T10, T12, T14, T23), after the stage's own review. The serial path T16 → T21 → T23 → T25 → T26 → U1 → T18 → T8 is
   seven tasks and a check-in. `kit-status core-0-6-2` gives the forecast. With no throughput history for this spec,
   treat it as a guess.
4. **Five tasks are L.** T2 (about 1000 lines of restored tests, a 220-line fixture copy and about 150 lines of code)
   and T4, T6, T12 and T25 (about 250-350 lines each, mostly tests). Each one covers one design section, and every
   split would be a serial task on the same owned file, so it would gain no parallelism. The reviewer reads T2 by
   design §1(a)-(c).
5. **The extra review round** covers T2, T4, T6, T8, T10, T12, T14 and T23 (guards, hooks, installer, enable and
   config trust; AGENTS.md "A review's fix round gets its own review"). The stage's review runs it, after T26, and
   again after T8 under D-3 A. If round 1 finds a shape-S line that 0.6.1 refuses and T2 allows, other than R1's and
   R2's intended cases, D-2's flip condition applies: remove the recognizer (D-2 B). That is the user's call, as a
   new brief that supersedes D-2.
6. **ADAPTER.md claims R5 needs a locked edit.** "Known gaps (0.4.1)" (`ADAPTER.md:397-399`) says that fixing HW_C
   "needs an edit to the locked `tests/test-contract.sh`". R5 and R10 say the contract tests pass unchanged, and
   design §1(d) relies on shape S for that. If T4 finds a contract case that R5 breaks, it stops and reports it with a
   brief. It never edits the test.
7. **Agents' own command lines are still read by the 0.6.1 guards.** Write hook-skip options and env-file names from
   pieces (`-""n`), or with the file tools. Commit subjects hold no `-n` word and no env-file name. A scratch repo's
   branch is never named like the base.
8. **The user's steps outside the tasks (R35):** after T2 merges, remove CLAUDE.local.md's "run guard misreads"
   lesson (the file isn't tracked). After release-0-6-2, each kit reinstalls so its guard entries get `onFailure`.
   T26's notes name both, and the lead gives them as numbered steps.
9. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`npx playwright test`), which is for
   UI and HTTP journeys. This spec changes command-line tools, hooks, health and Hawthorne's supervisor. Every new test
   drives `$CORE/bin/*`, `$CORE/tools/*` and `$CORE/hooks/*` end to end on scratch repos under `tests/lib.sh`'s
   `HOME`, on both mocks, as core-0-6-1 did.
10. **Two `agent-verify` runs in one checkout wipe each other's logs** (CLAUDE.local.md). Worktree tasks can run side
    by side. Never start a second run in the main checkout while one is going.

## How the plan is built

- **One package.** `agent-verify paths` shows one root with no package graph. `fast` is `tests/run.sh`: every
  `tests/test-*.sh` in parallel, then shellcheck 0.11 on `bin/*`, `lib/*.sh`, `lib/*/*.sh`, `hooks/*.sh`,
  `tests/*.sh`, `tools/*.sh` and the mocks' scripts. It takes about 4-5 minutes. Write the next id's tests while it
  runs.
- **Verify lines.** Each `- verify:` sits straight under its `### Tn` heading (`hw_plan_verifies`, run.sh:301), as
  one backticked command.
- **Tests first, inside each id.** The test-writer writes only the files under *tests* and commits `test(Tn): …`. The
  implementer writes only the files under *code* and commits `feat(Tn): …` (`kit-status --check` reads those
  subjects). A wrong test goes back to the test-writer as a new file. Once committed, a test is locked, and it is
  never `git reset` to edit it.
- **Parallel waves** (owned files are disjoint within each wave):
  - wave 1: T2, T6, T10, T12, T16, T17, T19;
  - wave 2: T4 (after T2, T6), T14 (after T6), T21 (after T16);
  - wave 3: T23 (after T21);
  - wave 4: T25 (after T12, T23);
  - wave 5: T26 (after everything above);
  - the check-in: U1, the user's;
  - wave 6: T18 (after T17, T26, U1);
  - wave 7: T8 (after T17, T18, U1; D-3 A).

  A Hawthorne run takes them one at a time. Index order then puts the run guard and shell guard first, as tasks.md
  asks, so their review rounds come early.
- **Frozen here:** every existing `tests/test-*.sh` (apart from U1's two patches, applied by the user),
  `tests/lib.sh`, `tests/run.sh`, `tests/install-fixtures.sh` and the existing fixtures; both mocks (additions only,
  and none expected: the `user` kit mode lives in a scratch copy); `lib/adapter.sh`'s key and function tables;
  `templates/settings.json`; README.md, MIGRATION.md, CHANGELOG.md and VERSION (release-0-6-2's); every `bin/`
  header's line count (AGENTS.md pins the `--help` ranges, and only T8 owns AGENTS.md). A task that needs a file it
  doesn't own stops and reports it.
- **Rules for every task (R32, R33, AGENTS.md Traps):**
  - A new test file is mode 100755 (`git ls-files -s`), `shellcheck -x -S style` clean from the repo root (0.11:
    SC2329, and SC2154 after `printf -v`), holds no run of twelve digits (write `touch -d @<epoch>`), and needs no git
    history.
  - Tests source `tests/lib.sh` and call the core by path (`$CORE/bin/…`, `$CORE/hooks/…`, `$CORE/tools/…`). Hooks,
    enable and Hawthorne run only on scratch repos under `$WORK`, under `tests/lib.sh`'s `HOME`, on both mocks
    (`tests/mocks/web`, `tests/mocks/workspace`). K-4.1's cases set `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM` to
    scratch files. Never run `tools/kit-install.sh` for real.
  - Capture first, then grep. Never `cmd | grep -q` under `pipefail`, and never `while … done < <(cmd)` where an empty
    result would mean "allow". List files with `find … -print0`, never a glob.
  - A test that reads `docs/specs/` skips without `$CORE/docs/specs`, printing `# SKIP`.
  - In the agents' own commands: one git command per Bash call. Commit named paths only, never `-A`. Synthetic data
    only.
  - Before committing, run the locked tests the task lists, unchanged. `agent-verify fast` then runs them all.

## Tasks

### T2: The run guard's shape S and base check in the run's repos (tasks.md T1 + T2)
- verify: `bash tests/test-hawthorne-guard-k3-misreads.sh && bash tests/test-hawthorne-guard-k3-property.sh && agent-verify fast`
- goal: read a plain `git [-C p] commit …` word by word for hook-skip and amend, and check the base only in the
  run's repos, while every other line keeps 0.6.1's raw-line reading
- requirements: R1, R2, R3, R9, R10 (D-2 A)
- size: L (restored tests about 1000 lines, mostly copied; the property test about 150; the fixture a 220-line copy;
  code about 150)
- milestones: M2
- owns:
  - tests (test-writer), all new:
    - `tests/test-hawthorne-guard-k3-misreads.sh`, `-k3-r1.sh`, `-k3-r2.sh` and `-k3-r3.sh`: the four files removed in
      87e9762 (`git show 87e9762^:tests/test-hawthorne-guard-commit-misreads.sh`, `…-review-r1.sh`, `-r2.sh`,
      `-r3.sh`), with every verdict re-derived from R1-R4, not from the reverted T2. Each case is on both sides, on both
      hooks, on both mocks.
    - Round 4's cases (core-0-6-1 D-6), each with a `git -C <checkout> merge`: an apostrophe in a comment on a
      multi-line command, `bash <<<`, `echo '…' | sh`, `bash -c -- '…'`, and a candidate repeated past the cap.
    - R10: a line of 200 000 characters gets each hook's answer within 10 s.
    - `tests/fixtures/policy-0.6.1.sh`: today's `lib/hawthorne/policy.sh`, byte for byte, copied before any code
      change. It is sourced, not run, so `tests/run.sh` doesn't shellcheck it.
    - `tests/test-hawthorne-guard-k3-property.sh`: round 3's corpus (item 4 of the old r3 file) plus at least 5000
      generated lines from a fixed seed. It fails on a line the old policy refuses and the new one allows, unless the
      line is shape S and the only refusal was R1's quoted text or R2's other repo. The two policies define the same
      function names, so each runs in its own child bash, given the lines in batches. Keep it under about 60 s.
  - code (implementer): `lib/hawthorne/policy.sh` (`hw_shape_commit` beside `hw_simple_command` at `:178`, the R1 word
    rules for the `:62` and `:63` entries on shape S only, and `hw_touches_base` at `:161-174` per design §1(c), with
    the `--git-common-dir` compare against the run's repos, refusing when a repo can't be read); `hooks/hawthorne-gate.sh`
    and `hooks/hawthorne-guard.sh` (both pass the whole line and the main checkout, `hawthorne-guard.sh:50`,
    `hawthorne-gate.sh:62`). Every `kit-info forbidden` label and `core|kit|BROKEN<TAB>label<TAB>ERE` line stays
    byte-identical (`tests/test-contract-fold.sh:173`, `tests/test-kit-guard-round2.sh:75-83`).
- locked tests to run before committing: `tests/test-contract.sh`, `tests/test-contract-fold.sh`,
  `tests/test-hawthorne*.sh`, `tests/test-kit-guard-round2.sh`, `tests/test-kit-review-fixes.sh`
- deps: none
- risk: high. It narrows the run guard, and 0.6.1's four rounds each opened a hole. The property test, round 3's
  corpus and the +1 review guard against that.

### T4: The run guard's tightening: HW_C, HW_GIT, HW_E, aliases, G-8 and G-5 (tasks.md T3 + T4)
- verify: `bash tests/test-hawthorne-guard-tighten.sh && bash tests/test-hawthorne-guard-k3-property.sh && agent-verify fast`
- goal: refuse the wrapper, git-spelling, alias, scheduler and user-mode lines that 0.6.1's run guard lets through
- requirements: R4, R5, R6, R7, R8, R10
- size: L (test about 250, code about 90)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-hawthorne-guard-tighten.sh` (new). Each case is on both sides, on both hooks:
    every R5 wrapper (and each of R11's additions to `kg`, so the two prefixes are proved alike) before `git push`;
    every R6 git spelling before `push`, `rebase` and `commit -n` (written `-""n`); an inline alias rebase; a user
    alias from a scratch `GIT_CONFIG_GLOBAL`; `-n>/dev/null`; R4's literal directories, including past 32;
    `systemd-run --user`, `at now <<<`, `echo … | at`, `batch` and `crontab -` with `hawthorne start` and
    `moab start`; a `user` kit mode by name and by script path (a scratch copy of a mock with one `user` mode); and a
    message that merely mentions each of these (allowed).
  - code (implementer): `lib/hawthorne/policy.sh` (`:10-13`, `:58-75`, `:87-101`, and `hw_forbidden`'s alias read per
    design §1(d)). HW_C takes `lib/kit-rules.sh`'s `kg` prefix as T6 leaves it, with a comment naming it.
- locked tests to run before committing: as T2, plus `tests/test-kit-guard-forms.sh`,
  `tests/test-kit-actions-forbidden.sh`, `tests/test-kit-fail-closed.sh` and `tests/test-moab.sh` (slow)
- deps: T2 (`policy.sh`), T6 (R5's "stay alike")
- risk: high. Additions to `HW_C` can refuse a lead's ordinary commands in a run, and the alias read adds a
  `git config` per call. Every addition is an ERE alternative, so it can only refuse more.

### T6: The shell guard: record-hook spellings, ancestor rule, bytes cap, user modes, schedulers (tasks.md T5 + T6)
- verify: `bash tests/test-kit-guard-bash-0-6-2.sh && bash tests/test-kit-guard-bash.sh && agent-verify fast`
- goal: close ADAPTER.md's "Known gaps (0.4.1)" record-hook shapes, count the cap in bytes, and refuse user verify
  modes and scheduled user verbs
- requirements: R11, R12, R13, R14
- size: L (test about 250, code about 70)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-guard-bash-0-6-2.sh` (new), with each case on both sides. G-2: the 16
    wrapper spellings, a multi-line `$(` and `case`, `${x-}` and `$x` before the hook, and `mv`, `rmdir`,
    `find -delete` and `rsync --delete` of an ancestor. G-3: 8000 three-byte characters on one line refused, and the
    same count in ASCII allowed. G-5: a `user` mode by name and by path. G-8: the four schedulers, and `CLAUDECODE`
    cleared or set, before each user verb.
  - code (implementer): `lib/kit-rules.sh` (`:169-179` and the user-mode entries, built as `KR_TRUST` is);
    `hooks/kit-guard-bash.sh` (the length cap at `:56-67` only, under `LC_ALL=C`, with messages that say "bytes"; the
    G-8 entry with its verb lists copied from `policy.sh`, with a comment to keep them alike).
- locked tests to run before committing: `tests/test-kit-guard-bash.sh`, `tests/test-stamp-trust-review-s2d-r2.sh`
  (the cap; its wording check is loose, `:103`), `tests/test-kit-guard-*.sh`, `tests/test-kit-review-fixes.sh`
- deps: none
- risk: high. This guard runs on every Bash call in every session.

### T10: Guard keys never reach a verify step (tasks.md T9 + T10)
- verify: `bash tests/test-verify-guard-keys-0-6-2.sh && agent-verify fast`
- goal: a step's hooks answer as a direct run does, whatever the repo config sets
- requirements: R17
- size: M (test about 120, code about 40)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-verify-guard-keys-0-6-2.sh` (new): a repo-config `VENDORED_PATHS` and
    `IDENTIFIER_PATTERNS` absent from a step's environment; `EXTRA_FAST_CMD=PROTECTED_TESTS=x <step>` exits 2 naming
    the key; a kit mode's script sees no guard key; for each change, a case where a step's guard used to answer "ask"
    and now refuses.
  - code (implementer): `bin/agent-verify` (the step runner only, with its header length unchanged),
    `lib/verify/config.sh`, `lib/verify/run.sh`. Not `lib/verify/e2e.sh`, which is T19's.
- deps: none in the index; under D-4 A it also waits on U1 (the patched `tests/test-verify-config-guard-keys.sh:234`)
  before it can merge. Its implementer may finish on its branch first, with only those 8 locked cases red.
  `AV_GUARD_KEYS` stays exactly the four (`:125` pins it): `VENDORED_PATHS` and `IDENTIFIER_PATTERNS` go in a
  second list.
- risk: medium. It is the verify driver that every kit's definition of done runs through.

### T12: The config-trust probe's shapes, and ADAPTER.md's load-check limits (tasks.md T11 + T12)
- verify: `bash tests/test-config-trusted-review-0-6-2.sh && agent-verify fast`
- goal: `kit_config_file`'s probe refuses (99) every listed shape it can close, and names the rest as known limits
- requirements: R18
- size: L (test about 220, code about 60, docs about 10)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-config-trusted-review-0-6-2.sh` (new): one case per shape (an exported
    `KA__OK`, a kit-set `KA__OK`, CHANGELOG 0.4.0's "Config trust" shapes, core-config-trust tasks.md:163 D2, D4, D5),
    with 99 where design §4 closes it and today's answer pinned where it doesn't.
  - code (implementer): `lib/adapter.sh` (`KA_CHILD_PRE` and `KA_CALL_BODY` only); ADAPTER.md (the load-check limits
    paragraph only).
- locked tests to run before committing: every `tests/test-config-trusted*.sh` (12 files)
- deps: none
- risk: high. This is config trust on the guard path, and every earlier round here found new spellings, so budget a
  fix round.

### T14: The env-file rule skips the body of a quoted cat or tee heredoc (tasks.md T13 + T14)
- verify: `bash tests/test-kit-guard-env-heredoc.sh && bash tests/test-kit-guard-bash.sh && agent-verify fast`
- goal: stop refusing briefs and docs written by `cat > f <<'X'`, while every other env-file reading stays as in 0.6.1
- requirements: R15 (D-1 A)
- size: M (test about 120, code about 50)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-guard-env-heredoc.sh` (new), with both sides: D-1's three probes allowed; a
    `cat > <env file> <<'X'` start line refused; an unquoted delimiter read as today; `bash <<'X'`, `cat <<'X' | sh`
    and a heredoc with no closing line, each with an env read in the body, refused; a second command on the start
    line read as today. Env-file names are built from pieces.
  - code (implementer): `hooks/kit-guard-bash.sh` (the env-file section, `:205-240`, only).
- deps: T6 (`hooks/kit-guard-bash.sh`)
- risk: high. It narrows a secrets rule.

### T16: Decide-floor parsing, `[ask:]` routing, and USER_LABEL digits (tasks.md T15 + T16)
- verify: `bash tests/test-status-decide-floor-0-6-2.sh && agent-verify fast`
- goal: close 0.5.0's decide-floor known limits, and route `[ask:]` entries on the session line and in `/decide`
- requirements: R21
- size: M (test about 150, code about 60)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-status-decide-floor-0-6-2.sh` (new): deferrals in backticks or quotes;
    `[Confidence: medium]`; an `[ask:]` tag with a KELVIN SIGN K; the repo `--line` naming the person an `[ask:]`
    entry waits on, with its prefix unchanged; `USER_LABEL` holding `P²` fails health under a UTF-8 locale; a 100 KB
    Recommendation line answered in under 1 s.
  - code (implementer): `lib/status/decisions.sh`, `lib/status/render.jq`, `lib/status/render.sh` (`cmd_repo_line`
    only, added here), `skills/decide/SKILL.md`, `bin/kit-info` (the `USER_LABEL` line, `:511`, only),
    `lib/hawthorne/run.sh` (`hw_brief_floor` and its helpers, `:600-711`, only; added 2026-12-01, because the floor
    lives there, not in `decisions.sh`. T25 owns the rest of `run.sh` and runs after T16 in the chain).
- locked tests to run before committing: `tests/test-hawthorne-decide-floor.sh`, `tests/test-status-*.sh`,
  `tests/test-kit-info-status-people.sh`
- deps: none (it was T8; see Needs attention 1)
- risk: medium. The floor decides what a Hawthorne run may answer on its own.

### T17: The patches for the user's locked edits (G-12, and G-4 under D-3 A)
- verify: `git apply --check docs/proposals/core-0-6-2-G-12-locked-edit.patch docs/proposals/core-0-6-2-G-4-locked-edit.patch && agent-verify fast`
- goal: give the user two checked patches to apply on main at one check-in
- requirements: R19, R16 (D-3 A), R32
- size: S (two patches of about 40 lines each)
- milestones: M1, M2
- owns (one agent, the test-writer; no implementer step):
  - `docs/proposals/core-0-6-2-G-12-locked-edit.patch`: the 9 cases (`tests/test-slots.sh:155-175, 244-268`,
    `tests/test-slots-kit-info.sh:250`) expect the four keys to ignore the environment, local and repo config.
  - `docs/proposals/core-0-6-2-G-4-locked-edit.patch` (D-3 A only): `tests/test-install-hooks.sh:142-146, 165-167,
    180` accept `"onFailure": "block"` on the two guards' hook objects only, and keep pinning every other entry as
    today.
  - The hand-off lists the commands that checked each patch on a scratch copy under `$TMPDIR`: the patch applied,
    the one-line code change made (`lib/slots.sh:80`; for G-4, `_ki_hooks_entries` writing the field), and both
    patched files passing. No locked file in the checkout is touched.
  - `docs/proposals/core-0-6-2-G-6-locked-edit.patch` (D-4 A only): `tests/test-verify-config-guard-keys.sh:230-234`
    expects a kit mode's script to get no guard key from repo config, and keeps `GK_SENTINEL=kept`. Checked on a
    scratch copy with the kit mode's environment stripped of the guard keys.
- deps: none
- risk: low. It writes proposals only. If a patch is wrong, it costs a second check-in.

### T19: The capability-slots follow-ups 2 to 5
- verify: `bash tests/test-slots-followups.sh && agent-verify fast`
- goal: a repro for each follow-up, then a fix for each one that reproduces, or "not reproduced" in the follow-ups
  file
- requirements: R20
- size: M (test about 120, fixes up to about 60)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-slots-followups.sh` (new): item 2 (`ksf_fw_match`, `lib/slots/surface.sh:54`,
    with the cwd elsewhere), item 3 (`ksf_glob_match`, `:13`, `[a/]` against `x/y`), item 4 (`lib/verify/e2e.sh:87-90`,
    a framework only in a package script), item 5 (an AndroidManifest at depth 5 plus `ios/*.xcodeproj`,
    `surface.sh:95`). The cases set slot values through the adapter only, so they hold before and after T18.
  - code (implementer): `lib/slots/surface.sh`, `lib/verify/e2e.sh`, `docs/proposals/capability-slots-followups.md`.
    Not `lib/slots.sh`, which is T18's.
- deps: none
- risk: low to medium. It touches slot detection and the e2e step.

### T21: `specs-ignored`: glob escapes, link chains, newline names, SPECS_DIR as a file (tasks.md T20 + T21)
- verify: `bash tests/test-kit-info-specs-ignored-0-6-2.sh && agent-verify fast`
- goal: close 0.5.0's pipeline-places known limits in `kit-info specs-ignored` and in Hawthorne's prep check
- requirements: R22
- size: M (test about 100, code about 50)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-info-specs-ignored-0-6-2.sh` (new): a `[`, `\`, `*` and `?` in `SPECS_DIR`;
    a two-link chain, with one line per link; a newline in a name (exit 1); `SPECS_DIR` as a regular file (exit 1).
  - code (implementer): `lib/common.sh` (`kc_specs_exclude` and `kc_specs_ignored`, `:154-208`, only, added here);
    `bin/kit-info` (`cmd_specs_ignored`, `:710-733`, only). Not `lib/hawthorne/run.sh`: its `:164` call picks up the
    fix.
- locked tests to run before committing: `tests/test-kit-info-pipeline-places.sh`,
  `tests/test-pipeline-places-review-r1.sh`, `tests/test-pipeline-places-review-s4-r2.sh`,
  `tests/test-pipeline-specs-untracked.sh`, `tests/test-kit-health-precommit.sh`
- deps: T16 (`bin/kit-info`)
- risk: low to medium. A wrong exclude line makes `/ship` stop on a repo that is fine.

### T23: Shared hooks recognised by realpath in enable and health (tasks.md T22 + T23)
- verify: `bash tests/test-enable-personal-shared-hook.sh && bash tests/test-kit-health-precommit.sh && agent-verify fast`
- goal: a worktree hook linked into the global or system hooks directory, or a local `core.hooksPath` naming it,
  gets the guarded line
- requirements: R23 (K-4.1)
- size: M (test about 150, code about 40)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-enable-personal-shared-hook.sh` (new): review r3 findings 4 and 5, both sides,
    with scratch `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM`. It checks for the guarded line in enable's and health's
    step, and for one step per shared hook.
  - code (implementer): `tools/kit-enable.sh` (`:149-160`, `:263`); `bin/kit-info` (the pre-commit check only);
    `lib/common.sh` (`kc_hooks_scope`, `:349-361`, only, added here).
- locked tests to run before committing: `tests/test-enable*.sh`, `tests/test-kit-health-precommit.sh`,
  `tests/test-kit-health-companion-fail.sh`
- deps: T21 (`bin/kit-info`, `lib/common.sh`)
- risk: medium. Enable writes the user's hooks, and it needs the +1 review.

### T25: The notifier: heartbeat contract, stop-reason clamp, notes, report, health, warnings (tasks.md T24 + T25)
- verify: `bash tests/test-hawthorne-heartbeat-contract.sh && bash tests/test-hawthorne-heartbeat-notes.sh && bash tests/test-contract.sh && agent-verify fast`
- goal: a heartbeat that fails says why, in the run's notes, the morning report and health, and the contract is
  pinned
- requirements: R24, R25, R26, R27, R28, R29, R30, R31
- size: L (tests about 300, code about 120, docs about 20)
- milestones: M2
- owns:
  - tests (test-writer), both new: `tests/test-hawthorne-heartbeat-contract.sh` (the line pinned against ADAPTER.md's
    Notifier section; the 12 reasons in the docs and in `run.sh`'s array) and `tests/test-hawthorne-heartbeat-notes.sh`
    (a stop file holding `nonsense` reads as `other`, with the note; R25's property over 200 random stop-file contents;
    one note per heartbeat for sent, unset, not found, not executable, exit 3 and a stub exiting 124; the report line;
    health's three notifier lines; the init and start warnings; a `NOTIFY_CMD` found on PATH, and the finish
    heartbeat's text, on the nohup backend).
  - code (implementer): `lib/hawthorne/session.sh` (`hw_heartbeat`, `:19-25`; the clamp at `:268`; the start
    warning), `lib/hawthorne/run.sh` (the reason array, `cmd_next`'s read at `:445`, `cmd_init`'s warning),
    `lib/hawthorne/report.sh`, `bin/kit-info` (the notifier line only), ADAPTER.md (the Notifier section only).
- locked tests to run before committing: `tests/test-contract.sh`, `tests/test-hawthorne*.sh`,
  `tests/test-status-handoff.sh`, `tests/test-kit-info.sh`
- deps: T12 (ADAPTER.md), T23 (`bin/kit-info`)
- risk: medium. This is Hawthorne's supervisor. A note or report must never hold the notifier's output, and the
  heartbeat carries counts only.

### T26: Release notes, ADAPTER.md's length-cap paragraph and Known gaps
- verify: `agent-verify fast`
- goal: the CHANGELOG lines for release-0-6-2, and docs that no longer list fixed gaps
- requirements: R34, R35
- size: M (notes about 90 lines, docs about 40)
- milestones: M2
- owns (docs only; no test-writer, the reviewer checks it):
  - `docs/specs/core-0-6-2/release-notes.md` (new), written from the merged `feat(Tn)` commits. It names each
    behaviour change in R34: R1 and R2's narrowings, R4's refusal of a safe `cd sub && git commit` chain (design,
    "Failure modes"), the new refusals (R4-R8, R11, R13, R14), the bytes cap, G-9's heredoc rule, and the heartbeat
    notes. It also names the new test files and the user's CLAUDE.local.md step. G-12's line is T18's, and
    `onFailure`'s is T8's.
  - ADAPTER.md: the length-cap paragraph (`:383-387`, now in bytes) and "Known gaps (0.4.1)" (`:388-404`), trimmed to
    what's still open. Its `onFailure` sentence stays for T8.
- deps: T4, T10, T14, T17, T19, T25 (and so every id except T18 and T8)
- risk: low. It is docs only. The reviewer checks that every R34 item is named and that no fixed gap is left.

### T18: The four slot keys become adapter-only (needs U1)
- verify: `bash tests/test-slots-adapter-only-0-6-2.sh && bash tests/test-slots.sh && bash tests/test-slots-kit-info.sh && agent-verify fast`
- goal: `VERIFY_GRAPHS`, `FORMATTERS`, `SCAN_RULE_PACKS` and `CLIENT_EXPOSED_PREFIXES` read the adapter only, so
  `kit-info slots` and `diff` never show a value verify ignores
- requirements: R19 (capability-slots D-6 A)
- size: M (test about 80, code 3 lines, docs about 10)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-slots-adapter-only-0-6-2.sh` (new, moved here from T17): all four keys ignore
    the environment, local config and repo config.
  - code (implementer): `lib/slots.sh` (`:78-80`); ADAPTER.md (the "still read every layer" sentence, `:162-163`,
    only); `docs/specs/core-0-6-2/release-notes.md` (G-12's line only, as a behaviour change).
- deps: T17, T26 (ADAPTER.md, release notes). It also waits on U1, which isn't in the index: the lead marks it
  blocked until U1 is on main and merged into the ship branch.
- risk: medium. A kit that sets one of these keys in repo config or the environment loses it, which is the intended
  change, so the notes must say so.

### T8: The guards' `onFailure: "block"` in the registry, installer, health and docs (tasks.md T7 + T8; D-3 A, needs U1)
- verify: `bash tests/test-install-onfailure.sh && bash tests/test-install-hooks.sh && bash tests/test-kit-hooks-health.sh && agent-verify fast`
- goal: a guard that can't start, crashes or times out blocks the call, on Claude Code v2.1.295 or later
- requirements: R16, R35
- size: M (test about 140, code about 50, docs about 15)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-install-onfailure.sh` (new): the registry gives `"block"` to both guards and
    nothing else; an install writes it on their settings entries only; a bad value refuses the install before any
    write; health WARNs, with a numbered step, on a guard entry without it; the Stop and PostToolUse entries are
    unchanged.
  - code (implementer): `hooks/kit-hooks.json`; `lib/install/hooks.sh` (`_ki_hooks_entries`, `:12-45`); `bin/kit-info`
    (the hooks check only); AGENTS.md (the "A hook that times out lets the call through" bullet only); ADAPTER.md (the
    `onFailure` sentence in "Known gaps (0.4.1)", and `:384`'s timeout clause, only); `docs/specs/core-0-6-2/release-notes.md`
    (`onFailure`'s line only: a reinstall, and the Claude Code version).
- locked tests to run before committing: `tests/test-install*.sh` (with U1's patch), `tests/test-kit-hooks-health.sh`,
  `tests/test-kit-health-precommit.sh`, `tests/test-verify-format.sh`, `tests/test-verify-exit.sh`,
  `tests/test-kit-info-stamp-trust.sh`
- deps: T17, T18 (ADAPTER.md, release notes, and so `bin/kit-info` after T25). It also waits on U1 and on D-3 A.
- risk: medium to high. It is the installer and the user's settings, with +1 review. On a Claude Code older than
  v2.1.295, the field's behaviour is undocumented.

### T27: Config-trust D2, D4 and D5 (D-6 A's follow-up after U1)
- verify: `bash tests/test-config-trusted-d6-0-6-2.sh && agent-verify fast`
- goal: `ka_call` answers 99 for core-config-trust's D2, D4 and D5 kits, as R18 asks; any of the three that needs a
  parser stays a known limit, named in ADAPTER.md (D-6 A)
- requirements: R18 (D-6 A)
- size: M (test about 100, code about 30, docs about 10)
- milestones: M2
- owns (one agent, added by the lead after U1: the new test locks on its first commit, and only probing the code shows
  which of the three a probe can close, so it pins each at 99 or at its named limit after probing):
  - tests: `tests/test-config-trusted-d6-0-6-2.sh` (new), both mocks.
  - code: `lib/adapter.sh` (`KA_CHILD_PRE` and `KA_CALL_BODY` only); ADAPTER.md (the load-check limits paragraph and
    the "pending decision D-6" line only); `docs/specs/core-0-6-2/release-notes.md` (D2, D4 and D5's line only).
- locked tests to run before committing: every `tests/test-config-trusted*.sh` (U1 patched s2d and s2d-r1 to accept
  today's answer or 99)
- deps: T12, T26 (release notes). It also waits on U1 (on the ship branch since 7e0e59d).
- risk: high. Config trust on the guard path, with +1 review.

### U1 (yours, not in the index)
At the check-in before the night that runs T18, apply T17's patches to the locked files on main
(`tests/test-slots.sh`, `tests/test-slots-kit-info.sh`, and under D-3 A `tests/test-install-hooks.sh`). The lead then
merges main into `ship/core-0-6-2` and unblocks T18 and T8.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | L | - | M2 | Run guard: shape S read word by word, base check in the run's repos (tests T1 + code) |
| T6 | L | - | M2 | Shell guard: record-hook spellings, ancestor rule, bytes cap, user modes, schedulers (tests T5 + code) |
| T4 | L | T2,T6 | M2 | Run guard tightening: HW_C, HW_GIT, HW_E, aliases, G-8 and G-5 entries (tests T3 + code) |
| T10 | M | - | M2 | Guard keys never reach a verify step (tests T9 + code) |
| T12 | L | - | M2 | Config-trust probe shapes, and ADAPTER.md's load-check limits (tests T11 + code) |
| T14 | M | T6 | M2 | Env-file rule skips quoted cat/tee heredoc bodies (tests T13 + code) |
| T16 | M | - | M2 | Decide floor parsing, [ask:] routing on the session line, USER_LABEL digits (tests T15 + code) |
| T17 | S | - | M1,M2 | Patches for the user's locked edits: G-12, and G-4 under D-3 A |
| T19 | M | - | M2 | Capability-slots follow-ups 2-5: repros, and fixes for those that reproduce |
| T21 | M | T16 | M2 | specs-ignored: glob escapes, link chains, newline names, SPECS_DIR as a file (tests T20 + code) |
| T23 | M | T21 | M2 | Shared hooks recognised by realpath in enable and health (tests T22 + code) |
| T25 | L | T12,T23 | M2 | Notifier: heartbeat contract, stop-reason clamp, notes, report, health, warnings (tests T24 + code) |
| T26 | M | T4,T10,T14,T17,T19,T25 | M2 | Release notes, ADAPTER.md's cap paragraph and Known gaps |
| T18 | M | T17,T26 | M2 | The four slot keys become adapter-only (needs U1) |
| T8 | M | T17,T18 | M2 | Guards' onFailure block in registry, installer, health, docs (tests T7 + code; D-3 A, needs U1) |
| T27 | M | T12,T26 | M2 | Config-trust D2, D4 and D5 (D-6 A's follow-up after U1) |

## DAG

```mermaid
graph TD
  T2[T2 run guard shape S +1] --> T4[T4 run guard tightening +1]
  T6[T6 shell guard +1] --> T4
  T6 --> T14[T14 env heredoc +1]
  T16[T16 decide floor] --> T21[T21 specs-ignored]
  T21 --> T23[T23 shared hooks +1]
  T23 --> T25[T25 notifier]
  T12[T12 config trust +1] --> T25
  T4 --> T26[T26 release notes, docs]
  T10[T10 verify guard keys +1] --> T26
  T14 --> T26
  T19[T19 slots follow-ups] --> T26
  T25 --> T26
  T17[T17 locked-edit patches] --> T26
  T17 -.-> U1([U1 yours: apply the patches on main])
  U1 -.-> T18
  T26 --> T18[T18 slot keys adapter-only]
  T17 --> T18
  T18 --> T8[T8 onFailure +1, D-3 A]
  T17 --> T8
  U1 -.-> T8
```
