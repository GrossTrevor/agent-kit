# core-verify: tasks

Stage S2, one night. Tests come first for each component, in new `tests/test-verify-*.sh` files (D-1); mock kits take
additions only. Each test file sources `tests/lib.sh`, builds its scratch repo from a copy of the core and of
`tests/mocks/web` (and `tests/mocks/workspace` where the requirement says both), and fakes tools with stubs in
`$WORK/bin`, never the real package managers or scanners. A test that needs `node` prints `# node isn't on PATH: JS
module cases NOT RUN` and runs the rest. Property cases use a fixed `RANDOM` seed and 50 cases each.

Size: about 2,300 lines with tests (an estimate from the sources' 1,000 lines, plus new tests). That doesn't fit one
night, so the campaign splits it (core-workflow D-14: A, then D-17: A into S2a T1–T11, S2b T12–T19, S2c T20–T23): T20–T23 are last because
S2a's exit criteria don't need them (see the end of this file).

Every task's last check is `tests/run.sh` (all tests plus shellcheck) with no new failures. New keys' rows go in the
D-5 fixtures (`tests/fixtures/kit-info-defaults.tsv`, `-full.tsv`), which exist once the user's one-time D-5 edit of
`tests/test-kit-info.sh` is on main.

**A mock value lands with the file it names** (reconcile, 2026-11-14). `kit-info health` FAILs on a `VERIFY_STACKS`,
`FORMATTERS` or `SCAN_RULE_PACKS` entry that doesn't resolve (R20), and `tests/test-contract.sh:80` and `:217` need
health to exit 0 on both mocks. So each such line is added by the task that creates what it names: T2 the rule pack,
T5 the workspace module, T8 the js lines, T10 the py lines.

- [ ] T1: Tests for the new keys and their health checks (R20, R38). Owns `tests/test-verify-keys.sh`. Each of the seven
  keys' default (`kit-info get`), the mock values T2 adds (the `VERIFY_STACKS`, `VERIFY_GRAPHS` and `FORMATTERS` mock
  values are checked by T5's, T7's and T9's tests, which land with them), and, on throwaway copies of the mocks, health FAIL for each of these: a
  `VERIFY_STACKS` or `FORMATTERS` entry that doesn't resolve, a missing `SCAN_RULE_PACKS` path, and a bad
  `CLIENT_EXPOSED_PREFIXES` word; and PASS when they're right. Also `kit_tool_hint`: listed by `kit-info` as defined on
  the web mock and not defined on the workspace mock, and `reinstall_hint` using the mock's hint for its synthetic
  tool and the core's hint for gitleaks (exit 3). Verify: `tests/test-verify-keys.sh` (red until T2).
- [ ] T2: The keys. Owns `lib/adapter.sh` (KA_KEYS rows, kinds as in design.md), `ADAPTER.md` (rows, and a "Stack
  modules and slots" section with the module protocol), `bin/kit-info` (the health checks), the keys' lines in the D-5
  fixtures, `tests/mocks/web/kit/rules.yml` (new: a synthetic one-rule semgrep file), and additions to
  `tests/mocks/web/kit/adapter.conf`: `SCAN_RULE_PACKS=@KIT@/kit/rules.yml`, `CLIENT_EXPOSED_PREFIXES=MOCKPUB`,
  `VALUE_RULES=demo account id|acct-[0-9]{6}`, `VALUE_ALLOW=acct-000000`; `kit_tool_hint` in `KA_FUNCTIONS`
  (D-12), with its ADAPTER.md row, and an added `kit_tool_hint` in `tests/mocks/web/kit/adapter.sh` that answers for a
  synthetic tool (`mocktool`) and exits 3 otherwise. No `VERIFY_STACKS`, `VERIFY_GRAPHS` or `FORMATTERS` line yet (see
  above). Verify: `tests/test-verify-keys.sh`, `tests/run.sh` (with `tests/test-contract.sh` unchanged and green).
- [ ] T3: Tests for the driver, runner, config and stamp, with no stacks (R1–R10, R14, R16, R8a). Owns
  `tests/test-verify-core.sh`. Cases: usage errors and running outside a git repo exit 2; summary line forms; one log per step; `-v` streams; the
  not-enabled note names `ENABLE_MARKER`; config precedence (later file, then env); [PROPERTY] R7 reserved names never set;
  unparseable lines warned; [PROPERTY] R8a; the stamp written on PASS at `VERIFY_STAMP`, atomically, through `kit_stamp_write`; with `VERIFY_STAMP` empty, no
  stamp and the gate-off note (D-11: A);
  [PROPERTY] R10 no stamp with `AGENT_VERIFY_SKIP`, on FAIL or from other modes; R14's warning and `untested:` with no
  stacks; `EXTRA_FAST_CMD` evidence and REQUIRE_TESTS. Verify: `tests/test-verify-core.sh` (red until T4).
- [ ] T4: The driver. Owns `bin/agent-verify`, `lib/verify/run.sh`, `lib/verify/config.sh`, `lib/verify/tools.sh`,
  `lib/verify/evidence.sh`. Uses core-hooks' `lib/kit-common.sh` (S1): `kit_stamp_write`, `kit_scope`, `kit_changed_source` and the other names
  in design.md's Interfaces. Help is the header (add `agent-verify` to
  AGENTS.md's `--help` list in T19). Verify: `tests/test-verify-core.sh`.
- [ ] T5: Tests for the module protocol and the graph slot (R12, R13, R15, R19, R20, R23). Owns
  `tests/test-verify-stacks.sh`, `tests/mocks/workspace/kit/stack-demo.sh` (a synthetic module: `detect`,
  `packages`, `affected`, `plan`; executable), and two additions to `tests/mocks/workspace/kit/adapter.conf`:
  `VERIFY_STACKS=@KIT@/kit/stack-demo.sh` and `VERIFY_GRAPHS=@KIT@/kit/stack-demo.sh|@KIT@/kit/stack-demo.sh`.
  Its cases include those mock values and health PASS for them. Cases: a kit module by path runs; every verb's exit 3; [PROPERTY] R20 a bad exit,
  an unknown line kind or a short `step` line fails before any step runs, with no stamp; SKIP by kind; `VERIFY_GRAPHS`
  replaces a module's graph; the default prefix graph; `--all`; [PROPERTY] R15 untested counts over random packages and
  changed files. Verify: `tests/test-verify-stacks.sh` (red until T6).
- [ ] T6: Stacks and fast/full. Owns `lib/verify/stacks.sh`, `lib/verify/modes.sh`. Verify: `tests/test-verify-stacks.sh`,
  `tests/test-verify-core.sh`.
- [ ] T7: Tests for the js module (R21, R25), against stub `npm`/`pnpm` and stub `tsc`/`eslint`/`prettier`/`biome` bins
  in the scratch repo's `node_modules/.bin`. Owns `tests/test-verify-js.sh`. Cases: package manager detection; the
  install decision (up to date, link from main in a linked worktree, tree matches lock, install step); script choice
  and npm's placeholder as `untested`; full's build, property and mutation; `JS_FAST_CMD`/`JS_FULL_CMD`; ws-graph's
  dependents and root triggers via `affected`; `deps-diff`; `format` exit 0, 1 and 3 with biome, prettier only when
  configured, and eslint flat vs legacy. Verify: `tests/test-verify-js.sh` (red until T8).
- [ ] T8: The js module. Owns `lib/stacks/js.sh`, `lib/stacks/js/ws-graph.mjs` (moved as-is), `lib/stacks/js/rules.yml`
  (moved as-is), and two additions to `tests/mocks/web/kit/adapter.conf`: `VERIFY_STACKS=js`, `FORMATTERS=js`.
  Verify: `tests/test-verify-js.sh`, `tests/run.sh` (health still exits 0 on the web mock).
- [ ] T9: Tests for the py module (R22, R25), with stub `uv`, `ruff`, `pytest`, `pyright`, `mypy`. Owns
  `tests/test-verify-py.sh`. Cases: project discovery to depth 4; the root project's trigger files; ruff and
  pyright or mypy; pytest only with tests, else `untested`; unmanaged Python code as `untested`; `scan new` on added
  lines only; `format`. Verify: `tests/test-verify-py.sh` (red until T10).
- [ ] T10: The py module. Owns `lib/stacks/py.sh`, `lib/stacks/py/rules.yml` (moved as-is), and two additions to
  `tests/mocks/web/kit/adapter.conf`: `VERIFY_STACKS=py`, `FORMATTERS=py`. Verify: `tests/test-verify-py.sh`,
  `tests/run.sh`.
- [ ] T11: The stamp against S1's Stop gate (R9, R11): S2's exit criterion. Owns `tests/test-verify-gate.sh`. On the web
  mock, and on a copy of the workspace mock with a `VERIFY_STAMP` line appended (it sets none, and D-1 keeps it that
  way), run `agent-verify fast` in a scratch repo, then core-hooks' Stop hook with a Stop payload: it passes. Then
  [PROPERTY] R11: random edits to source files block, and edits only under `docs/`, `*.md` and `.agent/` don't. A
  linked worktree's stamp is its own. Verify: `tests/test-verify-gate.sh` (needs S1 merged; green once T4 and T6 are).
- [ ] T12: Tests for the formatter hook (R24): a blocked and an allowed case on both mock kits. Owns
  `tests/test-verify-format.sh`. (No separate lint test: `hooks/kit-format-and-lint.sh` sits flat in `hooks/`, so
  `tests/run.sh` shellchecks it.) Cases: blocked: a stub formatter leaves problems, so exit 2 with "Lint errors remain" and at most
  30 lines; a broken formatter, exit 2. Allowed: clean, not claimed (exit 3), `FORMATTERS` empty, not kit-enabled,
  vendored path, file missing. R38: the hook reads its keys with `ka_val` only (no `ka_get` or
  `$(` around a key in it). Verify: `tests/test-verify-format.sh` (red until T13).
- [ ] T13: The formatter hook. Owns `hooks/kit-format-and-lint.sh` (executable), plus one entry in core-hooks'
  `hooks/kit-hooks.json`: `PostToolUse`, `Edit|Write|MultiEdit`, timeout 120, `needs: ["FORMATTERS"]` (design.md).
  Verify: `tests/test-verify-format.sh`, then `tests/run.sh` (core-hooks' registry test checks the new entry).
- [ ] T14: Tests for the scanners in `full` (R26–R31), with stub `semgrep` (records its arguments) and stub `gitleaks`.
  Owns `tests/test-verify-scan.sh`. Cases: the pack order (modules, `SCAN_RULE_PACKS`, `.semgrep/`); a missing pack
  fails; the baseline commit and untracked files; semgrep broken with the py fallback, and with none, which fails at
  "code scanner works"; gitleaks too old; values (a) to (d) with `VALUE_ALLOW` and `FAKE_IDS`; [PROPERTY] R30 no
  matched text in any output, log or report; R31 with a hidden `.env` (a non-regular file) and a template.
  Verify: `tests/test-verify-scan.sh` (red until T15).
- [ ] T15: The scanners and audit. Owns `lib/verify/scan.sh`, `lib/verify/audit.sh`. Verify: `tests/test-verify-scan.sh`.
- [ ] T16: Tests for diff and paths (R17, R32, R34): S2's exit criterion. Owns `tests/test-verify-diff.sh`. Cases: level
  NONE, LOW and RISK; the risk rules and `RISK_PATHS` labels; vendored; `deps-diff` from a module; a deleted protected
  test; untested items when the fingerprint matches, and "unknown" when it doesn't; a line added through
  `AV_ATTENTION_HOOKS` appears under Needs attention; `DIFF_CMD`; the CHANGE REPORT line; paths' sections, stamp path,
  slots and tool table on both mock kits. Verify: `tests/test-verify-diff.sh` (red until T17).
- [ ] T17: diff and paths. Owns `lib/verify/diff.sh`, `lib/verify/paths.sh`. Verify: `tests/test-verify-diff.sh`.
- [ ] T18: Tests for audit, formal and e2e (R33, R35, R36), with stub `tlc`, `docker` and a module `plan e2e`. Owns
  `tests/test-verify-modes.sh`. Cases: audit NEW vs accepted and `--accept`; formal pass and mutant-fail, a missing
  mutant, a vacuous mutant; e2e with `E2E_CMD`, with module steps, with none ("no e2e tests ran"), with compose.
  Verify: `tests/test-verify-modes.sh` (red until T19).
- [ ] T19: formal and e2e, and the docs. Owns `lib/verify/formal.sh`, `lib/verify/e2e.sh` (the S3 seam: nothing but
  `mode_e2e` and its helpers), `README.md` (layout), `AGENTS.md` (the `--help` ranges and a short agent-verify section:
  the module protocol lives in ADAPTER.md). Verify: `tests/test-verify-modes.sh`, `tests/run.sh`.
- [ ] T20: Tests for workspaces (R37; core-workflow D-8: A). Owns `tests/test-verify-workspace.sh`. On
  `tests/mocks/workspace`: the per-repo loop with changed repos only, and every repo with `--all`; labels; one summary;
  the stamp at the root equals `kit_fingerprint <root>` and matches what `kit-status --check` reads; a linked worktree
  verified alone; e2e from the root fails with its message. Verify: `tests/test-verify-workspace.sh` (red until T21).
- [ ] T21: Workspaces. Owns `lib/verify/workspace.sh`, and the call to it in `bin/agent-verify` (after T4).
  Verify: `tests/test-verify-workspace.sh`, `tests/run.sh`.
- [ ] T22: The S2 exit check, end to end. Owns `tests/test-verify-exit.sh`. In a scratch repo built from
  `tests/mocks/web`, run `fast`, `full`, `diff` and `paths` with the core's `agent-verify` and stubs, and assert: each
  summary line, the stamp read by S1's gate, js and py on only through `VERIFY_STACKS`, a package with no tests in the
  summary and the report, and no `ws-graph`, `package.json` or `pyproject` string in `bin/agent-verify` or `lib/verify/*.sh` (the
  formatter and graph are module code). Also the D-18 grep and `tests/test-clean.sh`. Verify: `tests/run.sh`.
- [ ] T23: A final read-through for kit-specific words: no kit, host, person or employer in the new files, and the
  provider's name and 12-digit numbers only in the web kit's adapter, never here. Owns nothing new; fixes go to the
  file's owner task. Verify: `tests/test-clean.sh`, `tests/run.sh`.

Dependencies: T2 needs T1 and the D-5 fixtures. T4 needs T3 and S1 (`lib/kit-common.sh`). T6 needs T5 and T4. T8 and
T10 need T6. T11 needs T6 and S1's gate. T13 needs T12 and S1's `hooks/kit-hooks.json`. T15 needs T14 and T6. T17
needs T16 and T15. T19 needs T18 and T6. T21 needs T20 and T4. T22 needs T1–T21; T23 comes last.

**Three stages (core-workflow D-17: A, 2026-11-15; this replaces D-14's two).** S2a is T1–T11, S2b is T12–T19
and S2c is T20–T23. campaign.md gives each stage its exit criteria: S2a has fast, full, the stamp, the modules and the
graph slot; S2b has diff, paths, the formatter slot, audit, formal and e2e. The rest of this paragraph is the D-14
reasoning, kept for the record. S2a's exit criteria are checkable from its
own tasks: the stamp against S1's gate (T11), fast, full, diff and paths on the web mock (T11, T16), the opt-in modules
and untested reporting (T7–T10, T5), and the formatter and graph slots (T12–T13, T5). S2b adds workspaces (T20–T21),
the end-to-end exit check (T22) and the read-through (T23). The campaign re-plan names the criteria per stage.
