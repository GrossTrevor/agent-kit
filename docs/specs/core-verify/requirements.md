# core-verify: agent-verify moves into the core, with stack modules

Campaign `core-workflow`, stage S2. Follows `docs/specs/core-workflow/specs-brief.md` (row core-verify).

**Decided** (the briefs in `questions-core-verify.md` were filed; all answered A on 2026-11-14):
- core-workflow D-5 (was Q-A): new keys go in `tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv`, after
  the user's one-time edit of `tests/test-kit-info.sh` before S1.
- core-workflow D-8 (was Q-B): workspaces are supported in S2, with one stamp at the workspace root; a linked worktree
  is verified alone, with its own stamp.
- core-workflow D-9 (was Q-C): stack modules are child processes speaking a line protocol.
- core-verify D-1 (was Q-D): a repo's verify config is parsed, never sourced.

Decided at the reconcile (core-workflow log, 2026-11-14):
- core-workflow D-11 (A): with `VERIFY_STAMP` empty, agent-verify writes no stamp and the Stop gate is off (R9).
- core-workflow D-12 (A): a kit's install hints come from the adapter function `kit_tool_hint`, not a key (R5). This
  spec registers the function (T2), because agent-verify needs it in S2; core-install's `kit-info tools` uses it in S4.
- core-workflow D-14 (A): this spec runs as two stages, S2a (T1-T19) and S2b (T20-T23).

## Context

**The problem.** `agent-verify` is the definition of done in every kit-enabled repo, but it lives in the web kit
(`lib/verify`, `lib/vlib/{common,modes,js,py}.sh`, `lib/tools/ws-graph.mjs`, `lib/hooks/format-and-lint.sh`,
`lib/semgrep/`, about 1,000 lines). Another kit has to copy it or do without, and fixes land in one kit only. About
two-thirds of it is generic: the driver, the step runner, the stamp, test evidence, the scanners' engine, and the
`diff`, `audit`, `paths` and `formal` modes. The JS and Python checks aren't web-only, but they aren't universal
either (INBOX item 12; D-21).

**Who it's for.**
- *Agents* (implementer, verifier, a Hawthorne lead) run `agent-verify fast|full|diff` as their definition of done. The
  output, the summary lines and the files they read must not change under them.
- *Kit authors* (the web kit, the work kit) turn stacks on and fill slots through the adapter. A kit's own stack (the
  work kit's build tool, D-21) is a module the kit ships. It is never a fork of the driver.
- *The user* reads hand-offs whose first lines come from the change report's "Needs attention". Untested work must show
  up there, and never pass quietly.

**Why now.** S2 of the campaign. S1 moves the Stop gate (core-hooks), which reads the stamp this spec writes. S3
(capability-slots, core-pipeline) builds the e2e slot on top of this driver and templates the `/verify` skill from its
modes.

## Requirements

### The command and its modes
- R1. THE core SHALL provide `bin/agent-verify` with the web kit's modes and flags: `fast [--all] [-v]`,
  `full [--all] [-v]`, `e2e [filter]`, `formal [model]`, `diff`, `audit [--accept]`, `paths`, and `-h|--help`. Exit codes
  are 0 on pass, 1 on fail, 2 on a usage error (D-19: the name stays).
