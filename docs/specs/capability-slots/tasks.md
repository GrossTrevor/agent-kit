# capability-slots: tasks

Built in S3, the same night as core-pipeline, and after S2 (core-verify) has merged. Tests come first for each
component. D-1 means new cases go in new `tests/test-slot*.sh` files and the mock kits take additions only. Night order
(reconcile, 2026-11-14): T1–T3, then core-pipeline T1–T7, then T4–T8, because core-pipeline's templates need
`E2E_FRAMEWORK` and `kit-info slots`, and T8 needs its templates. Both specs edit `lib/adapter.sh`, `ADAPTER.md`,
`bin/kit-info`, the web mock and the D-5 fixtures, one task at a time. Each task
is about 200 lines or less. The verify command is the task's own test file, then `tests/run.sh` (which also runs
shellcheck) before the task is called done.

If the night runs short: T6 and T7 (the onboarding brief) are the part that can move to a new stage at the check-in.
Everything that checks the stage's exit criteria is in T1 to T5.

**Each id is its own tests, then its code** (capability-slots D-2: A, 2026-11-18, as core-verify D-2: A). The test-only
ids below (T1, T4, T6) would stay red until the next id, and Hawthorne needs `agent-verify fast` to pass after every
task. So each id now writes one new test file and the code it tests, split by scope as plan.md's Task index lists:
T1 the registry and resolution; T2 the e2e state, E1-E7 and the framework files; T3 `kit-info slots`, health and
ADAPTER.md; T4 e2e dispatch (read as D-3: A); T5 slot reporting; T6 the surface detector and `slots suggest`; T7 the
brief; T8 the template test. plan.md is the source for each id's owned files and verify. The campaign runs T1-T3 in
S3a and T4-T8 in S3b (core-workflow D-27: A).

- [ ] T1: test: the slot registry and the e2e slot's state, validation and resolution (R1-R3, R5-R7, R9, R10, R12-R15, R20 for `kit-info`, R36, R37)
  - Owns: `tests/test-slots.sh` (new).
  - Both mock kits, copied next to a copy of the core. Web has no `E2E_FRAMEWORK`, so the slot is unfilled. Workspace
    has `E2E_FRAMEWORK=bats` from the kit, so it's filled. The cases:
    - `kit-info slots` lines, `--json` and exit codes;
    - the fix line for unfilled;
    - E1 to E7, each with its message and the file it names;
    - health FAIL for E6 and E7 (and for E1 to E5 under D-1 A);
    - a kit-added framework (`mockwright`) and replacing one by name;
    - every registry key exists (R12);
    - nothing under `hooks/` (or the hook library) mentions `slots` (R10).
  - [PROPERTY] An exhaustive enumeration. `E2E_FRAMEWORK` ∈ {unset, playwright, mockwright, custom, none, bogus} ×
    `E2E_CMD` set or not × `E2E_NONE_REASON` set or not × the source the value comes from ∈ {environment, local, repo,
    kit}. Each combination has exactly one state (R3). The state is unfilled, invalid or non-committed iff
    `ks_attention` prints an e2e line (R36). The highest layer wins (R37).
  - Verify: `tests/test-slots.sh`; with its code in the same id (D-2: A).

- [ ] T2: the registry, resolution and e2e state (R1-R7, R10, R13-R15)
  - Owns:
    - `lib/slots.sh` (new);
    - `lib/slots/e2e.sh` (new);
    - `lib/adapter.sh` (two `KA_KEYS` lines), and their lines in both D-5 fixtures, in `KA_KEYS` order;
    - `tests/mocks/workspace/kit/adapter.conf` (add `E2E_FRAMEWORK=bats`);
    - `tests/mocks/web/kit/adapter.conf` (add `E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e`);
    - `tests/mocks/web/kit/e2e/mockwright.conf` (new).
  - What it does:
    - `ks_value`, which is `cfg_get` with the source recorded, then `ka_val`;
    - the generic `ks_state`;
    - `ks_state_e2e`, with E1 to E7 and the framework-file parser (`ka_unquote_to`, never `source`);
    - `ks_attention`.
  - The registry rows follow design.md §3, using the key names reconcile settled on (`docs/specs/core-workflow/reconcile.md`).
  - Verify: the T1 cases for state, resolution and validation in `tests/test-slots.sh` pass; then `tests/run.sh`.

