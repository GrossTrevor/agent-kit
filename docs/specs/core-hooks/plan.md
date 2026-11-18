# core-hooks: plan

Stage S1 of the `core-workflow` campaign, sharing the night with `user-steps`. Input: requirements.md (R1-R46),
design.md, tasks.md (T1-T9), and the decided questions in the campaign log (D-1, D-3, D-5/D-7, D-8, D-10, D-11,
D-15). This plan keeps tasks.md's nine ids and order.

## Open questions

- **D-1 (core-hooks log, open): `tests/run.sh` fails on main today, because shellcheck now runs.** shellcheck was
  installed at 22:51 on 2026-11-14, after the last `agent-verify fast` (04:40, "NOT RUN"). When the planner ran
  `tests/run.sh` on main, 5 steps passed and the shellcheck step failed: `lib/hawthorne/session.sh:114` (SC2002),
  `lib/moab/campaign.sh:37` (SC2120) and `:216` (SC2119). This spec may not change either file. Hawthorne's
  preflight runs verify on the base (`lib/hawthorne/run.sh:193`), so S1 can't start until this is settled, and no
  task's verify below can pass. If nobody decides, S1 doesn't start. The recommendation is that the user fixes the
  three lines on main before prep. It blocks user-steps just as much: one brief covers both specs. Answer with
  `/decide core-hooks`.
- **Settled by the spec or the log, noted here so nobody asks again:**
  - *R33 against R7.* R33 says the gate exits 2 when jq is missing, "apart from R6". design.md (Stop gate, steps 1-3)
    checks `AGENT_SKIP_VERIFY_GATE` before the preamble. That is the web kit's order (`require-verify.sh:12-13`), so
    R3 parity requires it. T4 pins it: the escape hatch passes even with jq missing.
  - *AGENTS.md versus D-1.* AGENTS.md wants "a case on both sides in `tests/test-contract.sh`" for a forbidden-command
    change, and "a case in `tests/test-kit-info.sh`" for a new key. Both files are locked (core-workflow D-1). Under
    D-1, T9's cases on both sides go in `tests/test-kit-actions-forbidden.sh`. Under D-5, the key lists go in the
    fixtures.
  - *The full-kit fixture.* The adapter behind "a kit that sets every key" is written inside the locked
    `tests/test-kit-info.sh` (lines 42 onwards), so it can't set a new key. A new key's line in
    `tests/fixtures/kit-info-full.tsv` therefore carries its default: empty for T1's five keys. This also applies to
    user-steps T2's `ACTIONS_DIR` line (see the ownership section).
- **Production actions:** none (design.md, "Production actions for the user").

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is `EXTRA_FAST_CMD=tests/run.sh`:
  every `tests/test-*.sh`, then shellcheck. On main it takes about 3 minutes, `test-moab.sh` being the slow one.
  Tasks don't run `full` (scanners). The lead runs `agent-verify full` on the stage branch after T9.
- **No browser surface, so no `agent-verify e2e` task.** A hook's end-to-end test drives the script the way Claude
  Code does: a JSON payload on stdin, then a check of the exit code, the stderr and the `ask` JSON. T4-T6 test at
  that level, and T7's health probes do the same from `kit-info`.
- **Tests first, inside each task.** The test-writer writes the files listed under *tests* and commits them as
  `test(Tn): …`. The implementer then writes the *code* files and commits them as `feat(Tn): …`; `kit-status --check`
  reads those subjects. The session's test guard blocks `AGENT_IMPLEMENTER` from editing test files committed at
  HEAD. A wrong test therefore goes back to the test-writer: nobody edits around it, and no `.skip` or loosened
  assertion.
- **Order.** Hawthorne runs one foreground task at a time, so the night follows tasks.md: user-steps T1, T2, then
  T1 to T9 here, then user-steps T3. The DAG below shows only real dependencies. T4, T5 and T6 own disjoint files and
  could run in parallel. `kit-status` refuses another spec's ids, so the Task index can't list cross-spec
  dependencies. Each task states them under `deps` instead.
- **`lib/kit-common.sh` and `lib/kit-rules.sh` are frozen after T3.** If T4-T7 need a change there, they report it to
  the lead, who reopens T2 or T3 or assigns the edit explicitly. They don't edit the file.
- **Rules for every task:**
  - Any file that names a deploy or publish command, or a `.env` file, is written with Write/Edit, never through a
    command line (R46). That includes test files, `lib/kit-rules.sh` and `bin/kit-info`'s probes. Payloads are built
    inside the test (`jq -n --arg` over lines read from the file), so the session's own guard never sees them in a
    command line.
  - Commit subjects don't name those commands either.
  - Fixtures use made-up hosts and tools (`db.example.invalid`, `mockhost`, `wsctl`). Database URLs carry a user but no
    password (`postgres://app@example.invalid/app`: `tests/test-clean.sh` allows `user@` only on `example.invalid`, never a subdomain), so `full`'s secret scanner has nothing to flag. Don't work
    around a scanner hit; report it.
  - Synthetic `.env` files are created under `$WORK` at test time. None is ever committed.
  - Tests need neither the web kit's repo nor this repo's git history (AGENTS.md, Traps). Expected answers ported
    from the web kit are pinned in the test file.
  - Under `pipefail`, capture output first, then grep. Never `cmd | grep -q`.
  - Each new `tests/test-*.sh` is executable and sources `tests/lib.sh`. `tests/run.sh` runs it as `"$t"`, so a file
    without the bit fails the suite.
  - To hide `jq` or `git`, build a PATH directory of symlinks without them. Never remove the tool itself.

## Tasks

### T1: The five guard adapter keys
- `goal`: add `GUARD_PROD_RULES`, `GUARD_DESTRUCTIVE_DB`, `GUARD_LOCAL_DB_HOSTS`, `GUARD_SNAPSHOT_RULES` and
  `PROTECTED_TEST_GLOBS` (kind `a`, empty defaults), with their ADAPTER.md table, the mock values and the D-5
  fixture lines
