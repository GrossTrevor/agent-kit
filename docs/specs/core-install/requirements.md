# core-install: the install mechanics in the core, and release 0.3.0

Stage S4 of the core-workflow campaign (`docs/specs/core-workflow/campaign.md`). Follows `specs-brief.md`.

**Decisions:**
- `core-install` D-1, decided: **C**. The check-tools runner (`kit-info tools`) and enable-repo's generic part
  (`tools/kit-enable.sh`) move too, with the release tasks last. You accepted that this likely means a second night.
- `core-workflow` D-4, decided: the status skill is `/kit-status`. core-pipeline changes the default, and MIGRATION.md
  lists it.
- `core-workflow` D-5, decided: **A**. Before S1 the user changes `tests/test-kit-info.sh` once so its key lists come
  from `tests/fixtures/kit-info-defaults.tsv` and `-full.tsv`; T2 adds fixture lines.
- `core-workflow` D-6: closed as a duplicate of D-4.
- `core-workflow` D-10 to D-14, decided 2026-11-14 (all A): the eight hosting-provider guard rules are the web kit's
  (MIGRATION.md lists them); no `VERIFY_STAMP` means no Stop gate; hints come from `kit_tool_hint`, which core-verify
  registers in S2 and `kit-info tools` asks (no `TOOL_HINTS` key); and this spec runs as two stages, S4a (T1-T12) and
  S4b (T13-T19). No decision is open.

## Context

**The problem.** After S1 to S3, the core holds the kit hooks, `agent-verify`, and the pipeline's agents and skills
as templates. But only the web kit's scripts know how to put a kit on a machine and turn it on in a repo:
- `install.sh` copies, links, renders, places files without overwriting edits, merges `~/.claude/settings.json` with
  the hooks, and writes the shared-rules block;
- `check-tools.sh` probes and installs the tools;
- `enable-repo.sh` writes a repo's starting files, git excludes and the secret-scanning pre-commit hook;
- `kit-metrics` (`lib/metrics`).

The work kit would have to copy all of that, and copies drift. So the mechanics move into the core, the kit supplies
only what differs, and release 0.3.0 ships a migration note that both kits follow (D-22).

**Who uses it:**
- **Kit maintainers** (the user): run their kit's install and enable scripts, which now call the core's.
- **Kits** (the web kit; the work kit; the mock kits in tests): describe what differs through adapter keys and
  `adapter.sh` functions.
- **Every Claude Code and Codex session** on the box gets the settings, hooks, rules, agents and skills installed.

**Why now.** It's the campaign's last stage. Without it, 0.3.0 has hooks and templates that no kit can install
without copying the web kit's scripts.

**Sources, read 2026-11-14:** web kit `install.sh` (120 lines), `enable-repo.sh` (208), `check-tools.sh` (74),
`claude/settings.template.json` (82), `lib/templates/`, `lib/metrics` (24), `lib/hooks/lib-common.sh:110-175`
(probes). Also the other core-workflow specs as written so far (core-hooks, core-pipeline, user-steps).

## Requirements

### The installer
- **R1.** WHEN a kit runs `<core>/tools/kit-install.sh` THE installer SHALL install the kit whose `kit/adapter.conf`
  sits next to that `core/` (the directory holding both, "the kit directory") for the current user. It ignores
  `$KIT_ADAPTER`.
- **R2.** IF it runs as root, or with `CLAUDECODE` set, or an item in `REQUIRED_TOOLS` isn't on PATH, or
  `kit-info health --no-verify` prints a `FAIL adapter` line, or `KIT_NAME` isn't a plain name
  (`^[a-z0-9][a-z0-9._-]*$`), THEN THE installer SHALL exit 1 before writing anything, and name the reason. Every check
  that can refuse an install runs before the first write, so a refusal leaves the machine as it was. These are the
  checks in R2, R7, R8, R10, R15, R17 and R22 to R28.
- **R3.** WHEN run with `--print-settings` THE installer SHALL print the merged `~/.claude/settings.json` it would write,
  and write no file.
- **R4.** WHEN run with `--help` THE installer SHALL print its header comment and exit 0. An unknown flag exits 2.
- **R5.** WHEN it finishes THE installer SHALL print one summary and exit 0. The summary covers what it installed, the
  edited files it kept, the files it pruned, the hooks it skipped for unset `needs`, and each warning.

