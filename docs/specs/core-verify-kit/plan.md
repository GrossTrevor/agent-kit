# core-verify-kit: plan

Stage S3 of the campaign core-0-4-0 (piece c: C-2, C-3, C-4, C-5, C-18). It runs Friday night, from main after S2b
(core-config-trust T13) and S2c (core-stamp-trust T10, core-config-trust T14, campaign D-11 A) are merged, and release-0-4-0's tasks run after it in the same night.
Inputs: requirements.md (R1-R27, no milestones), design.md, tasks.md (T1-T12), campaign.md (S3's section and its
comments, Scope limits, Delegation), release-0-4-0's draft tasks.md and design.md, and `moab journal core-0-4-0`.
Decisions checked: core-verify-kit's D-1 (A: kit modes in `--help` only on a terminal) and D-2 (A: C-18 stays in S3),
decided at S2b's check-in, are this plan's briefs 1 and 2. Campaign D-1, D-3 to D-10 are decided, D-2 is superseded, and repo D-1
to D-3 are decided. This plan applies three of them:
- core-config-trust D-1 A: test-only ids are folded into the implementation id after them;
- campaign D-5 A: the parallel `tests/run.sh` brings `agent-verify fast` to about 4-5 min;
- campaign D-7 C: release-0-4-0 stops the config leak, and this plan's tests are written so that its T2 passes.

The code was read on main at `d4ead25`, which has S1 and S2 but not S2b or S2c. Where they change the same files, a
task says so (see "S2b's overlap", which covers S2c too).

## Open questions

There are two briefs, in `docs/proposals/`. They aren't filed yet, because this plan was written in a linked worktree.
Once plan.md is on main, the lead files each one with `kit-status decision add core-verify-kit --file <file> --by
planner`, the first one first. The user answers them with `/decide core-verify-kit` at S3's check-in.

- `docs/proposals/core-verify-kit-plan-1.md`: **R6 has `agent-verify --help` list the kit's modes. That fails two
  locked help tests in every kit that sets `VERIFY_KIT_MODES`. How should `--help` show them?** (blocks T4's `--help`
  part.)
  - `tests/test-verify-docs.sh:24-28` and `tests/test-release-files.sh:117-121` want `--help` to be exactly `sed -n
    3,20p`. In a kit's vendored `core/`, the adapter they load is that kit's own (`tests/lib.sh:10`,
    `lib/adapter.sh:7-8`).
  - This plan is written to A: list the kit's modes only when stdout is a terminal. **The default is safe.** No
    locked test changes, and the user still sees the list in their shell. It does change how R6 reads, so the user
    should confirm it.
  - Under B, T4 drops the listing and prints a health PASS line for each mode instead.
  - Under C, the user edits both tests at the check-in.