- `requirements`: R2, R43; AGENTS.md's new-key rule, by way of D-5
- `size`: M (about 110 lines: 5 KA_KEYS rows, 7 mock lines, 10 fixture lines, about 15 in ADAPTER.md, and a test of
  about 80)
- `milestones`: none
- `verify`: `bash tests/test-kit-hooks-keys.sh && agent-verify fast`. fast runs `tests/run.sh`, where
  `test-kit-info.sh` (reading the fixtures) and `test-contract.sh` must pass unchanged
- `owns`:
  - tests (test-writer):
    - `tests/test-kit-hooks-keys.sh` (new);
    - `tests/mocks/web/kit/adapter.conf` (+5 lines) and `tests/mocks/workspace/kit/adapter.conf` (+2 lines), exactly
      as in design.md's "Mock kit additions", appended (D-1);
    - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv` (+5 lines each, empty values, in
      `KA_KEYS` order).
  - code (implementer):
    - `lib/adapter.sh`: five `KA_KEYS` rows. The suggested place is right after `GUARD_HOOK`; whatever the place, it
      must match the fixtures' order;
    - `ADAPTER.md`: the "Kit hooks" key table, and a note that the built-in lists always apply. T8 adds the prose.
- `deps` (must merge first): none in this spec. In the night, user-steps T2 comes first: it edits the same
  `lib/adapter.sh`, `ADAPTER.md`, workspace mock and fixtures.
- `risk`: medium. `lib/adapter.sh` and `ADAPTER.md` are risk paths (`adapter`). A fixture order that differs from
  `KA_KEYS` fails `test-kit-info.sh:68` and `:197`. The "adds, never replaces" check uses `ka_get` here. Its
  `kit-info guards` form belongs to T7's test.

### T2: Checkout scope, changed source and the verify stamp
- `goal`: create `lib/kit-common.sh` with `kh_adapter_ok`, `kit_scope`, `kit_config_dir`, `kit_test_edits_allowed`,
  `kit_merge_base`, `kit_base_missing_msg`, `kit_changed_source`, `kit_scope_fingerprint`,
  `kit_stamp_file|ok|write` and `KIT_CACHE_EXCLUDE`; switch `lib/common.sh` to `ka_val` with no behaviour change
- `requirements`: R13, R15, R16, R17; R39 for the `lib/common.sh` functions
- `size`: L (about 330 lines: about 130 in `lib/kit-common.sh`, 25 in `lib/common.sh`, a test of about 180). Not split,
  because scope and stamp are the one interface core-verify (S2) builds on, and `kit_stamp_ok` needs `kit_scope`. A
  split would add a serial task to a 12-task night and give no smaller interface.
- `milestones`: none
- `verify`: `bash tests/test-kit-common.sh && agent-verify fast`. `test-contract.sh` and `test-moab.sh` must pass
  unchanged (they cover the fingerprint through Hawthorne's preflight and kit-status)
- `owns`:
  - tests (test-writer): `tests/test-kit-common.sh` (new). It covers tasks.md T2's list: scope in five places on both
    mocks; changed source; the stamp formats; R17 over 30 trees with a fixed seed; and `kit-status --check` reading
    `kit_stamp_write`'s stamp as "on this exact tree".
  - code (implementer):
    - `lib/kit-common.sh` (new);
    - `lib/common.sh`, limited to: split `kc_repo_fingerprint` out of `kit_fingerprint`, and use `ka_val` in
      `kit_fingerprint`, `kc_repos` and `kc_config_name`.
- `deps` (must merge first): none.
- `risk`: high. `kit_fingerprint` feeds `kit-status --check` (`lib/status/check.sh:153,191`) and Hawthorne's
  preflight-ok (`lib/hawthorne/run.sh:202,286`). Any change in its output invalidates every stamp and every preflight.
  `kc_config_name` must still print exactly the first `REPO_CONFIG` entry.

### T3: Rule lists, protected tests, vendored paths and policy files
- `goal`: create `lib/kit-rules.sh` (the built-in arrays from design.md, and `kr_compile` filling `KR_PROD`, `KR_DB`,
  `KR_SNAP`, `KR_LOCAL_HOSTS`, `KR_ENV_EXEMPT`, `KR_TEST_GLOBS` and `KR_BAD`); add `kit_protected_test`, `kit_vendored`
  and `kit_policy_files` to `lib/kit-common.sh`
- `requirements`: R21, R22, R30 and R32 (which files apply), R35, R36, R40
- `size`: L (about 320 lines: about 120 in `lib/kit-rules.sh`, 60 more in `lib/kit-common.sh`, a test of about 150).
  Not split, because `kr_compile`'s broken-entry handling (R35, R36) covers the lines of the policy files too, so the
  compiler and `kit_policy_files` land together.
- `milestones`: none
- `verify`: `bash tests/test-kit-rules.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-kit-rules.sh` (new). It pins every built-in entry's text from design.md and
    every glob from the web kit's `lib-common.sh:205-211`, then covers tasks.md T3's list.
  - code (implementer):
    - `lib/kit-rules.sh` (new, written with the file tools: it holds the publish and migration rules);
    - `lib/kit-common.sh`: the three added functions.
- `deps` (must merge first): T1 for the keys, and T2 for `lib/kit-common.sh`.
- `risk`: high. These lists are what the guards block. A built-in entry lost or mistyped is a silent loosening, and
  D-10 approved only the move of the eight hosting rules. An ERE compiles when `[[ "" =~ $p ]]` doesn't return 2,
  with no subprocess per entry (R40).

### T4: The Stop gate
- `goal`: add `hooks/kit-require-verify.sh` (design.md's preamble, then the gate), with the web kit's 16 cases ported
  and both mocks covered
- `requirements`: R3 (the gate), R4 to R14, R33, R38; S1 exit criterion 3 for the gate
- `size`: L (about 340 lines: a hook of about 90, and a test of about 250 with 16 ported cases and the R9/R10
  properties on two mocks). Not split: it is one hook, and its cases make one test file.
- `milestones`: none
- `verify`: `bash tests/test-kit-stop-gate.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-kit-stop-gate.sh` (new). It ports the web kit's
    `scripts/test-require-verify.sh` (read only), cases 1 to 16, and the properties with `RANDOM=42`. Then it covers
    tasks.md T4's list on the web mock and on a `$WORK` copy of the workspace mock with `VERIFY_STAMP=.agent/ws-stamp`
    appended:
    - Stop with a running background subagent passes on both mocks, and SubagentStop with one still blocks;
    - with jq hidden, `stop_hook_active` passes and `AGENT_SKIP_VERIFY_GATE=1` passes;
    - the workspace mock as it stands (no `VERIFY_STAMP`) passes.
  - code (implementer): `hooks/kit-require-verify.sh` (new, executable).
- `deps` (must merge first): T2.
- `risk`: high. It decides whether any agent may stop. Wrong one way, it blocks every session in every kit-enabled
  repo; wrong the other, unverified work goes through. It isn't registered anywhere until core-install (S4), so
  tonight's own sessions are unaffected.

### T5: The test guard
- `goal`: add `hooks/kit-guard-tests.sh`, keying the implementer rule on `AGENT_IMPLEMENTER`, with both mocks covered
- `requirements`: R3 (the test guard), R18 to R25, R33, R34, R38; S1 exit criterion 3 for this guard
- `size`: M (about 200 lines: a hook of about 55, a test of about 150)
- `milestones`: none
- `verify`: `bash tests/test-kit-guard-tests.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-kit-guard-tests.sh` (new), covering tasks.md T5's list on both mocks.
  - code (implementer): `hooks/kit-guard-tests.sh` (new, executable).
- `deps` (must merge first): T3, for `kit_protected_test` and `kit_vendored` (T1's `PROTECTED_TEST_GLOBS` comes
  through T3).
- `risk`: high. It is what stops agents from loosening tests. The vendored `ask` JSON must stay byte for byte the web
  kit's (`guard-tests.sh:18-21`).

### T6: The shell guard
- `goal`: add `hooks/kit-guard-bash.sh`: the production, database, `.env`, deny-list, snapshot and action-script rules,
  fail-closed, with the parity table and both mocks covered
- `requirements`: R3 (the shell guard), R26 to R31a, R32 to R36, R38; S1 exit criteria 3 and 4 (refusing)
- `size`: L (about 420 lines: a hook of about 140, and a test of about 280 with a pinned table of at least 40
  commands). Not split, because the parity table has to run against the whole guard: half a guard can't have its
  answers pinned.
- `milestones`: none
- `verify`: `bash tests/test-kit-guard-bash.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-kit-guard-bash.sh` (new). Its commands sit in a here-document inside the file,
    written with the file tools. The parity answers are pinned from reading the web kit's `guard-bash.sh:18-109`, on a
    `$WORK` copy of the web mock with the eight `GUARD_PROD_RULES` lines from design.md appended. It covers tasks.md
    T6's list, including `cat`, `less` and `ls` of an action script being allowed (D-3).
  - code (implementer): `hooks/kit-guard-bash.sh` (new, executable). Its preamble also sources `lib/kit-rules.sh`
    through `kh_refuse`.
- `deps` (must merge first): T3. In the night, user-steps T2 first as well, for `ACTIONS_DIR`.
- `risk`: high. Once registered, it sees every Bash call on the machine. The new tightenings (a payload that isn't JSON,
  jq or git missing, a broken line, a bash error) mean a bug here refuses every command. The action-script rule runs
  before allow-commands, so nothing exempts it.

### T7: The registry, health probes and `kit-info guards`
- `goal`: add `hooks/kit-hooks.json`, give `kit-info health` the guard and hook lines and probes, and add a
  `kit-info guards` subcommand and its header line
- `requirements`: R37, R39 (the static check), R41, R42; S1 exit criterion 4 (health FAIL)
- `size`: L (about 280 lines: about 10 of JSON, 100 in `bin/kit-info`, a test of about 170). Not split: the probes,
  `guards` and the FAIL lines share `kit-info`'s new code, and the R39/R42 checks are about 40 lines.
- `milestones`: none
- `verify`: `bash tests/test-kit-hooks-health.sh && agent-verify fast`. `test-kit-info.sh`, `test-contract.sh` and
  `test-moab.sh` must pass unchanged
- `owns`:
  - tests (test-writer): `tests/test-kit-hooks-health.sh` (new), covering tasks.md T7's list. The R39 check names the
    `lib/common.sh` functions the hooks call and greps only their bodies.
  - code (implementer):
    - `hooks/kit-hooks.json` (new);
    - `bin/kit-info`: `cmd_health`'s new lines, the probes as data, `cmd_guards`, the header, and the `--help` range
      (`sed -n '3,18p'` at line 194).
- `deps` (must merge first): T4, T5, T6.
- `risk`: medium-high. `kit-info health` gates Moab's preflight (`lib/moab/stage.sh:243-244`), and existing tests
  expect exit 0 on clean mocks (`test-contract.sh:80,217`, `test-kit-info.sh:171`). A probe that fails on a clean
  adapter therefore breaks every later night. Three more cautions:
  - `kit-info` must load `lib/kit-rules.sh` and `lib/kit-common.sh` tolerantly. In "a copy of the core with
    `lib/kit-rules.sh` removed", it must print `FAIL hooks`, not die.
  - The probes' scratch directories come from `mktemp -d` under `$TMPDIR` and are deleted.
  - The probes add time to every `health` call, and `test-moab.sh` calls it often.

### T8: The docs
- `goal`: write the docs: AGENTS.md's "Kit hooks" section (and the moved `kit-info` help range), README.md's layout
  lines, and ADAPTER.md's prose on policy files, the stamp format and `GUARD_HOOK`
- `requirements`: R1 (layout, documented), R45 (the D-1 rule, written down)
- `size`: M (about 90 lines, docs only, so no test-writer step)
- `milestones`: none
- `verify`: `bash tests/test-clean.sh && agent-verify fast`. Its output must show `ok - shellcheck` and no "NOT RUN"
  line (S1 exit criterion 1)
- `owns`:
  - code (implementer):
    - `AGENTS.md`;
    - `README.md`: the layout lines for `hooks/kit-*.sh`, `lib/kit-*.sh` and `hooks/kit-hooks.json`;
    - `ADAPTER.md`: the prose only, after T1's table.
- `deps` (must merge first): T7.
- `risk`: low. Docs only, though `ADAPTER.md` is a risk path and shows under the diff's "Needs attention".
  `README.md` and `ADAPTER.md` are edited again by user-steps T3 after this task.

### T9: The action-script entry in Hawthorne's forbidden list
- `goal`: add one core `HW_FORBIDDEN` entry, "running a user action script", built from `ka_val ACTIONS_DIR` with
  `hw_glob_ere` and `HW_C`, so that a run refuses the forms T6 refuses
- `requirements`: R31b (core-workflow D-3: A, approved up front)
- `size`: M (about 130 lines: about 8 in `policy.sh`, a test of about 120)
- `milestones`: none
- `verify`: `bash tests/test-kit-actions-forbidden.sh && agent-verify fast`. `test-contract.sh` and `test-moab.sh`
  must pass unchanged
- `owns`:
  - tests (test-writer): `tests/test-kit-actions-forbidden.sh` (new), with cases on both sides, on both mocks (web:
    `.agent/actions`; workspace: `.agent/for-you`):
    - `kit-info forbidden` lists the entry as `core`;
    - `hooks/hawthorne-guard.sh`, driven as `test-contract.sh` drives it, blocks `bash`, `sh`, `source`, `.` and the
      path itself, relative and absolute;
    - `cat` and `ls` of the file are allowed, and so is a commit message that only mentions the path.
  - code (implementer): `lib/hawthorne/policy.sh`, one entry before `HW_CORE_N` (line 57) so that it lists as `core`,
    and left out when `ACTIONS_DIR` is empty. Nothing else in `lib/hawthorne/`.
- `deps` (must merge first): T6, for the same forms. In the night, user-steps T2 first as well, and per tasks.md this
  runs after T8.
- `risk`: high. It changes what a run may never do (the `policy` risk path), approved only for this one entry. The
  entry must keep commit messages that mention the path passing (`HW_C`). `hawthorne-guard.sh` sources this file on
  every call, so it uses `ka_val` and no subshell.

### T10: Review fixes found after S1 (core-workflow D-18)
Added at the 2026-11-15 check-in, by the user's choice (core-workflow D-18: A). S1's 9 tasks merged on
`ship/core-workflow-s1-core-hooks`, but two defects there break this spec's own requirements, and the night ran out
before the review. This task fixes them. Because it runs, Hawthorne's wrap-up runs after it (full verify, change
report, review, verifier). It runs as stage S1b, stacked on S1's branch.
- `goal`: (a) the Stop gate fails closed when `kit_changed_source` fails: `hooks/kit-require-verify.sh:52` takes
  `changed=$(kit_changed_source …)` and ignores its status, so an error gives an empty list and `exit 0`. It must
  block (exit 2, naming the cause and ending with `kit-info health`), as R33 says for the gate's own code failing.
  (b) T9's `HW_FORBIDDEN` entry refuses the forms the shell guard (T6) refuses, including options between the shell
  and the path (`bash -x <file>`, `sh -e <file>`, `bash --norc <file>`). T6 matches them with
  `(-[^[:space:];&|]*[[:space:]]+)*` in `hooks/kit-guard-bash.sh`; T9's entry doesn't.
- `requirements`: R4, R33 (a); R31a, R31b (b). No new requirement, key or command.
- `size`: S (about 10 lines of code, a test of about 120)
- `milestones`: none
- `verify`: `bash tests/test-kit-review-fixes.sh && agent-verify fast`. `test-contract.sh`, `test-moab.sh` and S1's
  `tests/test-kit-*.sh` files must pass unchanged
- `owns`:
  - tests (test-writer): `tests/test-kit-review-fixes.sh` (new, D-1), on both mocks:
    - (a) with `kit_changed_source` made to fail (a stub `git` on PATH that fails only for the calls it makes, or an
      unreadable repo), Stop and SubagentStop exit 2 with the cause on stderr. A clean checkout still exits 0, and so
      does `stop_hook_active: true` (R6);
    - (b) `hooks/hawthorne-guard.sh`, driven as `test-contract.sh` drives it, and `kit-info forbidden` block
      `bash -x`, `sh -e`, `bash --norc` and `bash -x -e` on a file under `ACTIONS_DIR` (relative and absolute),
      while `cat`, `ls` and a commit message mentioning the path stay allowed.
  - code (implementer): `hooks/kit-require-verify.sh` (the line 52 call only) and the one T9 entry in
    `lib/hawthorne/policy.sh`. Nothing else in `lib/hawthorne/`.
- `deps` (must merge first): T4, T9.
- `risk`: high. It changes a guard and what a run may never do (the `hooks` and `policy` risk paths). Both changes
  only tighten (they refuse more), D-3's approval covers the entry, and R33 covers the gate. Keep `ka_val` and no new
  subshell per key.

### T11: The three confirmed findings left open by S1b's review (core-workflow D-19)
Added at the 2026-11-15 afternoon check-in, by the user's choice (core-workflow D-19: A, D-20: C). The user runs it
in the daytime with `/web-ship core-hooks` on `ship/core-hooks`, which starts at S1b's tip (c7e05cf). Review:
`.agent/review/ship/core-workflow-s1b-core-hooks.md`; repros beside it (`repro-d2-changed-source.sh`,
`repro-guards.sh` sections F2 and F3).
- `goal`:
  (a) core-hooks D-2: `kit_changed_source` returns non-zero when any git call it makes fails. In `kc_repo_changed`
  (`lib/kit-common.sh`), a failing `git status` is lost today: the `{ …; if …; }` group takes the `if`'s status, and
  the pipeline's status is the last loop's. At a workspace root, the loop over `kc_repos` reads process substitutions
  and ends in `return 0`. Both paths must propagate the failure. Then T10's check at `hooks/kit-require-verify.sh:52`
  blocks on them with no change there.
  (b) F2: in `kr__policy` (`lib/kit-rules.sh`), a policy file that exists but can't be read goes to `KR_BAD`
  ("<file> can't be read"), so the shell guard refuses every command and `kit-info health` FAILs (R36, R37). Today
  `done < "$f"` fails, bash prints "Permission denied", and the file's rules are skipped.
  (c) F3: T9's entry in `lib/hawthorne/policy.sh` stops treating any `-…c` option as a shell's `-c`. `HW_C`'s
  alternative `(^|[[:space:]])-[a-z]*c[[:space:]]+` is right for the other entries, so it stays. This one entry
  uses its own command position, `HW_C` with that alternative written as `(bash|sh)[[:space:]]+-[a-z]*c[[:space:]]+`.
  `ls -lc <dir>/` and `wc -c <file>` then pass, and `bash -c '<file>'` still refuses.
- `requirements`: R4, R33 (a); R36, R37 (b); R31b (c). No new key or command.
- `size`: S (about 25 lines of code, a test of about 150)
- `milestones`: none
- `verify`: `bash tests/test-kit-fail-closed.sh && agent-verify fast`. Every existing `tests/test-*.sh` passes
  unchanged, `test-contract.sh`, `test-moab.sh` and S1's and S1b's `tests/test-kit-*.sh` included.
- `owns`:
  - tests (test-writer): `tests/test-kit-fail-closed.sh` (new, D-1). Model the repro scripts, on both mocks:
    - (a) a stub `git` on PATH that fails only `status`. On the base branch (no `git diff` call), Stop and
      SubagentStop exit 2 naming the cause and `kit-info health`. At the workspace mock's root, the stub fails only for
      one repo (match on `-C <that repo>`), and the gate exits 2 too. `kit_changed_source` itself returns non-zero in
      both cases. A clean tree with a working git still exits 0, and so does `stop_hook_active: true` (R6);
    - (b) a deny-commands file at mode 000, in the repo's config dir and in `.agent/`, and an allow-commands file at mode
      000: `true` refuses with the file named, and `kit-info health` exits 1 with a FAIL line naming it. Skip with a
      `# SKIP` line, not a pass, when the test runs as root (mode 000 is readable then);
    - (c) `hooks/hawthorne-guard.sh`, driven as `test-contract.sh` drives it, and `kit-info forbidden` allow
      `ls -lc <ACTIONS_DIR>/`, `wc -c <file>` and `ls -ltc <file>`, while `bash -c '<file>'`, `sh -c "<file>"`,
      `bash -xc '<file>'` and every T9 and T10 blocked form still refuse.
  - code (implementer): `lib/kit-common.sh` (`kc_repo_changed`, `kit_changed_source` only), `lib/kit-rules.sh`
    (`kr__policy` only), and the one T9 entry in `lib/hawthorne/policy.sh`. Nothing else in `lib/hawthorne/`.