- R2. WHEN a mode finishes, THE driver SHALL print exactly one summary line in the web kit's form: `VERIFY <mode>: PASS
  (<n> steps)` or `VERIFY <mode>: PASS (nothing to check)`, `VERIFY <mode>: FAIL — at "<label>"`, `VERIFY diff: report
  written`, `AUDIT: …`. The adapter's default `VERIFY_PASS_REGEX` and `VERIFY_LINE_REGEX` SHALL match the PASS and FAIL summary lines unchanged (not the `diff` or `audit` lines; D-12).
- R3. WHILE a step runs, THE driver SHALL write its output to `.agent/logs/<mode>-<NN>-<label>.log` and print one line per
  step (`ok`, `WARN` or `FAIL` with the log's last 40 lines and its path). With `-v` it SHALL stream the output instead.
- R4. WHEN `agent-verify` runs outside a kit-enabled root, THE driver SHALL still run, and SHALL print a note naming the
  adapter's `ENABLE_MARKER` and `ENABLE_HINT` rather than a kit's own file name or script.
- R5. THE driver's help, notes and hints SHALL name no kit, host, person or employer. Install hints SHALL come from the
  core's generic hints, overridden per tool by the adapter function `kit_tool_hint <tool>` (run with `ka_call`; exit
  3 means it isn't the kit's tool, and the core's hint is used). No hook asks it.

### Config
- R6. THE driver SHALL read a repo's config from the adapter's `REPO_CONFIG` files in order, with later files winning
  and an environment variable of the same name winning over both, as ADAPTER.md documents and `cfg_get` does. It is
  parsed, never sourced (core-verify D-1: A).
- R7. [PROPERTY] IF a config line would set `PATH`, `HOME`, `IFS`, `ENV`, `BASH_ENV`, `CDPATH`, `SHELLOPTS`, `PS4`, or a
  name starting `BASH_` or `LD_`, THEN THE driver SHALL ignore it with a warning naming the file and line. No config file
  can change which programs the driver runs.
- R8. THE repo config keys the web kit documents SHALL keep their names and meaning: `BASE_BRANCH`, `SPECS_DIR`, `SKIP`,
  `REQUIRE_TESTS`, `TEST_EVIDENCE_REGEX`, `EXTRA_FAST_CMD`, `ENV_FALLBACK_FROM`, `E2E_COMPOSE`, `E2E_CMD`, `RISK_PATHS`,
  `DIFF_CMD`, `PROTECTED_TESTS`, `VENDORED_PATHS`, `FAKE_IDS`, `IDENTIFIER_PATTERNS`, and the stack modules' `JS_FAST_CMD`,
  `JS_FULL_CMD`, `INSTALL_CMD` and `RUFF_SECURITY_RULES`. A repo's existing config needs no edit.
- R8a. [PROPERTY] WHEN a name is in `SKIP` or `AGENT_VERIFY_SKIP`, THE driver SHALL run no step of a kind that maps to it
  (design.md, the step runner), and SHALL warn `SKIPPED BY CONFIG: <name>` exactly once per run.

### The stamp (what the Stop gate reads)
- R9. WHEN `fast` or `full` passes, THE driver SHALL write the stamp through core-hooks' `kit_stamp_write <root>`:
  one line holding the checkout's fingerprint (`kit_scope_fingerprint`, honouring the adapter's
  `FINGERPRINT_EXCLUDE`), at `<root>/<VERIFY_STAMP>`. `<root>` is the checkout `agent-verify` ran in (a linked
  worktree's own root, not its main checkout). The path comes from `kit_stamp_file`, which S1's Stop gate also uses,
  and the write is atomic (a temporary file, then a rename). WHEN `VERIFY_STAMP` is empty, THE driver SHALL write no
  stamp, and `fast` and `full` SHALL print a note that the Stop gate is off for this kit (core-workflow D-11: A). There
  is no fallback path.
- R10. [PROPERTY] IF `AGENT_VERIFY_SKIP` holds anything but spaces, THEN THE driver SHALL write no stamp and SHALL warn that
  the Stop gate still wants a run without it. No other mode (`e2e`, `formal`, `diff`, `audit`, `paths`) and no failing
  run writes or touches the stamp.
- R11. [PROPERTY] AFTER a passing `fast` on a tree, the Stop gate SHALL let the turn end. After any edit to a file
  `FINGERPRINT_EXCLUDE` doesn't exclude, it SHALL block. After an edit only to excluded paths (`docs/`, `*.md`, `.agent/`),
  it SHALL still let it end.

### Untested is never silent
- R12. WHEN a stack module reports a target package with no tests, THE driver SHALL warn `<package> has no tests (<why>) —
  changes there are untested`. It SHALL count the package in the summary line, which becomes `VERIFY <mode>: PASS (<n>
  steps; untested: <k> packages, <m> files)`. That form still matches `VERIFY_PASS_REGEX`.
- R13. WHEN changed source files lie outside every target that an enabled stack module checked, and `EXTRA_FAST_CMD` is
  unset, THE driver SHALL warn that they aren't checked by any stack module (the first 10, and how many in all). It
  SHALL count them as untested files in the summary.
- R14. WHEN `VERIFY_STACKS` is empty or no module applies to the repo, and source changed, THE driver SHALL say so in
  one warning ("no stack module checks this repo: nothing was typechecked, linted or tested"). It SHALL count every
  changed source file as untested, never `PASS (nothing to check)` alone.
- R15. [PROPERTY] For any set of packages, with or without tests, and any set of changed files, the summary line SHALL
  carry `untested:` if and only if R12, R13 or R14 found at least one item, and the counts SHALL equal what they found.
- R16. IF a test step ran but its log matches no test-result pattern (`TEST_EVIDENCE_REGEX`, or the default that covers
  vitest, jest, pytest, playwright and node's test runner), and `REQUIRE_TESTS` isn't `0`, THEN THE driver SHALL fail at
  "test evidence in test output". With `REQUIRE_TESTS=0` it SHALL warn. It SHALL record `yes|partial|no <date> <mode>` in
  `.agent/last-tests`, as today.
- R17. WHEN `fast` or `full` finishes, THE driver SHALL record its untested items, with the tree's fingerprint, in
  `.agent/verify/untested.txt`. WHEN `diff` runs and that fingerprint matches the tree, the report SHALL list them under
  "Needs attention" as `untested: <item>`. When it doesn't match, the report SHALL say the untested status is unknown
  until `fast` runs.

### Stack modules (opt-in, D-21)
- R18. THE core SHALL ship the JS and Python checks as stack modules, `js` and `py`, which run only when the adapter's
  `VERIFY_STACKS` names them. The core's default SHALL be no stacks, and the driver SHALL contain no JS- or
  Python-specific code.
- R19. A `VERIFY_STACKS` entry SHALL be a core module's name or a path to a kit's module (`@KIT@` and `@CORE@` expanded).
  A kit's module SHALL run the same way the core's do, under the module contract in design.md.
- R20. [PROPERTY] IF a listed module is missing or not executable, exits with a status the contract doesn't allow, or
  prints a line the contract doesn't define, THEN THE driver SHALL fail at a step naming the module, and SHALL write no
  stamp. `kit-info health` SHALL report as `FAIL` a `VERIFY_STACKS` or `FORMATTERS` entry that doesn't resolve to an executable,
  a `SCAN_RULE_PACKS` path that doesn't exist, and a `CLIENT_EXPOSED_PREFIXES` entry that isn't `^[A-Z][A-Z0-9_]*$`.
- R21. WHILE `js` is enabled and the repo has a `package.json`, THE `js` module SHALL behave as the web kit's `js.sh`.
  That covers: package manager detection, install only when manifests or the lockfile changed, linking an agent
  worktree's `node_modules` from its main checkout when the lockfiles match, a frozen-lockfile install otherwise,
  `typecheck|type-check|check-types|tsc` (else `tsc --noEmit` when there's a tsconfig), `lint`, `test:unit|test` (npm's
  placeholder test counts as no tests), and in `full` `build`, `test:property` and `test:mutation`. `JS_FAST_CMD` and
  `JS_FULL_CMD` replace the per-package steps.
- R22. WHILE `py` is enabled, THE `py` module SHALL behave as the web kit's `py.sh`. That covers: every `pyproject.toml`
  directory to depth 4, `ruff check`, `pyright` or `mypy` when configured, `pytest -q -m "not e2e"` when there are tests,
  through `uv run` where the project uses it, and a warning for Python code with no `pyproject.toml`. Such code counts as
  untested under R13.

### Slots: formatter, affected-package graph, scanner rule packs (plain adapter keys for now)
- R23. THE affected-package graph SHALL be a slot. Its contract: given the changed files, return `<dir>\t<reason>` per
  affected package. Its default: a package is affected when a changed file is under its directory. The `js` module fills
  it with `ws-graph.mjs` (dependents, transitively, and root-config triggers, as today). The adapter's `VERIFY_GRAPHS`
  can replace a stack's graph. With `--all`, every package is a target.
- R24. THE formatter SHALL be a slot. THE core's PostToolUse hook `hooks/kit-format-and-lint.sh` (registered by one
  `hooks/kit-hooks.json` entry) SHALL, in a kit-enabled root and
  outside `VENDORED_PATHS`, offer the edited file to each `FORMATTERS` entry in order. The first entry that claims the file
  formats it and auto-fixes lint. Remaining problems go back to Claude with exit 2, with "Lint errors remain in <file>
  after auto-fix" and the first 30 lines. With `FORMATTERS` empty, or no entry claiming the file, the hook SHALL exit 0.
  A missing tool SHALL be skipped silently, as today: agent-verify is the gate.
- R25. THE `js` and `py` modules SHALL fill the formatter slot with the web kit's behaviour. `js`: biome when the
  package has it, else prettier only where the project configured it, then eslint `--fix`, with `--no-warn-ignored` only
  for flat config. `py`: `ruff format`, then `ruff check --fix`.
- R26. THE code scanner's rule packs SHALL be a slot. In `full`, semgrep SHALL run with each enabled module's own pack
  first, then each `SCAN_RULE_PACKS` entry, then the repo's `.semgrep/` when present. It SHALL report only findings new
  since the merge-base, plus every finding in new untracked files.
- R27. IF semgrep doesn't work, THEN THE driver SHALL run each enabled module's fallback scan (the `py` module's ruff
  security rules on added lines), and SHALL warn that semgrep's rules didn't run. IF no fallback exists and `semgrep`
  isn't in `SKIP`, THEN it SHALL fail at "code scanner works", with each tool's probe result and the install hint.

### Scanners on what the branch adds (`full`)
- R28. WHILE `gitleaks` isn't in `SKIP`, THE driver SHALL require gitleaks 8.19 or later and SHALL scan the branch's
  commits since the base, with the core's excludes and `VENDORED_PATHS` allowlisted and values redacted.
- R29. THE driver SHALL flag, in lines the branch adds (and in new untracked files), outside `.agent/` and
  `VENDORED_PATHS`, with the value always redacted:
  (a) a real `.env` file git would commit (not `.example`, `.sample` or `.template`);
  (b) a secret-looking name (`SECRET`, `PRIVATE`, `SERVICE_ROLE`, `PASSWORD`) behind any `CLIENT_EXPOSED_PREFIXES` prefix;
  (c) a match of any `VALUE_RULES` entry, after the adapter's `VALUE_ALLOW` strings and the repo's `FAKE_IDS` are
  removed from the line;
  (d) a match of the repo's `IDENTIFIER_PATTERNS`.
- R30. [PROPERTY] No output, log or report the driver writes SHALL contain the text a value scan matched, only
  `path:line: <kind> (value redacted)`.
- R31. THE driver SHALL never read a real `.env` file. `ENV_FALLBACK_FROM` SHALL accept only `.example`, `.sample` and
  `.template` files, and SHALL export their values only where the real `.env` beside them is missing or not a regular
  readable file, never overriding a variable already set.

### diff, audit, paths, formal, e2e
- R32. WHEN `diff` runs, THE driver SHALL write the change report to `RISK_REPORT_FILE` with the first line `# Change
  report: NONE|LOW|RISK`, a "Needs attention (put these first in the hand-off)" section, "Affected packages", the
  `DIFF_CMD` output and "Changed files". It SHALL print `CHANGE REPORT: <level> (<n> files, <k> needing attention)`.
  Needs attention SHALL cover the risk-path rules (`RISK_PATHS` first, then the web kit's defaults; D-11), vendored code, dependency
  changes (from each module's `deps-diff`), deleted protected tests, untested items (R17), and any lines the slot seam
  adds (Interfaces).
- R33. WHEN `audit` runs, THE driver SHALL scan the whole repo read-only (semgrep, or the modules' fallback; gitleaks
  over files; tracked `.env` files and client-exposed secret names). It SHALL write `.agent/audit/findings.tsv` and
  `report.md` with every finding NEW or accepted, and print `AUDIT: <n> new, <k> accepted, <v> in vendored code`.
  `--accept` makes the current findings the baseline.
- R34. WHEN `paths` runs, THE driver SHALL print the root (and a worktree's main checkout), whether the kit is enabled,
  the config files, the base branch and compare ref, logs, specs, the last test evidence, each enabled module's
  section, deploy config files, vendored paths, the shell guard's deny-list count, the code scanner, the stamp path, the
  slots' values, and a probe of each tool.
- R35. WHEN `formal` runs, THE driver SHALL require `tlc`. Every `formal/<model>/<M>.cfg` SHALL pass, and its
  `<M>.mutant.cfg` SHALL fail with a violation. A missing mutant or spec SHALL fail the run, as today.
- R36. `e2e` SHALL behave as the web kit's `mode_e2e`: dev services from `E2E_COMPOSE` or the default compose files,
  then `E2E_CMD`, else each module's e2e steps (the `js` module: `test:e2e` in the root, else in affected packages). It
  warns when none ran, then checks test evidence. Its code SHALL sit in one file that capability-slots replaces in S3,
  and nothing else in the driver SHALL depend on how it works inside.

### Workspaces (core-workflow D-8: A)
- R37. WHERE `WORKSPACE_MODE` is `multi-repo-workspace`, THE driver SHALL treat the workspace root as `<root>`. It SHALL
  run the modules and scanners once per repo (every repo with `--all`, else the repos with changed source), with each
  repo's own base. It SHALL write one stamp at the workspace root, holding `kit_fingerprint` of the workspace (which
  covers every repo), and print one summary line.

### Fit with the rest of the core
- R38. THE driver SHALL read every adapter key through `lib/adapter.sh`, and the format hook SHALL read its keys with
  `ka_val` (parse-once, no subshell per key).
- R39. Hawthorne, Moab and kit-status SHALL behave exactly as before. Every existing `tests/test-*.sh` SHALL pass
  unchanged, and the defaults of `VERIFY_STAMP` and `FINGERPRINT_EXCLUDE` SHALL stay as they are.
- R40. `tests/run.sh` SHALL pass with shellcheck run on every new script, `tests/test-clean.sh` SHALL pass, and the
  D-18 grep in the campaign's definition of done SHALL print nothing for the new files.

## What changes, and what must not

| changes | must not change |
|---|---|
| new: `bin/agent-verify`, `lib/verify/*.sh`, `lib/stacks/{js,py}.sh`, `lib/stacks/js/ws-graph.mjs`, `lib/stacks/{js,py}/rules.yml`, `hooks/kit-format-and-lint.sh`, one entry in `hooks/kit-hooks.json` | `lib/hawthorne/`, `lib/moab/`, `lib/status/`, `hooks/hawthorne-*.sh` |
| `lib/adapter.sh` (new rows in `KA_KEYS`), `ADAPTER.md` (new rows and a stack-module section) | existing adapter keys' defaults, `VERIFY_STAMP`'s and `FINGERPRINT_EXCLUDE`'s included |
| `bin/kit-info` (health checks for `VERIFY_STACKS` and `FORMATTERS`) | every existing `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh`, `tests/stub-claude.sh` (D-1) |
| new `tests/test-verify-*.sh`; additions to `tests/mocks/*/kit/` (D-1) | any existing line in a mock kit (D-1) |
| `AGENTS.md` (the `--help` range list), `README.md` (layout) | anything in the web kit's repo (read-only source) |

## Out of scope
- The e2e slot itself (`E2E_FRAMEWORK`, D-20) and the generic "unfilled slot" reporting: capability-slots, S3. This
  spec only leaves the seams (Interfaces in design.md).
- Templating the `/verify` skill and the agents: core-pipeline, S3. Installing, linking and registering the hooks, and
  `MIGRATION.md`: core-install, S4.
- Slimming the web kit to its adapter: a separate night in that repo after the release.
- The web kit's semgrep pack (`lib/semgrep/web/` and its rule test), the Playwright MCP and Chromium probes, and
  `check-tools.sh`: they stay in the web kit (D-21).
- Verify metrics (item 7), the lint and type ratchet (item 5), comment hygiene (item 9): no inbox item but 12 and 13.
- Any change to what the verify modes check beyond R12–R17 (untested reporting) and R7 (reserved config names).

## Milestones

None: the campaign's budget governs (specs-brief). The table is left empty on purpose.

| id | milestone | target |
|---|---|---|
