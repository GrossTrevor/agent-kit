# core-hooks: the kit hooks move into the core

Campaign `core-workflow`, stage S1 (with user-steps). Source: the web kit's `lib/hooks/require-verify.sh` (with
triage item 1's background-task fix as it is), `guard-tests.sh`, `guard-bash.sh`, `lib-common.sh`, and
`scripts/test-require-verify.sh`, read on 2026-11-14.

**Decided** in the campaign log (`core-workflow`), 2026-11-14 (the drafts in `questions/` are history):
- **D-10: A.** The eight hosting-provider rules move to the web kit's `GUARD_PROD_RULES`; publishing, production
  migrations, non-local databases and ORMs, `.env` reads and snapshot rewrites stay built in (R26-R28, R31).
- **D-11: A.** With `VERIFY_STAMP` empty, the Stop gate is off and `kit-info health` WARNs; agent-verify writes no
  stamp (R14; core-verify R9).

The requirements below follow both answers.

## Context

**The problem.** The Stop gate, the test guard and the shell guard are generic, but they exist only in the web
kit. Every kit that wants them has to keep its own copy, and the web kit's copies hard-code its names
(`.kit/verify.env`, `web-implementer`, `agent-verify`, `~/.config/<kit>/`) and its stack (eight hosting providers' CLIs, JS
test globs). They also aren't fail-closed everywhere. With no `jq`, or with a payload that isn't JSON, the shell guard
lets every command through. A `deny-commands` line that isn't a valid ERE matches nothing, and nobody is told.
The shell guard and the test guard have no tests at all.

**Who this is for.**
- *Kit maintainers* (the web kit, the work kit, any later kit): after this they get the three guards from the core.
  They describe their differences as adapter keys, and those keys can only add to what is blocked.
- *Agents working in a kit-enabled repo* (the lead, `planner`, `test-writer`, `implementer`, `reviewer`, `verifier`):
  these are the people being guarded. They get the same decisions and messages they get today.
- *The user*: gets a `kit-info health` that says when a guard is broken or off.

**Why now.** This is stage S1 of the core-workflow campaign. core-verify (S2) writes the stamp this gate reads, and
core-install (S4) registers these hooks. Both need the interfaces defined here.

## Requirements

### What moves, and how it's named
- R1. THE core SHALL provide the Stop gate as `hooks/kit-require-verify.sh`, the test guard as
  `hooks/kit-guard-tests.sh`, the shell guard as `hooks/kit-guard-bash.sh`, and the helpers they share as
  `lib/kit-common.sh`. The hooks SHALL get adapter keys, repo config, the base branch and the fingerprint from
  `lib/adapter.sh` and `lib/common.sh`, not from copies of them.
- R2. THE kit hooks SHALL name no kit. Every name a kit can differ on SHALL come from the adapter:
  - `KIT_NAME` in messages and in the global policy directory, `~/.config/<KIT_NAME>/`;
  - `ENABLE_MARKER`, `REPO_CONFIG` and `WORKSPACE_MODE` for where the kit is on and where config lives;
  - `AGENT_IMPLEMENTER` for the implementer rule;
  - `VERIFY_CMD`, `VERIFY_BIN`, `VERIFY_FAST_MODE`, `VERIFY_FULL_MODE` and `RISK_REPORT_CMD` in the gate's message and
    its exemption;
  - `VERIFY_STAMP` and `FINGERPRINT_EXCLUDE` for the stamp.
- [PROPERTY] R3. WHEN an adapter sets the web kit's values (the web mock kit plus the additions MIGRATION.md lists),
  THE core's hooks SHALL decide every case the web kit's hooks decide, identically. That covers the exit code, the
  `ask` decision, and whether the message names the changed file. Every case in the web kit's
  `scripts/test-require-verify.sh` is included. R3a lists the only cases where the answer differs.