- `deps` (must merge first): T10.
- `risk`: high (`hooks`, `policy` risk paths). (a) and (b) only tighten. (c) loosens one entry of a run's forbidden
  list for reads only, which D-19 approves. Its test keeps every blocked form from T9 and T10. `kit_changed_source` is
  on the Stop gate's path (its only caller, `hooks/kit-require-verify.sh:52-53`), so no new subshell per repo beyond
  what it runs today.

### T12: Tightenings past web-kit parity (core-workflow D-19)
Added with T11, same check-in. These are the two review briefs that went past the spec, approved as R31a/R31b's new
forms and R3a. They come from `docs/proposals/core-hooks-review.md`, the "dropped-candidate probes" and "Codex P1s"
sections of `repro-guards.sh`.
- `goal`:
  (a) Action scripts, in the shell guard (`hooks/kit-guard-bash.sh`, section 0): refuse a script run after `cd` into
  `ACTIONS_DIR` in the same command, a script named relative to the payload's cwd when that cwd is inside
  `ACTIONS_DIR` (resolved against the repo root, the workspace root and as an absolute path, as R31a matches), and a
  script's bare path behind `env`, `exec`, `nohup` or `timeout <n>`. In the run guard (T9's entry in
  `lib/hawthorne/policy.sh`): the `cd <dir> && …` / `cd <dir>; …` form. The run guard has no cwd, so the cwd form
  stays out of it (R31b).
  (b) R3a, in the shell guard (section 2): `url_host` checks every database URL on every line, not the last one
  `^.*` lands on. Any non-local one refuses unless an allow-commands line exempts the command, as today.
  (c) R3a, in the shell guard (section 3): the `creating` exemption no longer passes the whole command. The
  template-copy clause (`cp <template> <env file>`) is replaced like the other exemptions (`kg_sub … 'X'`) before the
  `envref` check, so only its own two operands are exempt.