- [ ] T3: `kit-info slots`, health lines, the core's framework files, ADAPTER.md (R9, R11, R14, R15, R20)
  - Owns:
    - `bin/kit-info` (`slots [<id>] [--json]`; health FAIL lines; header comment and its `sed -n` range, also in
      AGENTS.md's list of ranges);
    - `lib/slots/e2e/{playwright,hurl,bats,maestro}.conf` (new, the values in design.md §4.2);
    - `ADAPTER.md` (`### Capability slots`, `### Repo config keys`, rows for the two new keys);
    - `AGENTS.md` (only the `kit-info` help range).
  - Verify: `tests/test-slots.sh` passes in full; then `tests/run.sh`.

- [ ] T4: test: agent-verify with the e2e slot (R8, R16-R26)
  - Owns: `tests/test-slot-verify.sh` (new).
  - Scratch repos are built from `tests/mocks/web` with the core's `agent-verify` (from S2). A stub `mockwright`
    binary in `$WORK/bin` prints evidence, prints nothing, or exits 1, as the case needs.
  - The cases:
    - **Unfilled:**
      - `diff`'s report has `## Needs attention` with `e2e: no framework chosen` under `### Capability slots`, and its
        level and first line are unchanged. This is the campaign's DoD line.
      - `full` prints `needs attention:` before the summary, still matches `VERIFY_PASS_REGEX`, and writes the stamp.
      - `e2e` warns and passes.
    - **Invalid:** `none` without a reason, or `custom` without `E2E_CMD`. `e2e` and `full` FAIL naming the file and
      key, and `diff` lists it at level `RISK`. These are S3's exit criteria.
    - **Declined:** `e2e` prints the reason and `PASS (nothing to check)`.
    - **Filled:**
      - with evidence: PASS;
      - without evidence: FAIL;
      - nothing to run: WARN;
      - tool missing: FAIL with the `INSTALL` hint;
      - the filter is appended to the command;
      - `E2E_CMD` replaces the framework's command;
      - an `E2E_CMD` (or a `test:e2e` script) that prints only generic test evidence, such as `Tests: 3`, still
        passes under the kit default `playwright`. This is the parity with today's web kit.
    - **Environment or local source:** an attention line in `diff` and `full`.
    - **fast:** its output is identical with and without each slot state (R26).
    - **paths:** it has a `slots:` block.
  - Verify: `tests/test-slot-verify.sh`; with its code in the same id (D-2: A).

- [ ] T5: e2e dispatch and slot reporting in agent-verify (R16-R26)
  - Owns:
    - core-verify's e2e mode file, `lib/verify/e2e.sh`: its body is replaced with design.md §4.3;
    - in core-verify's report and output code: `ks_attention` appended to `AV_ATTENTION_HOOKS`, `diff`'s
      `### Capability slots` list, `full`'s `needs attention:` block and its `slots valid` step, and `paths`'s
      `slots:` block.
  - Must not change the summary line, the stamp, or `fast`.
  - Verify: `tests/test-slot-verify.sh`; then `tests/run.sh`.

- [ ] T6: test: surface detection and the onboarding brief (R27-R31)
  - Owns: `tests/test-slot-brief.sh` (new).
  - Synthetic fixture repos, one per row of design.md §6.1:
    - web UI;
    - HTTP API;
    - web UI with an API;
    - CLI;
    - mobile;
    - library;
    - nothing;
    - existing hurl tests;
    - existing tests in two frameworks.

    Each prints the right `kit-info slots suggest e2e` line.
  - For every fixture, `kit-info slots brief e2e` passes `kit-status decision add repo --file` in a scratch kit root,
    is at most 260 words, and lists its signals.
  - A fixture `.env` holding a marker string never shows up in the output (R27).
  - In the workspace mock, the brief says the choice covers every repo.
  - Verify: `tests/test-slot-brief.sh`; with its code in the same id (D-2: A).

- [ ] T7: the surface detector and the brief (R27-R31)
  - Owns: `lib/slots/surface.sh` (new), `bin/kit-info` (`slots suggest e2e`, `slots brief e2e`).
  - The signals, the precedence and the brief text are those in design.md §6.
  - Verify: `tests/test-slot-brief.sh`; then `tests/run.sh`.

- [ ] T8: test: the pipeline templates take e2e from the slot (R32-R35)
  - Owns: `tests/test-slot-templates.sh` (new).
  - Depends on core-pipeline T4 (`agents/`) and T6 (`skills/onboard/`).
  - The cases:
    - the planner, test-writer, verifier and onboard templates render with no unknown key, for both mock kits;
    - each contains `kit-info slots e2e`, and the planner also contains `e2e: no framework chosen`;
    - `grep -rwiE 'playwright|hurl|bats|maestro'` (whole words) over `agents/ skills/ rules/` matches nothing outside
      lines that use `{{E2E_FRAMEWORK}}`;
    - with `E2E_FRAMEWORK=playwright` appended to a copy of the web mock's adapter, the onboard template renders the
      kit-default line, and without it, it doesn't.
  - Verify: `tests/test-slot-templates.sh`; then `tests/run.sh`.

- [ ] T9: slot layers for adapter-only keys and empty overrides (D-5: A), and one capped re-review of S3b's F1-F5
  - Added at the 2026-11-19 check-in (core-workflow D-30: A); runs in S3c, stacked on S3b.
  - Owns: `lib/slots.sh` (`ks_value`, `ks__file_get`), ADAPTER.md's Layers sentence; new tests
    `tests/test-slots-adapter-layers.sh` and `tests/test-slots-empty-override.sh`.
  - Verify: both new tests; then `tests/run.sh`.