- R3a. The core's shell guard SHALL refuse where the web kit allows in exactly these cases, and nowhere else
  (core-workflow D-19: A, 2026-11-15). Each one only tightens:
  - a command that names more than one database URL is checked for each of them, so a non-local URL refuses even
    when a local one comes after it on the same line (the web kit checks the last one only);
  - copying a template to an env file (`cp .env.example .env`, `cp .env.sample .env.local`) exempts only that copy's
    two operands, so a real env file read elsewhere in the same command still refuses (the web kit lets the whole
    command through).
  Every answer the web kit's own tests and T6's parity table pin stays the same.

### The Stop gate (`Stop` and `SubagentStop`)
- R4. WHEN Stop or SubagentStop fires in a kit-enabled checkout, and source changed (uncommitted files, or commits on
  this branch that aren't on the base), and the stamp doesn't hold the checkout's current fingerprint, THE gate SHALL
  exit 2. Its message SHALL name up to five changed files and say to run `<VERIFY_CMD> <VERIFY_FAST_MODE>` (and
  `<VERIFY_CMD> <VERIFY_FULL_MODE>` and `RISK_REPORT_CMD`, when set, before review).
- R5. WHEN no source changed, or the stamp matches the current fingerprint, THE gate SHALL exit 0.
- R6. WHEN the payload's `stop_hook_active` is true, THE gate SHALL exit 0. It SHALL read that field even when `jq` is
  missing, so a broken install can't block a session forever.
- R7. WHEN the hook's environment has `AGENT_SKIP_VERIFY_GATE=1` (the user's escape hatch for one session), THE gate
  SHALL exit 0.
- R8. WHEN `hook_event_name` is `Stop` and `background_tasks` is an array with an entry whose `status` is `running` or
  `pending` and whose `type` is `subagent`, `workflow` or `teammate`, or is `shell` with a `command` containing
  `VERIFY_CMD` (or `VERIFY_BIN` when that differs), THE gate SHALL exit 0.
- [PROPERTY] R9. SubagentStop SHALL decide as it would with no `background_tasks` at all, whatever the list holds.
- [PROPERTY] R10. Stop with only non-exempt entries in `background_tasks` SHALL decide as it would with none.
- R11. IF the payload isn't JSON, or `background_tasks` is missing, isn't an array, or has an unknown type or status,
  THEN THE gate SHALL grant no exemption and decide on the tree.
- R12. WHILE the directory isn't kit-enabled (no `ENABLE_MARKER` found for it), THE gate SHALL exit 0.
- R13. WHILE in a multi-repo workspace, THE gate's checkout SHALL be the workspace root, covering every repo
  (`kc_repos`). The changed files are each repo's, prefixed with its path. The exception is a session inside a linked
  worktree of one of those repos: then the checkout is that worktree alone, and its config still comes from the
  workspace root.
- R14. IF `VERIFY_STAMP` is empty, THEN THE gate SHALL exit 0 (it is off), and `kit-info health` SHALL say so with a
  WARN (core-workflow D-11: A).

### The verify stamp (the interface core-verify writes)
- R15. THE stamp SHALL be the file `<checkout>/<VERIFY_STAMP>` (checkout as in R13). It holds exactly one line: the
  checkout's fingerprint (64 lowercase hex characters, as `kit_fingerprint` prints it), then a newline. Any other
  content, or a file that is missing or can't be read, SHALL count as no passing run.
- R16. THE core SHALL provide `kit_stamp_file <dir>`, `kit_stamp_write <dir>` and `kit_stamp_ok <dir>` in
  `lib/kit-common.sh`. `kit_stamp_file` prints the stamp's path for `<dir>`'s checkout (R13, R15), or nothing when
  `VERIFY_STAMP` is empty (D-11: A); there is no fallback path. `kit_stamp_write` writes the stamp for that checkout atomically (a temporary file next to
  it, then `mv`). `kit_stamp_ok` is the gate's test. core-verify writes the stamp only through `kit_stamp_write`.
- [PROPERTY] R17. For any tree of synthetic files:
  - `kit_stamp_write` followed by `kit_stamp_ok` with nothing changed SHALL be true;
  - adding, changing or deleting any file that `FINGERPRINT_EXCLUDE` doesn't exclude SHALL make it false;
  - changing only excluded paths SHALL leave it true.