- `requirements`: R31a, R31b (a); R3, R3a (b, c). No new key or command.
- `size`: S (about 35 lines of code, a test of about 180)
- `milestones`: none
- `verify`: `bash tests/test-kit-guard-tighten.sh && agent-verify fast`, with every existing `tests/test-*.sh`
  unchanged. T6's parity table (`tests/test-kit-guard-bash.sh`) still passes: `cp .env.example .env` and
  `[ -f .env ] || cp .env.example .env` are 0, and `cp .env .env.backup` is 2.
- `owns`:
  - tests (test-writer): `tests/test-kit-guard-tighten.sh` (new, D-1), on both mocks, written with the file tools
    (R46):
    - (a) blocked: `cd <dir> && bash 01-x.sh`, `cd <dir>; ./01-x.sh`, `cd <abs dir> && sh -x 01-x.sh`; with the
      payload's cwd inside `ACTIONS_DIR`: `bash 01-x.sh`, `./01-x.sh`, `source 01-x.sh`; `env FOO=1 <file>`,
      `exec <file>`, `nohup <file>`, `timeout 5 <file>`. The run guard and `kit-info forbidden` refuse the `cd` forms.
      Allowed: with the cwd inside, `cat 01-x.sh`, `ls`, `less 01-x.sh`; `cd <dir> && ls`; `cd <dir> && cat 01-x.sh`;
      a commit message that names the `cd` form;
    - (b) blocked: a non-local URL followed by a local one on the same line, and on separate lines of one command.
      Allowed: two local URLs; the non-local form with an allow-commands line;
    - (c) blocked: `cp .env.example .env && cat .env`, `cp .env.sample .env.local; source .env`. Allowed: the three
      parity answers above, and `cp .env.example .env && cat .env.example`.
  - code (implementer): `hooks/kit-guard-bash.sh` (sections 0, 2 and 3 only) and the one T9 entry in
    `lib/hawthorne/policy.sh`.
