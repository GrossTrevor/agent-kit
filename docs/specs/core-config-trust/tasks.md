# core-config-trust: tasks

Order: the interface first (key, function names, docs, fixtures, mocks), because every later task reads it. Then a
test task and its implementation for each item. C-1's reads come before its hooks, and C-20 and C-22 follow, because
they edit the same two libraries. The review and its extra round are the stage's, after T10.

- Test files are new: existing ones are locked (AGENTS.md, "Tests (D-1, R45)"). A fix to a test written earlier the
  same night goes in another new file.
- Each new test file is mode 100755, `shellcheck -x -S style` clean from the repo root, and holds no run of twelve
  digits (R27).
- Tests call the core by path (`$CORE/...`), run under `tests/lib.sh`'s throwaway `HOME`, and cover both mocks (R28).
- `agent-verify fast` runs `tests/run.sh`, about 30 minutes now: run the next test task while it runs.
- **Folded (D-1 A):** each test-only id below is done inside the implementation id after it (T1 in T2, T3 in T4, T5 in T6,
  T7 in T8, T9 in T10): the test-writer's `test(Tn)` commit, then the implementer's `feat(Tn)`. plan.md's Task index is
  the five ids that run.

- [ ] T1 (folded into T2, D-1 A): Tests for the interface (R21-R25). Cases:
  - `kit-info` lists `BASE_BRANCH_FALLBACKS` with the default `main master`, and the web mock's value;
  - `kit_config_file` and `kit_test_globs` are listed: defined on the workspace mock, not defined on the web mock;
  - with no `MOCK_*` variable set, both mock functions exit 3;
  - MIGRATION.md names both functions and has the key's row, each marked `(0.4.0)`.

  Files: `tests/test-kit-info-config-trust.sh` (new). Verify: it fails until T2.
- [ ] T2: The interface (design §4). `KA_KEYS` and `KA_FUNCTIONS` rows, ADAPTER.md, MIGRATION.md, both kit-info
  fixtures, the mocks' additions (workspace `adapter.sh` functions inert by default, web `adapter.conf` value), and
  `docs/specs/core-config-trust/release-notes.md` with the CHANGELOG lines so far (R26). Before committing, run
  `tests/test-kit-info.sh`, `tests/test-migration.sh`, `tests/test-slots.sh` and `tests/test-install-keys.sh`: all are
  locked and must pass unchanged. R21-R26. Files: `lib/adapter.sh`, `ADAPTER.md`, `MIGRATION.md`,
  `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv`, `tests/mocks/workspace/kit/adapter.sh`,
  `tests/mocks/web/kit/adapter.conf`, `docs/specs/core-config-trust/release-notes.md`. Verify:
  `bash tests/test-kit-info-config-trust.sh && bash tests/test-migration.sh && agent-verify fast`.
- [ ] T3 (folded into T4, D-1 A): Tests for C-1's config reads (R1-R7, R9, R11). With the workspace mock's `MOCK_CONFIG_TRUST` set to an
  answer for each exit code:
  - `cfg_get` and agent-verify read the approved copy on 0, nothing on 1, and the file on 3;
  - on 2, `agent-verify fast` prints the kit's line, exits 1, runs no step and writes no stamp, while `cfg_get`
    reads nothing;
  - a crash, exit 5 and exit 0 with a missing path make agent-verify and kit-status exit nonzero naming the file;
  - an environment variable still wins;
  - the call log shows one call per (path, role) per process, and two workspace roots' files never share an answer;
  - with the function undefined, the call log stays empty and reads are 0.3.2's.

  Files: `tests/test-config-trusted.sh` (new). Verify: it fails until T4.
- [ ] T4: The resolver and config reads (design §1, "One resolver"): `kc_trust`, `kc_trust_prime`, `config_files`,
  `cfg_get`, priming in `bin/agent-verify`, `bin/kit-status`, `bin/hawthorne`, `bin/moab`, and agent-verify's refusal
  before `av_load_config`. Adjust a `bin/` script's `--help` range if its header changes length (AGENTS.md). R1-R7,
  R9, R11. Files: `lib/common.sh`, `lib/verify/config.sh`, `bin/agent-verify`, `bin/kit-status`, `bin/hawthorne`,
  `bin/moab`. Verify: `bash tests/test-config-trusted.sh && agent-verify fast`.
