# core-verify: design

Sources, read-only, in the web kit as of 2026-11-14: `lib/verify` (93 lines), `lib/vlib/common.sh` (336), `modes.sh`
(170), `js.sh` (146), `py.sh` (56), `lib/tools/ws-graph.mjs` (130), `lib/hooks/format-and-lint.sh` (68),
`lib/semgrep/lang/*.yml`, and the helpers the driver uses from `lib/hooks/lib-common.sh`. The web kit's own check
says "there are no behaviour tests yet for the guard matrix or verify modes" (`scripts/check.sh:6`), so the tests
here are new work, not a port.

## Layout

```
bin/agent-verify            the driver: flags, root, config, mode dispatch (help = its header)
lib/verify/run.sh           output, the step runner, SKIP, need, summary line, the stamp write
lib/verify/config.sh        repo config parse (R6-R8), ENV_FALLBACK_FROM, git excludes
lib/verify/tools.sh         probe_tool, reinstall_hint (asks kit_tool_hint first), semgrep_spec; core-install sources it
lib/verify/evidence.sh      test evidence, untested accounting, .agent/last-tests, .agent/verify/untested.txt
lib/verify/stacks.sh        module resolution, the protocol runner and plan check, the graph slot, coverage
lib/verify/modes.sh         mode_fast, mode_full
lib/verify/scan.sh          semgrep engine and rule packs, fallback scan, gitleaks, added lines, value scan
lib/verify/audit.sh         mode_audit
lib/verify/diff.sh          mode_diff, risk rules, diff_attention (the slot seam)
lib/verify/paths.sh         mode_paths
lib/verify/formal.sh        mode_formal
lib/verify/e2e.sh           mode_e2e, alone in its file: capability-slots replaces it in S3
lib/verify/workspace.sh     the per-repo loop (D-8: A)
lib/stacks/js.sh            the js module (protocol below); its graph and rules beside it:
lib/stacks/js/ws-graph.mjs    moved as-is from the web kit
lib/stacks/js/rules.yml       the web kit's lib/semgrep/lang/typescript.yml, moved as-is
lib/stacks/py.sh            the py module
lib/stacks/py/rules.yml       the web kit's lib/semgrep/lang/python.yml, moved as-is
hooks/kit-format-and-lint.sh  the PostToolUse formatter hook, flat beside core-hooks' hooks/kit-*.sh
```