- `deps` (must merge first): T11 (the same policy.sh entry).
- `risk`: high (`hooks`, `policy` risk paths). Only tightens. Risk of false positives on reads from inside
  `ACTIONS_DIR`, which the allowed cases pin. core-install's MIGRATION.md must list R3a's two answers as changes from
  the web kit.

### T13: The round-2 review's N1-N4, and `cfg_get` reads `export` lines (core-hooks D-6, core-verify D-5)
Added at the 2026-11-16 check-in; runs in S2c. N1-N4 are the confirmed findings in `.agent/review/ship/core-hooks.md`
(round 2, "Findings"), each with its fix; their cases are in `.agent/review/ship/core-hooks/repro-round2.sh`. That
file sits in the main checkout's `.agent/`, so copy the cases into the new test rather than calling it.
- `goal`:
  (a) N1, both guards (`hooks/kit-guard-bash.sh`'s `cutre`, `lib/hawthorne/policy.sh`'s `hw_seg`): a `)` ends the
  cd form only when it closes a subshell that the cd itself opened (`(cd …)`), and a cd right after `(` isn't a later cd.
  (b) N2, both guards: only a later cd that can leave the directory ends the cd form, meaning a target starting with
  `/`, `~`, `-` or `..`, or a bare `cd`. `cd sub`, `cd .` and `cd ./x` stay inside. Multi-line commands too.
  (c) N3: a script inside a `( … )` or `{ …; }` group after the cd, or with the cwd inside `ACTIONS_DIR`, refuses in
  both guards (`[({][[:space:]]*` before `hw_kw${hw_kx}`; `{` added to `kpm`).
  (d) N4, an over-block: a shell's `-c` with an unquoted word is code, not a script name, so `bash -c ls` from inside
  `ACTIONS_DIR` and `cd <dir> && bash -c ls` pass. The unquoted alternative of `kx`/`hw_kx` takes only options
  without `c`, as the quoted one already does.
  (e) core-verify D-5: `cfg_get` (`lib/common.sh`) parses as `av_load_config`/`av_cfg_value` do
  (`lib/verify/config.sh`): an optional `export ` prefix, `"…"` and `'…'` kept whole, and otherwise a trailing
  ` # comment` and trailing space dropped. An environment variable still wins, and it still never sources anything.
