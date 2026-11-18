# core-hooks: tasks

Stage S1, shared with user-steps. Both edit `lib/adapter.sh`, `ADAPTER.md`, `README.md`, the workspace mock and the
D-5 fixtures, so the night runs user-steps T1, T2, then T1-T9 here, then user-steps T3 (reconcile, 2026-11-14). Interfaces first, then each component with its tests
first: the test-writer writes the named test file before the implementer touches the code. Each task is about 200
lines of change. **All test files, and anything that names a deploy or publish command or a `.env` file, are written
with the file tools (Write/Edit), never through a shell command line (R46).** New tests go in new files, and the mock
kits only gain lines (D-1). Existing tests must pass unchanged.

- [ ] T1: Add the adapter keys.
  - Files:
    - `lib/adapter.sh`: five `KA_KEYS` rows, `GUARD_PROD_RULES`, `GUARD_DESTRUCTIVE_DB`, `GUARD_LOCAL_DB_HOSTS`,
      `GUARD_SNAPSHOT_RULES` and `PROTECTED_TEST_GLOBS`, all kind `a` (the kit adds to the default) with empty
      defaults, so behaviour is as before and capability-slots R6(d) holds;
    - `ADAPTER.md`: a "Kit hooks" table with those five rows, and a note that the built-in lists always apply;
    - `tests/mocks/web/kit/adapter.conf` and `tests/mocks/workspace/kit/adapter.conf`: the additions in design.md;
    - `tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv`: the five keys, in `KA_KEYS` order (D-5). The
      fixtures exist once the user's one-time D-5 edit has landed on main;
    - test: `tests/test-kit-hooks-keys.sh`.
  - The test checks:
    - each key's default and kind (`kit-info`);
    - each mock's values, and that both mocks show no unknown-key WARN;
    - that setting a key adds to the built-in list and never replaces it (via `kit-info` once T7 lands, and via
      `ka_get` until then).
  - Verify: `tests/test-kit-hooks-keys.sh`, then `tests/test-kit-info.sh` and `tests/test-contract.sh` unchanged.
  - Covers R2, R43.

- [ ] T2: Add `lib/kit-common.sh`'s checkout, changed source and stamp.
  - Files:
    - `lib/common.sh`: split out `kc_repo_fingerprint`; `ka_val` in `kit_fingerprint`, `kc_repos` and
      `kc_config_name` (today `ka_get REPO_CONFIG | head -n1`). Behaviour stays the same;
    - `lib/kit-common.sh`: `kh_adapter_ok`, `kit_scope`, `kit_config_dir`, `kit_test_edits_allowed`, `kit_merge_base`,
      `kit_base_missing_msg`, `kit_changed_source <root> [<cfgroot>]` (each repo's files unprefixed when called per
      repo), `kit_scope_fingerprint`, `kit_stamp_file`, `kit_stamp_ok` and `kit_stamp_write`, and the constant
      `KIT_CACHE_EXCLUDE` (the cache ERE core-verify reads);
    - test: `tests/test-kit-common.sh`.
  - On both mocks, the test checks:
    - scope in a repo, a linked worktree, a workspace root, a workspace repo, and a worktree of a workspace repo;
    - changed source, with base commits, uncommitted files, excluded paths and a non-regular file;
    - the stamp format: one line passes; two lines, CRLF, empty or missing fail;
    - R17 as a property over 30 generated trees with a fixed seed;
    - that `kit-status --check` reads a stamp `kit_stamp_write` wrote as "on this exact tree".
  - Verify: `tests/test-kit-common.sh`, then `tests/run.sh`.
  - Covers R13, R15-R17.

- [ ] T3: Add `lib/kit-rules.sh`, and `lib/kit-common.sh`'s protected tests, vendored paths and policy files.
  - Files:
    - `lib/kit-rules.sh`: the built-in arrays from design.md and `kr_compile` (`KR_PROD`, `KR_DB`, `KR_SNAP`,
      `KR_LOCAL_HOSTS`, `KR_ENV_EXEMPT`, `KR_TEST_GLOBS`, `KR_BAD`);
    - `lib/kit-common.sh`: `kit_protected_test`, `kit_vendored` and `kit_policy_files`;
    - test: `tests/test-kit-rules.sh`.
  - On both mocks, the test checks:
    - built-ins plus kit additions, in order;
    - each broken shape ends up in `KR_BAD` with its key and label: no `|`, no `cmd:` or `re:`, an ERE that doesn't
      compile, and a policy-file line that isn't an ERE (with its file and line);
    - `@START@` and `@END@` are expanded, and `cmd:` spaces become `[[:space:]]+`;
    - policy-file order and deduplication, in repo, worktree and workspace;
    - the built-in protected-test globs (every pattern from `lib-common.sh:205-211`), and the kit's globs adding to
      them;
    - a repo's `PROTECTED_TESTS` replacing both;
    - `VENDORED_PATHS`.
  - Verify: `tests/test-kit-rules.sh`.
  - Covers R21, R22, R30, R35, R36, R40.