- [ ] T5 (folded into T6, D-1 A): Tests for C-1 in the hooks, policy files and health (R6, R8, R10). On both mocks:
  - the test guard uses the approved copy's `PROTECTED_TESTS`, and the vendored-path ask uses the approved
    `VENDORED_PATHS`;
  - a deny line in the live file refuses at once, and one only in the approved copy refuses too;
  - an allow file's approved copy replaces the live one;
  - a crash refuses the edit, refuses every Bash command, and blocks Stop, each naming `kit-info health`;
  - `kit-info health` has PASS, WARN and FAIL lines as R10 says.

  Files: `tests/test-config-trusted-hooks.sh` (new). Verify: it fails until T6.
- [ ] T6: Policy files, the hooks' priming and health (design §1, "Policy files" and "kit-info"). R6, R8, R10. Files:
  `lib/kit-common.sh`, `lib/kit-rules.sh`, `hooks/kit-guard-tests.sh`, `hooks/kit-guard-bash.sh`,
  `hooks/kit-require-verify.sh`, `bin/kit-info`. Verify: `bash tests/test-config-trusted-hooks.sh && bash
  tests/test-config-trusted.sh && agent-verify fast`.
- [ ] T7 (folded into T8, D-1 A): Tests for C-20 (R12-R15), in scratch repos with no `origin/HEAD`:
  - only `trunk` exists: found with `main trunk master`, and `main` comes back with the default;
  - `main` and `trunk` both exist: `main` wins under the web mock's order;
  - `BASE_BRANCH` and `origin/HEAD` still win;
  - an invalid entry is skipped and WARNed in health;
  - an empty value is the default;
  - the test guard and the Stop gate use the fallback.

  Files: `tests/test-base-branch-fallbacks.sh` (new). Verify: it fails until T8.
- [ ] T8: `base_branch` and its health line (design §2). R12-R15. Files: `lib/common.sh`, `bin/kit-info`. Verify:
  `bash tests/test-base-branch-fallbacks.sh && agent-verify fast`.
- [ ] T9 (folded into T10, D-1 A): Tests for C-22 (R16-R20). With `MOCK_TEST_GLOBS`:
  - a printed glob protects a file the built-in globs don't, both with and without a repo `PROTECTED_TESTS`;
  - no file protected before is unprotected (a property over generated paths);
  - exit 3 adds nothing;
  - a crash protects every file under the root and FAILs health;
  - one call per root per process, from the call log;
  - with the function undefined, the call log stays empty.

  Files: `tests/test-kit-guard-tests-repo-globs.sh` (new). Verify: it fails until T10.
- [ ] T10: `kit_protected_test` and its health line (design §3), and the release notes' C-20 and C-22 lines. R16-R20,
  R26. Files: `lib/kit-common.sh`, `bin/kit-info`, `docs/specs/core-config-trust/release-notes.md`. Verify:
  `bash tests/test-kit-guard-tests-repo-globs.sh && bash tests/test-config-trusted-hooks.sh && agent-verify fast`.

## Follow-up: review round 2 (campaign D-9 A, runs first in S2)

S1's second review round confirmed four low gaps after the run's one fix round. The findings are in
`.agent/tmp/review-core-config-trust-r2.md` (main checkout), and the repros are in `/tmp/claude-1000/review-r2/`
(`c1.sh`, `c2.sh`, `r2.sh`, `trapfix.sh`; scratch, so they may be gone). D-5 B puts items 2 and 3 in `bin/kit-info`, and
item 1 with item 4. D-6 A decides item 4. Each fix only tightens.