### The test guard (`PreToolUse`, `Edit|Write|MultiEdit`)
- R18. WHEN an edit targets a protected test that exists on the base branch, in a kit-enabled repo, THE guard SHALL
  exit 2. The message names the file and the base, says to change the code and not the test, and names
  `touch .agent/allow-test-edits` as the user's override.
- R19. WHEN the protected test doesn't exist on the base (a new test), THE guard SHALL allow the edit (exit 0).
- R20. WHEN the payload's `agent_type` equals `AGENT_IMPLEMENTER` and the file is committed at HEAD, THE guard SHALL
  exit 2, even though the file isn't on the base.
- R21. A test is protected when it matches the repo's `PROTECTED_TESTS` (space-separated globs relative to the repo
  root, which replace the defaults). Without that, it is protected when it matches the core's built-in globs or the
  kit's `PROTECTED_TEST_GLOBS`, which only add to them.
- R22. WHEN the file is under one of the repo's `VENDORED_PATHS`, THE guard SHALL answer `ask` with the reason, before
  any test check.
- R23. WHILE `.agent/allow-test-edits` exists in the repo or its main checkout (or, in a workspace, the workspace
  root), THE guard SHALL allow test edits. Vendored paths still ask.
- R24. IF the base branch doesn't resolve, THEN THE guard SHALL protect what HEAD has. Its message names where to set
  `BASE_BRANCH` (the first `REPO_CONFIG` file).
- R25. WHILE in a multi-repo workspace, paths SHALL be relative to the edited file's repo, the base SHALL be that
  repo's, and config SHALL come from the workspace root.

### The shell guard (`PreToolUse`, `Bash`)
- R26. WHEN a command matches a production rule, THE guard SHALL exit 2 with
  `Blocked by <KIT_NAME> guard: <label> — …`, unless an allow-commands line matches. This applies everywhere on the
  machine, whether or not the directory is kit-enabled. The production rules are the core's built-in rules plus the
  kit's `GUARD_PROD_RULES`. The built-in rules are those core-workflow D-10 (A) keeps: publishing and production
  migrations; the hosting providers are the kit's.
- R27. WHEN a command names a database URL whose host isn't local, or runs a database client with `-h`/`--host` and a
  host that isn't local, THE guard SHALL exit 2 unless an allow-commands line matches. The local hosts are the core's
  built-in list, plus the kit's `GUARD_LOCAL_DB_HOSTS`, plus the repo's `LOCAL_DB_HOSTS`.
- R28. WHEN a command runs a destructive database tool (the core's built-in list plus `GUARD_DESTRUCTIVE_DB`), and
  the database it would hit is not local, THE guard SHALL exit 2. It finds that database as today: an inline URL,
  else the first URL line in `.env.local` or `.env` in the cwd or the repo root, else `$DATABASE_URL`.
- R29. WHEN a command references a real `.env` file, THE guard SHALL exit 2 unless an allow-commands line matches.
  These don't count as references: `.env.example`, `.sample`, `.template` and `.defaults`; existence tests;
  `cp <template> .env`; and the kit's own `REPO_CONFIG` files whose names end in `.env`.
- R30. WHEN a command matches a line of the global deny list (`~/.config/<KIT_NAME>/deny-commands`), THE guard SHALL
  exit 2, wherever it runs. WHEN it matches a line of a repo's deny list (`<config dir>/deny-commands` or
  `.agent/deny-commands`, in the repo or its main checkout) in a kit-enabled repo, it SHALL also exit 2. The config
  dir is the directory that holds `ENABLE_MARKER`. Allow-commands lines don't exempt deny lists.