- [ ] T4: Add the Stop gate, `hooks/kit-require-verify.sh` (the preamble in design.md, then the gate).
  - Test: `tests/test-kit-stop-gate.sh`. It ports `the web kit's `scripts/test-require-verify.sh``, cases 1-16
    and the R3/R5 properties (its R9/R10 here) with `RANDOM=42`.
  - It runs the cases on the web mock and on a copy of the workspace mock with `VERIFY_STAMP` appended, and adds:
    - Stop with a running background subagent passes, and SubagentStop with one still blocks, on both mocks;
    - a background shell running each mock's own `VERIFY_CMD` (`mock-verify`, `ws-verify`) passes;
    - a linked worktree has its own stamp;
    - the workspace mock as it stands (no `VERIFY_STAMP`) passes;
    - `stop_hook_active` passes with `jq` hidden from PATH;
    - jq missing, adapter missing, a bad adapter line, and a forced bash error all block;
    - the message names the mock's verify command and modes.
  - Verify: `tests/test-kit-stop-gate.sh`.
  - Covers R3-R14, R33, R38.

- [ ] T5: Add the test guard, `hooks/kit-guard-tests.sh`.
  - Test: `tests/test-kit-guard-tests.sh`. On both mocks it checks:
    - an existing protected test on the base blocks, and a new one is allowed;
    - each mock's `PROTECTED_TEST_GLOBS` entry blocks;
    - an `agent_type` equal to the mock's `AGENT_IMPLEMENTER` is blocked on a file committed at HEAD, while another
      agent type is allowed;
    - `.agent/allow-test-edits` allows the edit (the workspace root's file too);
    - a vendored path gives `ask`, and still does with the override file;
    - with no base branch, HEAD is protected and the message names the mock's config file;
    - a path outside any repo is allowed;
    - a payload that isn't JSON, jq missing and a bad adapter all block (R38).
  - Verify: `tests/test-kit-guard-tests.sh`.
  - Covers R3, R18-R25, R33, R34, R38.

- [ ] T6: Add the shell guard, `hooks/kit-guard-bash.sh`.
  - Test: `tests/test-kit-guard-bash.sh`. It reads its commands from a here-document inside the test file, written
    with the file tools.
  - On both mocks it checks:
    - each built-in rule blocks, and so does each mock's `GUARD_PROD_RULES` entry;
    - a mention inside a quoted message is allowed where the web kit allows it;
    - a non-local database URL blocks and a local one is allowed, as is the mock's `GUARD_LOCAL_DB_HOSTS` name;
    - `psql -h` with a non-local host blocks;
    - a destructive tool with a non-local `DATABASE_URL` in a synthetic `.env` blocks;
    - `cat .env` blocks; `.env.example`, `test -f .env`, `cp .env.example .env` and the mock's own config file are
      allowed;
    - a global deny line blocks outside a repo, and a repo deny line blocks only in a kit-enabled repo (the
      workspace root's file too);
    - an allow-commands line exempts a production rule but not a deny line;
    - the snapshot rule blocks, and is allowed with `.agent/allow-test-edits`;
    - running an action script under `ACTIONS_DIR` blocks, as `bash`, `sh`, `source`, `.`, or its relative or
      absolute path, even with an allow-commands line; `cat` of it is allowed (D-3).
  - Parity: a copy of the web mock with the eight `GUARD_PROD_RULES` lines from design.md appended must block and
    allow exactly what the web kit's `guard-bash.sh` does, over a fixed list of at least 40 synthetic commands. The
    test pins the expected answers, so it never needs the web kit.
  - Fail-closed: a broken entry in each `GUARD_*` key and a broken policy line each refuse `true`; a payload that
    isn't JSON, jq missing and a bad adapter all block.
  - Verify: `tests/test-kit-guard-bash.sh`.
  - Covers R3, R26-R36 (with R31a), R38.

- [ ] T7: Add the registry, health and `kit-info guards`.
  - Files:
    - `hooks/kit-hooks.json`;
    - `bin/kit-info`: `cmd_health` gets the guard and hook lines and probes from design.md, and there's a new
      `guards` subcommand with its header line;
    - test: `tests/test-kit-hooks-health.sh`.
  - The test checks R42 against the JSON, plus the R39 static check: no `$(ka_get`, `$(ka_list`, `< <(ka_get` or
    `ka_get … |` in
    `hooks/kit-*.sh`, `lib/kit-common.sh`, `lib/kit-rules.sh`, or the `lib/common.sh` functions the hooks call.
  - On both mocks it checks:
    - a clean adapter gives `PASS hooks` for all three probes;
    - a broken `GUARD_PROD_RULES` entry gives `FAIL guard` and exit 1;
    - a broken repo deny line gives `FAIL guard <file>:<n>`;
    - a hook made unrunnable (a copy of the core with `lib/kit-rules.sh` removed) gives `FAIL hooks`;
    - the workspace mock gives `WARN hooks the Stop gate is off`;
    - the missing weakened entries give WARNs;
    - `kit-info guards` lists core and kit lines, and `BROKEN`.
  - Also: `kit-info --help` shows the new header.
  - Verify: `tests/run.sh`. `tests/test-kit-info.sh`, `tests/test-contract.sh` and `tests/test-moab.sh` must pass
    unchanged.
  - Covers R37, R39, R41, R42, and the S1 exit criterion on `kit-info health`.

- [ ] T8: Write the docs.
  - Files:
    - `AGENTS.md`: a "Kit hooks" section covering fail-closed, the EXIT trap, `ka_val`, the stamp being written only
      through `kit_stamp_write`, and fixtures written with the file tools. It also moves the `kit-info` help range;
    - `README.md`: the layout lines for `hooks/kit-*.sh`, `lib/kit-*.sh` and `hooks/kit-hooks.json`;
    - `ADAPTER.md`: prose on policy files (the config dir is `ENABLE_MARKER`'s directory), the stamp format, and
      `GUARD_HOOK` pointing at `@CORE@/hooks/kit-guard-bash.sh`.
  - No test file. Verify: `tests/test-clean.sh`, then `tests/run.sh`, with shellcheck run (no "NOT RUN" line).
  - Covers R1, R45.

- [ ] T9: Add the action-script entry to Hawthorne's forbidden list (R31b, core-workflow D-3: A). Needs user-steps T2
  (`ACTIONS_DIR`) and T6 (the same forms).
  - Files:
    - `lib/hawthorne/policy.sh`: one core `HW_FORBIDDEN` entry, "running a user action script", built from
      `ka_val ACTIONS_DIR` with `hw_glob_ere` and `HW_C`. Nothing else in `lib/hawthorne/` changes;
    - test: `tests/test-kit-actions-forbidden.sh`.
  - On both mocks (the web mock's default `.agent/actions`, the workspace mock's `.agent/for-you`), the test checks:
    - `kit-info forbidden` lists the entry as `core`;
    - the run guard (`hooks/hawthorne-guard.sh`, as `tests/test-contract.sh` drives it) blocks `bash`, `sh`,
      `source`, `.` and the path itself, relative and absolute;
    - `cat` and `ls` of the file are allowed, and so is a commit message that only mentions the path.
  - Verify: `tests/test-kit-actions-forbidden.sh`, then `tests/run.sh`, with `tests/test-contract.sh` and
    `tests/test-moab.sh` unchanged.
  - Covers R31b.

- [ ] T10: Review fixes found after S1 (core-workflow D-18: A, added at the 2026-11-15 check-in). Needs T4 and T9.
  Runs alone as stage S1b, stacked on S1's branch, so Hawthorne's wrap-up (full verify, review, verifier) follows it.
  - Files:
    - `hooks/kit-require-verify.sh`: when `kit_changed_source` fails, the gate exits 2 with the cause and
      `kit-info health`, instead of reading an empty list as "nothing changed" (R4, R33);
    - `lib/hawthorne/policy.sh`: T9's entry also matches options between the shell and the path (`bash -x <file>`),
      as the shell guard does (R31a, R31b). Nothing else in `lib/hawthorne/` changes;
    - test: `tests/test-kit-review-fixes.sh` (new, D-1).
  - On both mocks, the test checks: Stop and SubagentStop block when `kit_changed_source` fails, while a clean checkout
    and `stop_hook_active: true` still pass; the run guard and `kit-info forbidden` block `bash -x`, `sh -e`,
    `bash --norc` and `bash -x -e` on an action script, while `cat`, `ls` and a commit message naming it stay allowed.
  - Verify: `tests/test-kit-review-fixes.sh`, then `tests/run.sh`, with `tests/test-contract.sh`, `tests/test-moab.sh`
    and S1's `tests/test-kit-*.sh` unchanged.
  - Covers R4, R31a, R31b, R33.

- [ ] T11: The three confirmed findings S1b's review left open (core-workflow D-19: A, added at the 2026-11-15
  afternoon check-in). Needs T10. Runs in the daytime with `/web-ship core-hooks` (D-20: C).
  - Files: `lib/kit-common.sh` (`kc_repo_changed`, `kit_changed_source` pass git failures on, core-hooks D-2);
    `lib/kit-rules.sh` (`kr__policy`: an unreadable policy file goes to `KR_BAD`, F2); the T9 entry in
    `lib/hawthorne/policy.sh` (only a shell's own `-c` counts, F3); test: `tests/test-kit-fail-closed.sh` (new, D-1).
  - Verify: `tests/test-kit-fail-closed.sh`, then `tests/run.sh`, with every existing test unchanged.
  - Covers R4, R31b, R33, R36, R37.

- [ ] T12: Tightenings past web-kit parity (core-workflow D-19: A). Needs T11.
  - Files: `hooks/kit-guard-bash.sh` (action scripts after `cd`, from a cwd inside `ACTIONS_DIR` and behind wrappers;
    every database URL on a line; the template-copy exemption covers only its own operands); the T9 entry in
    `lib/hawthorne/policy.sh` (the `cd` form); test: `tests/test-kit-guard-tighten.sh` (new, D-1).
  - Verify: `tests/test-kit-guard-tighten.sh`, then `tests/run.sh`, with every existing test unchanged.
  - Covers R3, R3a, R31a, R31b.

- [ ] T13: The round-2 review's N1-N4 and `cfg_get`'s `export` lines (core-hooks D-6: A, core-verify D-5: A; added at
  the 2026-11-16 check-in). Needs T12. Runs in S2c.
  - Files: `hooks/kit-guard-bash.sh` (`cutre`, `kpm`, `kx`); the T9 entry in `lib/hawthorne/policy.sh` (`hw_seg`,
    `hw_kx`, the cd alternative); `cfg_get` in `lib/common.sh`; test: `tests/test-kit-guard-round2.sh` (new, D-1).
  - Verify: `tests/test-kit-guard-round2.sh`, then `tests/run.sh`, with every existing test unchanged.
  - Covers R31a, R31b, and core-verify D-5.

- [ ] T14: The round-3 re-review's L2b, L2c, L3b and D2 (core-hooks D-7: A; added at the 2026-11-17 check-in). Needs
  T13. Runs in S2e.
  - Files: `hooks/kit-guard-bash.sh` (`kx`, `cutlv`); the T9 entry in `lib/hawthorne/policy.sh` (`hw_kx`); test:
    `tests/test-kit-guard-round4.sh` (new, D-1).
  - Verify: `tests/test-kit-guard-round4.sh`, then `tests/run.sh`, with every existing test unchanged.
  - Covers R31a, R31b.

- [ ] T15: Keep N4 with the round-4 fix: the BASH_ENV residual as a known limit, T14's risk line reworded, and the
  Codex re-review (core-hooks D-9: A; added at the 2026-11-17 check-in, core-workflow D-25: A). Needs T14. Runs in S2f.
  - Files: `docs/specs/core-hooks/requirements.md` (R31a/R31b's known limit), `docs/specs/core-hooks/plan.md` (T14's
    risk line); test: `tests/test-kit-guard-round6.sh` (new, D-1). No guard code changes unless the re-review confirms a
    finding.
  - Verify: `tests/test-kit-guard-round6.sh`, then `tests/run.sh`, with every existing test unchanged.
  - Covers R31a, R31b.
  - Resumes in S2g (added at the 2026-11-18 check-in, core-hooks D-10: A, core-workflow D-26: A): widen R31a's known
    limit to what N4's bare word reaches through the environment or files, pin the R5-4 rows in
    `tests/test-kit-guard-round8.sh` (new, D-1), reword T14's risk line, and the last, capped re-review of 4bafc2d.

## Order
T1 → T2 → T3 → {T4 (needs T2), T5 (needs T3), T6 (needs T3)} → T7 → T8 → T9 (needs T6 and user-steps T2). Hawthorne
runs one foreground task at a time, so the night runs them in this order. T10 (needs T4 and T9) runs in S1b. T11
(needs T10), then T12 (needs T11), run in the daytime on 2026-11-15. T13 (needs T12) runs in S2c (D-6: A). T14 (needs T13) runs in S2e (D-7: A). T15 (needs T14) runs in S2f (D-9: A) and resumes in S2g (D-10: A).

## S1 exit criteria, and the tasks that make each one checkable
| exit criterion (campaign.md, S1) | checked by |
|---|---|
| every core-hooks task is done, and `tests/run.sh` passes with shellcheck run | T8's verify; `kit-status core-hooks --line` |
| the Stop gate, test guard and shell guard each have blocked and allowed cases on both mock kits, including Stop with a background subagent (passes) and SubagentStop with one (still blocks) | T4, T5, T6 |
| a broken guard pattern, or a guard that can't run, refuses everything and makes `kit-info health` FAIL | T6 and T4/T5 (refuses); T7 (health FAIL) |
| (D-3, no campaign criterion) an agent can't run an action script, under the shell guard or a run's guard | T6, T9 |
