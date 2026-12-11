# core-0-8-0-ratchet: plan

IA-5.1 (backlog B-10), the lint ratchet, for Moab campaign core-0-8-0's stage S3: one unattended Hawthorne night,
Friday 2026-12-11, 10 h budget, one foreground task at a time (campaign D-1 A, roadmap-1-0 D-5 A). It is stacked on S1's
unmerged branch `ship/core-0-8-0-s1-core-0-8-0-verify` (campaign D-5 A). Inputs: requirements.md (R1-R15, milestones M1
and M2), design.md (§1-§10), tasks.md (T1-T7), decisions.md (D-1 A, D-2 A, both decided), campaign.md (S3's exit
criteria). Every line reference below is to the S1 branch at `48c460a`, not to main. Every test file there was
recounted (362 files under `tests/`, 320 of them `tests/test-*.sh`). S1's guard fix round today (branch
`fix-review-r2-core-0-8-0-verify`, so far one new test, `tests/test-verify-guard-keys-b68-r10-0-8-0.sh`) was checked
too. It touches no file or pin this plan depends on.

## Open questions

None. D-1 A and D-2 A are decided, and no locked edit is needed (see the pre-scan). The plan settles the spec's
mistakes below as constraints on tasks. None of them changes a requirement.

## Needs attention