- R31. WHEN a command matches a snapshot-rewrite rule (the core's built-in rules plus `GUARD_SNAPSHOT_RULES`) in a
  kit-enabled repo, and `.agent/allow-test-edits` doesn't exist, THE guard SHALL exit 2. Allow-commands lines don't
  exempt it.
- R31a. WHEN an agent runs a file under `ACTIONS_DIR` (user-steps' key) as `bash <file>`, `sh <file>`,
  `source <file>`, `. <file>` or `<file>` itself, THE shell guard SHALL exit 2 everywhere. The message says that
  action scripts are the user's to run. Reading one (`cat`, `less`, `ls`) SHALL stay allowed, and no allow-commands
  line exempts it (core-workflow D-3: A). The directory comes from `ka_val ACTIONS_DIR`, matched relative to the cwd,
  the repo root and the workspace root, and as an absolute path. These forms SHALL refuse too (core-workflow D-19: A):
  a script run after `cd` into `ACTIONS_DIR` in the same command (`cd <dir> && bash 01-x.sh`, `cd <dir>; ./01-x.sh`);
  a script named relative to the hook's cwd when the cwd is inside `ACTIONS_DIR` (`bash 01-x.sh`, `./01-x.sh`); and a
  script behind `env`, `exec`, `nohup` or `timeout <n>`. Reading stays allowed in every case, including from inside
  the directory (`cat 01-x.sh`, `ls`). Deeper indirection (a script that runs one, an alias, `eval` of a variable) is
  past what a command-text tripwire can see.
  Known limit (R31a and R31b both; D-6, D-9, D-10): a shell's `-c` run from inside `ACTIONS_DIR` (N4: the `-c` code is
  one bare word that ends the command) can still run an action script through what the shell reads from the
  environment or from files, none of which the command text shows: `BASH_ENV` (or `ENV`) set in a form the guard can't
  read as an assignment (`declare -x`, `read`, an escaped or quoted name); a `PATH` with `.` or an empty entry; functions
  from `export -f` or `set -a`; and build files such as a Makefile. Main before T13 (fdf621c) let the same commands
  through without the `-c`, so this is no new loosening. The guards are a tripwire (D-6), not a sandbox.
  `tests/test-kit-guard-round8.sh` pins these cases as the known limit (D-10), and `tests/test-kit-guard-round6.sh`
  pins the first four `BASH_ENV` spellings, so a later fix flips them on purpose.
- R31b. Hawthorne's forbidden list (`HW_FORBIDDEN` in `lib/hawthorne/policy.sh`) SHALL gain one core entry,
  "running a user action script", built from `ka_val ACTIONS_DIR` with `hw_glob_ere` and `HW_C`'s command positions,
  so a run's guard and `kit-info forbidden` refuse the same forms R31a refuses. Reading one stays allowed, including
  with an option that ends in `c` (`ls -lc <dir>/`, `wc -c <file>`): only a shell's own `-c` counts as one. The run
  guard reads the command text alone, so R31a's cwd form isn't in this entry; in a run, the kit's shell guard covers
  it. The `cd <dir> && …` form is. The user approved this addition up front (core-workflow D-3: A, 2026-11-14) and
  its follow-ups (D-18, D-19); it is the only change to `lib/hawthorne/`.
- R32. WHILE in a multi-repo workspace, "kit-enabled" and the config dir SHALL be the workspace root's (`kc_find_root`),
  and repo deny lists SHALL be read from the workspace root as well as from the repo the command runs in.

### Fail-closed
- R33. IF `jq` or `git` isn't on PATH, a library the hook sources can't be loaded, no adapter is found, or the adapter has a
  line that isn't `KEY=value`, or the hook's own code exits with anything but 0 or 2, THEN THE shell guard SHALL exit 2
  for every command and THE test guard for every edit. Their message SHALL name the cause and end with
  `kit-info health`. THE Stop gate SHALL exit 2 too, apart from R6. For the Stop gate this includes any git call
  that `kit_changed_source` makes failing: `git status` on the base branch as well as on a branch, `git diff`, and
  either one in any repo of a workspace (core-hooks D-2, core-workflow D-19).
- R34. IF the shell guard's or the test guard's payload isn't JSON, THEN it SHALL exit 2. A JSON payload with no
  command or file path (another tool) exits 0.
- R35. IF an entry in `GUARD_PROD_RULES`, `GUARD_SNAPSHOT_RULES` or `GUARD_DESTRUCTIVE_DB` isn't `label|cmd:<words>`
  or `label|re:<ERE>`, or its ERE doesn't compile, THEN THE shell guard SHALL refuse every command. The message names
  the key and the entry's label.
- R36. IF a line in any deny-commands or allow-commands file the guard reads isn't a valid ERE, or such a file exists
  but can't be read, THEN THE shell guard SHALL refuse every command. The message names the file, and the line
  number for a bad line (core-workflow D-19: A for the unreadable file).
- R37. THE `kit-info health` command SHALL report FAIL for:
  - each entry in R35 and each line in R36 (adapter keys, the current repo's policy files and the global ones), one
    FAIL each;
  - each kit hook that doesn't give the expected answer to its synthetic probe (design.md, Health).

  It SHALL report WARN when the Stop gate is off (R14), when `WEAKENED_ENV` doesn't list `AGENT_SKIP_VERIFY_GATE`,
  and when `WEAKENED_FILES` doesn't list `.agent/allow-test-edits`.
- [PROPERTY] R38. For every guard on both mock kits, each can't-run cause in R33 (missing `jq`, a missing adapter, a
  bad adapter line, a bash error), and each broken pattern in R35 and R36, SHALL turn that guard's allowed case into a block.

### Speed: hooks run on every tool call
- [PROPERTY] R39. Every adapter key a kit hook reads SHALL be read with `ka_val`. No `$(ka_get …)`,
  `$(ka_list …)`, `< <(ka_get …)` or `ka_get … |` SHALL appear in `hooks/kit-*.sh`, in `lib/kit-common.sh`,
  `lib/kit-rules.sh`, or in the `lib/common.sh` functions they call. That includes `kc_config_name`, which today runs
  `ka_get REPO_CONFIG | head -n1` and moves to `ka_val`. A test checks this statically.
- R40. THE adapter SHALL be parsed once per hook process, when `lib/adapter.sh` is sourced. The shell guard's rule
  lists SHALL be compiled once per process, in bash, without a subprocess per entry.
- R41. A kit hook SHALL run no `adapter.sh` function. The one exception is `kit_list_repos`, which `kc_repos` already
  calls in a workspace.

### Registration (the data core-install reads)
- R42. THE core SHALL describe each kit hook in `hooks/kit-hooks.json`: its event, matcher, script (relative to the
  core), timeout, and the adapter keys it needs set. A test SHALL check that:
  - every entry's script exists and is executable;
  - every `hooks/kit-*.sh` has an entry;
  - every event is `PreToolUse`, `PostToolUse`, `Stop` or `SubagentStop` (`PostToolUse` is for core-verify's
    formatter, `hooks/kit-format-and-lint.sh`, which core-verify T13 adds to this file);
  - neither Hawthorne hook appears.
- R43. THE core SHALL offer no adapter key that switches off one of these hooks or removes a built-in rule.

### Tests
- R44. Each guard SHALL have a blocked case and an allowed case against both mock kits (`tests/mocks/web`,
  `tests/mocks/workspace`). Both kits SHALL also cover:
  - Stop with a running background subagent (passes) and SubagentStop with one (still blocks);
  - a broken pattern, and a guard that can't run.
- R45. New cases SHALL go in new `tests/test-*.sh` files. The mock kits' files SHALL only gain lines (D-1). Every
  existing test SHALL pass unchanged.
- R46. Test fixtures that name a deploy command, a publish command or a `.env` file SHALL be written with the file
  tools, and the tests SHALL read them as data. No command line typed while building or running the tests should
  name them: the session's own guards scan command lines.

## What changes, and what must not

**Changes:**
- New files: `hooks/kit-require-verify.sh`, `hooks/kit-guard-tests.sh`, `hooks/kit-guard-bash.sh`,
  `hooks/kit-hooks.json`, `lib/kit-common.sh`, and new `tests/test-kit-*.sh` files.
- `lib/adapter.sh`: new keys.
- `lib/common.sh`: changes that don't alter behaviour. `kc_repo_fingerprint` is split out of `kit_fingerprint`, and
  that function, `kc_repos` and `kc_config_name` read keys with `ka_val`.
- `lib/hawthorne/policy.sh`: the one forbidden-list entry of R31b (D-3: A), and nothing else.
- `bin/kit-info`: health lines, and a `guards` subcommand.
- `ADAPTER.md`, `AGENTS.md`, `README.md`.
- The mock kits' `adapter.conf`: additions only.

**Must not change:**
- `lib/hawthorne/` apart from R31b's entry, `lib/moab/`, `lib/status/`, and `hooks/hawthorne-*.sh` (no other
  behaviour change to Hawthorne, Moab or kit-status).