- [ ] T11 (folded into T12, D-1 A): Tests for review round 2 (R6, R7, R19), on both mocks unless a case says otherwise:
  - item 1: an adapter.sh whose top level runs `exit 1` (or `exit 0`, or trips `set -u`) while `ka_call` loads it makes
    `ka_call` return 99, and the bash guard refuses `git commit` from a linked worktree. A function's own return or exit
    is unchanged;
  - item 4 (D-6 A): an adapter.sh that stops loading (a syntax error, a top-level `return 1`) above a
    `kit_config_file` or `kit_test_globs` definition makes the bash guard and the test guard refuse, and `kit-info
    health` FAILs "adapter.sh doesn't load". With the same failure in a file that doesn't name either function, both
    guards behave as with the function undefined (R7);
  - item 2, on the workspace mock: health run in a workspace repo's linked worktree FAILs for the test globs wherever
    the test guard refuses there;
  - item 3: health run from a linked worktree FAILs and names the main checkout's config file when the bash guard
    refuses on it (D-3 A), in a workspace too.

  Files: `tests/test-config-trusted-review-r2.sh` (new). Verify: it fails until T12.
- [ ] T12: The review round 2 fixes. Item 1: `ka_call`'s child bash traps `exit 99` while adapter.sh loads (the
  reviewer's `trapfix.sh` shape). Item 4: `ka_has` records a failed source, and a name adapter.sh's text defines counts
  as defined. Items 2 and 3: `bin/kit-info` health also probes the checkout PWD is in, and the main checkout's config
  when it differs. Also the release notes' line. R6, R7, R19. Files: `lib/adapter.sh`, `bin/kit-info`,
  `docs/specs/core-config-trust/release-notes.md`. Verify: `bash tests/test-config-trusted-review-r2.sh && bash
  tests/test-config-trusted-review-r1.sh && agent-verify fast`.
- [ ] T13 (D-8 A, campaign D-10 A, stage S2b): The S2 guard review's findings 1-3
  (`docs/proposals/core-config-trust-review-s2-r2.md`). Tests first, in this task, on both mocks unless a case says
  otherwise:
  - finding 1: an adapter.sh that loads cleanly and defines its own `echo` (one that adds a prefix), `declare` or
    `trap` wrapper answers every `ka_call` as on 0.3.2, health doesn't FAIL "adapter.sh doesn't load", and with
    `kit_config_file` defined the guards read its answer (requirements.md, "Must not change"). Fix: `builtin` before
    each of the core's own commands in the probe's trap strings, the `trap -p` comparison text and both bodies;
  - finding 2: a kit that sets its own EXIT trap and then fails by `return` or a falsy last line, after defining
    `kit_config_file`, is refused as main refuses it. Fix (only tightens): `source "$1" >/dev/null 2>&1 || { builtin
    declare -F; builtin exit 99; }`;
  - finding 3, on the workspace mock: health run in a workspace repo's linked worktree outside the workspace directory
    (`git worktree add ../x`) FAILs wherever the bash guard refuses there. Fix (only tightens): find the root as the
    guard does (`kit_scope "$PWD"`), or fall back to the worktree's main checkout.

  Also the release notes' line. R6, R7, R19. Files: `tests/test-config-trusted-review-s2b.sh` (new), `lib/adapter.sh`,
  `bin/kit-info`, `docs/specs/core-config-trust/release-notes.md`. Verify: `bash tests/test-config-trusted-review-s2b.sh
  && bash tests/test-config-trusted-review-s2.sh && bash tests/test-config-trusted-review-r2.sh && agent-verify fast`.