- `requirements`: R31a, R31b (a-d); the gate and the driver agree on config (core-verify design.md, D-1, D-5) (e).
  No new key or command.
- `size`: S (about 25 lines of code, a test of about 150)
- `milestones`: none
- `verify`: `bash tests/test-kit-guard-round2.sh && agent-verify fast`, with every existing `tests/test-*.sh`
  unchanged; `.agent/review/ship/core-hooks/repro-round2.sh` prints `# fails 0`, and
  `.agent/review/ship/core-workflow-s2a-core-verify/r5-export-line-disagrees.sh` prints `RESULT: agree` (both run by
  the lead from the main checkout against the stage branch).
- `owns`:
  - tests (test-writer): `tests/test-kit-guard-round2.sh` (new, D-1), on both mocks, written with the file tools (R46):
    - blocked, in both guards: every N1, N2 and N3 FAIL row in `repro-round2.sh`, including the multi-line N2 form;
    - allowed: the N4 rows (`bash -c ls` and `sh -c pwd` with the cwd inside, `cd <dir> && bash -c ls`), and the
      repro's controls, among them G3's `(cd <dir> && ls) && bash tools/build.sh`. `bash --norc 01-x.sh` still refuses;
    - `cfg_get` with `export KEY=v`, `KEY="a # b"`, `KEY='x'`, `KEY=v   # note` and trailing spaces gives the same
      value as `av_load_config` (the `r5` shape, with `BASE_BRANCH` and `PROTECTED_TESTS`), and an environment
      variable still wins.
  - code (implementer): `hooks/kit-guard-bash.sh` (`cutre`, `kpm`, `kx` only), the T9 entry in
    `lib/hawthorne/policy.sh` (`hw_seg`, `hw_kx` and the cd alternative only), and `cfg_get` in `lib/common.sh`.
- `deps` (must merge first): T12 (the same lines).
- `risk`: high (`hooks`, `policy` risk paths). (a)-(c) tighten and (d) undoes an over-block, so nothing passes that
  main at 2040097 refused. If a locked test asserts the old behaviour, park with a brief, as core-verify T24 did
  (core-verify D-7). (e) changes what the Stop gate and guards read for `BASE_BRANCH`, `PROTECTED_TESTS` and
  `VENDORED_PATHS` only for configs with `export` lines, quotes or trailing space.