- Every existing `tests/*.sh`, including `tests/run.sh`.
- The web kit and the work kit: nothing outside this repo.

## Out of scope
- `format-and-lint.sh`, and the tool probes in `lib-common.sh` (`probe_tool`, `reinstall_hint`, `semgrep_spec`, the
  Playwright MCP). These belong to core-verify, and the browser parts to the web kit.
- Writing the stamp. core-verify does that, through R16's `kit_stamp_write`.
- Registering the hooks in a kit's settings, and the migration note (core-install).
- Slot "unfilled" reporting (capability-slots, S3). These guard lists have built-in defaults, so they are never
  unfilled.
- Blocking only once per fingerprint (the web kit's D-17, deferred) and adding `NotebookEdit` to the test guard's
  matcher. Both would change decisions the web kit makes today.
- Changing what a Hawthorne run refuses (its weakened lists, `GUARD_HOOK`'s default), apart from R31b.
- Slimming the web kit to use these hooks (a separate night in that repo).
- Edits to a test made through the shell (`sed -i`, `cp` over it). The test guard sees only Edit/Write/MultiEdit,
  as today, and the shell guard is a tripwire, not a boundary.

## Self-critique (for the reconcile session)
- **A conflict with AGENTS.md, settled by core-workflow D-5.** It says a new key gets "a case in
  `tests/test-kit-info.sh`", which compares the exact key list, but D-1 locks that file. Under D-5 (A), before S1 the
  user changes that test once so its lists come from `tests/fixtures/kit-info-*.tsv`. T1 adds its five keys there, in
  `KA_KEYS` order, and its other cases go in `tests/test-kit-hooks-keys.sh`.
- **These are tightenings, not loosenings.** Compared with the web kit, the shell guard now blocks in these cases: a
  payload that isn't JSON, `jq` or `git` missing, a broken deny or allow line, and a bash error inside the hook. A
  kit may only add to what is forbidden, so that is allowed. None of these cases is in the web kit's tests (it has no
  shell-guard tests). The Stop gate keeps its one tested non-JSON case (test 15: decide on the tree).
- **There are two possible loosenings, both decided.** D-10 (A) leaves the web kit's eight hosting rules to its
  adapter, so a kit that doesn't add them has no interactive guard on those CLIs (Hawthorne's core list still blocks
  them in runs). D-11 (A) turns the gate off for a kit without a stamp. Two things guard
  against them: the parity test (T6), and MIGRATION.md listing every line.
- **R3 is checked with answers pinned in the test.** The tests never run the web kit (tests must not need another
  repo), so the web kit has to stay frozen for the campaign. campaign.md's risk table says it does.
- **Two ways to fail open remain, and the core can't reach them.** A hook script that is missing, and a hook that
  times out, both let the call go ahead in Claude Code. Health probes and absolute paths reduce the first; the
  second is unchanged from today (design.md, Failure modes).
- **Health's new lines.** The probes add PASS and WARN lines to `kit-info health`. From reading
  `tests/test-kit-info.sh:77-274`, its assertions match patterns and exit codes, not whole outputs, so the new lines
  shouldn't break them. That is inferred; T7's verify confirms it.

## Milestones
None: the campaign's budget governs (`docs/specs/core-workflow/campaign.md`), so the table has no rows.

| id | milestone | target |
|---|---|---|
