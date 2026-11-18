# core-verify: plan

Stage S2 of the `core-workflow` campaign, run as three nights (core-workflow D-17: A, re-cut by core-verify D-3: A):
S2a is T1-T7 and T11, S2b is T24, T8 and T12-T19, and S2c is T9, T10 and T20-T23. Input: requirements.md (R1-R40),
design.md, tasks.md (T1-T24), and the decided questions: core-workflow D-1, D-5/D-7, D-8, D-9, D-11, D-12, D-17,
D-19, D-20, D-21, and core-verify D-1 to D-6. This plan keeps tasks.md's 23 ids and their order, and changes what each id
holds (D-2). T24, the S2a review's follow-ups (core-verify D-4: A, D-6: A), was added on 2026-11-16 (core-workflow
D-21: A) and runs first in S2b. core-verify D-5: A (the hooks' `cfg_get` reads `export ` lines) is core-hooks' work,
in its T13 in S2c, not this plan's.

## Open questions

None. The user decided both of the plan's questions on 2026-11-15: core-verify D-2: A and D-3: A. tasks.md and
campaign.md match them. The planner's notes on each are kept below for the record.

- **D-2 (decided, A; brief in `questions-plan.md`): tasks.md's ten test-only tasks can't pass Hawthorne's
  per-task check.** T1, T3, T5, T7, T9, T12, T14, T16, T18 and T20 each commit a test that is red until the next id
  ("red until T2"). Hawthorne merges every task into the stage branch and then needs its verify and `agent-verify
  fast` to pass there (`skills/hawthorne/SKILL.md:109-113`; `lib/hawthorne/run.sh:408` refuses a non-passing line).
  fast runs every `tests/test-*.sh`, so T1 would fail three times and park, and the rest of the night would wait on
  it. **This plan is written as option A:** every id keeps its number, its stage and its place in the order, and is
  tests first and then code, in one Hawthorne task (the test-writer step, then the implementer step). Each pair's
  work is split between its two ids by scope. The lead updates tasks.md's lines to match when filing the answer.
  Without an answer, S2a runs this plan as written (A), and tasks.md's lines describe the old split until updated.
- **D-3 (decided, A; brief in `questions-plan-2.md`): S2a as staged doesn't fit one night with its wrap-up.**
  The estimate below gives T1-T11 about 6.8h, with 20 min of startup and 45 min of wrap-up, against a 6h night. The
  recommendation (A) is S2a = T1-T7 and T11 (about 5.5h), S2b = T8 and T12-T19 (about 5.5h), and S2c = T9, T10 and
  T20-T23 (about 3.6h). With it, "Python opt-in" and py's formatter move to S2c's exit criteria. Only the user can
  re-approve campaign.md, so without an answer the stages stay as they are (option C): S2a will probably checkpoint
  before its review, as S1 did. No dependency below needs either staging: the DAG holds for both.
- Both briefs are written as files because this plan was made in a linked worktree. The lead files them with
  `kit-status decision add core-verify --file docs/specs/core-verify/questions-plan.md --by planner` (then the `-2`
  file), and the user answers with `/decide core-verify`. kit-status assigns the real ids; D-2 and D-3 are what they
  will be if nothing else is filed first. D-2 blocks earlier, so it goes first.
- **Settled by the spec, the logs or S1's code, noted here so nobody asks again:**
  - *A stamp that can't be written.* R9 says a passing `fast` or `full` SHALL write the stamp. So when
    `kit_stamp_file` gives a path and `kit_stamp_write` then fails, the run fails at "write the verify stamp", naming
    the path. Writing no stamp isn't a failure in two cases. With `VERIFY_STAMP` empty there is the gate-off note
    (D-11: A). Outside a kit-enabled root there is R4's note, and the hooks are off there anyway. T4 pins all three.
  - *The health WARN for a hook whose key is unset.* S1's `health_hooks` (`bin/kit-info`) prints "the Stop gate is
    off: <key> isn't set" for any entry whose `needs` key is empty. With the format hook's `needs: ["FORMATTERS"]`,
    that line would be false. On the web mock it would also break S1's `tests/test-kit-hooks-health.sh:102`, which
    D-1 locks. T12 words the line per hook and keeps the Stop gate's text byte for byte (`:162` pins it).
  - *The format hook and its registry entry land together, in T12.* S1's `test-kit-hooks-health.sh:36-39` fails while
    any `hooks/kit-*.sh` has no entry.
  - *`kit_changed_source` can fail.* After core-hooks T11 (D-19: A) it returns non-zero when a git call fails. The
    driver checks the status, and a failure fails the run at "changed files". It never counts as "nothing changed".
  - *R10 for the other modes.* `e2e`, `formal`, `diff`, `audit` and `paths` don't exist in S2a, so each mode's own task
    (T15-T18) checks that it never writes or touches the stamp.
  - *tasks.md T14's "semgrep broken with the py fallback".* T14 tests the fallback with a synthetic module's `scan new`,
    so S2b doesn't wait for the py module. py's own `scan new` is T10's, and T22 runs it through `full`.
  - *Where code sits* (campaign delegation: "where a moved file sits, and splitting a moved script"). Module
    resolution is one function in `lib/verify/resolve.sh` (T2), which both `kit-info health` and the driver use, so
    the two can't disagree. The graph slot and coverage go in `lib/verify/graph.sh` (T6), split from `stacks.sh`.
    `write_stamp` goes in `modes.sh`, as in the web kit (`lib/vlib/modes.sh:7`), not in `run.sh`. The AGENTS.md
    `--help` range for `agent-verify` lands with the header (T3); T19 writes the section.
- **Production actions:** none. No deploy, data, migration or hosted service (design.md, "Security and privacy").
- **Requirements with no verifiable check:** none found. R39 is checked by every existing test passing unchanged, and
  R18 and R36 by static greps (T7, T18, T22).

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is `EXTRA_FAST_CMD=tests/run.sh`:
  every `tests/test-*.sh`, then shellcheck. It takes about 10 min now (journal, 2026-11-15 08:37), and each new test
  file adds to it. Each task's `verify` below ends in `agent-verify fast`. That is the run Hawthorne's step 5 asks
  for, so the lead runs it once, not twice. Tasks never run `full`. The lead runs `agent-verify full` on the stage
  branch at the wrap-up (about 13 min, in the background while the reviewer reads).
- **`agent-verify` means two things tonight.** The verify the session runs is the installed kit's `agent-verify`. The
  core's new `bin/agent-verify` runs only inside the tests: `tests/lib.sh` puts `$CORE/bin` on PATH, and tests call
  `"$CORE/bin/agent-verify"` by path, never the bare name. Never run the core's copy in this repo's own checkout.
- **Base.** Every task builds on S1's `lib/kit-common.sh` and `hooks/kit-require-verify.sh`. S2a starts from main
  after S1, S1b and core-hooks T11-T12 merge (D-20: C). If it has to start earlier, it stacks on `ship/core-hooks`
  (`hawthorne init --from`). The interfaces it uses, as `ship/core-hooks:lib/kit-common.sh` has them:
  - `kit_scope <dir>` sets `KS_ROOT`, `KS_CFG` and `KS_KIND` (`repo`, `workspace` or `ws-worktree`), and returns 1
    when the kit is off there. The driver takes `<root>` and the config's directory from it (R9, R37);
  - `kit_changed_source <root> [<cfgroot>]`, `kit_merge_base`, `kit_base_missing_msg`, `kit_vendored`,
    `kit_protected_test`, `kit_policy_files` and `KIT_CACHE_EXCLUDE`;
  - `kit_stamp_file <dir>` prints the stamp's path, and returns 1 with `VERIFY_STAMP` empty or the kit off.
    `kit_stamp_write <dir>` writes `kit_scope_fingerprint` through `<stamp>.tmp.$$` and `mv`, and returns 1 on any
    failure. `kit_stamp_ok <dir>` is the gate's test.

  `lib/kit-common.sh`, `lib/kit-rules.sh`, `lib/common.sh` and S1's three `hooks/kit-*.sh` scripts are
  core-hooks' and frozen here. A task that needs a change there stops and reports it. It doesn't make the edit.
- **Tests first, inside each task (D-2: A).** The test-writer writes the files under *tests* and commits them as
  `test(Tn): …`. The implementer then writes the files under *code* and commits them as `feat(Tn): …`. `kit-status
  --check` reads those subjects. T11, T13 and T22 are tests of code that is already merged, so they are green when they
  land. If one exposes a defect, the implementer fixes it in the file that holds it, which an earlier task owned and
  merged. It says so in its hand-off.
- **No browser surface, so no `agent-verify e2e` task.** The user-facing journey is the command line. T11 drives the
  Stop gate the way Claude Code does (a JSON payload on stdin), and T22 runs `fast`, `full`, `diff` and `paths` end to
  end in a scratch repo built from `tests/mocks/web`.
- **Order.** Hawthorne runs one foreground task at a time, in the Task index's order, which is tasks.md's. The DAG
  below shows only real dependencies. Tasks with disjoint files could run in parallel. The files that several tasks
  edit are listed after the tasks, and their dependencies make those edits serial.
- **Rules for every task:**
  - **Pin the mock lines you depend on.** T1, T5-T10 append `VERIFY_STACKS`, `VERIFY_GRAPHS`, `FORMATTERS` and scanner
    lines to the mocks, and a later line would change an earlier test's meaning. So every verify test builds its kit in
    `$WORK` from a copy of the mock's `kit/`, with those lines dropped (`grep -vE
    '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)='`), and then appends exactly what the case needs. The only exception is
    a health check of a mock as committed (T2, T5-T10).
  - **Keep each new test file under about a minute.** fast already takes 10 min and runs twice a task. Property cases
    (fixed `RANDOM` seed, 50 cases) call the sourced function under test (`av_load_config`, `av_plan_check`, the
    accounting), not the whole driver, except where the property is about the command (R10, R11).
  - Each new `tests/test-*.sh` sources `tests/lib.sh`, is executable (`chmod +x`, since the Write tool makes 0644
    files), and needs neither this repo's git history nor the web kit's repo (AGENTS.md, Traps). Answers ported from
    the web kit are pinned in the test file. Files moved as-is are checked against their sha256, given in their task.
  - Fake every tool with a stub in `$WORK/bin` (or in a scratch repo's `node_modules/.bin`), never the real package
    managers, type checkers or scanners. Nothing reaches the network. A case that needs `node` prints `# node isn't on
    PATH: JS module cases NOT RUN` and runs the rest (tasks.md).
  - Synthetic data only. Value-rule fixtures use the mock's `acct-[0-9]{6}`, never a provider's id format, and no
    tracked file holds a twelve-digit number or the provider's name: `tests/test-clean.sh` rejects them. Any file that
    names a `.env` file or a deploy command (T14, T15) is written with the file tools, never through a command line.
    Synthetic `.env` files are created under `$WORK` at test time, and none is ever committed.
  - Under `pipefail`, capture output first, then grep it. Never `cmd | grep -q`. And `x=$(f) || exit 2` where a
    failure must stop the script (AGENTS.md, Traps).
  - Every adapter key is read through `lib/adapter.sh` (`ka_val` where it's hot, never a subshell per key in the hook).
    The core names no kit, host, person or employer. Help is the script's header.
  - Commit named paths only (`git add <files>`): inside the sandbox the root shows `/dev/null` bind mounts as
    untracked files (journal, 2026-11-15 00:19).
  - A plan line's `deps` is written `deps (must merge first): …` so Hawthorne's plan reader doesn't take the next
    `verify` for another task (journal, 2026-11-14 23:46).

## Tasks

### T1: The seven adapter keys and `kit_tool_hint`
- `goal`: add `VERIFY_STACKS`, `VERIFY_GRAPHS` and `FORMATTERS` (kind `l`), and `SCAN_RULE_PACKS`,
  `CLIENT_EXPOSED_PREFIXES`, `VALUE_RULES` and `VALUE_ALLOW` (kind `a`), all with empty defaults. Register
  `kit_tool_hint` in `KA_FUNCTIONS`. Add ADAPTER.md's rows and its "Stack modules and slots" section, the D-5 fixture
  lines and the web mock's scanner values
- `requirements`: R5 (the function's registration), R18 (the default is no stacks), R20 (the keys), R38; AGENTS.md's
  new-key rule, by way of D-5
- `size`: M (about 150 lines: 7 `KA_KEYS` rows, 14 fixture lines, about 50 in ADAPTER.md, 12 in the mock, a test of
  about 70)
- `milestones`: none
- `verify`: `bash tests/test-verify-keys.sh && agent-verify fast`. `test-kit-info.sh` (reading the fixtures) and
  `test-contract.sh` must pass unchanged
- `owns`:
  - tests (test-writer): `tests/test-verify-keys.sh` (new). It checks each key's default and kind (`kit-info get`),
    that a kit's `a` value adds after the default and an `l` value replaces it, the web mock's four values read back,
    `kit_tool_hint()` listed as defined on the web mock and as not defined on the workspace mock, and no unknown-key
    WARN on either mock.
  - code (implementer):
    - `lib/adapter.sh`: seven `KA_KEYS` rows together (suggested after `RISK_LEVEL_REGEX`; the fixtures must follow
      whatever order is chosen), and `kit_tool_hint` in `KA_FUNCTIONS`;
    - `ADAPTER.md`: the key rows, the function's row, and "Stack modules and slots" (design.md's module verbs, plan
      lines, environment and slot tables);
    - `tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv`: seven lines each, empty values, in `KA_KEYS`
      order. The full kit's adapter lives inside the locked `test-kit-info.sh`, so its lines carry the defaults too;
    - `tests/mocks/web/kit/adapter.conf`, appended: `SCAN_RULE_PACKS=@KIT@/kit/rules.yml`,
      `CLIENT_EXPOSED_PREFIXES=MOCKPUB`, `VALUE_RULES=demo account id|acct-[0-9]{6}`, `VALUE_ALLOW=acct-000000`;
    - `tests/mocks/web/kit/rules.yml` (new): one synthetic semgrep rule;
    - `tests/mocks/web/kit/adapter.sh`: an added `kit_tool_hint` that prints one line for `mocktool` and exits 3
      otherwise.
- `deps` (must merge first): none in this spec. S1 merged (the base).
- `risk`: medium. `lib/adapter.sh` and `ADAPTER.md` are risk paths (`adapter`). A fixture order that differs from
  `KA_KEYS` fails `test-kit-info.sh`. `SCAN_RULE_PACKS` lands with the file it names, so T2's health check finds it.

### T2: kit-info health for the new keys
- `goal`: `kit-info health` FAILs on a `VERIFY_STACKS` or `FORMATTERS` entry that doesn't resolve to an executable, a
  `SCAN_RULE_PACKS` path that doesn't exist, and a `CLIENT_EXPOSED_PREFIXES` word that isn't `^[A-Z][A-Z0-9_]*$`, with
  module resolution in one shared function
- `requirements`: R20 (the health side), R19 (resolution: a bare name is `$CORE_HOME/lib/stacks/<name>.sh`, anything
  with a `/` is a path, with `@KIT@` and `@CORE@` already expanded)
- `size`: M (about 110 lines: `resolve.sh` about 15, `bin/kit-info` about 25, a test of about 70)
- `milestones`: none
- `verify`: `bash tests/test-verify-health.sh && agent-verify fast`. `test-contract.sh:80,217`, `test-kit-info.sh:171`
  and `test-kit-hooks-health.sh` must still see health exit 0 on both clean mocks
- `owns`:
  - tests (test-writer): `tests/test-verify-health.sh` (new). On `$WORK` copies of both mocks: one FAIL line, and
    exit 1, for each of a missing module, a non-executable module, a missing formatter, a missing rule pack and a bad
    prefix (lower case, a trailing `_`, a space). PASS (no FAIL) when each is right: a bare name of a module present
    in a scratch core copy's `lib/stacks/`, and a kit path.
  - code (implementer): `lib/verify/resolve.sh` (new: `av_module_path <entry>`), and `bin/kit-info` (`cmd_health`'s
    new checks; it loads `resolve.sh` tolerantly, as it loads the hook libraries).
- `deps` (must merge first): T1.
- `risk`: medium-high. Health gates Moab's preflight (`lib/moab/stage.sh`), so a check that fails on a clean adapter
  stops every later night. The check reads each list once (`ka_val`).

### T3: The driver: flags, root, config and the step runner
- `goal`: `bin/agent-verify` (help as its header, the modes and flags of R1, exit codes 0/1/2, `<root>` from `kit_scope`
  or else the git toplevel, the tool-directory excludes, the exported CI variables, the not-enabled note, the
  `<repo> · <branch>` line, the base-missing warning), `run.sh` (output, `step <kind> <label> …`, SKIP by kind,
  `finish` with every summary form of R2 and R12), `config.sh` (the parse of D-1: A), and `modes.sh` with `mode_fast`
  and `mode_full` running `EXTRA_FAST_CMD` as a step of kind `extra`
- `requirements`: R1, R2, R3, R4, R5 (help and notes), R6, R7, R8, R8a, R38
- `size`: L (about 370 lines: the driver about 90, `run.sh` about 80, `config.sh` about 45, `modes.sh` about 10, a test
  of about 150). Not split: the 23 ids are fixed, and the runner, the config and the driver are what every later test
  calls
- `milestones`: none
- `verify`: `bash tests/test-verify-core.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-core.sh` (new), on the web mock with no stacks. Cases:
    - usage errors (an unknown mode or flag, a second argument outside `e2e`/`formal`) and running outside a git repo
      exit 2. `-h` prints the header;
    - `PASS (<n> steps)`, `PASS (nothing to check)` and `FAIL — at "<label>"`, matched against the adapter's default
      `VERIFY_PASS_REGEX` and `VERIFY_LINE_REGEX`; the untested clause from preset counters (`; untested: 2 packages, 3
      files`, a zero part left out);
    - one log per step at `.agent/logs/<mode>-<NN>-<label>.log`; on FAIL the last 40 lines and the path; `-v` streams;
    - outside a kit-enabled root, the note names `.kit/mock.conf` and "run mock-enable", and no kit's own file name;
    - config: a later `REPO_CONFIG` file wins, then the environment; quotes, ` # comments` and `export ` are parsed,
      and nothing is expanded;
    - [PROPERTY] R7: 50 seeded files mixing reserved names (`PATH`, `HOME`, `IFS`, `ENV`, `BASH_ENV`, `CDPATH`,
      `SHELLOPTS`, `PS4`, `BASH_*`, `LD_*`) with ordinary keys: no reserved name is ever set, and each warning names
      `<file>:<line>`. An unparseable line is warned and ignored;
    - [PROPERTY] R8a: for random `SKIP` and `AGENT_VERIFY_SKIP` sets over the kinds, no step of a mapped kind runs, and
      each name warns `SKIPPED BY CONFIG: <name>` exactly once;
    - R38: `bin/agent-verify` and `lib/verify/*.sh` read no adapter file directly.
  - code (implementer): `bin/agent-verify` (new, executable), `lib/verify/run.sh`, `lib/verify/config.sh` and
    `lib/verify/modes.sh` (new), and one line in `AGENTS.md`: `agent-verify` in the `--help` range list. The driver
    sources `lib/verify/*.sh`, and the dispatch exits 2, naming the missing file, when a mode's function isn't defined.
    In S2a that is true of `diff`, `paths`, `audit`, `formal` and `e2e`.
- `deps` (must merge first): none in this spec. S1 merged (the base).
- `risk`: medium. The summary line and log names are what agents and Hawthorne read (`VERIFY_PASS_REGEX`). The config
  parse is the security change of D-1, and R7's names must never reach the environment. `shellcheck -x -S style` must
  pass on a sourced, multi-file driver.

### T4: Test evidence, untested accounting, tool hints and the stamp
- `goal`: `evidence.sh` (test evidence, `REQUIRE_TESTS`, `.agent/last-tests`, the untested counters, R14's warning when
  `VERIFY_STACKS` is empty, `.agent/verify/untested.txt` with the tree's fingerprint), `tools.sh` (`probe_tool`,
  `reinstall_hint` asking `kit_tool_hint` first, `need`), and `modes.sh`'s evidence step, accounting and `write_stamp`
- `requirements`: R5 (the hints), R9, R10 (for `fast` and `full`), R14 (no stacks), R16, R17 (the write side)
- `size`: L (about 240 lines: `evidence.sh` about 60, `tools.sh` about 40, `modes.sh` about 15, a test of about 120).
  Not split: the stamp is written after the accounting, and the accounting after the evidence
- `milestones`: none
- `verify`: `bash tests/test-verify-stamp.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-stamp.sh` (new). Cases:
    - on a PASS of `fast` and of `full`, the stamp at `<root>/.agent/verify-stamp` (the web mock's `VERIFY_STAMP`)
      equals `kit_scope_fingerprint <root>`, with no `.tmp.` file left. A static check finds that `modes.sh` writes it
      only through `kit_stamp_write`;
    - with `VERIFY_STAMP` emptied in a `$WORK` copy: no stamp, and the note that the Stop gate is off (D-11: A).
      Outside a kit-enabled root: no stamp, and still PASS. With the stamp's directory made unwritable: FAIL at "write
      the verify stamp", naming the path;
    - [PROPERTY] R10: 50 seeded `AGENT_VERIFY_SKIP` values with something besides spaces write no stamp and warn that
      the gate still wants a run without it. Values of spaces only do write it. After a FAIL (`EXTRA_FAST_CMD=false`),
      an existing stamp is byte for byte the same, with the same mtime;
    - R14 with no stacks and a changed source file: the warning, `untested: … files` counted, never `PASS (nothing to
      check)` alone. With nothing changed there's no warning;
    - R16, by sourcing `evidence.sh`: a test log with no result fails at "test evidence in test output". With
      `REQUIRE_TESTS=0` it warns. `TEST_EVIDENCE_REGEX` replaces the default. Each default form is pinned (vitest, jest,
      pytest, playwright, node's runner). `EXTRA_FAST_CMD`'s log counts when it shows results and needn't.
      `.agent/last-tests` holds `yes|partial|no <date> <mode>`;
    - R17's write side: `.agent/verify/untested.txt` holds the fingerprint and each item;
    - R5: `reinstall_hint mocktool` prints the mock's line, and `reinstall_hint gitleaks` (exit 3) the core's. No
      `hooks/*.sh` calls `kit_tool_hint`.
  - code (implementer): `lib/verify/evidence.sh`, `lib/verify/tools.sh` (new); `lib/verify/modes.sh` (the evidence
    step, the accounting, `write_stamp`).
- `deps` (must merge first): T1 (`kit_tool_hint` in `KA_FUNCTIONS`, the mock's function), T3.
- `risk`: high. The stamp is what lets every agent stop. A stamp written after a skipped or failed check lets
  unverified work through the gate. One never written blocks every session. `untested.txt`'s format is T16's input:
  keep it line-based and documented in `evidence.sh`'s header.

### T5: The module protocol
- `goal`: `stacks.sh` resolves each `VERIFY_STACKS` entry (`av_module_path`) and calls `<module> <verb>` with the
  repo as cwd, stdin from `/dev/null` and the `AV_*` environment. It enforces each verb's allowed exits, reads and
  checks the whole plan before running any of it, and runs `need`, `step`, `untested`, `note` and `warn` lines.
  `modes.sh` runs the per-module loop (`detect`, then targets from the module's `affected` or else `.`, then `plan
  <mode>`, check, run)
- `requirements`: R12, R16 (module test steps are evidence), R18, R19, R20 (the driver side), R8a (on module steps)
- `size`: L (about 280 lines: `stacks.sh` about 110, the demo module about 40, a test of about 130). Not split: the
  plan check and the runner share the line grammar
- `milestones`: none
- `verify`: `bash tests/test-verify-stacks.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-stacks.sh` (new). Cases:
    - a kit module by path (`@KIT@` expanded) and a bare name (a module added to a scratch core copy's `lib/stacks/`)
      both run. Each verb's exit 3 is accepted where the table allows it;
    - [PROPERTY] R20: 50 seeded faults (an exit the verb doesn't allow, an unknown line kind, a `step` line short of
      its five fields, an unknown kind) fail at a step naming the module and verb, with its stderr, before any `step`
      runs, and with no stamp written. A missing or non-executable module fails the same way;
    - an `untested` line gives R12's warning and counts in `untested: <k> packages`;
    - a module's `test`, `property` and `e2e` steps count as evidence, and a silent one fails at "test evidence in
      test output";
    - SKIP by kind applies to module steps;
    - the workspace mock as committed: health PASS for its new line.
  - code (implementer):
    - `lib/verify/stacks.sh` (new) and `lib/verify/modes.sh` (the loop);
    - `tests/mocks/workspace/kit/stack-demo.sh` (new, executable): a synthetic module, pure bash, that answers every
      verb from files under `$AV_ROOT/.demo/` (`detect`, `packages`, `affected`, `plan-<mode>`, `exit-<verb>`), so
      each case sets it up;
    - `tests/mocks/workspace/kit/adapter.conf`, appended: `VERIFY_STACKS=@KIT@/kit/stack-demo.sh`.
- `deps` (must merge first): T2 (`resolve.sh`), T4.
- `risk`: medium-high. This is the contract a kit's own module (the work kit's, D-21) is written against. A plan line
  the check lets through, or a bad exit treated as "doesn't apply", is untested code passing quietly. In S2a a
  workspace runs the modules once, at its root. The per-repo loop is T20's.

### T6: The graph slot and coverage
- `goal`: `graph.sh`: targets come from a `VERIFY_GRAPHS` entry for the module, else the module's `affected`, else the
  `packages` that own a changed file (longest prefix), else `.`. With `--all`, every package is a target. Coverage
  marks changed source outside every applied module's targets as untested (R13), unless `EXTRA_FAST_CMD` is set, and
  covers listed modules where none applies (R14). `modes.sh` calls it
- `requirements`: R13, R14 (modules listed, none applies), R15, R23
- `size`: M (about 190 lines: `graph.sh` about 70, `modes.sh` about 5, a test of about 110)
- `milestones`: none
- `verify`: `bash tests/test-verify-graph.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-graph.sh` (new), with the demo module. Cases:
    - `VERIFY_GRAPHS` replaces a module's graph. The default prefix graph picks the deepest owning package. `--all`
      gives every package, and `.` when `packages` exits 3;
    - R13's warning lists the first 10 files and the total. `EXTRA_FAST_CMD` set means no R13 warning;
    - R14 when the listed module's `detect` exits 1;
    - [PROPERTY] R15: 50 seeded sets of packages (with and without tests) and changed files. `untested:` appears if and
      only if R12, R13 or R14 found something, and its counts equal what they found;
    - with `git` made to fail on `status` (a PATH stub), the run fails at "changed files";
    - the workspace mock as committed: health PASS with its new line.
  - code (implementer): `lib/verify/graph.sh` (new), `lib/verify/modes.sh` (the coverage call), and
    `tests/mocks/workspace/kit/adapter.conf`, appended:
    `VERIFY_GRAPHS=@KIT@/kit/stack-demo.sh|@KIT@/kit/stack-demo.sh`.
- `deps` (must merge first): T5.
- `risk`: medium. The counts are what R15 promises the user: an undercount is untested work passing silently.
  `kit_changed_source` is S1's. Don't reimplement it.

### T7: The js module for fast and full
- `goal`: `lib/stacks/js.sh`'s `detect`, `packages`, `affected` (through `ws-graph.mjs`, moved as-is), `plan fast|full`:
  `need <pm>`, the install decision (the deps stamp in `$AV_STATE`, linking `node_modules` from the main checkout when
  the lockfiles match, the tree matching the lock, else an `install` step), and per target typecheck, lint and unit
  tests, with `untested` for no test script or npm's placeholder. In `full`, build, `test:property` and
  `test:mutation`. `JS_FAST_CMD` and `JS_FULL_CMD` replace the per-package steps. The web mock gets
  `VERIFY_STACKS=js`
- `requirements`: R18, R21 (fast and full), R23 (js fills the graph)
- `size`: L (about 370 lines: `js.sh` about 120, `ws-graph.mjs` 130 moved unchanged, a test of about 120). Not split:
  the install decision and the plan are one verb
- `milestones`: none
- `verify`: `bash tests/test-verify-js.sh && agent-verify fast`. Health still exits 0 on the web mock
- `owns`:
  - tests (test-writer): `tests/test-verify-js.sh` (new). Stub `npm` and `pnpm` in `$WORK/bin` log their arguments, and
    stub `tsc` and `eslint` sit in the scratch repo's `node_modules/.bin`. Cases:
    - the package manager from `packageManager`, else the lockfile;
    - the install decision: up to date, linked from main in a linked worktree, the tree matching the lock, an install
      step;
    - script choice (`typecheck|type-check|check-types|tsc`, else `tsc --noEmit` with a tsconfig; `lint`;
      `test:unit|test`). npm's placeholder counts as `untested`;
    - full's build, property and mutation steps. `JS_FAST_CMD` and `JS_FULL_CMD`;
    - ws-graph's dependents and root-config triggers through `affected`;
    - `sha256sum lib/stacks/js/ws-graph.mjs` is
      `f2507fa2767d0f160d7960ecbb01fda90125106f9ccf42cd8e0fc3bb554d1d3d` (the web kit's `lib/tools/ws-graph.mjs`);
    - R18: `bin/agent-verify` and `lib/verify/*.sh` hold no `ws-graph`, `package.json` or `pyproject`.
  - code (implementer): `lib/stacks/js.sh` (new, executable), `lib/stacks/js/ws-graph.mjs` (copied byte for byte from
    the web kit, executable), and `tests/mocks/web/kit/adapter.conf`, appended: `VERIFY_STACKS=js`.
- `deps` (must merge first): T6.
- `risk`: medium. It must keep `js.sh`'s choices exactly (R21), because the web kit's repos will run this after the
  sync. The deps stamp moves to `$AV_STATE/deps-stamp`, so the first run after the sync installs once (design.md).

### T8: The js module's other verbs
- `goal`: `js.sh`'s `plan e2e` (the install, then `test:e2e` in the root, else in each target that has it), `deps-diff`
  (ws-graph's), `rules` (`js/rules.yml`, moved as-is), `paths`, `tools` and `format` (biome when the package has it,
  else prettier only where configured, then eslint `--fix`, with `--no-warn-ignored` only for flat config; exit 3 for
  any extension it didn't handle before). The web mock gets `FORMATTERS=js`
- `requirements`: R21 (the rest), R25 (js), R26 (js's pack)
- `size`: M (about 180 lines: `js.sh` about 60, `rules.yml` 30 moved, a test of about 90)
- `milestones`: none
- `verify`: `bash tests/test-verify-js-verbs.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-js-verbs.sh` (new). Each verb against stubs. `format` exits 0, 1 and 3 with
    biome, with prettier only when configured, and eslint flat against legacy. `sha256sum lib/stacks/js/rules.yml` is
    `0e5052fc8817f2f9fe862e0b971d83765227c63344789b68939a26c3c51ca658` (the web kit's
    `lib/semgrep/lang/typescript.yml`). Health PASS on the web mock with `FORMATTERS=js`.
  - code (implementer): `lib/stacks/js.sh` (the added verbs), `lib/stacks/js/rules.yml` (copied byte for byte), and
    `tests/mocks/web/kit/adapter.conf`, appended: `FORMATTERS=js`.
- `deps` (must merge first): T7, T24 (both edit `js.sh`).
- `risk`: low-medium. `format` runs from the PostToolUse hook (T12) on every edit once a kit sets it: keep it to the
  forks `format-and-lint.sh` makes today.

### T9: The py module for fast and full
- `goal`: `lib/stacks/py.sh`'s `detect` and `packages` (every `pyproject.toml` directory to depth 4), `affected`
  (`py_targets`, with the root project's trigger files) and `plan`: `need uv` once, then per project `ruff check`,
  pyright or mypy when configured, and `pytest -q -m "not e2e"` when there are tests (else `untested`), through `uv run`
  where the project uses it. Unmanaged Python code with changes is `untested`. The web mock gets `VERIFY_STACKS=py`
- `requirements`: R22 (fast and full), R13 (unmanaged code)
- `size`: M (about 140 lines: `py.sh` about 60, a test of about 80)
- `milestones`: none
- `verify`: `bash tests/test-verify-py.sh && agent-verify fast`. Health still exits 0 on the web mock
- `owns`:
  - tests (test-writer): `tests/test-verify-py.sh` (new), with stub `uv`, `ruff`, `pytest`, `pyright` and `mypy`.
    Cases: discovery to depth 4 and not 5; the root project's triggers (`.py`, `pyproject.toml`, `uv.lock`,
    `requirements*.txt`); ruff, and pyright or mypy only when configured; pytest only with tests, else `untested`;
    unmanaged code as `untested`; `uv run` against a bare tool.
  - code (implementer): `lib/stacks/py.sh` (new, executable), and `tests/mocks/web/kit/adapter.conf`, appended:
    `VERIFY_STACKS=py`.
- `deps` (must merge first): T6; T8, for the order of the web mock's appended lines.
- `risk`: low-medium. Like T7, it must keep `py.sh`'s choices (R22).

### T10: The py module's other verbs
- `goal`: `py.sh`'s `rules` (`py/rules.yml`, moved as-is), `scan new` (ruff's security rules, `RUFF_SECURITY_RULES`, on
  added lines only), `scan all <tsv>`, `paths`, `tools` (`uv ruff`) and `format` (`ruff format`, then `ruff check
  --fix`, for `*.py`). The web mock gets `FORMATTERS=py`
- `requirements`: R22 (the scan), R25 (py), R26 and R27 (py's pack and fallback, the module side)
- `size`: M (about 150 lines: `py.sh` about 30, `rules.yml` 58 moved, a test of about 60)
- `milestones`: none
- `verify`: `bash tests/test-verify-py-verbs.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-py-verbs.sh` (new). `scan new` reports added lines only and exits 0 with
    none, 1 with some. `scan all` appends `<tool>\t<rule>\t<file>\t<line>` rows. `format` exits 0, 1 and 3.
    `sha256sum lib/stacks/py/rules.yml` is `fd43b86b2b889e3e26be4fed36523f61611076d004ad437c0477982c63a280ea` (the web
    kit's `lib/semgrep/lang/python.yml`). Health PASS with `FORMATTERS=py`.
  - code (implementer): `lib/stacks/py.sh` (the added verbs), `lib/stacks/py/rules.yml` (copied byte for byte), and
    `tests/mocks/web/kit/adapter.conf`, appended: `FORMATTERS=py`.
- `deps` (must merge first): T9.
- `risk`: low. Findings print `path:line: <rule> <message>`, and never the matched text.

### T11: The stamp against S1's Stop gate (S2a's exit criterion)
- `goal`: prove that the stamp the core's `agent-verify fast` writes is the one S1's Stop gate reads, on both mock
  kits and in a linked worktree, and that only source edits make it stale
- `requirements`: R9, R11; campaign.md S2a's second exit criterion
- `size`: M (a test of about 110 lines; no code expected)
- `milestones`: none
- `verify`: `bash tests/test-verify-gate.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-gate.sh` (new). On the web mock, and on a `$WORK` copy of the workspace mock
    with `VERIFY_STAMP=.agent/ws-stamp` appended (the committed mock sets none, and D-1 keeps it so). The scratch repo
    sits on a branch with a committed source change against `BASE_BRANCH`, so the gate can't pass on "nothing
    changed". `"$CORE/bin/agent-verify" fast` passes, and then `hooks/kit-require-verify.sh` with a Stop payload exits
    0. Then:
    - [PROPERTY] R11: 50 seeded edits. A change, addition or deletion of a file `FINGERPRINT_EXCLUDE` doesn't exclude
      makes the gate exit 2. Edits only under `docs/`, `*.md` and `.agent/` leave it at 0. A new `fast` clears it;
    - in a linked worktree, `fast` writes the worktree's own stamp, the gate passes there, and the main checkout's
      stamp is untouched.
  - code (implementer): none expected. A defect the test exposes is fixed in T4's or T6's file (see "How the plan is
    built").
- `deps` (must merge first): T4, T6. S1's gate on the base.
- `risk`: medium. It is the one test of the gate and the driver together. If it fails, S2a's exit criterion fails, so
  under D-3 A it runs right after T7.

### T12: The formatter hook and its registry entry
- `goal`: `hooks/kit-format-and-lint.sh` as design.md draws it: the file path from the payload, the root from
  `kit_scope`, nothing outside a kit-enabled root or inside `VENDORED_PATHS`, then each `FORMATTERS` entry's `format`
  in order (3: next; 0: exit 0; 1: "Lint errors remain in <rel> after auto-fix" and 30 lines, exit 2; anything else:
  "formatter <entry> failed (exit <n>)", exit 2). Its `hooks/kit-hooks.json` entry. `health_hooks`' WARN worded per
  hook
- `requirements`: R24, R38
- `size`: M (about 170 lines: the hook about 55, one JSON line, `bin/kit-info` about 5, a test of about 110)
- `milestones`: none
- `verify`: `bash tests/test-verify-format.sh && agent-verify fast`. `test-kit-hooks-health.sh` must pass unchanged
  (every `hooks/kit-*.sh` has an entry; `:102` and `:162`)
- `owns`:
  - tests (test-writer): `tests/test-verify-format.sh` (new), on the web mock with a stub formatter module in `$WORK`.
    Blocked: problems left (exit 2, the message, at most 30 lines), a broken formatter (exit 2). Allowed: clean, not
    claimed (exit 3, then nothing), `FORMATTERS` empty, not kit-enabled, a vendored path, a missing file. R38: the hook
    reads its keys with `ka_val` only (no `ka_get` and no `$(` around a key). `kit-info health` on the workspace mock
    shows the format hook off with its own wording, and the gate's line unchanged.
  - code (implementer): `hooks/kit-format-and-lint.sh` (new, executable); `hooks/kit-hooks.json`, one entry:
    `{"id": "format-and-lint", "event": "PostToolUse", "matcher": "Edit|Write|MultiEdit", "script":
    "hooks/kit-format-and-lint.sh", "timeout": 120, "needs": ["FORMATTERS"]}`; `bin/kit-info`, `health_hooks`' one
    WARN line.
- `deps` (must merge first): T2 (`resolve.sh`, `bin/kit-info`).
- `risk`: high. Once core-install registers it, it runs after every edit in every kit-enabled repo (`hooks` risk path),
  and S1's registry and health tests are locked. A hook that exits 2 wrongly blocks every edit. Keep it to one fork
  per entry.

### T13: The formatter hook on the workspace mock and in worktrees
- `goal`: blocked and allowed cases on the workspace mock: a file in a workspace repo (config from the workspace root),
  a linked worktree of one of its repos, and a vendored path from the workspace's config. Together with T12, both
  mocks are covered (S2b's exit criterion)
- `requirements`: R24
- `size`: M (a test of about 80 lines; little or no code)
- `milestones`: none
- `verify`: `bash tests/test-verify-format-ws.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-format-ws.sh` (new).
  - code (implementer): only a fix the test exposes, in `hooks/kit-format-and-lint.sh`.
- `deps` (must merge first): T12.
- `risk`: medium (`hooks` risk path). Same root rule as S1's hooks (`kit_scope`), so no new resolution code.

### T14: The code scanner, gitleaks and `ENV_FALLBACK_FROM`
- `goal`: `scan.sh`'s semgrep engine. The rule packs come from each applied module's `rules`, then `SCAN_RULE_PACKS`,
  then the repo's `.semgrep/`; a missing pack fails at "rule packs exist". Findings are only those new since the
  merge-base, plus every one in new untracked files. When semgrep doesn't work, each module's `scan new` runs with a
  warning; with no fallback, the run fails at "code scanner works" with each probe and its hint. Then gitleaks 8.19
  or later over the branch's commits, with the core's excludes and `VENDORED_PATHS` allowlisted and values redacted.
  `mode_full` calls the scanners. `config.sh` gets `ENV_FALLBACK_FROM`
- `requirements`: R26, R27, R28, R31
- `size`: L (about 230 lines: `scan.sh` about 90, `config.sh` about 25, `modes.sh` 1, a test of about 110)
- `milestones`: none
- `verify`: `bash tests/test-verify-scan.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-scan.sh` (new, written with the file tools: it names `.env` files). A stub
    `semgrep` records its arguments, a stub `gitleaks` reports a version, and a synthetic module provides `rules` and
    `scan new`. Cases: the pack order; a missing pack; the baseline commit and untracked files; semgrep broken with the
    module's fallback, and with none; gitleaks too old, and in `SKIP`; R31 with a hidden `.env` (a symlink to
    `/dev/null`, so not a regular file) and a template, never overriding a set variable, and a non-template entry
    refused.
  - code (implementer): `lib/verify/scan.sh` (new), `lib/verify/config.sh` (`ENV_FALLBACK_FROM`), and
    `lib/verify/modes.sh` (`mode_full`'s call).
- `deps` (must merge first): T6.
- `risk`: high. A scanner that silently doesn't run is a hole (`semgrep` in `SKIP` must show `SKIPPED BY CONFIG`).
  R31 must never read a real `.env`, and the session's own guard enforces that for commands.

### T15: Value scans and audit
- `goal`: `scan.sh`'s added-line value checks in R29's order: (a) a real `.env` git would commit, (b) a secret-looking
  name behind a `CLIENT_EXPOSED_PREFIXES` prefix (a bad entry warns), (c) each `VALUE_RULES` entry after `VALUE_ALLOW`
  and `FAKE_IDS` are removed, (d) `IDENTIFIER_PATTERNS`, always as `path:line: <kind> (value redacted)`. Then
  `audit.sh`'s `mode_audit`: semgrep or the modules' `scan all`, `gitleaks dir`, tracked `.env` files and exposed
  names, into `.agent/audit/findings.tsv` and `report.md`, `--accept` as the baseline, and the `AUDIT:` line
- `requirements`: R29, R30, R33, R10 (audit doesn't touch the stamp)
- `size`: L (about 230 lines: `scan.sh` about 50, `audit.sh` about 60, a test of about 120)
- `milestones`: none
- `verify`: `bash tests/test-verify-audit.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-audit.sh` (new, written with the file tools). Values (a) to (d) on the web
    mock's synthetic `acct-[0-9]{6}` rule, with `VALUE_ALLOW` and `FAKE_IDS`. [PROPERTY] R30: 50 seeded secret-looking
    values never appear in any output, log or report. Audit: NEW against accepted, `--accept`, vendored counted apart,
    the tree unchanged afterwards (read-only), and the stamp untouched.
  - code (implementer): `lib/verify/scan.sh` (the value checks), `lib/verify/audit.sh` (new).
- `deps` (must merge first): T14.
- `risk`: high. A matched value printed anywhere is a leak (R30). The web kit's provider-specific patterns stay out of
  the core (test-clean), and move to its adapter later as `VALUE_RULES`.

### T16: The change report
- `goal`: `diff.sh`'s `mode_diff`: the level line, "Needs attention (put these first in the hand-off)" (the web kit's
  risk rules and `RISK_NOT`, then `RISK_PATHS` labels, vendored code, each module's `deps-diff`, deleted protected
  tests, untested items from `untested.txt` when its fingerprint matches and "unknown until `fast` runs" when it
  doesn't, then each `AV_ATTENTION_HOOKS` function's lines), affected packages from the graph slot, `DIFF_CMD`'s
  output, changed files, at `RISK_REPORT_FILE`, and the `CHANGE REPORT:` line. `finish` reads `AV_ATTENTION_HOOKS`
  in `full` too (the S3 seam)
- `requirements`: R17 (the read side), R32, R10 (diff doesn't touch the stamp), R2 (`VERIFY diff: report written`)
- `size`: L (about 230 lines: `diff.sh` about 110, `run.sh` about 5, a test of about 110)
- `milestones`: none
- `verify`: `bash tests/test-verify-diff.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-diff.sh` (new). Levels NONE, LOW and RISK; the default rules pinned from the
    web kit (`lib/vlib/modes.sh:93-105`) and `RISK_PATHS` labels; vendored; `deps-diff` from the demo module; a deleted
    protected test; untested with a matching and a stale fingerprint; a line from a function added to
    `AV_ATTENTION_HOOKS` in both `diff` and `full`; `DIFF_CMD`; the stamp untouched.
  - code (implementer): `lib/verify/diff.sh` (new), `lib/verify/run.sh` (`finish` in `full`).
- `deps` (must merge first): T6.
- `risk`: medium-high. Its "Needs attention" is the first thing in every hand-off. The `AV_ATTENTION_HOOKS` seam is
  capability-slots' contract (D-20, "e2e: no framework chosen"), so its name and call order are API.

### T17: paths
- `goal`: `paths.sh`'s `mode_paths`: the root (and a worktree's main checkout), enabled, config files, base and compare
  ref, logs, specs, last test evidence, each module's `paths` section, deploy config files, vendored paths,
  the deny-list count (`kit_policy_files`), the code scanner, the stamp path (or that the gate is off), a "slots:"
  block (`VERIFY_STACKS`, `FORMATTERS`, rule packs, client-exposed prefixes), and a probe of
  `git jq semgrep gitleaks docker tlc`, `REQUIRED_TOOLS` and each module's `tools`
- `requirements`: R34, R10 (paths doesn't touch the stamp)
- `size`: M (about 130 lines: `paths.sh` about 60, a test of about 70)
- `milestones`: none
- `verify`: `bash tests/test-verify-paths.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-paths.sh` (new), on both mocks: each section, the stamp path or the gate-off
    line, the slots block, the tool table with stubbed tools, and the stamp untouched.
  - code (implementer): `lib/verify/paths.sh` (new).
- `deps` (must merge first): T14 (`code_scanner` in `scan.sh`).
- `risk`: low. Read-only, but every onboarding reads it.

### T18: formal and e2e
- `goal`: `formal.sh` (`modes.sh:61-89` of the web kit, unchanged: `tlc` required, every `formal/<model>/<M>.cfg`
  passes, its `<M>.mutant.cfg` fails with a violation, a missing mutant or spec fails) and `e2e.sh`, alone in its file
  as the S3 seam (dev services from `E2E_COMPOSE` or the default compose files, then `E2E_CMD`, else each module's
  `plan e2e`; "no e2e tests ran" when none ran; then test evidence)
- `requirements`: R35, R36, R10 (neither touches the stamp)
- `size`: M (about 170 lines: `formal.sh` about 35, `e2e.sh` about 35, a test of about 100)
- `milestones`: none
- `verify`: `bash tests/test-verify-modes.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-modes.sh` (new), with stub `tlc` and `docker`. formal: pass, mutant fails,
    missing mutant, vacuous mutant. e2e: `E2E_CMD`, a module's `plan e2e` steps, none ("no e2e tests ran"), compose.
    R36, statically: nothing outside `e2e.sh` calls a function defined in it other than `mode_e2e`. Both modes leave
    the stamp untouched.
  - code (implementer): `lib/verify/formal.sh`, `lib/verify/e2e.sh` (new).
- `deps` (must merge first): T6.
- `risk`: low-medium. `e2e.sh` is the file capability-slots replaces in S3: keep everything else off its internals.

### T19: The docs
- `goal`: README.md's layout (`bin/agent-verify`, `lib/verify/`, `lib/stacks/`, the format hook) and AGENTS.md's short
  agent-verify section (the driver owns the runner, SKIP, evidence and the stamp; the module protocol lives in
  ADAPTER.md; tests call the core's copy by path)
- `requirements`: requirements.md's "What changes" rows for AGENTS.md and README.md; R40 (the docs side)
- `size`: M (about 60 lines: docs about 40, a test of about 20)
- `milestones`: none
- `verify`: `bash tests/test-verify-docs.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-docs.sh` (new): AGENTS.md's `--help` range for `agent-verify` prints
    exactly what `agent-verify --help` prints, and README.md names each new path.
  - code (implementer): `README.md`, `AGENTS.md` (the section).
- `deps` (must merge first): T13, T15, T16, T17, T18.
- `risk`: low.

### T20: Workspaces for fast and full
- `goal`: `workspace.sh`: when `kc_multi` holds and the cwd isn't a linked worktree, run the modules and `full`'s
  scanners once per repo (each repo with changed source, or every repo with `--all`), with `AV_ROOT` set to the repo,
  that repo's base and labels prefixed with `kc_repo_name`. Logs, `.agent/last-tests` and the stamp (`kit_fingerprint
  <root>`) sit at the workspace root, under one summary line. `bin/agent-verify` calls it
- `requirements`: R37 (fast and full); core-workflow D-8: A
- `size`: M (about 180 lines: `workspace.sh` about 60, the driver about 5, `modes.sh` about 5, a test of about 110)
- `milestones`: none
- `verify`: `bash tests/test-verify-workspace.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-workspace.sh` (new), on the workspace mock with the demo module. Cases: the
    loop over changed repos only, and every repo with `--all`; the labels; one summary; the root stamp equals
    `kit_fingerprint <root>` and `kit-status --check` reads it as on this tree; a linked worktree of one repo is
    verified alone, with its own stamp.
  - code (implementer): `lib/verify/workspace.sh` (new), `bin/agent-verify` (the call), `lib/verify/modes.sh` (the loop
    seam).
- `deps` (must merge first): T14.
- `risk`: medium-high. The stamp here is what the gate reads for a whole workspace (R13 in core-hooks), and
  `kit-status --check` reads the same fingerprint.

### T21: Workspaces for the other modes
- `goal`: `diff`, `audit` and `paths` write one report with a section per repo. `formal` uses the workspace root's
  `formal/`. `e2e` runs in the repo that holds the cwd, and fails at the root with "run e2e from inside one repo" (in
  `workspace.sh`, so `e2e.sh` stays the S3 seam)
- `requirements`: R37 (the other modes)
- `size`: M (about 130 lines of edits across four files, a test of about 90)
- `milestones`: none
- `verify`: `bash tests/test-verify-workspace-modes.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-workspace-modes.sh` (new).
  - code (implementer): `lib/verify/workspace.sh`, `lib/verify/diff.sh`, `lib/verify/paths.sh` and `lib/verify/audit.sh`
    (the per-repo sections only).
- `deps` (must merge first): T15, T16, T17, T18, T20.
- `risk`: medium. It touches four files from earlier tasks, so it runs after all of them.

### T22: The S2 exit check, end to end
- `goal`: in a scratch repo built from `tests/mocks/web` (as committed, with js and py on), run `fast`, `full`, `diff`
  and `paths` with the core's `agent-verify` and stubs, and assert each summary line, the stamp read by S1's gate, js
  and py on only through `VERIFY_STACKS`, a package with no tests in the summary and the report, the py fallback
  through `full` with semgrep broken, R18's grep, the D-18 grep and `tests/test-clean.sh`
- `requirements`: R2, R9, R12, R18, R27, R40; campaign.md S2's exit criteria
- `size`: M (a test of about 110 lines; no code expected)
- `milestones`: none
- `verify`: `bash tests/test-verify-exit.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-exit.sh` (new).
  - code (implementer): none expected. A defect the test exposes is fixed in the file that holds it.
- `deps` (must merge first): T8, T10, T11, T19, T21 (and through them every other task).
- `risk`: low (tests only), but it is the campaign's check that S2 is done.

### T23: A read-through for kit-specific words
- `goal`: read every file S2 added for a kit, host, person or employer, and for the provider's name or a
  twelve-digit number (they belong only in the web kit's adapter). Fixes go in the file, attributed to its task
- `requirements`: R5, R40
- `size`: S (a read; any fixes are a few lines)
- `milestones`: none
- `verify`: `bash tests/test-clean.sh && agent-verify fast`
- `owns`:
  - code (implementer): only the lines it fixes, in files earlier tasks created.
- `deps` (must merge first): T22.
- `risk`: low. `test-clean.sh` knows only the words it lists (AGENTS.md), so this is a human-style read, not a grep.

### T24: The S2a review's follow-ups: coverage after a run (D-4) and the `suite` kind (D-6)
- `goal`: two fixes the S2a review left open (`.agent/review/ship/core-workflow-s2a-core-verify.md`, findings and
  repros; the briefs in `decisions.md`).
  - D-4: A. A module's targets count as covered only when its `plan <mode>` exits 0 and the plan runs at least one
    step. Exit 3, or a plan with no `step` line, leaves its changed files untested (`untested:` count, no quiet
    `PASS (nothing to check)`). Today `av_note_applied` runs before the plan (`lib/verify/stacks.sh:114`); call it
    after `av_run_plan` instead, only when a step ran.
  - D-6: A. A new plan-line kind, `suite`: it has no SKIP name (so `SKIP=test` doesn't skip it; `step_skip_name`
    already returns nothing for a kind it doesn't list, so `run.sh` doesn't change), and its log is required test
    evidence like `test`. Add it to `AV_KINDS` (`stacks.sh:11`) and the evidence case (`stacks.sh:88`). js plans
    `JS_FAST_CMD` as `suite` (`lib/stacks/js.sh:146`, review finding 3), matching the web kit (R21).
  - Docs: ADAPTER.md's plan-line row (`kind` list, and that SKIP doesn't apply to `suite`), and design.md's plan-line
    row and its coverage sentence ("applied" becomes "applied and ran a step", R13's "checked").
- `requirements`: R13, R15 (D-4); R21, R14 evidence (D-6)
- `size`: S (about 100 lines: `stacks.sh` about 8, `js.sh` 1, docs about 6, a test of about 85)
- `milestones`: none
- `verify`: `bash tests/test-verify-followups.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-followups.sh` (new; existing test files are locked, D-1). D-4: a kit
    module whose `plan` exits 3 with a changed file under its target gives `untested: 1` and no "nothing to check"
    (the review's `r3-plan-exit3-covers.sh`); a plan with only `need` lines, the same; a plan with one step covers its
    files (control). D-6: `av_plan_check` accepts `suite`; `SKIP=test` still runs a `suite` step; a `suite` log with
    no test results fails "test evidence in test output"; js with `JS_FAST_CMD` and `SKIP=test` runs it (the review's
    `r6-js-fast-cmd-skipped-by-test.sh`). Every existing test passes unchanged.
  - code (implementer): `lib/verify/stacks.sh` (the three lines above), `lib/stacks/js.sh` (line 146 only),
    `ADAPTER.md` (the plan-line row), `docs/specs/core-verify/design.md` (the plan-line row and the coverage sentence).
- `deps` (must merge first): T7 (done in S2a). T8 waits for it, because both edit `js.sh`.
- `risk`: low-medium. D-4 can raise `untested:` counts for a kit module that legitimately has nothing to run; that is
  D-4's accepted trade-off. `suite` is a plan-line kind, so it's adapter contract: its name is API from here on.

### T25: The S2e wrap-up review's follow-ups (D-9, D-10, D-11, D-12)
Added at the 2026-11-17 check-in (core-workflow D-25: A); runs in S2f, from main. The findings and repros are in
`.agent/review/ship/core-workflow-s2e-core-verify.md` (f2, f6, f6b, f7, f10) and Codex's two P2s in
`.agent/review/ship/core-workflow-s2e-core-hooks/codex-review.out`. Those files sit in the main checkout's `.agent/`,
so copy the cases into the new test rather than calling them.
- `goal`:
  (a) D-9: A. `lib/stacks/py.sh` `detect` also exits 0 when `py_unmanaged` is non-empty (one line naming the unmanaged
  directories); `plan` then emits only the `untested` lines (no `need uv`), and `rules` and `scan` apply. The user
  amends the locked `tests/test-verify-py.sh:208` (and the header at line 16) on `ship/core-workflow-s2f-core-verify`,
  created from main before prep (on main it would fail preflight); the run continues on that branch. If that edit is
  missing, park with a brief rather than touching the file.
  (b) D-10: C. A VENDORED_PATHS entry matches when it equals, or is a prefix directory of, either the raw path or the
  path relative to the repo's own root. One helper in `lib/kit-common.sh` (next to `kit_vendored`), used by
  `kit_vendored`, `av_vendored`/`AV_VENDORED` in `lib/verify/scan.sh` and `py_vendored` in `lib/stacks/py.sh`, so the
  format hook, `kit-guard-tests.sh`, the scanners and py agree at a workspace root, in a worktree and per repo.
  (c) D-11: A. `risk_label` (`lib/verify/diff.sh:30-45`) tries RISK_PATHS before the defaults; the level and count don't
  change. Update the comment and design.md's sentence on the order.
  (d) D-12: A. requirements.md R2: the adapter's default regexes match the PASS and FAIL summary lines (not the diff or
  audit lines). Docs only.
  (e) Codex's P2s, each confirmed with a repro first, or dismissed with a reason in the review file: the root directory
  `.` in unmanaged change matching (`py.sh:31-32`), and VENDORED_PATHS not excluded from py's audit scan
  (`py.sh:158-159`; with (b)'s helper).
- `requirements`: R2, R22, R26, R32 (D-11 reading), and VENDORED_PATHS in R24, R28 and R29
- `size`: M (about 200 lines: py.sh about 25, kit-common.sh about 12, scan.sh about 4, diff.sh about 6, docs about 6,
  a test of about 150)
- `milestones`: none
- `verify`: `bash tests/test-verify-review-s2f.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-review-s2f.sh` (new, D-1), on both mocks: f6 (a Python-only change under a
    `requirements.txt` directory, with js covering `.`, reports `untested`), f6b (py's semgrep pack loads with no
    pyproject.toml), f2 (one VENDORED_PATHS value, repo-relative and workspace-relative, hides the path at the
    workspace root, in a worktree and per repo, in the format hook, the test guard and the scanners), f7 (a path in
    both a default rule and a labelled RISK_PATHS entry shows the RISK_PATHS label at the same level), and the two
    P2s if confirmed. Every other existing test passes unchanged; only `test-verify-py.sh:16,208` changes, by the user.
  - code (implementer): `lib/stacks/py.sh` (`detect`, `plan`, `py_unmanaged`'s matching, the audit scan's vendored
    filter), `lib/kit-common.sh` (the new helper and `kit_vendored`), `lib/verify/scan.sh` (the vendored match only),
    `lib/verify/diff.sh` (`risk_label` only), `docs/specs/core-verify/requirements.md` (R2), `design.md` (py's
    detect row, the risk-label order).
- `deps` (must merge first): T22 (done in S2e), and the user's edit of `tests/test-verify-py.sh:16,208` on the stage branch.
- `risk`: medium (`hooks`: `kit-common.sh` is read by every kit hook). D-9 can add `untested` warnings in repos with
  stray `requirements.txt` files, D-9's accepted trade-off. D-10 C lets a vendored path in one repo also hide the same
  path in another, D-10's accepted trade-off. Run shellcheck on every touched file before committing (S2e lesson).

### T26: The whole-repo VENDORED_PATHS warning (D-14), and the last re-review of S2f's fixes
Added at the 2026-11-18 check-in (core-workflow D-26: A); runs in S2g, from main once both S2f branches are merged. The
S2f re-review's file is `.agent/review/ship/core-workflow-s2f-core-verify.md`, and the verifier's brief D-a (filed as
D-14) was in `docs/proposals/core-verify-s2f-verifier.md`.
- `goal`:
  (a) D-14: A. When a VENDORED_PATHS entry covers a whole workspace repo, so semgrep and gitleaks skip it (today
  `lib/verify/scan.sh` and `audit.sh` return 0 with only a log line, and gitleaks gets a `.*` allowlist), `full` and
  `audit` add one warning to the summary: `semgrep and gitleaks skip <repo>: VENDORED_PATHS covers it whole`. The
  step's result doesn't change.
  (b) The wrap-up re-reviews S2f's unreviewed fix (2c252a3) and T26 with the Codex second opinion. It is the last S2
  round (D-26: A): a confirmed finding that is a bug is fixed in this task with a case in the new test; one that needs
  a decision is filed as a brief for after the campaign. The round's own fixes get no further re-review.
- `requirements`: R24, R28, R29 (VENDORED_PATHS), and WEB-RULES' "name skipped scanners"
- `size`: S (scan.sh and audit.sh about 15 lines, a test of about 80)
- `milestones`: none
- `verify`: `bash tests/test-verify-vendored-warn.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-verify-vendored-warn.sh` (new, D-1), on the workspace mock: `VENDORED_PATHS=src`
    covering a repo whole gives the warning and still `PASS` in `full` and `audit`; a value covering part of a repo
    gives none; an empty value still FAILs as today. Every existing test passes unchanged.
  - code (implementer): `lib/verify/scan.sh` and `lib/verify/audit.sh` (the whole-repo check and the warning only).
    Other files only for a confirmed re-review finding.
- `deps` (must merge first): T25 (merged with S2f).
- `risk`: low; medium if the re-review leads to a change in `lib/kit-common.sh` (`hooks`). Run shellcheck on every
  touched file before committing.

## Files more than one task edits

Within this spec, each of these is edited by one task at a time. The dependencies make the order below, and each later
task adds to what the earlier one left. Every other file has one owner.

| file | tasks, in order | what each adds |
|---|---|---|
| `lib/verify/modes.sh` | T3, T4, T5, T6, T14, T20 | the extra step; evidence, accounting, stamp; the module loop; coverage; `full`'s scanners; the workspace seam |
| `lib/verify/run.sh` | T3, T16 | the runner; `finish` reading `AV_ATTENTION_HOOKS` in `full` |
| `lib/verify/config.sh` | T3, T14 | the parse; `ENV_FALLBACK_FROM` |
| `lib/verify/scan.sh` | T14, T15 | semgrep and gitleaks; the value checks |
| `lib/verify/diff.sh`, `paths.sh`, `audit.sh` | T16, T17, T15, then T21 | the mode; its per-repo sections |
| `lib/verify/workspace.sh` | T20, T21 | fast and full; the other modes |
| `bin/agent-verify` | T3, T20 | the driver; the workspace call |
| `bin/kit-info` | T2, T12 | the new health checks; `health_hooks`' per-hook WARN (S1's file: only those lines) |
| `lib/stacks/js.sh` | T7, T24, T8 | fast and full; `JS_FAST_CMD` as `suite` (line 146); the other verbs |
| `lib/verify/stacks.sh` | T5, T24 | the module loop; `suite` and coverage after a run (D-4, D-6) |
| `ADAPTER.md` | T1, T24 | the new keys; the plan-line row gains `suite` |
| `lib/stacks/py.sh` | T9, T10 | fast and full; the other verbs |
| `AGENTS.md` | T3, T19 | the `--help` range; the section |
| `tests/mocks/web/kit/adapter.conf` | T1, T7, T8, T9, T10 | four scanner values; `VERIFY_STACKS=js`; `FORMATTERS=js`; `VERIFY_STACKS=py`; `FORMATTERS=py` (appended, D-1) |
| `tests/mocks/workspace/kit/adapter.conf` | T5, T6 | `VERIFY_STACKS`; `VERIFY_GRAPHS` (appended, D-1) |
| `hooks/kit-format-and-lint.sh` | T12, then T13 only for a defect | the hook |

`lib/adapter.sh`, the D-5 fixtures, `tests/mocks/web/kit/adapter.sh` and `rules.yml`, `kit-hooks.json`
and `README.md` have one owner each (T1, T1, T1, T12, T19). No task edits `lib/hawthorne/`, `lib/moab/`,
`lib/status/`, `hooks/hawthorne-*.sh`, S1's `lib/kit-*.sh` and `lib/common.sh`, or any existing `tests/test-*.sh`,
`tests/lib.sh`, `tests/run.sh` or `tests/stub-claude.sh` (R39, D-1). Each task's test file is its own new file.

## Estimate per stage

An estimate, not a measurement. It is fitted to S1's run (`.agent/hawthorne/run-20261114T234958Z.json`: M tasks 18-24
min, L 32-46, with fast at 3-9 min) and S1b's (23 min startup, 32 min wrap-up), with fast at about 10 min now and run
twice per task. Per task: about 18 min plus 0.07 min per changed line. Per night: 20 min startup and 45 min wrap-up
(full verify, change report, review with Codex, verifier) on a branch of about 2,000 lines. It's about one night of
history, so treat it as ±20%.

| stage | as campaign.md has it (D-3 C) | as D-3 A would have it |
|---|---|---|
| S2a | T1-T11 → about 6.8h | T1-T7, T11 → about 5.5h |
| S2b | T12-T19 → about 5.0h | T8, T12-T19 → about 5.5h; with T24 (D-21: A) about 5.9h |
| S2c | T20-T23 → about 2.7h | T9, T10, T20-T23 → about 3.6h |

Per task (minutes, estimated): T1 28, T2 25, T3 44, T4 34, T5 38, T6 31, T7 36, T8 31, T9 28, T10 24, T11 26; T12 30,
T13 24, T14 34, T15 34, T16 34, T17 27, T18 30, T19 22; T20 30, T21 27, T22 26, T23 15; T24 25 (added with D-21: A, 18 + 0.07 × about 100 lines); T25 32 (added with core-workflow D-25: A, 18 + 0.07 × about 200 lines), S2f with core-hooks T15 and two wrap-ups about 3h. T26 20 (added with core-workflow D-26: A, 18 + 0.07 × about 95 lines), S2g with core-hooks T15's rest and two capped wrap-ups about 3h.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | - | The seven adapter keys, kit_tool_hint, ADAPTER.md, D-5 fixtures, web mock scanner values |
| T2 | M | T1 | - | kit-info health checks for the new keys; shared module resolution (resolve.sh) |
| T3 | L | - | - | The driver: flags, root, parsed config, step runner, summary lines |
| T4 | L | T1,T3 | - | Test evidence, untested accounting, tool hints and the verify stamp |
| T5 | L | T2,T4 | - | The module protocol: resolve, call, plan check and run; the demo module |
| T6 | M | T5 | - | The graph slot and coverage: VERIFY_GRAPHS, prefix graph, --all, untested counts |
| T7 | L | T6 | - | The js module for fast and full, ws-graph.mjs moved, VERIFY_STACKS=js |
| T8 | M | T7,T24 | - | The js module's e2e, deps-diff, rules, paths, tools and format verbs, FORMATTERS=js |
| T9 | M | T6,T8 | - | The py module for fast and full, VERIFY_STACKS=py |
| T10 | M | T9 | - | The py module's rules, scan, paths, tools and format verbs, FORMATTERS=py |
| T11 | M | T4,T6 | - | The stamp against S1's Stop gate on both mocks and in a worktree (S2a exit) |
| T12 | M | T2 | - | The formatter hook, its registry entry, health wording per hook |
| T13 | M | T12 | - | The formatter hook on the workspace mock and in worktrees |
| T14 | L | T6 | - | The code scanner and rule packs, gitleaks, ENV_FALLBACK_FROM |
| T15 | L | T14 | - | Value scans (redacted) and audit |
| T16 | L | T6 | - | The change report (diff) and the attention seam |
| T17 | M | T14 | - | paths |
| T18 | M | T6 | - | formal, and e2e as the S3 seam |
| T19 | M | T13,T15,T16,T17,T18 | - | Docs: README.md layout, AGENTS.md section |
| T20 | M | T14 | - | Workspaces for fast and full: the per-repo loop, one stamp at the root |
| T21 | M | T15,T16,T17,T18,T20 | - | Workspaces for diff, audit, paths, formal and e2e |
| T22 | M | T8,T10,T11,T19,T21 | - | The S2 exit check, end to end on the web mock |
| T23 | S | T22 | - | A read-through for kit-specific words |
| T24 | S | T7 | - | S2a review follow-ups: coverage only after a plan runs a step (D-4), the `suite` kind for JS_FAST_CMD (D-6) |
| T25 | M | T22 | - | S2e review follow-ups: py detect for unmanaged Python (D-9), VENDORED_PATHS in both forms (D-10), RISK_PATHS labels first (D-11), R2 (D-12), Codex's py.sh P2s |
| T26 | S | T25 | - | Whole-repo VENDORED_PATHS warning (D-14), last re-review of S2f's fixes (D-26) |

```mermaid
graph LR
  S1["core-hooks S1, S1b, T11-T12 merged (the base)"] -.-> T1
  S1 -.-> T3
  S1 -.-> T11
  T1 --> T2
  T1 --> T4
  T3 --> T4
  T2 --> T5
  T4 --> T5
  T5 --> T6
  T6 --> T7
  T7 --> T8
  T6 --> T9
  T8 --> T9
  T9 --> T10
  T4 --> T11
  T6 --> T11
  T2 --> T12
  T12 --> T13
  T6 --> T14
  T14 --> T15
  T6 --> T16
  T14 --> T17
  T6 --> T18
  T13 --> T19
  T15 --> T19
  T16 --> T19
  T17 --> T19
  T18 --> T19
  T14 --> T20
  T15 --> T21
  T16 --> T21
  T17 --> T21
  T18 --> T21
  T20 --> T21
  T8 --> T22
  T10 --> T22
  T11 --> T22
  T19 --> T22
  T21 --> T22
  T22 --> T23
```