- `docs/proposals/core-verify-kit-plan-2.md`: **the estimate is about 7.3 h of 8 h, and S2's slowest figures put it
  at 8.5 h. Should C-18 (T12) stay in S3?** (blocks S3 prep's `--only`.) **The default (A, keep it) is safe.** An
  overrun cuts release-0-4-0's T4, which the morning can pick up. The campaign's rule (S3, "if the planner puts it
  over 8 h") doesn't trigger, because the point estimate is under 8 h. The check-in decides, not this plan.

**Settled by the spec, the code or the Delegation, noted here so nobody asks again:**
- *Folded ids (core-config-trust D-1 A, the precedent; not asked again).* tasks.md's test-only T1, T3, T5, T7, T9
  and T11 are the test-writer steps of T2, T4, T6, T8, T10 and T12, with the same test files. Each id gets a
  `test(Tn)` commit by the test-writer, then a `feat(Tn)` commit by the implementer. The Task index lists the six ids
  that run.
- *`VERIFY_KIT_MODES` goes in the workspace mock, not the web mock (design §6).* The locked
  `tests/test-verify-core.sh:151-154` copies the web mock and wants `-h` to print exactly the header. Under R6 as
  written, or under brief 1's C, it would fail from T4 on. The workspace mock carries two items:
  - `baseline|@KIT@/kit/mode-baseline.sh`;
  - `approve-config|@KIT@/kit/mode-approve-config.sh|user`.

  The scripts sit directly in `kit/` with a `.sh` name, because `tests/run.sh:35` shellchecks
  `tests/mocks/*/kit/*.sh` and nothing deeper. A `kit/modes/` directory would go unchecked. R24 asks only that "a
  mock" set each key. The web mock keeps the other three:
  - `TEST_EVIDENCE_EXTRA=Tests run: [1-9]`: no locked test's output has `Tests run`;
  - `VALUE_EXCLUDE=mock-generated/*`: no locked test writes under that path;
  - `AUDIT_VALUES=off`: the default, written out as `PREFLIGHT_VERIFY=run` was (R22, and the locked R33).
- *`plan-root` in the workspace mock needs no `MOCK_PLAN_ROOT`.* `stack-demo.sh` already answers any verb from
  `$AV_ROOT/.demo/<key>` and exits 3 when there's no file (`tests/mocks/workspace/kit/stack-demo.sh:7-24`). It also
  already exits 3 for `plan-root`. T2 adds one case arm, `plan-root) key="plan-root-${2:-}" ;;`, and one header line,
  so fast and full can differ the way `plan <mode>` does. No existing line changes. The locked
  `tests/test-verify-workspace.sh` keeps a root `.demo/` with no `plan-root-*` file (`:87-104`), so it still sees
  exit 3.
- *A kit mode's environment adds `MODE` (equal to `AV_MODE`) and `VERBOSE=0` to R2's list.* `run.sh` reads `$MODE`
  as it's sourced (`lib/verify/run.sh:11`), `step` reads `VERBOSE` (`:62`), and `finish` reads `MODE`. Without them,
  R2's "may source run.sh" fails under `set -u`. The addition is ADAPTER.md text plus two exports. `MODE` and `AV_*`
  are already reserved from repo config (`lib/verify/config.sh:14`).
- *Only the first argument dispatches a kit mode (R2).* `agent-verify -v baseline` is an unknown mode, exit 2, as in
  0.3.2. The core's own flag loop never sees a kit mode's arguments.
- *Fail-closed readings, each only a tightening (Delegation, "May decide"):*
  - `CLAUDECODE` counts as set even when it's empty;
  - a kit mode's path must be absolute after `@KIT@` expands, or it's refused and health FAILs. A relative path
    would resolve in the repo, which agents can write;
  - two items with the same name refuse that name, and health FAILs;
  - an item whose name can't be read never matches anything.
- *New driver state gets an `AV_` name (`AV_MAY_MISS`, `AV_NOT_INSTALLED`), and `run.sh` sets each to 0 when it's
  sourced.* `lib/verify/config.sh:8-18` reserves `AV_*` from repo config, but design §3's `NOT_INSTALLED` isn't
  covered. A variable that is only read could also come in from the agent's environment. Then an exported
  `AV_MAY_MISS=1` would let every 127 pass, which breaks R14. T8's test covers both.
- *`VALUE_EXCLUDE` isn't the vendored skip.* `av_value_hits` skips vendored and `.agent/` paths before every kind,
  `.env` included (`lib/verify/scan.sh:269-272`). If `VALUE_EXCLUDE` were added there, R20 would break. Instead,
  `av_value_kind` holds kinds (c) and (d) only, and checks the globs. `av_value_hits` keeps (a) and (b) before it.
  The globs are bash patterns (`*` crosses `/`), relative to each repo's root, in a workspace too.
- *The audit pass (R21):*
  - the rows' label is exactly what `av_value_kind` prints: the `VALUE_RULES` label, or `matches IDENTIFIER_PATTERNS`;
  - a vendored or excluded path gets no row at all, as in `full`. That differs from the other audit rows, which are
    written and marked vendored (`lib/verify/audit.sh:103-111`);
  - there's no `:!*.md` exclusion, as in `full`;
  - one row a line: two rules matching the same line give the first label;
  - only `on` turns the pass on, and anything else is off. The spec asks for no health line for `AUDIT_VALUES`, so
    none is added.
- *R22's 0.3.2 pin is the locked `tests/test-verify-audit.sh`, run unchanged.* A test can't run 0.3.2's code (AGENTS.md
  Traps: no git history). The new test checks that `off` and unset write byte-identical files.
- *R16 (strip ANSI) is on at the defaults.* It's the one change the four keys don't switch on. The spec states it
  outright, so it wins over the general "Must not change" line. It only lets a real, coloured summary count, because
  stripping escapes can't add a count. The release notes name it as a behaviour change. In `e2e`, a framework slot sets
  `TEST_EVIDENCE_REGEX` (`lib/verify/e2e.sh:71,96`), so extras don't apply there, as R15 says for a repo's value.
- *`may-be-missing` is the last tab field, and only on `lint` with four fields before it.* A non-lint step whose
  command ends in a tab and that exact word was accepted in 0.3.2 and is now rejected. No module prints that shape.
- *A kit mode's test pins a sentinel config key, never one of release-0-4-0's guard keys.* Those keys are
  `PROTECTED_TESTS`, `BASE_BRANCH`, `SPECS_DIR` and `LOCAL_DB_HOSTS` (release-0-4-0 design §1). That spec's T2 then
  stops them reaching commands and runs `tests/test-verify-kit-modes.sh` unchanged.
- *Production actions:* none. Nothing is deployed, migrated or published, and no hosted database is involved.

## Needs attention

1. **The design's line references, checked on main at `d4ead25`.** Most still hold: `bin/agent-verify:36`,
   `stacks.sh:13-30`, `run.sh:52-74`, `evidence.sh:24-43` and `audit.sh:71-84`. Four moved or are incomplete:
   - `mode_fast` and `mode_full` are `modes.sh:38-51`, not `:38-50`;
   - `TEST_EVIDENCE_DEFAULT` is `evidence.sh:18`, not `:17` (requirements.md C-5);
   - `av_value_hits` is `scan.sh:264-289`, and `av_values_init` is `:227-253`;
   - design §1 says to move only the adapter load up, but `AV_HOME` (`bin/agent-verify:45`) has to move with it.
     S1's `kit_scope` and `kc_trust_prime` are `:56-64`.

   S2b and S2c may move all of these again (see "S2b's overlap").
2. **`av_call` under `set -u` (`bin/agent-verify:22`) reads `AV_STATE_DIR` and `AV_MAIN_DIR` (`stacks.sh:53`).** At
   the workspace root, `main_root` fails. `av_ws_root_plan` sets both, to `<ws>/.agent/verify/<name>` and the
   workspace root, and empties `AV_CHANGED_FILE` and `AV_TARGETS_FILE`. If it didn't, the call would die unbound and
   read as exit 1.
3. **R3's allowed case needs a terminal.** `/usr/bin/script` is installed, but a pty inside a run's sandbox isn't
   proven. T4's test probes it with `script -qec 'test -t 0 && test -t 1' /dev/null`. Without a pty, that one case
   prints `# not run: no pty`, the refusal cases still run, and the hand-off names the gap. That is reporting what
   wasn't run, not skipping a test.
4. **For the review: these readings are this plan's, not the spec's.**
   - A valid extra such as `.*` makes every log count as evidence. The spec allows it, because extras come from the
     kit only. The review decides whether a pattern that matches the empty string is refused.
   - A kit mode can share a name with the kit's own `VERIFY_FAST_MODE` or `VERIFY_FULL_MODE`, say `quick`. The record
     hook then sees `agent-verify quick` as a bare verify. It records nothing, because `AV_KIT_MODE=1` keeps the
     in-checkout stamp unwritten. Should health FAIL on such a name?
   - Brief 1's A makes `--help` differ between a terminal and captured output.
5. **The tasks.md note "fast takes about 30 minutes" is out of date.** Since D-5 A it takes about 4-5 min. The verify
   that checks this repo is the web kit's vendored 0.3.2, with the user's `env -u PROTECTED_TESTS` workaround
   (D-7 C). The tests drive the core by path.

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is `EXTRA_FAST_CMD`, which runs
  `tests/run.sh`: every `tests/test-*.sh`, in parallel, then shellcheck 0.11 (`/usr/bin/shellcheck`). Each task's
  verify is its own test file(s), then `agent-verify fast`. Tasks never run `full`. The lead runs `agent-verify full`
  on the ship branch after T12, in the background, while the reviewer reads.
- **e2e:** no e2e task. `kit-info slots e2e` gives the kit's Playwright slot, which is for UI and HTTP journeys. This
  spec changes neither: its changes are to a command-line driver, its library and `kit-info`. Each test drives
  `$CORE/bin/agent-verify` and `$CORE/bin/kit-info` end to end on scratch repos and workspaces.
- **Tests first, inside each id (D-1 A).** The test-writer writes only the files under *tests*, and commits them as
  `test(Tn): …`. The implementer then writes only the files under *code*, and commits them as `feat(Tn): …`. A wrong
  test goes back to the test-writer. Once a test is committed, the test guard locks it, so a later fix goes in a new
  file.
- **Order: T2, T4, T6, T8, T10, T12.** This is tasks.md's order: C-2 first because it changes the driver's start, and
  C-18 last so the check-in can move it out (brief 2). The real dependencies fan out from T2:
  - T4 and T10 share `bin/kit-info`;
  - T6, T8 and T12 need only T2's keys, docs and mock arm.

  Hawthorne runs one foreground task at a time, so it follows the index order. No two tasks own the same file.
  `release-notes.md` is T2's, and T12 adds the last lines after the others have merged.
- **S2b's overlap (re-read these files after S2b and S2c merge; this plan's line numbers are from before them).**
  - core-stamp-trust T10 (in S2c, not S2b, campaign D-11 A) adds the trusted fingerprint line in `lib/verify/modes.sh` (`write_stamp`) or
    `bin/agent-verify`. It also changes `hooks/kit-record-verify.sh`, `lib/kit-rules.sh`, `lib/install/settings.sh`,
    `lib/hawthorne/policy.sh` and ADAPTER.md. Four of those files are this stage's:
    - T4 owns `bin/agent-verify`;
    - T6 owns `lib/verify/modes.sh`;
    - T8 owns `finish` in `lib/verify/run.sh`, and the fingerprint line must stay "just before the summary"
      (core-stamp-trust tasks.md T10) when a skip adds a warning;
    - T2 owns ADAPTER.md.
  - core-config-trust T13 changes `ka_call` and `ka_has` in `lib/adapter.sh`, and health's root for a linked
    worktree in `bin/kit-info` (`docs/proposals/core-config-trust-review-s2-r2.md`). Here, T2 owns `lib/adapter.sh`
    (the `KA_KEYS` rows only), and T4 and T10 own `bin/kit-info` (`health_verify_keys` only). core-config-trust T14
    (S2c, its D-9 A) changes the same two files again: `ka_call`'s probe (a `KA__LISTED` sentinel) and health's check
    on a nested kit.conf (`docs/proposals/core-config-trust-review-s2b-r2.md`).
  - S2b's and S2c's new test files are locked by the time S3 starts: `tests/test-config-trusted-review-s2b.sh`,
    `tests/test-config-trusted-review-s2b-r1.sh`, `tests/test-stamp-trust-review-s2b.sh` and
    `tests/test-config-trusted-review-s2c.sh`. They appear in the before-committing lists below.
  - Since campaign D-13 A, S2d also runs before S3: core-stamp-trust T11 (`lib/kit-rules.sh`'s record-hook rule) and
    core-config-trust T15 (`ka_call`'s `KA__OK` in `lib/adapter.sh`), each with ADAPTER.md lines. Re-read those after
    S2d merges. Its test files are locked too, and join the before-committing lists of any task that touches those
    files: `tests/test-stamp-trust-review-s2c.sh`, `tests/test-config-trusted-review-s2c-r1.sh`,
    `tests/test-stamp-trust-review-s2d.sh` and `tests/test-config-trusted-review-s2d.sh`.
- **Frozen here:**
  - every existing `tests/test-*.sh`, plus `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh`;
  - every existing mock line;
  - `hooks/`, `lib/kit-rules.sh`, `lib/install/`, `lib/hawthorne/`, `lib/moab/`, `lib/status/`, `lib/stacks/` and
    `tools/`;
  - every `lib/verify/*.sh` that no task owns.

  A task that needs anything else stops and reports it. **No task needs an edit to a locked test or an existing mock
  line,** given the choices in "Settled". Only brief 1's C would need one (two help tests), and so would release-0-4-0's
  R1 (`tests/lib.sh`, the user's edit at the check-in).
- **Rules for every task:**
  - A new test file must be mode 100755 (`git ls-files -s`) and `shellcheck -x -S style` clean (0.11) from the repo
    root before its first commit. It must hold no run of twelve digits.
  - Tests source `tests/lib.sh` and call the core by path. They cover both mocks wherever the code reads the
    adapter, through scratch copies under `$WORK`. They use `MOCK_CONFIG_TRUST` on the workspace mock for config
    approval. Aim for under a minute per file.
  - Tests set `CLAUDECODE` explicitly in each case that depends on it. `tests/lib.sh` unsets it, and an agent's
    shell has it set.
  - Pin only what you depend on. Never pin `KA_KEYS`' length, `kit-info`'s line counts or the whole health output.
  - The test-writer checks the cases against a throwaway reference in `$TMPDIR`, built with `cp -R` and the file
    tools, one plain command per call (journal: a run's gate refuses compound commands from subagents). The
    signatures that later code calls go in the test's header comment. The lead copies the reference patch to
    `.agent/tmp/` for the implementer.
  - Scratch repos' branch is never named `main` (journal: a run's guard refuses `git commit` there).
  - Capture first, then grep; never `cmd | grep -q` under `pipefail`. Never `while … done < <(cmd)` where an empty
    result would mean "allow" (AGENTS.md Traps).
  - Synthetic data only. No test, fixture or commit message names a deploy command, an env file's real name in a
    command line, git's hook-skipping flag or one of the user's Moab commands (CLAUDE.local.md). Write such fixtures
    with the file tools.
  - Commit named paths only (`git add <files>`), never `-A`.

## Tasks

### T2: The interface: four keys, docs, fixtures, mock values and release notes (tasks.md T1 + T2)
- verify: `bash tests/test-kit-info-verify-kit.sh && agent-verify fast`
- goal: register `VERIFY_KIT_MODES`, `TEST_EVIDENCE_EXTRA`, `VALUE_EXCLUDE` and `AUDIT_VALUES` at 0.3.2's
  behaviour, document them with the `plan-root` verb and the sixth plan-line field, and give each a mock value
- requirements: R23, R24, R25, R26, R27
- size: M (about 180 lines: a test of about 80; 4 `KA_KEYS` rows, about 35 ADAPTER.md lines, 4 MIGRATION.md rows, 8
  fixture lines, about 25 mock lines and about 20 release-note lines)
- milestones: none (requirements.md has none)
- owns:
  - tests (test-writer): `tests/test-kit-info-verify-kit.sh` (new). The cases:
    - with no adapter, `kit-info get` and `--json` give `VERIFY_KIT_MODES`, `TEST_EVIDENCE_EXTRA` and
      `VALUE_EXCLUDE` empty and `AUDIT_VALUES` `off`;
    - the workspace mock's `VERIFY_KIT_MODES` reads back as its two items with `@KIT@` expanded to an absolute
      path. Its source is `adapter`, and both scripts are 100755 in the index;
    - the web mock's three values read back, each with source `adapter`. Neither mock sets the other's keys;
    - MIGRATION.md's `## New adapter keys` has the four rows with `(0.4.0)` and the defaults `(none)`, `(none)`,
      `(none)` and `off`;
    - ADAPTER.md names `VERIFY_KIT_MODES` and `TEST_EVIDENCE_EXTRA` under "Verification", and `VALUE_EXCLUDE` and
      `AUDIT_VALUES` with the scanner keys. Its verb table has `plan-root`, and its plan-line table has
      `may-be-missing`;
    - `stack-demo.sh plan-root fast`, with `AV_ROOT` a scratch directory, exits 3 and prints nothing without
      `.demo/plan-root-fast`. With the file, it prints the file and exits 0;
    - AGENTS.md still names `agent-verify` `3,20` (R25);
    - `docs/specs/core-verify-kit/release-notes.md` exists, and CHANGELOG.md has no `## Unreleased` (R26). The
      release-notes case runs only when `$CORE/docs/specs` exists, and otherwise prints `# SKIP`. `docs/specs/` isn't
      shipped, so a vendored copy has none, and without the skip `tools/release-check.sh` fails (release-0-4-0
      brief 3: two S1/S2 tests did exactly this). The CHANGELOG case always runs.
  - code (implementer):
    - `lib/adapter.sh`: the four `KA_KEYS` rows with design §6's text. `VERIFY_KIT_MODES` and `TEST_EVIDENCE_EXTRA`
      go after `FORMATTERS`, and `VALUE_EXCLUDE` and `AUDIT_VALUES` after `VALUE_ALLOW`;
    - `ADAPTER.md`: the rows, the verb table, the plan-line table, and a "Kit verify modes" paragraph. The paragraph
      covers R1-R5, the environment ("Settled": `MODE` and `VERBOSE` too), what sourcing `run.sh` gives, and the
      `user` rule;
    - `MIGRATION.md`: four rows;
    - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`: four lines each, at the
      `KA_KEYS` positions. The locked full adapter in `tests/test-kit-info.sh` sets none of them;
    - `tests/mocks/workspace/kit/adapter.conf`: two `VERIFY_KIT_MODES` lines, appended;
    - `tests/mocks/workspace/kit/mode-baseline.sh` and `mode-approve-config.sh` (new, 100755). Each prints one
      `arg: <a>` line for each argument, then `env: <NAME>=<value>` for R2's variables, `MODE`, `VERBOSE` and
      `$MOCK_MODE_ENV` (a name the test sets). Then it touches `$MOCK_MODE_MARK` if that's set, and exits
      `${MOCK_MODE_EXIT:-0}`;
    - `tests/mocks/workspace/kit/stack-demo.sh`: one case arm and one header line, added. `git diff` shows only `+`
      lines;
    - `tests/mocks/web/kit/adapter.conf`: `TEST_EVIDENCE_EXTRA`, `VALUE_EXCLUDE` and `AUDIT_VALUES`, appended;
    - `docs/specs/core-verify-kit/release-notes.md` (new): a CHANGELOG line for each of C-2, C-3, C-4, C-5 and C-18,
      naming R16 as on by default.
- deps: none (S1, S2 and S2b merged)
- before committing, the locked suites that read these files. Each must pass unchanged, or the value moves to a
  scratch copy (R24):
  - `tests/test-kit-info.sh`, `test-migration.sh`, `test-verify-keys.sh`, `test-kit-hooks-keys.sh`,
    `test-pipeline-keys.sh` and `test-install-keys.sh`;
  - `test-install-mocks.sh` (both mocks health-clean), `test-install-settings.sh` and `test-install-review-s4c.sh`;
  - `test-verify-docs.sh`, `test-steps-docs.sh`, `test-slots-kit-info.sh`, `test-tools.sh` and `test-release-files.sh`;
  - `test-verify-stacks.sh` (the demo protocol), `test-verify-workspace.sh` and `test-verify-workspace-modes.sh`;
  - `test-verify-core.sh`, `test-verify-scan.sh` and `test-verify-audit.sh` (web-mock copies);
  - `test-kit-info-config-trust.sh`, `test-kit-info-stamp-trust.sh` and `test-clean.sh`.
- risk: medium. It's the shared interface, and the mocks feed about 100 locked tests. A mock value that changes one of
  them is caught here, not at T4 or later.

### T4: Kit verify modes: dispatch, the user-only refusal, no stamps, health and --help (tasks.md T3 + T4)
- verify: `bash tests/test-verify-kit-modes.sh && agent-verify fast`
- goal: `agent-verify <kit mode> …` runs the kit's script with its arguments unchanged, after config approval (or
  before it, for `user,before-config`). A `user` mode refuses agents and non-terminals, no kit mode writes a stamp, and
  health FAILs on every bad item
- requirements: R1, R2, R3, R4, R5, R6, R7, R25, R27. Brief 1 (written to A)
- size: L (about 250 lines: a test of about 160, about 45 in the driver, 4 in `lib/kit-common.sh`, about 35 in
  `bin/kit-info`). It's kept whole because the dispatch, the refusal and health read one key and share one table of
  items. The code alone is M.
- milestones: none
- owns:
  - tests (test-writer): `tests/test-verify-kit-modes.sh` (new). On scratch copies of the workspace mock, plus one
    web-mock copy with the key appended for repo mode. The cases:
    - R2: `agent-verify baseline -v --all -- 'a b' ''` passes exactly those five arguments. The cwd is the root.
      `ROOT`, `LOGDIR` (which exists), `CORE_HOME`, `KIT_DIR`, `AV_MODE=baseline`, `AV_KIT_MODE=1`, `MODE` and
      `VERBOSE` are set. A sentinel repo-config key (`KITMODE_SENTINEL`) arrives. The exits 0, 1 and 7 come back
      unchanged. A script that sources `run.sh` and calls `step` and `finish` ends with `VERIFY baseline: PASS`;
    - R3, the `user` mode:
      - it refuses, with exit 2 and the "from their own shell" message, under `CLAUDECODE=1` with a pty, under
        `CLAUDECODE=` (set but empty), with stdin from `/dev/null`, and with stdout captured;
      - in each refusal, `$MOCK_MODE_MARK` is absent;
      - with a pty from `script` and `CLAUDECODE` unset, it runs ("Needs attention" 3);
    - R4:
      - `before-config` without `user` refuses with exit 2 and doesn't run, and health FAILs naming the mode;
      - with `MOCK_CONFIG_TRUST` making the repo config unapproved, a plain kit mode exits 1 with the unapproved
        line and doesn't run. A `user,before-config` mode under a pty runs, and gets no repo config;
    - R5:
      - for each core name (`fast`, `full`, `e2e`, `formal`, `diff`, `audit` and `paths`) as an item, the core mode
        runs and the script doesn't, and health FAILs;
      - on a scratch copy with `VERIFY_STAMP` and `VERIFY_STAMP_TRUSTED` set, a kit mode whose script calls
        `kit_stamp_write` and `kit_trusted_stamp_write`, then runs `$CORE/bin/agent-verify fast`, leaves neither
        stamp;
      - `AV_KIT_MODE=1` exported by hand only stops stamps. It never makes a kit mode or a refusal pass;
    - R6:
      - health FAILs for `baseline` (no path), `x|`, `Bad|<path>`, a relative path, a path that isn't executable, an
        unknown flag (`user,sometimes`) and a duplicate name;
      - the workspace mock as committed has no FAIL;
      - `--help` under brief 1 A: with a pty, a "Kit modes" block after the header lists `baseline` and
        `approve-config  (user)`. Captured, the output is exactly `sed -n 3,20p bin/agent-verify`;
    - R7: `agent-verify bogus` exits 2 with "unknown mode", and so does `agent-verify -v baseline` ("Settled").
  - code (implementer):
    - `bin/agent-verify`: `AV_HOME` and the adapter load move above the flag loop. Then the dispatch: refusals,
      `before-config` right after `kit_scope` and `cd`, and otherwise after `av_load_config`. Then the `--help`
      block. The header (`:3-20`) and its range don't change;
    - `lib/kit-common.sh`: `kit_stamp_write` and `kit_trusted_stamp_write` return 1 without writing when
      `AV_KIT_MODE=1`;
    - `bin/kit-info`: `health_verify_keys` gets R4-R6's FAILs, and one PASS line for each good item.
- deps: T2
- before committing:
  - `tests/test-verify-core.sh` (the `-h` range, the unknown mode, outside a repo), `test-verify-docs.sh`,
    `test-release-files.sh`, `test-verify-exit.sh`, `test-verify-modes.sh` and `test-verify-stamp.sh`;
  - `test-kit-common.sh`, `test-kit-stop-gate.sh`, `test-stamp-record.sh`, `test-kit-stamp-trusted.sh` and
    `test-stamp-trust-review-s2b.sh`;
  - `test-config-trusted.sh`, `test-config-trusted-review-s2b.sh`, `test-config-trusted-review-s2b-r1.sh`, `test-config-trusted-review-s2c.sh`, `test-kit-hooks-health.sh` (R39, R41: hooks
    source `kit-common.sh`), `test-kit-fail-closed.sh`, `test-kit-info.sh`, `test-verify-health.sh` and
    `test-install-mocks.sh`.
- risk: high. The driver's start changes for every mode. The user-only refusal is the boundary that keeps an agent
  from running the user's approval, and both stamp writers change. It gets the Codex second opinion and C-2's extra
  guard round (S3 exit 6).

### T6: The workspace-root plan (tasks.md T5 + T6)
- verify: `bash tests/test-verify-plan-root.sh && agent-verify fast`
- goal: at a workspace root, each module's `plan-root <mode>` runs once, before any per-repo step. Exit 3, and repo
  mode, stay as 0.3.2
- requirements: R8, R9, R10, R11, R27
- size: M (about 150 lines: a test of about 110, about 35 in `lib/verify/workspace.sh`, 2 in `lib/verify/modes.sh`)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-verify-plan-root.sh` (new). A scratch workspace is built as in
    `tests/test-verify-workspace.sh`: a copy of the workspace mock, the demo module wrapped in a logger that appends
    its arguments and cwd, and root `.demo/plan-root-fast` and `plan-root-full`. Every step command appends to one
    `ran.log`. The cases:
    - fast and full: the root step runs once, before the first per-repo step, with cwd and `AV_ROOT` the workspace
      root and the mode as its argument;
    - a failing root step exits 1 at its label, and `ran.log` has no repo line;
    - `exit-plan-root-fast` of 5 fails at a step naming the module and `plan-root fast`, with its stderr shown. A
      bad plan line fails too;
    - on a clean workspace, without `--all`: `VERIFY fast: PASS (nothing to check)`, and the logger has no
      `plan-root` call. With `--all`, the root step runs;
    - a root `test` step printing `# pass 2` counts as evidence. A root `test` step printing nothing fails at "test
      evidence in test output";
    - with no `plan-root-*` file (exit 3), the output is the same as for a module that never answers the verb, and
      the per-repo steps and stamp are unchanged;
    - repo mode, on a web-mock copy with a logging module: `plan-root` is never called.
  - code (implementer): `lib/verify/workspace.sh` (`av_ws_root_plan`, setting the `av_call` variables from "Needs
    attention" 2), `lib/verify/modes.sh` (one call at the top of `mode_fast` and `mode_full`).
- deps: T2
- before committing: `tests/test-verify-workspace.sh`, `test-verify-workspace-modes.sh`, `test-verify-format-ws.sh`,
  `test-verify-stacks.sh`, `test-verify-graph.sh`, `test-verify-modes.sh`, `test-verify-stamp.sh` and
  `test-stamp-trust-review-s2b.sh` (S2c's line in `modes.sh`).
- risk: medium. It's a new phase in every workspace `fast` and `full`. R11 holds only if exit 3 and repo mode leave
  everything as it was, which the locked workspace tests pin.

### T8: `may-be-missing` lint steps (tasks.md T7 + T8)
- verify: `bash tests/test-verify-lint-skipped.sh && agent-verify fast`
- goal: exit 127 from a lint step its module marked `may-be-missing` is reported as SKIPPED, warned and counted.
  Every other exit, or the field on another kind, fails as in 0.3.2
- requirements: R12, R13, R14, R27
- size: M (about 140 lines: a test of about 100, about 10 in `lib/verify/stacks.sh`, about 20 in `lib/verify/run.sh`)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-verify-lint-skipped.sh` (new). Modules are the demo module (`.demo/plan-fast`)
    on scratch copies of both mocks. The cases:
    - a marked lint step exiting 127 shows ` SKIPPED: not installed` on its line. The summary warns `SKIPPED: not
      installed (<label>)`, the run exits 0, and the PASS line reads `(<n> steps; 1 step(s) skipped: not
      installed)` and still matches `VERIFY_PASS_REGEX`. Two such steps give 2. The clause comes after an untested
      clause. In a workspace, the label carries the repo's name;
    - these fail: 127 without the field, 1 or 126 with it, and `EXTRA_FAST_CMD` exiting 127;
    - the plan check rejects the field on `test`, `build` and `extra` steps, and on a lint line with fewer than four
      fields before it;
    - R14: `AV_MAY_MISS=1` exported into agent-verify's environment doesn't let an unmarked 127 pass. A repo-config
      line setting `AV_MAY_MISS` or `AV_NOT_INSTALLED` is warned as reserved and ignored;
    - `SKIP=lint` skips a marked step as before (`SKIPPED BY CONFIG`), with no not-installed count;
    - with `VERIFY_STAMP` set, a pass with a skip writes the stamp. On a scratch copy with `VERIFY_STAMP_TRUSTED`,
      the record hook, given that run's output, records it. The output has no `SKIPPED BY`, and S2b's fingerprint
      line is still just before the summary (requirements.md, Assumptions).
  - code (implementer): `lib/verify/stacks.sh` (`av_plan_line_ok`, and `av_run_plan` setting `AV_MAY_MISS` for one
    `step` call), `lib/verify/run.sh` (the two counters set to 0 when it's sourced, `step`'s 127 branch, and
    `finish`'s clause).
- deps: T2
- before committing: `tests/test-verify-stacks.sh`, `test-verify-core.sh`, `test-verify-format.sh`,
  `test-verify-format-ws.sh`, `test-verify-modes.sh`, `test-verify-exit.sh`, `test-verify-js.sh`, `test-verify-py.sh`,
  `test-verify-js-verbs.sh`, `test-verify-py-verbs.sh`, `test-verify-workspace.sh`, `test-stamp-record.sh`,
  `test-stamp-trust-review-s2b.sh` and `test-verify-plan-root.sh` (T6's).
- risk: medium-high. It's one of the spec's two loosenings (plan F-3), in `step`, which every mode runs. R14's
  property is what keeps it narrow.

### T10: Evidence a kit can widen, and colour stripped (tasks.md T9 + T10)
- verify: `bash tests/test-verify-evidence-extra.sh && agent-verify fast`
- goal: `TEST_EVIDENCE_EXTRA` entries are OR-ed onto the default, a bad one is warned and left out (and FAILs
  health), and ANSI codes never hide a summary
- requirements: R15, R16, R17, R18, R27
- size: M (about 130 lines: a test of about 90, about 25 in `lib/verify/evidence.sh`, about 12 in `bin/kit-info`)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-verify-evidence-extra.sh` (new). On scratch copies of the web mock (`Tests run:
    [1-9]`) and the workspace mock (no extras), with a step printing the case's output. The cases:
    - `Tests run: 3, Failures: 0` counts. `Tests run: 0` doesn't: a FAIL under `REQUIRE_TESTS=1`, and a warning
      under 0;
    - the default (`3 passed`) counts with extras set and with none;
    - `\e[1mTests:\e[0m \e[32m3 passed\e[0m` counts with no extras (R16). A coloured JUnit line counts under the
      extra. The log on disk keeps its colour;
    - a repo's `TEST_EVIDENCE_REGEX` replaces the default and the extras: a log matching only an extra fails;
    - with a bad entry (`Tests run: [1-9`), the warning comes once, naming the entry. The good entries still apply,
      and a log holding the bad entry's literal text doesn't count. Health FAILs naming it, and the good entries
      give no FAIL;
    - both mocks as committed: health has no FAIL.
  - code (implementer): `lib/verify/evidence.sh` (the pattern built once, and the strip into a temp file under
    `$LOGDIR`, with no pipe), `bin/kit-info` (one FAIL for each invalid entry, in `health_verify_keys`).
- deps: T4 (`bin/kit-info`)
- before committing: `tests/test-verify-stamp.sh` (the evidence and `REQUIRE_TESTS` cases), `test-verify-followups.sh`,
  `test-verify-modes.sh`, `test-verify-core.sh`, `test-slot-verify.sh`, `test-slots-e2e.sh`, `test-verify-health.sh`,
  `test-pipeline-skills.sh` (the message text), `test-kit-info.sh`, `test-install-mocks.sh`,
  `test-config-trusted-review-s2b.sh`, `test-config-trusted-review-s2b-r1.sh`, `test-config-trusted-review-s2c.sh`, and T4's `test-verify-kit-modes.sh`.
- risk: medium-high. It's the spec's other loosening (plan F-4). A wrong pattern makes "tests ran" easy to fake, so
  the bad-entry and `Tests run: 0` cases are the ones that matter.

### T12: Value excludes and the audit value pass (tasks.md T11 + T12)
- verify: `bash tests/test-verify-value-exclude.sh && bash tests/test-verify-audit-values.sh && bash tests/test-verify-audit.sh && agent-verify fast`
- goal: `VALUE_EXCLUDE` exempts paths from `VALUE_RULES` and `IDENTIFIER_PATTERNS` only. `AUDIT_VALUES=on` adds
  redacted `values` rows for tracked files, and `off` is byte-identical to 0.3.2
- requirements: R19, R20, R21, R22, R26, R27
- size: L (about 260 lines: two tests of about 170, about 30 in `lib/verify/scan.sh`, about 40 in
  `lib/verify/audit.sh`, and about 10 release-note lines). It's kept whole because `av_value_kind` is one function
  that `full` and `audit` share. The code alone is M.
- milestones: none
- owns:
  - tests (test-writer):
    - `tests/test-verify-value-exclude.sh` (new). `full` runs with stub semgrep and gitleaks (as in
      `tests/test-verify-scan.sh`) on scratch web-mock repos. The cases:
      - `acct-482911` added under `mock-generated/` isn't flagged, and is flagged with its label in `src/a.js`. The
        same holds for an `IDENTIFIER_PATTERNS` hit;
      - R20, as a table: the globs `*`, `.env*` and `mock-generated/*` on scratch copies, against a committed
        `.env`, `mock-generated/.env` and a `MOCKPUB_..._SECRET` name in an excluded file. Every row is still
        flagged by kind (a) or (b);
      - a repo-config `VALUE_EXCLUDE=*` exempts nothing (F-8);
      - with the key unset, and with a glob that matches nothing, the output is the same;
      - in a workspace, globs are relative to each repo;
      - no value appears in any output or log.
    - `tests/test-verify-audit-values.sh` (new). On scratch copies with `AUDIT_VALUES=on`. The cases:
      - a tracked hit gives `values\t<label>\t<file>\t<line>`, and the value isn't in `findings.tsv`, `report.md`,
        `.agent/logs/` or stdout;
      - `VALUE_ALLOW`, `FAKE_IDS`, `VENDORED_PATHS` and `VALUE_EXCLUDE` each give no row. An `IDENTIFIER_PATTERNS`
        hit gives `matches IDENTIFIER_PATTERNS`. Two rules on one line give one row;
      - `--accept`, then a rerun: the rows are accepted;
      - in a workspace, rows name `<repo>/<path>`;
      - with `off`, unset and `On`, the three files are byte-identical. There's no `values` row beyond
        `env-file-tracked` and `public-env-secret-name`, although a tracked line matches `VALUE_RULES`.
  - code (implementer): `lib/verify/scan.sh` (`av_values_init` reads `VALUE_EXCLUDE`; `av_value_kind`; `av_value_hits`
    calls it after (a) and (b)), `lib/verify/audit.sh` (the pass in `av_audit_values`, only for `on`),
    `docs/specs/core-verify-kit/release-notes.md` (the last lines, and a final read against R1-R26).
- deps: T2
- before committing: `tests/test-verify-audit.sh` (R33, byte for byte), `test-verify-scan.sh`,
  `test-verify-core-self-values.sh`, `test-verify-vendored-warn.sh`, `test-verify-vendored-warn-nosemgrep.sh`,
  `test-verify-gitleaks-config-vendored.sh`, `test-verify-review-s2f.sh`, `test-verify-review-s2f-round2.sh` and
  `test-verify-workspace.sh`.
- risk: medium. It's a scanner. R20 must hold for every glob, and no value may reach a row, a log or the report.

## S3 exit criteria for core-verify-kit, and what proves each

| # | criterion (campaign.md, S3) | proved by |
|---|---|---|
| 1 | every task done; tests/run.sh passes with shellcheck run | each task's `agent-verify fast`, last on the ship branch after T12; then the lead's `agent-verify full` |
| 2 | a kit mode named like a core mode FAILs health; a `user` mode refuses under `CLAUDECODE` and without a terminal; `before-config` without `user` is refused; a kit mode writes no stamp | T4 (R3, R4, R5 cases, both stamps) |
| 3 | on the workspace mock, `plan-root` runs once, before the per-repo steps, and its logs count as evidence; a module without the verb is as 0.3.2 | T6; the locked workspace tests, unchanged |
| 4 | 127 on a marked lint step is SKIPPED with a warning; every other exit, or the field on another kind, fails | T8 |
| 5 | ANSI output counts; `TEST_EVIDENCE_EXTRA` only adds; `VALUE_EXCLUDE` never exempts `.env` or client-prefix checks; `AUDIT_VALUES=on` rows are redacted and `off` is byte-identical | T10; T12 (the R20 table, the redaction greps, the locked `test-verify-audit.sh`) |
| 6 | review with the Codex second opinion, and C-2's user-only refusal one more round | the stage's wrap-up after T12, not a task: the reviewer on T2-T12, then a guard round on T4's refusal and dispatch |

release-0-4-0's criteria (VERSION, CHANGELOG, MIGRATION, release-check, tarball) are that spec's plan.

## Night

S3 has 8 h (campaign Budget, D-3 C). These figures are measured, from S1's and S2's runs
(`.agent/hawthorne/run-20261126T233413Z.json` and `run-20261127T033113Z.json` in the main checkout):
- task durations from "started" to "done": 15, 19, 23, 33 and 24 min (S1), and 28, 16, 22, 43, 21 and 20 min (S2),
  a mean of 24 min. L tasks took 22-43 min;
- wrap-ups (full, review, fix round, second round, verifier): 49 min (S1), 51 min (S2's one-task core-config-trust)
  and 2.3 h (S2's core-stamp-trust);
- S1 took 2.7 h against 7.3 h planned, and S2 took 5.7 h.

Each figure below includes the test-writer, the implementer, the locked suites and one `fast` (about 4-5 min).

| step | estimate | running total |
|---|---|---|
| start: approval to the first task (measured 15 and 8 min) | 10 min | 0.2 h |
| T2 interface (S1 T2 15, S2 T2 16 measured) | 20 min | 0.5 h |
| T4 kit modes (L; S2 T6 43, S1 T6 33) | 40 min | 1.2 h |
| T6 plan-root (M) | 25 min | 1.6 h |
| T8 may-be-missing (M) | 20 min | 1.9 h |
| T10 evidence (M) | 20 min | 2.3 h |
| T12 value excludes and audit (L) | 35 min | 2.9 h |
| core-verify-kit wrap-up: full in the background, reviewer and Codex, one fix round with fast, C-2's extra guard round, verifier (S1 0.8 h, S2 2.3 h) | 2.0 h | 4.9 h |
| release-0-4-0 T2 (with T1's tests: the guard keys) | 30 min | 5.4 h |
| release-0-4-0 T3 (VERSION, CHANGELOG, MIGRATION; its verify runs `full`, about 10 min) | 40 min | 6.1 h |
| release-0-4-0 T4 (release-check in the background, then make-release; release-check measured 5.5 min wall on main, 2026-11-27, where it failed on release-0-4-0 brief 3) | 30 min | 6.6 h |
| release-0-4-0 wrap-up: review and verifier (S2's one-task wrap-up, 51 min) | 45 min | 7.3 h |
| **total** | **about 7.3 h, of 8 h** | |

- **What the total is.** It's an estimate from S1's and S2's measured figures, not a measurement of these tasks.
  The release figures are from release-0-4-0's draft tasks.md, which is T1-T4. Its T1 is folded into T2 here, as D-1
  A does.
- **The range is about 5.5-8.5 h.** The low end uses the fastest measured figure for each step, and the high end
  uses the slowest.
- **It's not over 8 h, so the campaign's C-18 rule doesn't trigger,** and moving C-18 is the check-in's call.
  Brief 2 asks it, written to "keep".
- **What an overrun costs.** One task retry (about 40 min) or a second fix round puts the night over. The release
  runs last, so an overrun cuts release-0-4-0's T4 first, not C-18. Without T12 (brief 2 B), the night is about
  6.6 h.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | M | - | - | Interface: VERIFY_KIT_MODES, TEST_EVIDENCE_EXTRA, VALUE_EXCLUDE, AUDIT_VALUES, docs, fixtures, mock values |
| T4 | L | T2 | - | Kit verify modes: dispatch, user-only refusal, no stamps, health and --help |
| T6 | M | T2 | - | Workspace-root plan-root, once before per-repo steps; exit 3 and repo mode as 0.3.2 |
| T8 | M | T2 | - | may-be-missing lint steps: 127 is SKIPPED, warned and counted; anything else fails |
| T10 | M | T4 | - | TEST_EVIDENCE_EXTRA OR-ed onto the default, bad entries left out and FAIL health; ANSI stripped |
| T12 | L | T2 | - | VALUE_EXCLUDE for VALUE_RULES and IDENTIFIER_PATTERNS only; AUDIT_VALUES audit pass, redacted |

Critical path: T2 → T4 → T10, by dependency. The run takes the tasks one at a time, in index order, so T12 (C-18)
comes last and can move to S4 as one unit (brief 2).

```mermaid
graph TD
  T2["T2 interface (M)"] --> T4["T4 kit modes (L)"]
  T2 --> T6["T6 plan-root (M)"]
  T2 --> T8["T8 may-be-missing (M)"]
  T4 --> T10["T10 evidence extras, ANSI (M)"]
  T2 --> T12["T12 value excludes, audit values (L)"]
  T4 --> R["wrap-up: full, review + Codex, C-2 guard round, verifier"]
  T6 --> R
  T8 --> R
  T10 --> R
  T12 --> R
  R --> REL["release-0-4-0 T2, T3, T4 (its own plan)"]
```