### T14: The round-3 re-review's L2b, L2c, L3b and D2 (core-hooks D-7: A)
Added at the 2026-11-17 check-in; runs in S2e. The findings are in `.agent/review/ship/core-workflow-s2c-core-hooks.md`
("Round 3 re-review (9ac1151)"), their cases in `.agent/review/ship/core-workflow-s2c-core-hooks/repro-rereview.sh`,
and a fix that passes every guard suite on a scratch copy in `fix-sketch.pl` next to it. Those files sit in the main
checkout's `.agent/`, so copy the cases into the new test rather than calling them.
- `goal`:
  (a) L2b, both guards (`kx` in `hooks/kit-guard-bash.sh`, `hw_kx` in `lib/hawthorne/policy.sh`): options after a
  shell's `-c` (`bash -c -- ./01-x.sh`, `bash -c - …`, `sh -c -e …`) are skipped before the code is read.
  (b) L2c, both guards: a shell's `-c` code passes only when it is a plain word (N4's `bash -c ls`, `sh -c pwd`).
  Code that starts with anything else, or a word followed by `\ = $ < > ` { (` or a quote that goes on, or a shell or
  wrapper word (`bash sh source exec env eval command builtin nohup time timeout sudo xargs`), refuses. This replaces
  the list of script spellings that 9ac1151 added.
  (c) L3b and D2, the shell guard (`cutlv`): a bare `cd` ends the cd form at once only after `;`, a newline, the start
  or the cd form's own `&&`. After any other `&&` or `||` it can be skipped, so it ends the cd form only where main
  did, and never before a `)`.
- `requirements`: R31a, R31b. No new key or command.
- `size`: S (about 3 changed lines of code, a test of about 100)
- `milestones`: none
- `verify`: `bash tests/test-kit-guard-round4.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-kit-guard-round4.sh` (new, D-1), on both mocks, written with the file tools (R46):
    - blocked, in both guards (the shell guard only for L3b): every FAIL row of `repro-rereview.sh`;
    - allowed: the N4 rows (`bash -c ls`, `sh -c pwd` with the cwd inside, `cd <dir> && bash -c ls`) and the repro's
      controls; `bash -c 'bash --version'` may refuse (a known over-block, Codex P2);
    - D2: `cd .agent/actions && (true; cd); bash 01-x.sh` gives the same answer in both guards (refused).
  - code (implementer): `hooks/kit-guard-bash.sh` (`kx`, `cutlv` only), the T9 entry in `lib/hawthorne/policy.sh`
    (`hw_kx` only).
- `deps` (must merge first): T13 (the same lines).
- `risk`: high (`hooks`, `policy` risk paths). Tightens only: compared with main before T13 (fdf621c), the lead runs
  `.agent/review/ship/core-workflow-s2c-core-hooks/decision-diff.sh` and the only loosenings left are the N4 rows
  (4 decisions on corpus.txt: `bash -c ls` with the cwd inside `ACTIONS_DIR`) and the known limit recorded under R31a/R31b (a bare `-c` word reaching `BASH_ENV`/`ENV`, `PATH`, exported
  functions or build files; D-10), and nothing else.
  The lead also checks that `repro-rereview.sh`, `repro-round3.sh` and `.agent/review/ship/core-hooks/repro-round2.sh`
  print `# fails 0` against the stage branch. If a locked test asserts the old behaviour, park with a brief.

### T15: Keep N4 with the round-4 fix: the BASH_ENV residual as a known limit, and the re-review (core-hooks D-9: A)
Added at the 2026-11-17 check-in (core-workflow D-25: A); runs in S2f, from main. The round-4 fix (fix-sketch5,
08189b7: `-c` code as one bare word that ends the command, BASH_ENV/ENV assignments refuse, a narrower bare-cd cut) is
already on main with `tests/test-kit-guard-round5.sh`. The residual is in
`.agent/review/ship/core-workflow-s2e-core-hooks/probe-resid-fix.out`; copy its cases into the new test.
- `goal`:
  (a) Record the known limit in requirements.md under R31a/R31b: a command that sets BASH_ENV (or ENV) in a form the
  guard can't read as an assignment (`declare -x`, `read`, an escaped or quoted name) and then runs a shell's `-c` from
  inside ACTIONS_DIR can run an action script. Main before T13 (fdf621c) let `export BASH_ENV=…; bash -c ls` through
  without a cd; the guards are a tripwire (D-6).
  (b) Reword T14's risk line: compared with fdf621c, the loosenings are the N4 rows plus the recorded BASH_ENV
  residual, and nothing else.
  (c) The wrap-up re-reviews T13, T14 and the round-4 fix with the Codex second opinion. A confirmed new finding that
  isn't the recorded residual is fixed in this task if it tightens only; otherwise park with a brief.
  Added at the 2026-11-18 check-in (core-workflow D-26: A); (a) to (c) ran in S2f, and the rest runs in S2g:
  (d) D-10: A. Widen R31a's known limit (and its R31b mention) to what N4's bare `-c` word reaches through the
  environment or files: BASH_ENV/ENV, PATH with `.` or an empty entry, `export -f` or `set -a` functions, and build
  files such as a Makefile. fdf621c let the same commands through without the `-c`. Reword T14's risk line: the N4
  rows plus that limit, and nothing else. Pin the R5-4 rows and repro-round5.sh's open rows as known-limit cases.
  (e) The last S2 re-review (D-26: A) of the round-5 fix (4bafc2d) and (d), with the Codex second opinion. A confirmed
  finding that tightens only is fixed in this task with a case in the new test; anything else is filed as a brief for
  after the campaign. The round's own fixes get no further re-review.
- `requirements`: R31a, R31b. No new key or command.
- `size`: S (docs about 10 lines, a test of about 80)
- `milestones`: none
- `verify`: `bash tests/test-kit-guard-round6.sh && bash tests/test-kit-guard-round8.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-kit-guard-round6.sh` (new, D-1), on both mocks, written with the file tools (R46):
    - pins the residual as known: the four `probe-resid-fix.out` spellings are allowed today (a known-limit case, named
      as such, so a later fix flips it on purpose);
    - blocked, in both guards: `BASH_ENV=…` and `export BASH_ENV=…` / `ENV=…` before a `-c`, and every FAIL row of
      `repro-round4.sh`;
    - allowed: the N4 rows (`bash -c ls`, `sh -c pwd` with the cwd inside, `cd <dir> && bash -c ls`).
  - tests for (d) and (e) (test-writer): `tests/test-kit-guard-round8.sh` (new, D-1; `round7` is S2f's), on both mocks,
    written with the file tools (R46): the R5-4 rows and repro-round5.sh's open rows pinned as the known limit (named
    as such), R5-1 to R5-3 still blocked in both guards, the N4 rows still allowed, and a case per fixed (e) finding.
  - code (implementer): `docs/specs/core-hooks/requirements.md` (the known-limit note), `docs/specs/core-hooks/plan.md`
    (T14's risk line). `hooks/kit-guard-bash.sh` and `lib/hawthorne/policy.sh` only for a confirmed re-review finding.
- `deps` (must merge first): T14 (done in S2e).
- `risk`: high (`hooks`, `policy` risk paths) only if the re-review leads to a code change; otherwise docs and a test.
  The lead checks that `repro-round2.sh`, `repro-rereview.sh`, `repro-round3.sh` and `repro-round4.sh` print
  `# fails 0` against the stage branch.

## Ownership shared with user-steps (for the lead to reconcile)

Within this spec, no two tasks own the same file, except `lib/kit-common.sh` (T2, then T3, serial: T3 depends on T2)
and `ADAPTER.md` (T1's table, then T8's prose, serial). Across the two specs, these files are shared. The order the
night runs in (user-steps T1, T2, then core-hooks T1-T9, then user-steps T3) settles them only while tasks run one
at a time:

| file | user-steps | core-hooks | note |
|---|---|---|---|
| `lib/adapter.sh` | T2 (`ACTIONS_DIR` row) | T1 (five rows) | adjacent `KA_KEYS` rows; the fixtures must follow the final order |
| `ADAPTER.md` | T2 (key row), T3 (template paragraph) | T1 (Kit hooks table), T8 (prose) | four edits by two specs, in the order us-T2, ch-T1, ch-T8, us-T3 |
| `README.md` | T3 (`lib/steps.sh` in the layout list) | T8 (`hooks/kit-*.sh`, `lib/kit-*.sh`, `hooks/kit-hooks.json`) | the same list: adjacent lines |
| `tests/mocks/workspace/kit/adapter.conf` | T2 (+`ACTIONS_DIR`) | T1 (+2 lines) | both append at the end |
| `tests/fixtures/kit-info-defaults.tsv`, `kit-info-full.tsv` | T2 | T1 | in `KA_KEYS` order. user-steps T2 plans "a set value" for `ACTIONS_DIR` in the full fixture, but the full kit's adapter is written inside the locked `test-kit-info.sh` and can't set it. The line must be its default, `.agent/actions`, or `test-kit-info.sh:197` fails. Worth telling that planner |
| `lib/hawthorne/` | T3 (`report.sh`) | T9 (`policy.sh`) | different files. Both specs call their change the only one in `lib/hawthorne/`, while campaign.md says "no behaviour change to Hawthorne" apart from D-3's entry. Whether user-steps T3's report change is covered there is for that plan |
| `tests/test-contract.sh` | T3 copies its setup | T9 drives `hawthorne-guard.sh` the same way | neither edits it (D-1) |

Not shared: `rules/CORE-RULES.md`, `templates/morning-actions.txt` and `skills/*/SKILL.md` (user-steps only);
`AGENTS.md`, `bin/kit-info`, `hooks/kit-*` and `lib/kit-*.sh` (core-hooks only). Test files don't collide either:
user-steps uses `tests/test-steps*.sh`, and this spec uses `tests/test-kit-*.sh`. user-steps T3's Hawthorne harness
runs after T9, so it already has the action-script entry: its stub lead must not run a file under `ACTIONS_DIR`.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | - | The five guard adapter keys, ADAPTER.md table, mock values, D-5 fixtures |
| T2 | L | - | - | lib/kit-common.sh: scope, changed source, verify stamp; lib/common.sh on ka_val |
| T3 | L | T1,T2 | - | lib/kit-rules.sh and protected tests, vendored paths, policy files |
| T4 | L | T2 | - | The Stop gate, hooks/kit-require-verify.sh |
| T5 | M | T3 | - | The test guard, hooks/kit-guard-tests.sh |
| T6 | L | T3 | - | The shell guard, hooks/kit-guard-bash.sh |
| T7 | L | T4,T5,T6 | - | hooks/kit-hooks.json, kit-info health probes and kit-info guards |
| T8 | M | T7 | - | Docs: AGENTS.md, README.md, ADAPTER.md prose |
| T9 | M | T6 | - | Hawthorne forbidden-list entry for action scripts (D-3) |
| T10 | S | T4,T9 | - | Review fixes: Stop gate fails closed on a changed-source error; T9's entry refuses shell flags (D-18) |
| T11 | S | T10 | - | S1b review: changed-source git failures propagate (D-2), unreadable policy file refuses (F2), reads with `-…c` pass (F3) (D-19) |
| T12 | S | T11 | - | Past parity: action scripts via `cd`, cwd and wrappers; every DB URL; the template copy exempts only itself (D-19) |
| T13 | S | T12 | - | Round-2 review N1-N4 in both guards (D-6); `cfg_get` reads `export` lines as the driver does (core-verify D-5) |
| T14 | S | T13 | - | Round-3 re-review L2b, L2c, L3b, D2: `-c` code only as a plain word; a skippable bare `cd` (D-7) |
| T15 | S | T14 | - | Keep N4 with the round-4 fix: BASH_ENV residual as a known limit, T14's risk line, Codex re-review (D-9); the wider known limit (D-10) and the last re-review in S2g (D-26) |

```mermaid
graph LR
  US2["user-steps T2 (ACTIONS_DIR)"] -.-> T1
  US2 -.-> T6
  US2 -.-> T9
  T1 --> T3
  T2 --> T3
  T2 --> T4
  T3 --> T5
  T3 --> T6
  T4 --> T7
  T5 --> T7
  T6 --> T7
  T7 --> T8
  T6 --> T9
  T4 --> T10
  T9 --> T10
  T10 --> T11
  T11 --> T12
  T12 --> T13
  T13 --> T14
  T14 --> T15
  T8 -.-> US3["user-steps T3"]
  T9 -.-> US3
```