### Files and commands
- **R6.** WHEN installing THE installer SHALL replace `INSTALL_HOME` with a copy of the kit directory. It copies into a
  sibling directory first and swaps it in, so a failed copy leaves the earlier install whole. It also creates the
  config directory, `~/.config/<KIT_NAME>/` (fixed, the path core-hooks' shell guard reads, its R30), and in it the
  policy files `deny-commands` and `allow-commands`. Each gets a one-line header, and only when missing.
- **R7. [PROPERTY]** THE installer SHALL never remove a directory other than an earlier install of the same kit. IF
  `INSTALL_HOME` is not under `$HOME` at least two levels down, or is one of the shared directories (`~/.claude`,
  `~/.codex`, `~/.config`, `~/.local`, `~/.local/share`, `~/.local/bin`, `INSTALL_BIN`), or is, holds or is inside
  `~/.config/<KIT_NAME>`, `~/.claude/agents` or `~/.claude/skills`, or exists, isn't empty, and doesn't hold
  `core/VERSION` and `kit/adapter.conf`, or holds a `kit/adapter.conf` whose `KIT_NAME` isn't this kit's, THEN it SHALL
  exit 1 and remove nothing. (core-install D-5: A.)
- **R8.** WHEN installing THE installer SHALL link, in `INSTALL_BIN`, every file in the installed core's `bin/` and each
  `INSTALL_LINKS` item. IF a link's path holds something that isn't a symlink, THEN it SHALL exit 1 and name it. IF
  the symlink points outside `INSTALL_HOME`, THEN it SHALL replace it and warn. IF `INSTALL_BIN` isn't on PATH, THEN it
  SHALL warn.

### Rules and the shared-rules block
- **R9.** WHEN installing THE installer SHALL render each core `rules/*.md` into `INSTALL_HOME/rules/`, using the
  installed core's `kit-info render` (so `@KIT@` is the installed copy).
- **R10.** IF an `INSTALL_RULES` path doesn't exist, isn't inside the kit directory, or would install over a rendered
  core rules file, THEN THE installer SHALL exit 1.
- **R11.** WHEN installing THE installer SHALL write one block, marked `<!-- KIT_NAME:begin -->` and
  `<!-- KIT_NAME:end -->`, into `~/.claude/CLAUDE.md`. It holds an `@<path>` import of each rules file in this order
  (core-pipeline's):
  1. the core's rules other than `CORE-RULES.md`, by name (`WORKFLOW-RULES.md`);
  2. the `INSTALL_RULES` files, in their order;
  3. `CORE-RULES.md`.
- **R12.** WHEN `INSTALL_CODEX_RULES` is set THE installer SHALL write the same marked block into that file, holding
  the rules files' contents in the same order. IF it's set empty, THEN that file is left alone.
- **R13. [PROPERTY]** THE installer SHALL keep the text outside its block byte for byte, apart from trailing blank lines
  before the block, which become exactly one. A file holds at most one block per kit, and another kit's block is kept.
- **R14.** IF a file has this kit's begin marker without an end marker after it, or an end marker without a begin,
  THEN THE installer SHALL leave that file untouched, warn, and go on.

### Agents and skills
- **R15.** WHEN installing THE installer SHALL render each core agent template `agents/<name>.md` to
  `~/.claude/agents/<value>.md`, and each core skill directory `skills/<name>/` to `~/.claude/skills/<value>/`.
  - The value is that of the key `AGENT_<NAME>` or `SKILL_<NAME>` (upper case, `-` as `_`) when the key exists, and
    `<name>` otherwise.
  - Files ending `.md` are rendered, and other files are copied.
  - A template that fails to render stops the install in the check phase.
- **R16.** WHEN `INSTALL_CLAUDE_DIR` is set THE installer SHALL place its `agents/*.md` and `skills/*/` as they are.
- **R17.** IF two sources give the same destination, THEN THE installer SHALL exit 1 and name both.
- **R18. [PROPERTY]** THE installer SHALL never overwrite a placed file that exists, differs from the new content, and
  doesn't match the hash its manifest recorded. It keeps the file, keeps its manifest line, and lists it.
- **R19.** THE installer SHALL keep its manifest at `~/.config/<KIT_NAME>/installed.sha256`, in the format the web kit
  uses today (`<sha256> <path>`, one a line), and read paths that contain spaces correctly.
- **R20. [PROPERTY]** WHEN a file in the manifest is no longer installed THE installer SHALL delete it only if its hash
  matches the manifest, and then remove the skill directory if it's left empty. An edited file is kept and listed on
  every install until the user removes it. A file that isn't in the manifest, or isn't under `~/.claude/agents/` or
  `~/.claude/skills/`, is never deleted.

### Settings
- **R21.** WHEN installing THE installer SHALL build the new settings from three layers:
  1. the core's base (`templates/settings.json`);
  2. the kit's `INSTALL_SETTINGS`;
  3. what it generates: `Edit` denies for `INSTALL_HOME/**` and the config directory, the hook registrations, and
     `sandbox.failIfUnavailable`.
  A kit's permission and sandbox lists add to the core's, and never replace them.
- **R22.** WHEN registering hooks THE installer SHALL add one group for each entry of the core's
  `hooks/kit-hooks.json` (core-hooks' schema 1), then each entry of the kit's `INSTALL_HOOKS` file (the same schema,
  with scripts relative to the kit directory).
  - Each group gets the entry's event, its matcher (no `matcher` key when it's null), an absolute command path into
    `INSTALL_HOME`, and its timeout when it isn't null. The path is bare, and single-quoted only when it holds a
    character outside `[A-Za-z0-9._/+@-]`. IF `INSTALL_HOME` holds a single quote, THEN it SHALL exit 1 in the check
    phase (core-install D-7: A).
  - An entry whose `needs` keys aren't all set is skipped, and the summary says so.
  - IF the file has another schema, an entry names a script the kit directory doesn't hold as an executable file, an
    event outside the set design.md lists, or a timeout that isn't a positive whole number, THEN it SHALL exit 1.
- **R23. [PROPERTY]** THE installer SHALL never register `hooks/hawthorne-*.sh` or any `PermissionRequest` hook, which
  exist only in a run's overlay (core AGENTS.md). IF any entry names one, THEN it SHALL exit 1.
- **R24.** IF `INSTALL_SETTINGS` isn't valid JSON, sets `sandbox.enabled` to `false`, or has a `hooks` key, THEN THE
  installer SHALL exit 1.
- **R25.** WHEN `sandbox.failIfUnavailable` is computed THE installer SHALL set it to `true`, unless on Linux `bwrap` is
  missing or can't run, in which case it is `false` with a warning (as today).
- **R26.** WHEN `~/.claude/settings.json` exists THE installer SHALL keep a timestamped backup, then merge:
  - the permission lists and sandbox lists are unions;
  - the user's `sandbox.enabled: false` is kept;
  - for each event, the hook groups whose every command is under `INSTALL_HOME` (absolute or `$HOME/` form, bare or
    single-quoted) are
    dropped. The result is the core's groups, then the kit's, then the user's other groups, in that order, with
    duplicates removed (the first is kept);
  - each `INSTALL_SETTINGS_REMOVE` entry is removed from its list in the user's file, before the merge, so no entry
    of the core's base, the kit's `INSTALL_SETTINGS` or the generated layer can be removed (core-install D-4: A);
  - any other key takes the new value (as today).
- **R27. [PROPERTY]** After a merge, every permission rule, sandbox list entry and hook group the user had is still
  there. The only exceptions are `INSTALL_SETTINGS_REMOVE` entries and hook groups under `INSTALL_HOME`.
- **R28.** IF `~/.claude/settings.json` exists and isn't valid JSON, THEN THE installer SHALL exit 1 and leave it as it was.
- **R29. [PROPERTY]** WHEN the installer runs twice with nothing changed in between THE second run SHALL leave
  `settings.json`, `CLAUDE.md`, the Codex rules file, the manifest and every placed file byte-identical to the first
  run's result (backups aside).

### Tools: `kit-info tools`
- **R30.** WHEN a user runs `kit-info tools` THE command SHALL probe each `CHECK_TOOLS` entry, by running it and not
  only by finding it on PATH. It prints one row per tool: the name, a status (`ok`, `MISSING`, `BROKEN`, `INSTALLED`,
  or `-` for an optional tool that's absent or broken) and a note. It writes nothing.
- **R31.** WHEN the kit's `adapter.sh` defines `kit_probe_tool`, `kit_install_tool` or `kit_tool_hint` THE command SHALL
  ask it first for each tool. It uses the core's own probe, installer or hint only when the function isn't defined or
  exits 3 ("not one of mine").
- **R32.** THE core's probes SHALL be:
  - git, jq and claude;
  - bwrap, on Linux only: it runs a trivial sandbox;
  - gitleaks: its `git` and `dir` subcommands, which need 8.19 or later;
  - semgrep;
  - any other tool: `<tool> --version`.
  Each has a timeout, and a timeout is reported as such.
- **R33.** WHEN run with `--install` THE command SHALL try to install each missing or broken tool, never with sudo, then
  probe it again, and report `INSTALLED` or the hint. Gitleaks is the pinned release (the environment variable
  `GITLEAKS_VERSION`, default 8.24.0, as the web kit's `check-tools.sh:30` reads it; not an adapter key) into `INSTALL_BIN`. On anything other than Linux x64 or arm64 it gives the hint only.
- **R34.** IF a required tool isn't `ok` or `INSTALLED`, THEN THE command SHALL end with `Needs attention: <names>` and
  exit 1. Otherwise it ends with `All required tools work.` and exits 0.
- **R35.** IF the gitleaks that the user's PATH finds first is too old, while a working one is in `INSTALL_BIN`, THEN
  THE command SHALL say to reorder PATH, and count it as needing attention.
- **R36.** WHEN the installer finishes THE installer SHALL run `kit-info tools` as a report. Its exit status never
  changes the installer's.

### Enabling a repo: `tools/kit-enable.sh`
- **R37.** WHEN a user runs `<core>/tools/kit-enable.sh <dir>` THE command SHALL turn the kit on in the git repo holding
  `<dir>` in repo mode, or with `<dir>` as the workspace root in a multi-repo workspace. IF in repo mode `<dir>` isn't
  in a git repo, or is a linked worktree, THEN it SHALL exit 1.
- **R38.** WHEN enabling THE command SHALL write each `ENABLE_FILES` entry (the core's, then the kit's; a kit entry for
  the same destination replaces the core's) only if the destination is missing.
  - Each is rendered with `kit-info render`, then `__PROJECT__` and `__SPECS__` are replaced.
  - `__PROJECT__` is what `kit_project_name` prints, or else the root's basename. `__SPECS__` is `SPECS_DIR`.
  - IF no entry writes `ENABLE_MARKER` and it doesn't exist yet, or a template fails to render, THEN it SHALL exit 1
    before writing anything.
- **R39.** IF `CLAUDE.md` exists without an `@AGENTS.md` line, THEN THE command SHALL leave it alone and add a note.
- **R40.** WHEN, in repo mode, it has just created the marker, and the base can't be found (no `origin/HEAD`, no `main`
  and no `master`) THE command SHALL append `BASE_BRANCH=<current branch>` to the first `REPO_CONFIG` file, with a
  note.
- **R41.** WHEN enabling THE command SHALL, in each repo (the one repo, or each of the workspace's repos):
  - install `.githooks/pre-commit` from the core's template if it's missing;
  - set `core.hooksPath` to `.githooks` when it's unset or already that. Otherwise it leaves it alone and adds a note.
- **R42.** WHEN a commit is made THE pre-commit hook SHALL refuse a staged real env file (`.env`, `.env.*`, `*.env`).
  The exceptions are `*.example`, `*.sample` and `*.template`, and the `REPO_CONFIG` files whose names end `.env`,
  compared as fixed strings. Then it runs gitleaks on what's staged. If gitleaks is missing, it warns and lets the
  commit through. If gitleaks is too old, it refuses. These are the web kit's rules today.
- **R43.** WHEN enabling THE command SHALL add each `ENABLE_EXCLUDES` line to each repo's `info/exclude`, unless that
  file or `.gitignore` already has it. The core's are `.agent/` and `/.claude/worktrees/`, and kits add their own.
- **R44. [PROPERTY]** THE command SHALL never overwrite or delete a file that exists. Running it twice changes nothing
  the second time.
- **R45.** WHEN it finishes THE command SHALL stage what it created in repo mode, commit nothing, and print what it
  created, what it left alone and its notes, ending with "nothing is committed". It exits 0.

### kit-metrics
- **R46.** WHEN a user runs `kit-metrics log <slug> [review_minutes] [escaped_defects]` inside a kit-enabled repo or
  workspace THE command SHALL append one row to `METRICS_FILE` under the main checkout (or the workspace root). The
  header and column order stay as the web kit writes them today.
- **R47.** WHEN logging THE command SHALL compute the row:
  - `commits`, `files`, `added` and `removed` are between the base and `<BRANCH_PREFIX><slug>`, summed over every repo
    that has that branch;
  - `change_level` is read from `RISK_REPORT_FILE` with `RISK_LEVEL_REGEX`, or `unknown`;
  - `review_findings_confirmed` counts the `- [confirmed]` lines in the first `REVIEW_PATHS` file that exists.
  IF no repo has the branch, THEN it SHALL log zeros and warn.
- **R48.** IF the slug isn't a valid spec slug, or `review_minutes` or `escaped_defects` isn't a whole number of zero or
  more, THEN THE command SHALL exit 2 and write nothing.
- **R49.** IF it's run outside a kit-enabled repo or workspace, THEN THE command SHALL exit 1, saying `ENABLE_HINT`.
- **R50.** WHEN a user runs `kit-metrics show` THE command SHALL print the file as a table, or `no metrics yet` when there
  is none. It writes nothing.

### The migration note and the release
- **R51.** THE core SHALL ship `MIGRATION.md` at its root. It has these sections: adopting 0.3.0 (copy-ready steps in
  user-steps' format), new adapter keys, new `adapter.sh` functions, renamed commands, files a kit deletes after
  syncing, and behaviour changes. It names no kit.
- **R52.** THE keys table SHALL list every key in `lib/adapter.sh`'s `KA_KEYS` that 0.2.3 didn't have, with the default
  exactly as `KA_KEYS` gives it, its layer (D-21) and what a kit does about it. Changed defaults (`SKILL_STATUS`, D-4)
  are listed too. `tests/test-migration.sh` checks this against a fixed list of 0.2.3's keys and defaults.
- **R53.** THE renamed-commands table SHALL list every `AGENT_*` and `SKILL_*` key with its 0.3.0 default (D-18, and D-4
  for `/kit-status`), and tell a kit to delete its override to take that default.
- **R54.** WHEN S4 ends THE repo SHALL have `VERSION` `0.3.0` and a `CHANGELOG.md` entry `## 0.3.0 (<date>)` that covers
  all six specs, with no `## Unreleased` heading left.
- **R55.** THE release SHALL leave `docs/specs/` out (`.gitattributes`: `docs/specs/ export-ignore`).
- **R56.** WHEN `tools/release-check.sh` runs THE check SHALL do these steps, and exit 0 only if every one passes:
  - clone `HEAD` into a scratch directory;
  - build the release there with `tools/make-release.sh`;
  - sync it with `tools/sync-core.sh` into a scratch copy of `tests/mocks/web` (which runs the release's own
    `tests/run.sh`);
  - run the synced core's `kit-install.sh` there with a scratch `HOME`, and its `kit-enable.sh` on a scratch repo.
  It writes nothing in the repo (no `dist/`) and nothing outside its scratch directory.
- **R57.** THE core's docs SHALL describe all of this:
  - ADAPTER.md gets an "Install, tools and enable" section with every new key and function, and the hooks file this
    spec reads;
  - README.md's layout shows the new paths;
  - AGENTS.md gets `kit-metrics`' `--help` line range and `kit-info`'s new one.
- **R58.** `tests/test-clean.sh` SHALL pass on every file this spec adds.

## What changes, and what must not

**Changes (core):**
- new: `tools/kit-install.sh`, `tools/kit-enable.sh`, `tools/release-check.sh`, `lib/install/`,
  `templates/settings.json`, `templates/repo/`, `bin/kit-metrics`, `MIGRATION.md`, `.gitattributes`;
- changed: `bin/kit-info` (a `tools` subcommand and its help lines only), `VERSION`, `CHANGELOG.md`, `ADAPTER.md`,
  `README.md`, `AGENTS.md`, and `lib/adapter.sh` (new keys and functions only);
- additions only: the mock kits (D-1);
- new test files: `tests/test-install-*.sh`, `tests/test-tools-check.sh`, `tests/test-enable.sh`,
  `tests/test-metrics.sh`, `tests/test-migration.sh`.

**Must not change:**
- `lib/hawthorne/`, `lib/moab/`, `lib/status/` and `hooks/hawthorne-*.sh`, with no behaviour change;
- `kit-info health`'s checks: `REQUIRED_TOOLS` keeps its meaning, so Moab's preflight is unaffected;
- the existing `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh` (D-1; D-5 for the key list),
  or any existing mock line;
- the hook scripts and `hooks/kit-hooks.json` that S1 and S2 add (this spec only reads them);
- `make-release.sh`, `sync-core.sh` and `core-check.sh`;
- the web kit, and anything outside this repo.

## Out of scope
- Slimming the web kit to call the core's scripts. That's a separate night in its repo after the release (campaign.md,
  Goal). design.md lists what it keeps, so that night has the list.
- The web kit's own enable extras: its `--ci` GitHub workflow, its earlier kit's migration, and its REVIEW.md,
  verify.env and deny-commands templates (it adds them through `ENABLE_FILES`).
- Building the real release and syncing it into any kit. The user does that from main after merging (D-22).
- Two kits installing onto the same machine and sharing destinations. The second sees the first's files as edited and
  keeps them. That's today's behaviour, and this spec doesn't change it.
- Honouring `CLAUDE_CONFIG_DIR`: the settings stay at `~/.claude/`, as today.

## Milestones
None: the campaign's budget governs (specs-brief.md), so the table has no rows.

| id | milestone | target |
|---|---|---|