1. **No blocker, but T6 must keep `bin/agent-verify`'s help header at exactly 18 lines (`3,20`) and leave AGENTS.md
   alone.** design.md §10 and tasks.md T6 say to grow the header and update AGENTS.md's range. Five locked tests pin
   `3,20` literally, so a longer header fails them all:
   - `tests/test-kit-info-verify-kit.sh:230` greps AGENTS.md for `` `agent-verify` `3,20` ``.
   - `tests/test-verify-config-guard-keys.sh:300` checks `--help` against exactly `sed -n 3,20p`.
   - `tests/test-verify-kit-modes.sh:391-396` does the same.
   - `tests/test-verify-kit-review-s3.sh:149` does the same.
   - `tests/test-verify-kit-reserved-ws.sh:235-238` checks "it keeps its line count".

   The two tests design §10 names read the range from AGENTS.md, so they pass either way:
   `tests/test-verify-docs.sh:20-26` and `tests/test-verify-core.sh:151-156`. `tests/test-release-files.sh` also runs
   every range AGENTS.md names.

   R15 still holds with 18 lines ("list the mode", "AGENTS.md's range SHALL match it"). One way to fit it: put `diff`
   on one line (`:11-12` today), so the line it frees holds `agent-verify ratchet [--accept]`. No test pins the
   header's wording (grepped). `test-verify-core.sh:161` only needs the words `fast full e2e formal diff audit paths
   --all --accept -v` to stay. So AGENTS.md drops out of T6's files.
2. **design §5 is wrong about `full`.** `risk_label` (`lib/verify/diff.sh:33-48`) runs only in `diff_collect`
   (`:139`). `full` writes no change report. What `full` prints before its summary comes from `diff_hooks`
   (`run.sh:33`) and the module attention lines (`run.sh:35`). A risk rule alone gives R12 in `diff` only.

   T4 adds two things, both in its own files:
   - **The `diff` rule:** `lint baseline` in `risk_label`, after the `RISK_PATHS` loop and before
     `AV_RISK_DEFAULT`. It is computed when called, never at source time.
   - **A full-only `AV_ATTENTION_HOOKS` hook in `lib/verify/ratchet.sh`:**
     - It is modelled on `av_slots_attention` (`lib/verify/slots.sh:37-44`) and returns at once unless `MODE` is
       `full`, so `diff` never counts the line twice.
     - In a workspace, `finish` calls it once, at the workspace root, so it walks `kc_repos` itself. It captures that
       list first, never `< <(…)` (AGENTS.md "Traps").
     - It prints `lint baseline: <path>` (prefixed `<repo>: ` in a workspace) when the branch or the working tree
       changed the baseline since the merge-base. Otherwise it prints nothing.

   T3's tests already ask for both `diff` and `full` (tasks.md T3).
3. **`bin/agent-verify` already sources every `lib/verify/*.sh` (`:151-154`).** So T4 doesn't touch `bin/agent-verify`,
   although tasks.md T4 lists it "for sourcing ratchet.sh only". `mode_ratchet` dispatches through `:160-161`
   (`src=$MODE`, then `mode_$MODE` must exist). T6 alone owns `bin/agent-verify`.
4. **Driver files must stay free of tool names (locked greps, comments included).** These tests grep
   `bin/agent-verify` and every `lib/verify/*.sh`, `ratchet.sh` included:
   - `tests/test-verify-exit.sh:34`: `ws-graph|package\.json|pyproject|pyright|mypy|uv run|pytest -q`;
   - `tests/test-verify-js.sh:175`: `ws-graph|package\.json|pyproject`;
   - `tests/test-verify-py.sh:170`: `pyright|mypy|uv run|pytest -q`.

   So `ratchet.sh`, the help header and every comment there say "a module that can't count" and never name pyright
   or mypy. Those names belong in `lib/stacks/py.sh`, ADAPTER.md and the release notes only (T2, T4, T7).
5. **`ratchet.sh` is sourced by locked harnesses under `set -u` with a minimal environment.** These source
   `lib/verify/*.sh` with only `MODE`, `LOGDIR`, `ROOT` and the flags set:
   - `tests/test-verify-audit.sh:298`
   - `tests/test-verify-stacks.sh:155`
   - `tests/test-verify-stamp.sh:138`
   - `tests/test-verify-core-self-values.sh:59`

   `ratchet.sh` sorts after `paths.sh` and before `resolve.sh` and `run.sh`, so it defines functions only. The one
   top-level statement allowed is `AV_ATTENTION_HOOKS+=(…)`: `diff.sh` declares the array earlier (`:12`), as
   `slots.sh:44` relies on. The hook reads every variable as `${X:-}`. Under `set -u`, an unbound variable ends the
   shell even inside `diff_hooks`' `|| true`.
6. **Where the step hook goes: `av_run_plan` (`stacks.sh:75-107`), not the `:88-99` that design §2 gives.**
   - **The call:** the step branch is `:91-104` and the `step … run_in` calls are `:96-100`. `av_call` is
     `av_call <module path> <name> <verb> [args]` (`:55-67`). design §2 leaves out `<name>`: the call is
     `av_call "$mod" "$name" counts <kind> <dir>`.
   - **No ratchet in plan-root:** `av_run_plan` has a second caller, `av_ws_root_plan` (`workspace.sh:107`), whose
     `ROOT` is the workspace root (not a repo). Only `av_run_module` turns the ratchet on, by passing the module
     explicitly or setting a variable it clears after the call. A plan-root `lint` step keeps its plain command. Don't
     rely on bash's dynamic scope for `mod` and `name`.
   - **No `fail_now` inside the step:** `step` sends the function's output to the log (`run.sh:68-69`).
     `av_ratchet_step` never calls `fail_now`, `av_stack_fail` or `exit`. It returns a status, and `step` prints FAIL
     and the tail. A `fail_now` inside would put the FAIL line in the log, not on screen.
   - **Read the baseline outside the step:** with `-v` the step body runs in a pipeline subshell (`run.sh:68`), so
     state set inside it is lost. Read the baseline once per repo, in `av_run_module`, before `av_run_plan`. `warn`
     still works inside the step, since it writes `$WARN_FILE`.
   - **Exit 127:** a `may-be-missing` step's exit 127 comes back unchanged, before any count, so `step`'s
     `:77-82` handling applies.
7. **Baseline keys.** `<module>` is the name `av_run_module` gives the module (`stacks.sh:120`: the file's base name
   without `.sh`). It is not the raw `VERIFY_STACKS` entry: the workspace mock's `@KIT@/kit/stack-demo.sh` becomes
   `stack-demo`. `<dir>` is compared after taking off a leading `./` and a trailing `/` on both sides, as
   `av_note_covered` does (`stacks.sh:112`). This matters because `ratchet` takes dirs from `packages` and the steps
   take them from `affected`. T4 and T6 use the same normaliser, from `ratchet.sh`.
8. **tsc's exit status (design §3, "Exit 2 when the tool exits with something other than 0 or 1").** Measured
   here, TypeScript 7.0.2 exits 1 with `error TS` lines under `--noEmit --pretty false`. From memory, not verified:
   TypeScript 5.x exits 2 when it has diagnostics and didn't skip emit, which can happen with `--noEmit`. T2 counts
   tsc's output when it exits 1 or 2 *and* prints at least one parseable `error TS` line. A tsc exit of 2 with nothing
   parseable, or any other status, makes the verb exit 2. T1 tests both. This is no looser than R1: the module still
   exits 2 only "when the tool failed".
9. **eslint scripts that already pick a format or output file.** `--format json` is appended to the script's
   arguments (design §3). A script with `-f`, `--format`, `-o` or `--output-file` would send its JSON elsewhere or
   clash. The js verb answers 3 for those (R2's "otherwise"; that only fails more steps, never fewer). T1 covers
   `-o out.json`.
10. **`ratchet` mode when a `counts` call fails (a gap in design §4).** design §4 covers only exit 3. For exit 2,
    another status, or a bad line, T6 does this:
    - the report lists the row as "failed: <module> <kind> <dir>, exit <n>";
    - the summary counts it among the packages it couldn't count;
    - the mode exits 1;
    - `--accept` writes nothing when any call failed, so a tool that failed once can't drop rows from the baseline.

    Exit 3 doesn't block `--accept`, because a module that can't count stays unable to. Dropping rows would only make
    the baseline stricter, so either choice is safe. This one is easier to read.
11. **Each test-only box is folded into its implementer, as every plan in this repo has done** (core-0-8-0-verify,
    core-0-8-0-install, and before them overstreet, tidy, status and backlog). tasks.md's T1, T3 and T5 write tests
    that fail until T2, T4 and T6 land. `tests/run.sh` runs every `tests/test-*.sh`, so a test box merged alone turns
    `fast` red. The Hawthorne loop already runs the test-writer and then the implementer inside one task.

    So the night has four tasks: T2, T4, T6 and T7. Every tasks.md id keeps its number, and the Task index's
    `tasks.md` column maps each row to its boxes. The test-writer owns only the new test file and commits
    `test(<row id>): …`. The implementer commits `feat(<row id>): …` (journal, S2: the implementer fast-forwards the
    test-writer's branch, then only the implementer's branch merges into ship).
12. **The night is one chain: T2 → T4 → T6 → T7.** tasks.md fixes the order:
    - ADAPTER.md goes T2 → T4 → T6;
    - `lib/verify/ratchet.sh` goes T4 → T6;
    - T6's `ratchet` mode calls T2's verb and reads T4's baseline;
    - T7 needs all three.

    So one park blocks every task after it. No task is +1 review (D-1 A: no guard, hook or installer file is touched).
13. **`agent-verify fast` takes 15-18 minutes here** (journal: 1043 s and 1058 s), past the 600 s foreground limit.
    The lead starts it with `run_in_background` and waits for the notification.
    - **Verify lines:** each `- verify:` line holds the task's own new test first, then the locked tests most likely
      to break. The run's loop adds `agent-verify fast` after it.
    - **Never at once:** the verify line runs first and `fast` after it. Only one agent-verify runs per checkout
      (CLAUDE.local.md).
    - **Long lines:** T4's verify line runs `tests/test-verify-diff.sh` and `test-verify-workspace.sh`, which may take
      more than 600 s together, so it also starts in the background.
14. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`agent-verify e2e`, `npx playwright
    test`), which is for UI journeys and HTTP endpoints. This spec changes a command-line tool (`agent-verify`,
    `kit-info`) and docs, with no UI journey and no HTTP endpoint. Each new test drives `$CORE/bin/agent-verify` or
    `$CORE/bin/kit-info` end to end, on scratch copies of both mocks under `tests/lib.sh`'s throwaway `HOME`.
15. **Words the run's guard refuses on a command line** (CLAUDE.local.md, journal S1):
    - a path into `.kit/` (so `.kit/lint-baseline.tsv` too);
    - an env file's name;
    - git's flag that skips hooks;
    - the user's Moab commands;
    - a cloud provider's name;
    - the Claude CLI's bare name as an argument.

    None of the verify lines below has one. Tests write the baseline from inside the test file, never from a Bash
    command line that names it. Agents read and write such files with the file tools.
16. **What this spec leaves for the backlog.** The lead files these as follow-ups and limits, and T7 lists them under
    Known limits:
    - **The verify skill doesn't name the mode.** `skills/verify/SKILL.md:17` lists `audit [--accept]` but can't gain
      `ratchet` tonight, because skills are pinned by `tests/fixtures/render-0.4.0.sha256`.
    - **`--accept` has no guard.** A kit `user` mode is refused by the shell guard and the run's policy
      (`lib/kit-rules.sh:140-171`, `lib/hawthorne/policy.sh:139-158`), but `ratchet --accept` has only the
      `CLAUDECODE`/terminal check (D-1 A chose this).
    - **A baseline under `.agent/` is never seen.** If a kit's first `REPO_CONFIG` entry is under `.agent/`, the
      baseline lands there, where `diff` never looks (`diff.sh:135`) and git usually ignores it.
    - **pyright and mypy counts** (requirements.md, "Decided in this spec").

## Locked-file pre-scan (campaign core-0-7-0 D-7 A, recounted for this stage)

Recounted on the S1 branch at `48c460a`: `git ls-tree` lists 362 files under `tests/`, 320 of them `tests/test-*.sh`.
The run's test guard locks `tests/*` (`lib/kit-rules.sh:50`), and this repo's `PROTECTED_TESTS` locks every
`tests/test-*.sh`. None of the three new test files exists yet.

Also checked:
- No task touches `agents/`, `skills/`, `hooks/`, `lib/kit-rules.sh`, `lib/kit-common.sh`, `lib/hawthorne/` or the
  installer.
- No task adds an adapter key, so `tests/fixtures/kit-info-*.tsv` doesn't move.
- `git grep -e lint-baseline -e 'lint baseline' -e ratchet` over `tests lib bin hooks tools ADAPTER.md AGENTS.md`
  finds nothing.

**Result: no locked edit, as the spec promised, as long as each constraint below holds:**

- **(a) The help range (T6).** Needs attention 1. `bin/agent-verify:3-20` keeps 18 lines, `:87`'s `sed -n '3,20p'`
  doesn't change, and AGENTS.md doesn't change.
- **(b) Core mode lists (T6).**
  - `tests/test-verify-kit-modes.sh:276` loops over its own `CORE_MODES=(fast full e2e formal diff audit paths)`.
    Adding `ratchet` to `bin/agent-verify:54` and `:104` and to `bin/kit-info:291` changes none of those seven cases.
  - `tests/test-verify-core.sh:161` checks that `-h` names each of those words.
  - `tests/test-kit-health-precommit.sh:43-…` compares health's output on both mocks with a pinned copy of
    `bin/kit-info`. Neither mock lists a kit mode named `ratchet` (the workspace mock's are `baseline` and
    `approve-config`, `tests/mocks/workspace/kit/adapter.conf:38-39`), so the output is unchanged.
  - **T6's constraint:** `bin/kit-info`'s header stays as it is (help range `3,37`), and health's wording for a core
    mode's name stays `is a core mode's name: …`.
- **(c) The risk rule and Needs attention (T4).** Nothing in any test, mock or fixture names `lint-baseline.tsv`
  (the grep above), and the rule matches only `^<first REPO_CONFIG dir>/lint-baseline\.tsv$`. So no locked
  diff test can gain a line, change its count or change its level:
  - `tests/test-verify-diff.sh` builds its case kits from the web mock, so the rule there is
    `^\.kit/lint-baseline\.tsv$`;
  - no file under `tests/` or `lib/` other than `diff.sh` reads `AV_RISK_DEFAULT` or `risk_label`, so adding a rule
    breaks no count;
  - the 23 test files that assert "Needs attention" lines only see the rule when they change that file, and none
    does.

  The full-only hook (Needs attention 2) prints nothing when the baseline path is unchanged. In `diff` it returns
  before doing anything, so `tests/test-verify-diff.sh:21,36` ("a hook that prints nothing adds nothing", "called in
  the array's order") hold. **T4's constraint:** the rule is computed when called, and `RISK_PATHS` still wins
  (D-11).
- **(d) R13, no baseline (T4).** Without a baseline file at the merge-base, every `lint` and `typecheck` step runs
  its plain `run_in` command, with no extra output, warning or file. That covers no base branch and no merge-base too,
  where `kit_base_missing_msg` already warns at `bin/agent-verify:176` and the ratchet adds no second warning.
  `git show`'s "path not there" stays silent. This keeps these locked tests unchanged:
  - `tests/test-verify-stacks.sh`
  - `test-verify-lint-skipped.sh` (`may-be-missing`)
  - `test-verify-plan-root.sh`
  - `test-verify-workspace.sh` and `test-verify-workspace-modes.sh`
  - `test-verify-js.sh` and `test-verify-py.sh`
  - `test-verify-exit.sh`

  Every one of them builds repos with no baseline.
- **(e) Driver greps (T4, T6).** Needs attention 4.
- **(f) Sourcing harnesses (T4).** Needs attention 5.
- **(g) Unknown verbs (T2).** Every module a locked test applies answers an unknown verb with 3 or with nothing:
  - the core's `js.sh:269` and `py.sh:240`;
  - `tests/test-verify-stacks.sh:81`'s scratch module;
  - the workspace mock's `stack-demo.sh`, which gives 3 when `.demo/counts` is absent.

  The driver calls `counts` only after a `lint` or `typecheck` step fails *and* the baseline has rows for it, which
  no locked test sets up. **T2's constraint:** `js.sh`'s and `py.sh`'s other verbs are unchanged
  (`tests/test-verify-js-verbs.sh`, `test-verify-py-verbs.sh`), and each header's verb list gains `counts`.
- **(h) ADAPTER.md tables (T2, T4, T6).** The locked pins are:
  - `tests/test-kit-info-verify-kit.sh:220-224`: exactly one `plan-root` row in the verb table;
  - `:225-227`: the plan-line table names `may-be-missing`;
  - `:197-201`: one row per scanner key.

  A `counts` row, a baseline paragraph, `ratchet` in the `AV_MODE` row (`ADAPTER.md:116`) and the Kit verify modes
  paragraph (`:152-164`) keep all three. **Constraint:** don't add a second table whose header row starts with
  `| verb |` or `| line |`.
- **(i) Mocks.** No mock line changes. T3 and T5 build their own scratch modules and kits in `$WORK`. The workspace
  mock's `stack-demo.sh` answers `counts` from `.demo/counts` for any kind and dir, which is enough for R14's
  per-repo case.
- Each new test file is locked once its `test(Tn)` commit lands. A wrong test gets a new file, never an edit or a
  `git reset` (AGENTS.md, Kit hooks).

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no package graph. `fast` is `tests/run.sh`: every
  `tests/test-*.sh` in parallel, then shellcheck 0.11 over `bin/*`, `lib/**/*.sh`, `hooks/*.sh`, `tests/*.sh`,
  `tools/*.sh` and the mocks' scripts.
- **The verify lines.** Each task's `- verify:` line is the first bullet under its `### Tn` heading, one backticked
  command (`hw_plan_verifies` reads the heading's second word as the id). It holds tasks.md's verify, minus `agent-verify
  fast` (the loop adds that, Needs attention 13), plus the locked tests the pre-scan ties to the task.
- **Shared files, one task at a time:**
  - `ADAPTER.md`, in order:
    - T2: the verb table, `### Stack modules and slots`, `:121-134`;
    - T4: a new "Lint ratchet" paragraph after the plan-line table, in the same section;
    - T6: the `AV_MODE` row `:116` and the Kit verify modes paragraph `:152-164`.
  - `lib/verify/ratchet.sh`: T4 (new), then T6.
  - Owned by one task only:
    - `lib/stacks/js.sh` and `lib/stacks/py.sh` (T2);
    - `lib/verify/stacks.sh` and `lib/verify/diff.sh` (T4);
    - `bin/agent-verify` and `bin/kit-info` (T6);
    - `release-notes.md` (T7).
  - AGENTS.md: no task (Needs attention 1).
- **Waves.** None: the chain is strictly serial (Needs attention 12), and a Hawthorne run takes one foreground task at
  a time anyway.

## Every task

- A new test file:
  - is mode 100755 (check with `git ls-files -s` after `git add`);
  - is `shellcheck -x -S style` clean from the repo root under 0.11 (SC2329 is split from SC2317, and SC2154 flags
    names set by `printf -v`);
  - passes `bash tests/test-clean.sh`: no run of twelve digits (write `touch -d @<epoch>`), and email addresses only
    at `@example.com`, `@example.org` or `@example.invalid`;
  - needs no git history beyond the scratch repos it builds in `$WORK`, and measures no time.
- Tests:
  - source `tests/lib.sh`, run under its scratch `HOME`, and call the core by path (`$CORE/bin/agent-verify`,
    `$CORE/bin/kit-info`);
  - cover both mocks, copied to `$WORK` (`tests/mocks/web`, `tests/mocks/workspace`);
  - put stubs first on PATH for eslint (or `npx` / a `node_modules/.bin/eslint` in the scratch package), tsc, ruff,
    uv, semgrep, gitleaks and bwrap, printing fixture output. They never need the real tools and never reach the
    network. `py_uses_uv` (`py.sh:57-59`) is true whenever `uv` is on PATH, so every py case says whether a `uv`
    stub is there;
  - write anything under a scratch repo's `.kit/` or `.wskit/` from inside the test script (Needs attention 15);
  - capture output first, then grep (`pipefail`), and never read a loop from `< <(cmd)` where an empty result would
    look like success;
  - for a pty, copy `HAVE_PTY` and `inpty` from `tests/test-verify-kit-modes.sh:68-80` into the new file (never
    source the locked one), and print `# SKIP` when `script(1)` can't make one;
  - use synthetic data only.
- Before committing: the task's verify line, then the "locked tests to run" listed with it.
- Git: one git command per Bash call. Commit named paths only, never `-A` or `.` (the sandbox's placeholder files).
  Never resume a subagent with `SendMessage`: start a fresh foreground one.
- In a worktree, `tests/test-clean.sh` scans untracked files too (`.agent/` logs and action scripts included), so keep
  flagged values out of them.

## Tasks

### T2: The counts verb in js and py (tasks.md T1 + T2)
- verify: `bash tests/test-verify-ratchet-counts-0-8-0.sh && bash tests/test-verify-stacks.sh && bash tests/test-verify-js-verbs.sh && bash tests/test-verify-py-verbs.sh && bash tests/test-kit-info-verify-kit.sh`
- goal: `js.sh counts lint|typecheck <dir>` and `py.sh counts lint|typecheck <dir>` print `<file>\t<count>` lines
  (root-relative, `-` for findings with no file) and exit 0, 3 or 2, as R1-R4 say
- requirements: R1, R2, R3, R4, R15 (the verb row)
- size: L (test about 200 lines, code about 100, docs about 5)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T1, committed `test(T2): …`): `tests/test-verify-ratchet-counts-0-8-0.sh` (new). It
    calls the modules directly, as `tests/test-verify-js-verbs.sh:182` does (`env -u AV_*`, cwd the scratch repo,
    `AV_ROOT` set):
    - js lint: fixture eslint JSON with errors, warnings and a fatal parse message, in two files and a nested package.
      Every message is counted, paths are root-relative, and files with no messages are left out;
    - js lint scripts answering 3: `eslint . && prettier --check .`, `eslint .; x`, `eslint . | cat`,
      `eslint $(x)`, a backquote, `eslint . > out`, `eslint . -o out.json`, and a script that isn't eslint;
    - js typecheck: fixture `--pretty false` output with per-file and `^error TS` (`-`) lines, for the module's own
      `tsc --noEmit -p .` (tsconfig.json, no script) and for a `typecheck` script `tsc --noEmit -p tsconfig.app.json`.
      tsc stubs exit 1 and 2 with parseable lines and are counted (Needs attention 8). `tsc -b`, `tsc --noEmit
      --watch` and `vue-tsc --noEmit` answer 3;
    - py lint: fixture ruff JSON with absolute `filename`s under both the logical and the physical root (`PY_REL`),
      with and without a `uv` stub on PATH. With one, the call goes through `uv run --quiet`, as the stub's argument
      log shows. py typecheck answers 3 with `[tool.pyright]` and with `[tool.mypy]`;
    - no findings: exit 0 and nothing printed;
    - tool failures give 2: eslint exiting 2, tsc exiting 2 with nothing parseable, ruff exiting 2, and a tool
      printing JSON that isn't an array;
    - an unknown kind (`counts build .`) answers 3;
    - it fails until the code lands.
  - code (implementer, tasks.md T2, committed `feat(T2): …`), design §3:
    - `lib/stacks/js.sh`:
      - `js_counts`: `detect_pm` first (the plan verb does it at `:258-262`; without it `PM` is empty and
        `pm_exec_cmd` falls back to npx);
      - lint (R2): `pkg_script_body <dir> lint` (`:105`) checked for a single eslint command (no `&&`, `||`, `;`,
        `|`, `$(`, a backquote, `<` or `>`, and no `-f`/`--format`/`-o`/`--output-file`, Needs attention 9). Then
        `$(pm_exec_cmd eslint <args> --format json)` (`:110-117`) in the package. jq counts `.messages | length` per
        `filePath`, made root-relative;
      - typecheck (R3): the script `first_script` would pick (`typecheck type-check check-types tsc`, `:107,123`),
        or the module's own step (`:124`) when there is none. It must be `tsc --noEmit` with at most `-p` or
        `--project <x>`. Run `tsc --noEmit -p <x> --pretty false` and count `^(.+)\([0-9]+,[0-9]+\): error TS` per
        file and `^error TS` as `-`;
      - the dispatch gains `counts) … ;;` before `*) exit 3` (`:249-270`), and the header's verb list (`:3-4`)
        gains `counts`.
    - `lib/stacks/py.sh`:
      - `py_counts`: lint runs `${pre}ruff check --output-format json .` in the package, with the same `pre` as
        `py_plan` (`:73`, `py_uses_uv`, `:57-59`);
      - counted per `$PY_REL` (`:146`, with `--arg root`/`--arg proot` as `:162` passes them). ruff's exit 0 and 1
        both count; any other status, or output that isn't an array, gives 2;
      - typecheck exits 3;
      - the dispatch (`:202-241`) and the header (`:3-5`) gain `counts`.
    - `ADAPTER.md`, the verb table (`:121-134`): one row, `` `counts <lint\|typecheck> <dir>` `` | `<file>\t<count>`
      per file with findings, root-relative, `-` for none | 0 counted, 2 the tool failed, 3 can't count. It names what
      the core's js and py modules count (R15, part).
- locked tests to run before committing: the four in its verify, `tests/test-verify-js.sh`, `tests/test-verify-py.sh`,
  `tests/test-verify-exit.sh`, `tests/test-clean.sh`
- deps: none (the stage branch starts from S1's)
- risk: medium. It is a new verb in both core modules, which every kit using js or py ships. The driver doesn't call
  it until T4. Parser drift across eslint, tsc and ruff versions can only make it exit 2 or 3, which fails the step as
  on 0.7.0, never holds it.

### T4: The step hook, the baseline read, the lint baseline risk line (tasks.md T3 + T4)
- verify: `bash tests/test-verify-ratchet-0-8-0.sh && bash tests/test-verify-stacks.sh && bash tests/test-verify-diff.sh && bash tests/test-verify-workspace.sh && bash tests/test-verify-plan-root.sh && bash tests/test-verify-lint-skipped.sh && bash tests/test-verify-exit.sh`
- goal:
  - a failing `lint` or `typecheck` step whose module, kind and package have baseline rows at the merge-base passes
    with WARN when no count rose, and fails listing each file that rose;
  - a branch change to the baseline is a `lint baseline` line in `diff`'s Needs attention and before `full`'s
    summary.
- requirements: R5, R6, R7, R8, R12, R13, R14, R15 (the baseline paragraph)
- size: L (test about 300 lines, code about 160, docs about 15)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T3, committed `test(T4): …`): `tests/test-verify-ratchet-0-8-0.sh` (new). It uses a
    scratch module in `$WORK` that plans one `lint`, one `typecheck` and one `test` step (each passing or failing by
    file) and answers `counts` from files (exit and lines per kind and dir). It covers:
    - R5:
      - the baseline is read from the merge-base;
      - a working-tree edit and a branch commit raising it are both ignored (the step still fails);
      - no merge-base, no file there, and no rows for this module, kind and package all fail as on 0.7.0;
    - R6:
      - held: the step line shows WARN, the warning gives both totals, and the summary repeats it;
      - the step log keeps the tool's output;
      - a missing baseline row counts as 0;
      - risen: FAIL, and the tail lists `<file> <old> → <new>` for each file that rose;
    - R7:
      - `counts` exits 3: the step fails with one line saying the module can't count it;
      - exits 2, exits 5, or prints a bad line: the step fails, naming the module and `counts`;
      - none of these runs `fail_now` inside the step: the FAIL line is on screen, not only in the log;
    - malformed and duplicate baselines: one warning naming the line, and every step fails as on 0.7.0;
    - R8:
      - a passing step is never counted (the call log shows no `counts`);
      - a failing `test` step is never held;
      - the property: at least 200 generated baselines and counts, with a fixed seed printed on failure. The verdict
        must equal "every count at or below its baseline". It calls `av_ratchet_step` directly in a child bash that
        sources `lib/verify/*.sh` (as `tests/test-verify-stacks.sh:150-160` does), so 200 cases take seconds;
    - R12:
      - `lint baseline` with the path under `diff`'s Needs attention, with level RISK;
      - the same in `full`, before the summary line, from the hook (Needs attention 2);
      - nothing when the path is unchanged;
      - `RISK_PATHS` still wins with its own label;
    - R13: no baseline, on both mocks. `fast`'s and `full`'s step lines, exit and summary equal a run of the same tree
      with the ratchet's functions shadowed (compared run against run, not with a fixture);
    - R14: on the workspace mock, two repos, each with its own `.wskit/lint-baseline.tsv` at its own merge-base. One
      is held and one rises;
    - `-v`: a held step still passes (the baseline is read outside the step, Needs attention 6);
    - a workspace plan-root `lint` step is never held;
    - it fails until the code lands.
  - code (implementer, tasks.md T4, committed `feat(T4): …`), design §1, §2 and §5, with Needs attention 2, 5, 6
    and 7:
    - `lib/verify/ratchet.sh` (new; functions only, plus the hook's `AV_ATTENTION_HOOKS+=` line):
      - `av_ratchet_path` takes the first `REPO_CONFIG` entry's directory, or the root for an entry with none, and
        returns `<dir>/lint-baseline.tsv`;
      - `av_ratchet_load`, once per repo: `kit_merge_base "$ROOT" <cfg>` (`lib/kit-common.sh:44`), then
        `git show <mb>:<path>` captured in memory (no temp file). It checks the format and duplicates fail-closed,
        and a bad baseline means none, with one `warn`;
      - the key normaliser;
      - `av_ratchet_step <module path> <name> <kind> <dir> <cmd>` runs `run_in`, returns 0 when the step passes and
        127 when the command does, then calls `av_call … counts`. It checks the exit (0, 2, 3) and every line
        (`^[^\t]+\t[1-9][0-9]*$`, or `-` as the file), compares in a bash loop, and either warns and returns 0 or
        prints what rose and returns the command's status. It never calls `fail_now`;
      - the full-only hook.
    - `lib/verify/stacks.sh`:
      - `av_run_module` (`:117-152`) calls `av_ratchet_load` before `av_run_plan` and turns the ratchet on for
        that call only;
      - `av_run_plan`'s `lint` and `typecheck` branches (`:96-100`) call `step … av_ratchet_step …` only when the
        loaded baseline has rows for that module, kind and dir. Every other step, and every step in a plan-root
        run, is unchanged.
    - `lib/verify/diff.sh`: `risk_label` (`:33-48`) checks `lint baseline` after the `RISK_PATHS` loop (`:35-40`)
      and before `AV_RISK_DEFAULT` (`:41`), from `av_ratchet_path` with dots escaped and both ends anchored.
    - `ADAPTER.md`: the baseline paragraph, covering where the file goes, its format, that it is read only from the
      merge-base and fail-closed, the WARN, and that `RISK_PATHS` wins.
- locked tests to run before committing:
  - the six in its verify;
  - `tests/test-verify-js.sh` and `tests/test-verify-py.sh`;
  - `tests/test-verify-workspace-modes.sh`;
  - `tests/test-verify-attention-0-8-0.sh` and `tests/test-verify-attention-ws-section-0-8-0.sh`;
  - `tests/test-verify-audit.sh`, `tests/test-verify-stamp.sh` and `tests/test-verify-core-self-values.sh`;
  - `tests/test-kit-info-verify-kit.sh` and `tests/test-clean.sh`.

  Several of these run long, so start the verify line and the long ones in the background.
- deps: T2 (ADAPTER.md; the verb it calls)
- risk: high. It changes when `fast` and `full` pass, which the Stop hook's stamp rests on:
  - **The danger:** a wrong comparison, or reading the branch's own baseline, would pass a step that should fail.
  - **The guards against it:** the merge-base read is the boundary (D-1 A). The format check is fail-closed, and the
    driver never holds a step whose `counts` call failed. The R8 property and R5's branch-commit case pin it.
  - **The other half:** R13 (no baseline means 0.7.0 exactly) is pinned by a run-against-run comparison and every
    locked verify test in its list.

### T6: agent-verify ratchet [--accept] (tasks.md T5 + T6)
- verify: `bash tests/test-verify-ratchet-mode-0-8-0.sh && bash tests/test-verify-docs.sh && bash tests/test-verify-core.sh && bash tests/test-verify-kit-modes.sh && bash tests/test-verify-kit-reserved-ws.sh && bash tests/test-verify-kit-review-s3.sh && bash tests/test-verify-config-guard-keys.sh && bash tests/test-kit-info-verify-kit.sh`
- goal:
  - `agent-verify ratchet` counts every package of every applied module, per repo. It writes
    `.agent/ratchet/current.tsv` and `report.md`, prints one `RATCHET:` line, and exits 1 when a count is above the
    baseline;
  - `--accept` (the user only) writes the baseline;
  - `ratchet` is a core mode's name.
- requirements: R9, R10, R11, R13, R14, R15 (help, `AV_MODE`)
- size: L (test about 220 lines, code about 130, docs about 10)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T5, committed `test(T6): …`): `tests/test-verify-ratchet-mode-0-8-0.sh` (new). It
    uses a scratch module answering `packages` and `counts` from files, plus both mocks. It covers:
    - R9:
      - `current.tsv` is in the baseline format and sorted;
      - `report.md` has the above, below and new rows, and the "can't count" rows;
      - the `RATCHET: <n> rows, <a> above the baseline, <b> below, <c> packages not counted. Report: …` line, which is
        the only summary line;
      - exit 1 with one above, exit 0 otherwise;
      - no verify stamp is written;
      - a failing `counts` call is reported, exits 1, and blocks `--accept` (Needs attention 10);
    - R10:
      - `--accept` is refused with `CLAUDECODE=1`, with stdin from `/dev/null`, and with stdout a pipe. Each exits 2
        before any `counts` call (the call log is empty) and writes nothing;
      - under `inpty` with `env -u CLAUDECODE`, it writes the sorted baseline with its header comment and prints the
        note to commit it;
      - it refuses when the baseline's directory is missing;
    - R11:
      - `kit-info health` FAILs a scratch kit's `VERIFY_KIT_MODES=ratchet|…` as a core mode's name;
      - `agent-verify ratchet` with that kit runs the core's mode, never the script (mark file absent);
    - R14: the workspace mock with two repos: each repo's rows, `ALL=1` (no repo skipped for having no changes), and
      `--accept` writing each repo's `.wskit/lint-baseline.tsv`;
    - R15:
      - `--help` names `ratchet` and is still exactly `sed -n 3,20p` (Needs attention 1);
      - `agent-verify ratchet x` gives "takes no argument", exit 2;
    - it fails until the code lands.
  - code (implementer, tasks.md T6, committed `feat(T6): …`), design §4 with Needs attention 1, 7 and 10:
    - `lib/verify/ratchet.sh`: `mode_ratchet` walks `av_ws_each` with `ALL=1`. For each applied module (`detect`), it
      takes `packages` and calls `counts` for both kinds through `av_call` (`AV_MODE=ratchet`). It writes
      `.agent/ratchet/` (current, report), prints the line, and exits 0 or 1 itself. With `ACCEPT=1` it writes each
      repo's baseline, under the header comment, only when no call failed.
    - `bin/agent-verify`:
      - the help header (`:3-20`) names `ratchet [--accept]` and stays 18 lines;
      - `:50`'s comment ("the core's seven") is updated;
      - `km_res` (`:54`) and the mode list (`:104`) gain `ratchet`;
      - for `ratchet` with `--accept`, the `user` check from `:67` (`CLAUDECODE`, `-t 0`, `-t 1`) runs right after
        the argument loop (`:111`), before the config or any count, with exit 2;
      - `ratchet` is dispatched beside `paths` (`:163-166`), so `finish` doesn't print a `VERIFY ratchet:` line.
    - `bin/kit-info`: `:291`'s core mode list gains `ratchet`. The header (`3,37`) stays as it is.
    - `ADAPTER.md`:
      - `ratchet` joins the `AV_MODE` row (`:116`);
      - the Kit verify modes paragraph (`:152-164`) names it as a core mode;
      - the baseline paragraph gains the `ratchet` / `--accept` sentence.
    - Not AGENTS.md (Needs attention 1).
- locked tests to run before committing:
  - the seven in its verify;
  - `tests/test-kit-health-precommit.sh`, `tests/test-kit-info.sh` and `tests/test-release-files.sh`;
  - `tests/test-verify-exit.sh`, `tests/test-verify-js.sh` and `tests/test-verify-py.sh`;
  - `tests/test-verify-ratchet-0-8-0.sh` (T4's, now locked);
  - `tests/test-clean.sh`.
- deps: T2 (the verb), T4 (`lib/verify/ratchet.sh`, ADAPTER.md)
- risk: medium. It is a new core mode, and the only writer of the baseline. `--accept` relies on the `user` check
  (stops mistakes, not a boundary; D-1 A). The merge-base read in T4 makes an agent's write inert until the user merges
  it. The help header and `kit-info`'s mode list are pinned by locked tests (pre-scan (a), (b)).

### T7: release-notes.md (tasks.md T7)
- verify: `bash tests/test-clean.sh && bash tests/test-release-files.sh`
- goal: `release-notes.md` names the mode, the verb, the step's WARN, the baseline file and the risk line, for S6's
  CHANGELOG and MIGRATION
- requirements: R15 (release notes)
- size: S (about 70 lines)
- milestones: M2
- owns (docs only; no test-writer, the reviewer checks it):
  - `docs/specs/core-0-8-0-ratchet/release-notes.md` (new), laid out like core-0-8-0-verify's: `## CHANGELOG lines`,
    `## MIGRATION text`, `## Test files`, `## Known limits`, with no `## Unreleased` heading.
    - **CHANGELOG:** `agent-verify ratchet [--accept]`, the `counts` verb and what js and py count, the held step's
      WARN, and `lint baseline` in `diff` and `full`.
    - **MIGRATION:** no new key. A kit mode named `ratchet` now FAILs health. To adopt it, the user runs
      `agent-verify ratchet --accept` in their own shell and commits the file.
    - **Test files:** from `git diff --name-only <stage start> HEAD -- tests/`.
    - **Known limits:**
      - renames;
      - pyright and mypy;
      - commits straight onto the base branch (design §6);
      - `--accept` isn't on the guards, unlike a kit `user` mode;
      - the verify skill doesn't name the mode yet;
      - a first `REPO_CONFIG` entry under `.agent/` (Needs attention 16).
  - The test-file list is checked again after the review's fix round, whose new tests are the ones most likely missed
    (AGENTS.md "Install, enable and release"). A fix is a `docs(T7): …` commit before the verifier.
- locked tests to run before committing: `tests/test-release-files.sh`, `tests/test-clean.sh`
- deps: T2, T4, T6
- risk: low. Docs only. The lead runs `agent-verify full` on the stage branch at the finish (the Hawthorne skill's
  `spec` step).

## Task index

| id | size | deps | milestones | goal | tasks.md |
|---|---|---|---|---|---|
| T2 | L | - | M2 | counts verb in js and py: per-file lint and typecheck counts, exit 0/2/3 (tests T1 + code) | T1, T2 |
| T4 | L | T2 | M2 | Step hook: merge-base baseline, held WARN or risen FAIL, lint baseline risk line (tests T3 + code) | T3, T4 |
| T6 | L | T2,T4 | M2 | agent-verify ratchet [--accept], core mode name, help in 18 lines (tests T5 + code) | T5, T6 |
| T7 | S | T2,T4,T6 | M2 | release-notes.md; test files re-checked after the fix round | T7 |

M1 (the spec approved and planned, 2026-12-11) has no task on its path: it is today's work, done once this plan is
in.

## Critical path and the night's hours

Points (S=1, M=2, L=4): 13. Critical path: T2 → T4 → T6 → T7, all 13 points. Every task is on it.

The hour estimates come from the last three Hawthorne runs' files. They are an estimate, not this spec's history. In
S1's night (`.agent/hawthorne/run-20261210T175824Z.json`), the L tasks took 33 to 56 minutes (median 36), the S task
22, and there were 19 minutes from start to the first task. The finish (review with the Codex second opinion, one fix
round, the verifier) took 1 h 50. S2's L tasks took 50 and 56 minutes (`run-20261210T004951Z.json`). Each includes its
`fast` run, 17 to 18 minutes here.

| task | estimate | why |
|---|---|---|
| start | 15-20 min | prep, the stage branch, first task's worktree |
| T2 | 40-55 min | two modules, fixture parsers, about 25 stubbed cases |
| T4 | 55-75 min | both mocks, workspace, a 200-case property, seven locked tests in its verify |
| T6 | 45-65 min | pty cases, health, five help-pinning locked tests |
| T7 | 15-25 min | docs |
| tasks | 2.9-4.0 h | |
| finish | 1.5-2.5 h | `full` (about 20 min, background), the review with the Codex second opinion, one fix round, the verifier; no +1 review (D-1 A) |
| night | 4.4-6.5 h | of the 10 h budget |

It fits, with 3.5 to 5.6 h to spare, which is room for one retried L task and a second fix round. No task moves to a
second run now. If the night runs long, Hawthorne stops at the budget and the next check-in splits what's left into
its own run (campaign "Risks", row 1). By the chain's order, that is T6 and T7, then the finish. M2 (2026-12-13)
leaves one day for review rounds after the night.

## Risks for the night

| risk | likelihood | impact | mitigation |
|---|---|---|---|
| One park blocks every later task (one serial chain) | medium | high | T2 is small and independent of the driver; T4, the riskiest, has the most time behind it; a park's brief names the failing case so the check-in can re-plan the rest |
| The help header grows and five locked tests fail (design §10's wording) | medium | medium | Needs attention 1 and pre-scan (a): 18 lines, AGENTS.md untouched; T6's verify runs all five |
| The step hook holds a step that should fail (reads the branch's baseline, or a bad comparison) | low | high | Merge-base only; fail-closed format check; never hold when `counts` failed; R5's branch-commit case and the 200-case R8 property |
| R13 breaks: output changes with no baseline | low | high | Plain command when no rows; no warning on a missing file; a run-against-run comparison on both mocks; nine locked verify tests across T4's lists |
| `ratchet.sh` breaks a locked sourcing harness (set -u, top-level code) or a driver grep (pyright, mypy, uv run) | medium | medium | Needs attention 4 and 5; T4's locked list runs all four harnesses and the three greps |
| The `lint baseline` line shows twice in `diff`, or never in `full` | medium | low | Needs attention 2: the rule for `diff`, a full-only hook for `full`; T3's cases cover both |
| eslint, tsc or ruff output differs from the fixtures (versions) | medium | low | Only exit 2 or 3 can follow, which fails as on 0.7.0; tsc's 1-or-2 exit (Needs attention 8) |
| `script(1)` can't make a pty in the sandbox | low | low | `# SKIP` with a note, as `tests/test-verify-kit-modes.sh:68-80`; the refusals need no pty |
| The run's guard refuses a command line naming `.kit/` | medium | low | Tests write the baseline from inside the test file; no verify line names it (Needs attention 15) |
| S1's fix round lands on S1 after S3's branch is cut | medium | low | It touches `lib/verify/config.sh`, ADAPTER.md's `EXTRA_FAST_CMD` paragraph and its release notes; S3's ADAPTER.md edits are in other sections, so a later merge of S1 into S3 shouldn't conflict |
| Two agent-verify runs in one checkout overwrite each other's logs | low | low | The verify line first, `fast` after it; an empty step log is read as that collision |

## DAG

```mermaid
graph TD
  T2[T2 counts verb in js and py, tests T1] --> T4[T4 step hook, baseline read, lint baseline line, tests T3]
  T2 --> T6[T6 agent-verify ratchet and --accept, tests T5]
  T4 --> T6
  T2 --> T7[T7 release notes]
  T4 --> T7
  T6 --> T7
```