**Why not `lib/verify/stacks/` (the brief's default).** The locked `tests/run.sh` shellchecks `lib/*.sh lib/*/*.sh
hooks/*.sh`, so a script at `lib/verify/stacks/js.sh` would never be shellchecked, and editing `run.sh` is parked (D-1).
`lib/stacks/*.sh` and `lib/verify/*.sh` are covered. So is `hooks/kit-format-and-lint.sh`: the hook sits flat in
`hooks/`, as core-hooks' do, so `run.sh` shellchecks it and no extra lint test is needed (reconcile, 2026-11-14).

Sizes, estimated from the sources: driver and libs about 900 lines, modules about 300, tests about 1,400.

## The driver

`bin/agent-verify` sources `lib/adapter.sh`, `lib/common.sh`, core-hooks' `lib/kit-common.sh` and `lib/verify/*.sh`.
In order, it:

1. Parses flags as the web kit does (R1). It rejects unknown flags and modes with exit 2. A second positional argument
   is allowed only for `e2e` (filter) and `formal` (model).
2. Finds `<root>` (R9, R37). In repo mode it's the git toplevel of the cwd, so a linked worktree is its own root. In a
   workspace (D-8) it's `kc_find_root`, except that a linked worktree is still its own root. It cds there.
3. Loads the repo config (below), then `SKIP=" $SKIP $AGENT_VERIFY_SKIP "`, then `ENV_FALLBACK_FROM`.
4. Exports `CI=true FORCE_COLOR=0 NO_COLOR=1 SEMGREP_ENABLE_VERSION_CHECK=0 SEMGREP_SEND_METRICS=off`. Creates
   `.agent/logs/` and clears this mode's old logs. Adds `.agent/`, `/.claude/worktrees/` and `/.playwright-mcp/` to
   `.git/info/exclude` unless they're ignored already. These are tool directories, harmless for any consumer, so no key.
5. Runs the mode. `paths` and `audit` come before the "kit not enabled" note, as today. For the rest it prints the note,
   the dim `<repo> · <branch>` line, and the base-missing warning (not for `formal`).
6. Calls `finish`, which prints the summary line (R2, R12).

### Config (R6–R8, core-verify D-1: A)

`av_load_config <root>` reads each file `config_files <root>` names (`REPO_CONFIG`, from the root or else its main
checkout) with the adapter's own value rules. A line is `KEY=value` or `export KEY=value`. Values may be in `"…"` or
`'…'`; an unquoted value drops a trailing ` # comment`; nothing is expanded. Later files win, then an environment
variable of the same name wins over all of them. Each key is set as a shell variable and exported, so the stack modules
see it (they're child processes). A name in R7's reserved set, or a line that is neither blank, a comment nor
`KEY=value`, is a warning (`<file>:<n>: …, ignored`). The hooks already read these values with `cfg_get`'s precedence,
so the gate and the driver agree on `BASE_BRANCH`, `PROTECTED_TESTS` and `VENDORED_PATHS`.

### The step runner (`run.sh`)

The step runner is ported from `common.sh:9-61` with the same behaviour, plus:
- `finish` adds `; untested: <k> packages, <m> files` when there are untested items. It leaves out a zero part, but
  never the whole clause when the total is above zero.
- `step` takes a `kind`, and `skipped` maps kinds to SKIP names. `lint` maps to `lint`; `test`, `property` and the
  test-evidence step map to `test`; `build` to `build`; `mutation` to `mutation`; `install`, `typecheck`, `e2e` and
  `extra` to nothing. Each skipped name warns `SKIPPED BY CONFIG: <name>` once (R8a).
- `write_stamp` (R9, R10): when `AGENT_VERIFY_SKIP` is non-blank, it warns and writes nothing. Otherwise it calls
  core-hooks' `kit_stamp_write "$ROOT"`, which writes the checkout's fingerprint to `kit_stamp_file`'s path through a
  temporary file and a rename. With `VERIFY_STAMP` empty, it writes nothing and notes that the Stop gate is off (D-11: A).

### The stamp: states

```
           fast/full PASS                         source edit (not excluded)
  absent ───────────────────▶ fresh ─────────────────────────────────▶ stale
                                ▲                                         │
                                └──────────── fast/full PASS ─────────────┘
  any FAIL, any other mode, or a PASS with AGENT_VERIFY_SKIP: the state doesn't change
```
The gate (core-hooks) lets a stop through when nothing changed against the base, or when the stamp is fresh.

## Stack modules (R18–R22, core-workflow D-9: A)

A module is an executable, called as `<module> <verb> [args]` with the repo root as cwd and stdin from `/dev/null`.
`VERIFY_STACKS` names them: a bare name means `$CORE_HOME/lib/stacks/<name>.sh`, and anything with a `/` is a path (with
`@KIT@` and `@CORE@` expanded by the adapter). Environment: the exported repo config, `CORE_HOME`, `KIT_DIR`, and:

| variable | |
|---|---|
| `AV_ROOT` | the repo the module works on (a workspace repo in workspace mode) |
| `AV_MAIN` | its main checkout (for js's link-from-main) |
| `AV_MODE` | `fast`, `full`, `e2e`, `diff`, `audit` or `paths` |
| `AV_ALL` | `1` with `--all` |
| `AV_CHANGED` | a file: changed source under `AV_ROOT`, one path a line (`kit_changed_source`) |
| `AV_TARGETS` | a file: `<dir>\t<reason>`, this module's affected packages, for `plan` |
| `AV_STATE` | `<root>/.agent/verify/<module name>/`, created for the module's own state (js's deps stamp) |

**Verbs.** Exit 3 means "this module doesn't provide that verb". Any status the table doesn't allow fails the run at
a step naming the module and verb, showing the module's stderr (R20).

| verb | prints | exit | used by |
|---|---|---|---|
| `detect` | one line: what it found (`pnpm`, `2 Python projects`) | 0 applies here, 1 doesn't | every mode |
| `packages` | `<dir>\t<name>` per package | 0, 3 | graph default, `--all`, `paths` |
| `affected` | `<dir>\t<reason>` per affected package, from `AV_CHANGED` | 0, 3 | the graph slot |
| `plan <fast\|full\|e2e>` | plan lines (below), from `AV_TARGETS` | 0, 3 | `fast`, `full`, `e2e` |
| `deps-diff <merge-base>` | `<dir>\t<added\|removed\|changed\|new-package>\t<dep>\t<from>\t<to>` | 0, 3 | `diff` |
| `rules` | semgrep config paths, one a line | 0, 3 | `full`, `audit` |
| `scan new` | findings in added lines, `path:line: <rule> <message>` | 0 none, 1 some, 3 | `full` when semgrep doesn't work |
| `scan all <tsv>` | appends `<tool>\t<rule>\t<file>\t<line>` rows to `<tsv>` | 0, 3 | `audit` when semgrep doesn't work |
| `paths` | lines for `agent-verify paths`, indented by the driver | 0, 3 | `paths` |
| `tools` | tool names for `paths`' probe table | 0, 3 | `paths` |
| `format <file>` | problems left after fixing | 0 clean, 1 problems, 3 not my file | the format hook |

**Plan lines**, tab-separated. The driver reads the whole plan, checks every line, and only then runs it, so a bad
line fails before anything runs:

| line | the driver |
|---|---|
| `need\t<tool>` | runs step `<tool> works` (`need`, `tools.sh`) |
| `step\t<kind>\t<label>\t<dir>\t<command>` | runs `bash -c <command>` in `<root>/<dir>` as step `<label>`. `kind` is one of `install typecheck lint test suite property build mutation e2e extra`; SKIP applies by kind (none names `suite`, so `SKIP=test` still runs it); the logs of `test`, `suite`, `property` and `e2e` steps count as test evidence |
| `untested\t<package>\t<why>` | R12's warning, and one untested package |
| `note\t<text>` / `warn\t<text>` | `note` / `warn` |

`plan` may prepare the checkout cheaply (js links `node_modules` from the main checkout, or records that the
installed tree matches the lockfile, as `js.sh:56-85` does outside a step today). It never installs: an install is a
`step` of kind `install`.

**Per module, in `fast` and `full`:** `detect` → targets (the graph slot, below) → `plan <mode>` → check → run. Then
`EXTRA_FAST_CMD` runs as a step of kind `extra`, its log optional evidence, as today. Then the test-evidence step, then
(in `full`) the scanners, then untested accounting, then the stamp.

**Coverage (R13, R14).** A changed file is covered when it's under a target directory of a module that applied and ran a step (or recorded `untested`) (`.`
covers everything), or when `EXTRA_FAST_CMD` is set. Every other changed source file is untested. The `py` module also
emits `untested` lines for Python code with no `pyproject.toml` (R22).

### The core's `js` module

This is `js.sh`'s logic re-expressed as verbs, with the same messages and choices (R21):
- `detect`: package manager from `packageManager`, else the lockfile.
- `packages` and `affected`: `ws-graph.mjs packages|affected`.
- `plan fast|full`: `need <pm>`; the install decision (the deps fingerprint in `$AV_STATE/deps-stamp`, link from main,
  the tree matching the lock, else an `install` step running `js.sh install`, which installs and records the
  fingerprint). Then either one `JS_FAST_CMD` step (plus `JS_FULL_CMD` in `full`) or, per target, typecheck, lint and
  unit tests, with `untested` for a package with no test script or with npm's placeholder; in `full`, build, property
  and mutation.
- `plan e2e`: the install, then `test:e2e` in the root, else in each target that has it. It emits nothing else when
  none has it, so the driver's "no e2e tests ran" warning stays where it is.
- `deps-diff`: ws-graph's. `rules`: `js/rules.yml`. `paths`: the package list with its recognised scripts, as today.
  `tools`: `node <pm>`.
- `format`: `format-and-lint.sh:14-61`'s JS and prettier half (R25). Exit 3 for any extension it didn't handle before.

The deps stamp moves from `.agent/deps-stamp` to `$AV_STATE/deps-stamp`. A first run after the move reinstalls once,
or links or keeps the tree when the lockfile matches.

### The core's `py` module

This is `py.sh`, re-expressed the same way (R22):
- `detect`: any `pyproject.toml` to depth 4, or unmanaged Python code (a `requirements*.txt` or `setup.py` under no project; D-9), so `rules` and `scan` apply. `packages`: the project directories.
- `affected`: `py_targets`, including the root project's rule (`.py`, `pyproject.toml`, `uv.lock`, `requirements*.txt`).
- `plan`: `need uv` once (not for unmanaged code alone), then per project `ruff`, pyright or mypy, and pytest. A project without tests is `untested`,
  and so is unmanaged Python code with changes.
- `rules`: `py/rules.yml`.
- `scan new|all`: `ruff_new`, and the audit's ruff pass, with `RUFF_SECURITY_RULES`.
- `paths`: projects and unmanaged code. `tools`: `uv ruff`.
- `format`: ruff format and fix, for `*.py`.

## Slots (R23–R27)

These follow capability-slots' shape as the brief states it: a contract, a default where a generic one exists, and a
required choice where none does. For now they are plain adapter keys; S3 adds the generic "unfilled" reporting.

| slot | contract | core default | the web kit fills it with |
|---|---|---|---|
| affected-package graph | `<cmd> affected` with `AV_CHANGED` → `<dir>\t<reason>` | per module: its `affected` verb; else every package from `packages` that holds a changed file (longest-prefix owner); else `.` | the js module's `ws-graph.mjs` (core); `VERIFY_GRAPHS` replaces a module's graph |
| formatter | `<module> format <file>` → 0, 1 (problems on stdout), 3 | `FORMATTERS` empty: the hook does nothing | `FORMATTERS=js`, `FORMATTERS=py` |
| code-scanner rule packs | semgrep `--config` paths | enabled modules' `rules`, then `SCAN_RULE_PACKS` (empty), then the repo's `.semgrep/` | `SCAN_RULE_PACKS=@KIT@/semgrep/web` |
| stack fast steps | the module protocol | `VERIFY_STACKS` empty: R14 says so | `VERIFY_STACKS=js`, `VERIFY_STACKS=py` |
| client-exposed prefixes | words; flagged with a secret-looking suffix | empty: check (b) doesn't run, and `paths` says so | its seven prefixes |
| value rules | `<label>\|<ERE>`, and `VALUE_ALLOW` strings | empty | its cloud account id rules and documented fake ids |

## The format hook (`hooks/kit-format-and-lint.sh`, R24)

```
input → file_path (jq) → root = hook_root(file) → kit enabled? (core-hooks) → not vendored?
      → ka_val FORMATTERS → for each entry: <module> format <file> (cwd root)
            3 → next entry;  0 → exit 0;  1 → stderr "Lint errors remain in <rel> after auto-fix. Fix them
            before moving on:" + 30 lines, exit 2;  other → stderr "formatter <entry> failed (exit <n>)", exit 2
      → no entry claimed it → exit 0
```
It forks once per entry, only on Edit, Write and MultiEdit. That's fewer forks than today's tool probing. Event and
matcher, as one `hooks/kit-hooks.json` entry (core-hooks' schema 1): `{"id": "format-and-lint", "event":
"PostToolUse", "matcher": "Edit|Write|MultiEdit", "script": "hooks/kit-format-and-lint.sh", "timeout": 120, "needs":
["FORMATTERS"]}`.

## Scanners (`scan.sh`, R26–R31)

The scanners are ported from `common.sh:116-248` with the same behaviour. The changes:
- The semgrep configs come from the rule-pack slot. A pack path that doesn't exist fails at "rule packs exist", so a
  rule set can never silently not run.
- The fallback is each module's `scan new`. The warning keeps today's meaning: semgrep isn't working, so only the
  fallback's rules ran.
- Values: the web kit's public-env secret-name pattern is built from `CLIENT_EXPOSED_PREFIXES`, which must each match
  `^[A-Z][A-Z0-9_]*$`; a bad entry is a FAIL in health and a warning here. The web kit's account-id check becomes the
  generic (c). For each `VALUE_RULES` entry, the driver removes every `VALUE_ALLOW` string and every `FAKE_IDS` word
  from the line, then matches the entry's ERE; a match prints `<label> (value redacted)`. The check order is as today:
  `.env` file, client-exposed, value rules, `IDENTIFIER_PATTERNS`.
- The core can't carry the web kit's provider-specific regexes or its fake ids, because `tests/test-clean.sh` rejects
  the provider's name and any 12-digit number in tracked files. They move to the web kit's adapter verbatim (below).
- `SCAN_EXCLUDES` (`common.sh:117`, now a variable in `lib/verify/scan.sh`) and the cache ERE (core-hooks'
  `KIT_CACHE_EXCLUDE`) stay as they are. They name build directories, harmless anywhere. capability-slots reads
  `SCAN_EXCLUDES` for its scanner slot.

## diff, audit, paths, formal, e2e

- **diff** (`diff.sh`, R32): `mode_diff` as today, with `RISK_DEFAULT` and `RISK_NOT` unchanged. Those regexes are
  framework paths (migrations, auth, API routes, configs), harmless where they don't match, so they stay in the core
  without a key. Dependencies come from each applied module's `deps-diff`, affected packages from the graph slot, and the
  report path from `RISK_REPORT_FILE`. `diff_attention` collects the Needs attention lines: risk paths (`RISK_PATHS` before the defaults, D-11), vendored,
  dependencies, deleted tests, untested (R17), and then every line from the functions in `AV_ATTENTION_HOOKS`, an array
  that is empty in S2 and that capability-slots appends to in S3 ("e2e: no framework chosen", D-20). The level is
  `RISK` when any of these exists.
- **audit** (`audit.sh`, R33): `mode_audit` and `audit_values` as today. Code rules come from the packs, or from the
  modules' `scan all`; secrets from `gitleaks dir`.
- **paths** (`paths.sh`, R34): the web kit's lines, generic. Package and Python sections come from each module's
  `paths`. The tool probe table covers `git jq semgrep gitleaks docker tlc`, the adapter's `REQUIRED_TOOLS` and each
  module's `tools`. It also shows the stamp path, `VERIFY_STACKS`, `FORMATTERS`, the rule packs, the client-exposed
  prefixes and the deny-list count (`kit_policy_files`, core-hooks).
- **formal** (`formal.sh`, R35): `modes.sh:61-89` unchanged.
- **e2e** (`e2e.sh`, R36): `modes.sh:33-59`, with its JS half asked of the modules: `plan e2e` from every applied
  module, then its steps. The messages are unchanged ("no e2e (no package.json and no E2E_CMD)" becomes "no e2e (no
  stack module plans e2e, and no E2E_CMD)"). This file is the S3 seam.

## Workspaces (`workspace.sh`, R37, core-workflow D-8: A)

When `kc_multi` holds and the cwd isn't a linked worktree, `<root>` is the workspace root and config comes from there.
For each repo in `kc_repos` (all of them with `--all`, else those where `kit_changed_source <repo> <root>` isn't empty),
the driver sets `AV_ROOT` to the repo and runs the modules and `full`'s scanners there, against that repo's base.
Labels start with the repo's name (`kc_repo_name`). Logs, `.agent/last-tests` and the stamp live at the workspace root,
and the stamp is `kit_fingerprint <root>`, which already covers every repo, exactly as `kit-status --check` reads it.
`diff`, `audit` and `paths` write one report with a section per repo. `formal` uses the workspace root's `formal/`. `e2e`
runs in the repo that holds the cwd, and fails with "run e2e from inside one repo" at the root. A linked worktree is
verified alone, as in repo mode, with its stamp in the worktree, so an implementer verifies its own tree.

## Authorization and trust

- Agents run `agent-verify`, inside their sandbox. Only `fast` and `full`, passing and without `AGENT_VERIFY_SKIP`, write
  the stamp. A module can't write it through the protocol, since the driver owns `write_stamp` (D-9). A module, like
  any program the agent runs, could still write the file directly. The gate trusts a matching fingerprint, not who
  wrote it, exactly as today.
- Repo config is data (core-verify D-1): it can name commands (`EXTRA_FAST_CMD`, `E2E_CMD`, `DIFF_CMD`, `INSTALL_CMD`), which the
  driver runs as today, but it can't set R7's names.
- Kit modules and formatters are the kit's code, as trusted as its `adapter.sh`. They run as child processes and can't
  change the driver's state.
- The format hook runs outside the sandbox, as every hook does, and runs the repo's own `node_modules/.bin` tools, as
  today. That's no change in exposure.

## Failure modes

| failure | what happens |
|---|---|
| a module missing, not executable, a bad exit, a bad plan line | FAIL at a step naming it; no stamp; `kit-info health` FAIL for the first two |
| a rule pack path missing | FAIL at "rule packs exist" in `full`; health FAIL |
| semgrep broken, a fallback present | the fallback runs, with a warning that semgrep's rules didn't |
| semgrep broken, no fallback | FAIL at "code scanner works", with probes and install hints |
| gitleaks missing or older than 8.19 | FAIL at "gitleaks works", with the hint (unless in SKIP) |
| a test step printing no results | FAIL at "test evidence in test output" (REQUIRE_TESTS=1), else a warning |
| no stacks enabled, source changed | PASS with R14's warning and `untested:` counts; the stamp is written, as for today's untested packages |
| `SKIP` set in the shell for another tool (pre-commit uses a `SKIP` variable too) | with env winning (core-verify D-1), those names are skipped. Every skipped name prints `SKIPPED BY CONFIG`, so it shows |
| a config line using shell syntax | warned and ignored (core-verify D-1: A) |
| the base branch missing | the web kit's warning; commits aren't seen as changes |
| two verifies at once in one checkout | they share log names, as today; the stamp write is atomic, so the gate never reads half a stamp |

## Security and privacy

- Values are always redacted (R30). The audit report shows rule, file and line, never the match.
- A real `.env` is never read: `ENV_FALLBACK_FROM` takes only templates (R31). The core-hooks guard and the sandbox
  enforce that for commands.
- Nothing here sends anything off the box. semgrep runs with metrics off and offline packs; gitleaks runs locally.
- No production action is needed. No data, migration or deploy is involved.

## Formal model

None. The one race is the gate reading the stamp while verify writes it, and the atomic rename settles that. The
stamp's states are the three above, which the property test R11 covers directly.

## Adapter keys

| key | default | layer (D-21) | read by | read by a hook? |
|---|---|---|---|---|
| `VERIFY_STACKS` | empty (list, a kit replaces) | core: empty; web kit: `js`, `py`; work kit: its build-tool module's path | `agent-verify`, `kit-info health` | no |
| `VERIFY_GRAPHS` | empty (list `<stack>\|<command>`) | core: empty; a kit when it has a better graph | `agent-verify` | no |
| `FORMATTERS` | empty (list, a kit replaces) | core: empty; web kit: `js`, `py` | `hooks/kit-format-and-lint.sh`, `kit-info health` | **yes**: `ka_val`, parse-once |
| `SCAN_RULE_PACKS` | empty (list, a kit adds) | web kit: `@KIT@/semgrep/web` | `agent-verify full\|audit\|paths`, `kit-info health` | no |
| `CLIENT_EXPOSED_PREFIXES` | empty (list, a kit adds) | web kit: its seven prefixes | `agent-verify full\|audit\|paths` | no |
| `VALUE_RULES` | empty (list `<label>\|<ERE>`, a kit adds) | web kit: its cloud account id rules; work kit: its own | `agent-verify full` | no |
| `VALUE_ALLOW` | empty (list, a kit adds) | web kit: its documented fake ids | `agent-verify full` | no |

Unchanged keys this spec relies on: `VERIFY_STAMP` (empty still means "no stamp" to kit-status; what the driver and
the gate do then is D-11: no stamp, gate off), `FINGERPRINT_EXCLUDE`, `REPO_CONFIG`, `ENABLE_MARKER`, `ENABLE_HINT`,
`RISK_REPORT_FILE`, `REQUIRED_TOOLS`, `WORKSPACE_MODE`, `WORKSPACE_REPOS`, `KIT_NAME` (the gitleaks allowlist's
description). A kit that uses the core's driver sets `VERIFY_CMD=agent-verify`, `VERIFY_BIN=@CORE@/bin/agent-verify`,
`RISK_REPORT_CMD=agent-verify diff`.

Each new key gets a KA_KEYS row, an ADAPTER.md row, a value in a mock kit, and a case in a new
`tests/test-verify-keys.sh`. Their rows in `tests/test-kit-info.sh`'s key lists go in the D-5 fixtures
(`tests/fixtures/kit-info-defaults.tsv` and `-full.tsv`), in `KA_KEYS` order.

Kinds (`KA_KEYS`): `VERIFY_STACKS`, `VERIFY_GRAPHS` and `FORMATTERS` are `l` (a kit's list replaces the empty
default). `SCAN_RULE_PACKS`, `CLIENT_EXPOSED_PREFIXES`, `VALUE_RULES` and `VALUE_ALLOW` are `a` (a kit adds).

**Adapter function** (core-workflow D-12: A): `kit_tool_hint <tool>` joins `KA_FUNCTIONS` in T2, with an ADAPTER.md
row. It prints one fix line, or exits 3 when the tool isn't the kit's. `reinstall_hint` in `lib/verify/tools.sh`
asks it through `ka_call` before the core's generic hint; it runs only when a tool fails, never in a hook.
core-install's `kit-info tools` (S4) asks the same function. `CLIENT_EXPOSED_PREFIXES` values are words without the trailing underscore.

**The web kit's adapter after the move** (for core-install's MIGRATION.md; the web kit's slimming night applies it):
`VERIFY_BIN=@CORE@/bin/agent-verify` (was `@KIT@/verify`), `VERIFY_STACKS=js`, `VERIFY_STACKS=py`, `FORMATTERS=js`,
`FORMATTERS=py`, `SCAN_RULE_PACKS=@KIT@/semgrep/web`, and seven `CLIENT_EXPOSED_PREFIXES` lines (`NEXT_PUBLIC VITE PUBLIC
EXPO_PUBLIC REACT_APP NUXT_PUBLIC GATSBY`). Its two account-id EREs (`common.sh:189-190`) move as `VALUE_RULES` lines,
its fake-id list (`:191`) as `VALUE_ALLOW` lines, and its host-specific hints (`lib-common.sh:160-172`: gitleaks, docker,
tlc, chromium, playwright-mcp) as a `kit_tool_hint` function in its `adapter.sh` (D-12). It then deletes `lib/verify`, `lib/vlib/`, `lib/tools/ws-graph.mjs`,
`lib/hooks/format-and-lint.sh` and `lib/semgrep/lang/`, and keeps `lib/semgrep/web/` and `lib/semgrep/tests/`. Its
`check-tools.sh` sources `core/lib/verify/tools.sh` for `probe_tool` and `reinstall_hint`, and keeps its own Playwright
and Chromium probes. Repo configs need no edit (R8), except any line the parse rejects (core-verify D-1).

## Interfaces with the other core-workflow specs

**What core-verify gives**
- *To core-hooks (S1):*
  - The stamp. It's one line, `kit_fingerprint <root>` and a newline. It's written to `kit_stamp_file <root>` on
    `fast`/`full` PASS without `AGENT_VERIFY_SKIP`, atomically, and nothing else writes it.
  - `<root>` is the checkout's toplevel (a worktree's own). In a workspace it's the workspace root, except in a linked
    worktree (D-8).
  - Test S2 T11 runs S1's Stop gate against it on both mock kits.
- *To capability-slots (S3):*
  - The e2e seam. `lib/verify/e2e.sh` holds only `mode_e2e`, its compose helper and its call to the modules' `plan e2e`.
    S3 may replace the whole file. The driver only calls `mode_e2e` and reads `TEST_LOGS`.
  - The attention seam: `AV_ATTENTION_HOOKS` in `diff.sh`, plus the same array read by `finish` in `full`, so S3 can
    print "e2e: no framework chosen" in both `diff` and `full` (D-20).
  - The slot keys above, all plain keys with core defaults, ready for S3's generic "unfilled slot" reporting.
  - `SCAN_EXCLUDES` (in `lib/verify/scan.sh`), and `plan e2e` from each module (the js module plans `test:e2e`), which
    capability-slots' default e2e path runs.
  - `paths` prints a "slots:" block that S3 can extend.
- *To core-pipeline (S3):*
  - The modes, flags, summary-line formats, `.agent/logs/` naming, `RISK_REPORT_FILE` and its sections ("Needs
    attention (put these first in the hand-off)"), `.agent/audit/report.md`, and `untested:` in the summary. The
    `/verify` skill and the agents template these.
  - Every message keeps the web kit's meaning, so the agents' current wording stays true.
- *To core-install (S4):*
  - Files: `bin/agent-verify` for `PATH`, executable `lib/stacks/*.sh` and `lib/stacks/js/ws-graph.mjs`.
  - The format hook's entry in `hooks/kit-hooks.json` (above), added by T13.
  - `lib/verify/tools.sh` (`probe_tool`, `reinstall_hint`, `semgrep_spec`), which core-install's `kit-info tools`
    sources.
  - MIGRATION.md content: the seven keys and defaults, the `kit_tool_hint` function, the web kit's new adapter values, and the files it deletes (both
    above). Two behaviour notes: config is parsed with env winning (core-verify D-1), and the deps stamp moves.
  - Also: every kit using the core's driver should list `AGENT_VERIFY_SKIP` in its `WEAKENED_ENV`, as the web kit does.
    The core can't add it, because that would change Hawthorne.
- *To user-steps (S1):* nothing new. The install hints are single commands, which an agent turns into steps in that
  format when it hands them to the user.

**What core-verify expects**
- *From core-hooks (S1), in `lib/kit-common.sh`:*
  - `kit_stamp_file <root>` and `kit_stamp_write <root>`: `<root>/<VERIFY_STAMP>`; the Stop gate uses the same
    functions. With `VERIFY_STAMP` empty, neither writes or reads a stamp (D-11).
  - Under core-hooks' names (reconcile, 2026-11-14; was this spec's web-kit names): `kit_changed_source <repo>
    [<cfgroot>]`, `kit_merge_base <repo> [<cfgroot>]` (was `merge_base`), `kit_base_missing_msg <repo> [<cfgroot>]`
    (was `base_missing_msg`), `kit_vendored <root> <rel>` (was `vendored_match`), `kit_protected_test <root> <rel>`
    (was `is_protected_test`), `kit_policy_files <dir> <name>` (was `policy_lines`), the constant `KIT_CACHE_EXCLUDE`
    (the cache ERE), and `kit_scope <dir>` (the kit-enabled test).
  - Each reads its keys with `ka_val`, from `lib/common.sh` and `lib/adapter.sh` as they are.
  - `hooks/kit-hooks.json` (schema 1), where T13 adds the format hook's entry; core-hooks' R42 allows `PostToolUse`.
  - The flat `hooks/kit-*.sh` layout, which `tests/run.sh` already shellchecks.
- *From capability-slots (S3):* that its slot contract doesn't need these keys renamed. If it does, the rename comes in S3
  with a MIGRATION line.
- *From core-install (S4):* that it links `agent-verify` and registers the format hook, and that MIGRATION.md carries the
  lists above.
- *From the campaign:* D-5 (A) carried out before S1: the user's one-time edit of `tests/test-kit-info.sh`, so the
  fixtures exist. Otherwise T1's keys fail it.