- [ ] T14 (D-9 A, campaign D-11 A, stage S2c): The S2b fix-round guard review's findings 1-3
  (`docs/proposals/core-config-trust-review-s2b-r2.md`). Three rounds on `lib/adapter.sh` have each found a new way for
  a kit to get past the probe, so this round detects a lost race instead of trying to win it. Tests first, in this task,
  on both mocks unless a case says otherwise:
  - finding 1: a kit `builtin` (a function, an alias, `enable -n builtin`) defined in a helper adapter.sh sources, then
    a failed load (`exit 1`, a `set -u` trip) that leaves through the EXIT trap; and a clean load where `unset -f
    builtin` can't work (`readonly -f builtin`, a kit `unset()`, `enable -n unset`, `enable -n builtin`). `ka_call`
    returns 99 or the answer, never 127, and the bash guard, the test guard and the `src/*.sh` protection refuse where
    main refuses. Fix (only tightens): both failure paths print a `KA__LISTED` sentinel after the listing; a failed load
    without it sets `KA_UNREAD=1`, so `ka_call` returns 99;
  - finding 2: a kit whose `kit_test_globs` or `kit_health` uses its own `builtin` function answers as on 0.3.2: the
    test guard blocks `src/app.sh`, and health keeps its FAIL line (requirements.md, "Must not change"). Fix: the
    state changes (`unset -f builtin`, `builtin enable ...`) stay in the probe child only, never in `KA_CALL_BODY`
    (the review's `mkfix4.sh`); `trap` is re-enabled only for the core's own check and disabled again (`mkfix5.sh`), so
    s2b-r1's 8 `enable -n trap` cases still pass;
  - finding 3, on the workspace mock: in a workspace repo's linked worktree with a nested ENABLE_MARKER and `$PWD`
    below it, health FAILs when only the nested kit.conf (the one `hooks/hawthorne-guard.sh` reads) is refused. Fix
    (only tightens): also run the config-trust check on `kc_find_root "$PWD"` when it differs from kit_scope's root.

  Also the release notes' line ("can no longer reach the core's probe"), true only once finding 1 holds. R6, R7, R19.
  Files: `tests/test-config-trusted-review-s2c.sh` (new), `lib/adapter.sh`, `bin/kit-info`,
  `docs/specs/core-config-trust/release-notes.md`. Verify: `bash tests/test-config-trusted-review-s2c.sh && bash
  tests/test-config-trusted-review-s2b-r1.sh && bash tests/test-config-trusted-review-s2b.sh && bash
  tests/test-config-trusted-review-s2.sh && agent-verify fast`.
- [ ] T15 (D-10 A, campaign D-13 A, stage S2d): The S2c fix-round guard review's finding 1, and the docs of findings 2-3
  (`docs/proposals/core-config-trust-review-s2c-r2.md`). Tests first, in this task, on both mocks unless a case says
  otherwise:
  - finding 1 (R6, R7): the call child's EXIT trap no longer trusts a `KA__OK` that already exists. Fix (only
    tightens; the review's fixD, tested on a scratch core): `unset KA__OK` first in `KA_CHILD_PRE`, and in
    `KA_CALL_BODY` exit 99 when `KA__OK` is set after the source, before setting it, with no `builtin` word on the
    success path. Cases: an exported `KA__OK=1` with a call-only failure (E1, CX1), a kit's `KA__OK=mine` (K2),
    `readonly KA__OK=mine` (K6), and both with `set -e` (K4, K5) give 99, and the bash guard and the test guard refuse
    where main refuses. Every other row of the review's p1-p5 and g2 tables answers as on S2c's branch;
  - findings 2 and 3, docs only: ADAPTER.md's divergence bullet and the release notes claim no more than the code does.
    They name the residual D2, D4 and D5 (a kit that writes the reserved name, then fails a call-only source, as main
    is open through `builtin() { :; }`), the core's EXIT trap showing in `trap -p EXIT` inside a kit's function
    (CX2), and `enable -n unset` (N5, N6); "none passes a failed load as a success", "no worse than 0.3.2" and
    "re-enables only trap" go or are narrowed.

  R6, R7, R19. Files: `tests/test-config-trusted-review-s2d.sh` (new), `lib/adapter.sh`, ADAPTER.md,
  `docs/specs/core-config-trust/release-notes.md`. Verify: `bash tests/test-config-trusted-review-s2d.sh && bash
  tests/test-config-trusted-review-s2c-r1.sh && bash tests/test-config-trusted-review-s2c.sh && agent-verify fast`.
