# Moving a kit to agent-kit-core 0.3.0

What a kit on 0.2.3 changes to adopt 0.3.0. The keys and functions below are additive: a kit that sets none of them
keeps working, with the defaults shown. ADAPTER.md describes every key in full.

## Adopting it
Do these in the kit's checkout, in order. Write `<the kit's checkout>` as its absolute path.

---

**Step 1 — Sync the release into the kit** (expect: `checksum ok: ...`, then the core's test totals with `# fail 0`).
Copy the tarball and its `.sha256` side by side first: sync-core.sh checks one against the other before it starts.
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.3.0.tar.gz --into <the kit's checkout>/core
```

---

**Step 2 — Edit the adapter.** By hand: in `kit/adapter.conf`, set the keys in "New adapter keys" that the kit needs,
and delete each override "Renamed commands" lists, to take the 0.3.0 default.

---

**Step 3 — Move tool and enable logic into the adapter.** By hand: the kit's own tool probes, installs and hints become
`kit_probe_tool`, `kit_install_tool` and `kit_tool_hint` in `kit/adapter.sh`, and its project name `kit_project_name`
(see "New adapter.sh functions").

---

**Step 4 — Delete the files the core now has.** By hand: each one in "Files a kit deletes after syncing".

---

**Step 5 — Run the core's tests against the kit** (expect: `# fail 0`)
```bash
bash <the kit's checkout>/core/tests/run.sh
```

---

**Step 6 — Run the kit's own checks.** By hand: whatever the kit's checks are; they must pass as before.

---

**Step 7 — Preview the merged settings** (optional: to see what the installer will write; it writes nothing)
```bash
bash <the kit's checkout>/core/tools/kit-install.sh --print-settings
```

---

**Step 8 — Re-run the installer** (in your own terminal) (expect: a summary ending without `refused`)
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```

---

**Step 9 — Check the install** (expect: no `FAIL` line)
```bash
kit-info health
```

---

**Step 10 — Check the tools** (expect: `All required tools work.`)
```bash
kit-info tools
```

---

## New adapter keys
Each default is written exactly as `lib/adapter.sh`'s `KA_KEYS` holds it: list items are joined by `\|`, `{{KEY}}`
and `@CORE@` are filled in when the value is read, and `(none)` means empty. A kit sets a key in `kit/adapter.conf`; a
list key (`l`) replaces the default, and an added key (`a`) adds to it.

| key | default | layer | what a kit does |
|---|---|---|---|
| `INSTALL_HOME` | `~/.local/share/{{KIT_NAME}}` | core | nothing, unless it installs elsewhere |
| `INSTALL_BIN` | `~/.local/bin` | core | nothing |
| `INSTALL_LINKS` | (none) | kit | one `name\|path` a line, for the kit's own commands |
| `INSTALL_RULES` | (none) | kit | its own rules files, read between the core's workflow rules and CORE-RULES |
| `INSTALL_SETTINGS` | (none) | kit | its settings layer: its old template minus the core's base |
| `INSTALL_SETTINGS_REMOVE` | (none) | kit | entries its old installer cleaned up by hand, from the user's own settings file |
| `INSTALL_CLAUDE_DIR` | (none) | kit | a directory of `agents/` and `skills/` it still installs as they are |
| `INSTALL_HOOKS` | (none) | kit | a kit-hooks.json of its own hooks |
| `INSTALL_CODEX_RULES` | `~/.codex/AGENTS.md` | core | set it empty to leave Codex alone |
| `INSTALL_EXTRA_RULES` (0.8.0) | (none) | kit | optional: one `<target>\|<header>` a line, for each other tool's rules file it used to copy the shared rules into by hand; no header is the kit's block in that file, a header (a file in the kit) makes the whole file |
| `CHECK_TOOLS` | `git required\|jq required\|claude required\|bwrap required needed for Claude Code's sandbox (Linux only; skipped elsewhere)\|gitleaks required secret scanning: agent-verify and the pre-commit hook\|semgrep optional agent-verify's code scanner` | core; kits add | a line per tool of its own |
| `ENABLE_FILES` | `@CORE@/templates/repo/AGENTS.md AGENTS.md\|@CORE@/templates/repo/CLAUDE.md CLAUDE.md` | core; kits add | its config and REVIEW.md templates |
| `ENABLE_EXCLUDES` | `.agent/\|/.claude/worktrees/` | core; kits add | its own tool output directories |
| `SKILL_STATUS` (changed) | `kit-status` | core | delete its override (see "Renamed commands") |
| `SKILL_SHIP` (changed in 0.7.0) | `overstreet` | core | delete an override that sets `ship`: Claude Code's own `/ship` takes that name, and it pushes (see "Renamed commands") |
| `ACTIONS_DIR` | `.agent/actions` | core | nothing; set it to keep the user's action scripts elsewhere |
| `GUARD_PROD_RULES` | (none; the core's built-in rules always apply) | core; kits add | its own hosting or deploy CLIs, as `label\|re:<ERE>` or `label\|cmd:<words>` lines (a kit that moved from its own guard copies its provider rules here) |
| `GUARD_DESTRUCTIVE_DB` | (none; built-in ORM entries) | core; kits add | nothing, unless its stack has another destructive tool |
| `GUARD_LOCAL_DB_HOSTS` | (none; built-in local names) | core; kits add | nothing, unless it names a local host differently |
| `GUARD_SNAPSHOT_RULES` | (none; built-in snapshot-rewrite rule) | core; kits add | nothing, unless its test runner has another rewrite flag |
| `PROTECTED_TEST_GLOBS` | (none; built-in test globs) | core; kits add | its stack's test-file globs the built-ins miss |
| `BASE_BRANCH_FALLBACKS` (0.4.0) | `main master` | core | nothing, unless its repos' base has another name and no `origin/HEAD`: list it, in order, with `master` |
| `VERIFY_STACKS` | (none) | kit | `js` and/or `py`, or a path to its own module |
| `VERIFY_GRAPHS` | (none) | kit | `<stack>\|<command>` when it has a better package graph |
| `FORMATTERS` | (none) | kit | the modules that format edited files (`js`, `py`, or its own) |
| `SCAN_RULE_PACKS` | (none) | kits add | its own semgrep rule pack paths |
| `CLIENT_EXPOSED_PREFIXES` | (none) | kits add | its framework's client-exposed variable prefixes, without the trailing `_` |
| `VALUE_RULES` | (none) | kits add | `<label>\|<ERE>` for identifiers it must never commit |
| `VALUE_ALLOW` | (none) | kits add | documented fake values those rules would match |
| `TEST_STACK_HINTS` | (none) | kit | one line naming its test frameworks, for the test-writer |
| `WORKTREE_DEPS_NOTE` | (none) | kit | one line on dependencies in a worktree, for the implementer |
| `REVIEW_CHECKS` | `authorization gaps (client and server side)\|data loss in migrations\|injection\|secrets in output or logs\|cross-package breakage\|races\|tests that assert implementation details` | core; kits add | its stack's checks (no commas in an item) |
| `ONBOARD_STEPS_FILE` | (none) | kit | a file of extra onboarding steps |
| `TOOLS_CHECK_CMD` | (none) | core | set `TOOLS_CHECK_CMD=kit-info tools`, so the onboard skill checks the tools; delete any line of its own |
| `E2E_FRAMEWORK` | (none: a required choice, reported when unset) | kit default; repo wins | its default framework, if any |
| `E2E_FRAMEWORK_DIRS` | `@CORE@/lib/slots/e2e` | core; kits add | a directory of its own framework files |
| `VERIFY_BIN` (changed use) | (as before) | kit | `@CORE@/bin/agent-verify`, with `VERIFY_CMD=agent-verify` and `RISK_REPORT_CMD=agent-verify diff` |
| `GUARD_HOOK` (changed use) | (as before) | kit | `@CORE@/hooks/kit-guard-bash.sh` |
| `GUARD_HOOK` (changed kind, 0.9.0) | (none) | kit | nothing, unless it has several guards: one `GUARD_HOOK` line each, and a run's overlay passes only a rule every guard passes. One line naming an executable file works as before; a directory, or a value that can't be read, now refuses every rule |
| `OVERLAY_STAR_PREFIXES` (0.9.0) | (none) | kit | optional: one command prefix a line (`git`, `npm test`). A rule outside the core's may end in ` *` only after one of them. Empty: any. An overlay written before 0.9.0 must be rewritten and approved again |
| `OVERLAY_RULE_REFUSE` (0.9.0) | (none) | kit | optional: one ERE a line. A rule outside the core's that matches one is refused at the dry run, `--add` and the lint |
| `OVERLAY_ASK_RULES` (0.9.0) | `allow` | kit | optional: `refuse` parks a command the user's ask rules cover, instead of letting the run's gate approve it. Anything but `allow` or `refuse` is read as `refuse`, and health FAILs |
| `VERIFY_STAMP` (existing) | (none) | kit | set it (e.g. `.agent/verify-stamp`), or the Stop gate is off and health WARNs |
| `VERIFY_STAMP_TRUSTED` (0.4.0) | (none) | kit | optional: a directory outside every repo (e.g. `~/.config/<kit>/stamps`) where a hook records bare verify passes; the Stop gate then trusts only those |
| `PREFLIGHT_VERIFY` (0.4.0) | run | core | `stamp` makes preflight inside Claude Code check the trusted stamp instead of running verify; it needs `VERIFY_STAMP_TRUSTED` |
| `VERIFY_KIT_MODES` (0.4.0) | (none) | kit | optional: one `<mode>\|<path>[\|user,before-config]` a line, for commands of its own that `agent-verify <mode>` runs |
| `TEST_EVIDENCE_EXTRA` (0.4.0) | (none) | kit | optional: EREs for its test runners' summaries that the default evidence pattern misses |
| `VALUE_EXCLUDE` (0.4.0) | (none) | kit | optional: path globs (generated files) exempt from `VALUE_RULES` and `IDENTIFIER_PATTERNS` only |
| `AUDIT_VALUES` (0.4.0) | `off` | core | `on` makes `agent-verify audit` check tracked files against `VALUE_RULES` and `IDENTIFIER_PATTERNS` |
| `AGENT_ISOLATION` (0.5.0) | `worktree` | kit | optional: `none` when its repos can't build in a git worktree, so tasks run in place one at a time; `caller` to ask `kit_isolation` per repo |
| `SPECS_TRACKED` (0.5.0) | `yes` | kit | optional: `no` when its specs are personal (never committed, read from the main checkout) |
| `USER_LABEL` (0.5.0) | `user` | kit | optional: the name written as `**Answer (<label>):**` when a decision is answered (letters, digits, `.`, `_`, `-`; at most 32) |
| `CHECK_WORKSPACE_REPOS` (0.5.0) | `off` | kit | optional: `on` makes `kit-status --check` run its git checks in each repo of a multi-repo workspace |
| `HANDOFF_TEMPLATE` (0.5.0) | (none) | kit | optional: a file of hand-off steps (the morning-actions syntax) when its review system has no push |
| `RUN_FOLD_FIXUPS` (0.6.0) | `off` | kit | optional: `on` lets a run's lead fold the night's own `fixup!` commits with `hawthorne fold` (in-place tasks only; see ADAPTER.md, A run's overlay) |
| `ENABLE_CORE_FILES` (0.6.0) | `on` | kit | optional: `off` when its repos are team-owned, so `kit-enable` skips the core's AGENTS.md and CLAUDE.md (a kit item must then write `ENABLE_MARKER`) |
| `ENABLE_PRECOMMIT` (0.6.0) | `hookspath` | kit | optional: `gitdir` puts the pre-commit hook in each repo's git directory and leaves the worktree and git config alone (see ADAPTER.md, Install, tools and enable) |
| `REPO_CONFIG_EDIT` (0.7.0) | (none; the first `REPO_CONFIG` entry) | kit | optional: the `REPO_CONFIG` entry the core's hints tell users to edit, when it isn't the first (it must equal an entry, or health FAILs) |
| `REPO_DECISIONS_FILE` (0.7.0) | (none; `<SPECS_DIR>/decisions.md`) | kit | optional: where the repo decision log lives, relative to the main checkout with no `..` component |
| `FORECAST_WORKDAYS` (0.7.0) | (none; every day counts) | kit | optional: the days kit-status forecasts count, e.g. `mon-fri` (day names, ranges and commas; invalid values FAIL in health) |
| `SCAN_EXCLUDES_UNTRACKED` (0.8.0) | (none) | kit | optional: untracked paths, anchored at each repo's root, that semgrep and audit's working-tree gitleaks scan skip; a tracked or invalid item is warned about and still scanned, and `full`'s commit scan never skips anything. Adapter-only |
| `SECOND_OPINION_NAME` (0.8.0) | `Codex` | kit | optional: the second opinion's name, when the kit uses another reviewer than Codex |
| `SECOND_OPINION_CMD` (0.8.0) | `codex review --base <base>` | kit | optional: the reviewer's second opinion on committed work (`<base>`, `<repo>`); empty for none. A kit that carried its own reviewer copy for this deletes it, and allows and sandbox-excludes the command in its settings. In a multi-repo workspace, set a command that names `<repo>`, such as `codex -C <repo> review --base <base>` (`-C` is Codex's top-level `--cd`); the allow rule and the `sandbox.excludedCommands` entry become `codex -C * review *`, never `codex -C *` |
| `SECOND_OPINION_ASK_CMD` (0.8.0) | `codex exec --skip-git-repo-check "<prompt>"` | kit | optional: the second opinion that takes a prompt (`<prompt>`, `<base>`, `<repo>`), for the reviewer, /decide and /formal-model; empty for none |
| `TASK_SIZE_NOTE` (0.8.0) | `~200 changed lines per task` | kit | optional: the planner's and WORKFLOW-RULES' task-size rule, for a kit whose own rule is stricter. At the default the planner reads as in 0.7.0, and WORKFLOW-RULES' "Small tasks (~200 lines)" reads "Small tasks (~200 changed lines per task)" |
| `NOTIFY_ACTIONS` (0.9.0) | (none) | kit | optional: set it (e.g. `on`) to push the user only when they have an action: approval, input or sign-in needed, and Hawthorne's halftime |
| `PROJECT_NOTES_FILE` (0.6.0) | `AGENTS.md` | kit | optional: the file /onboard writes project facts into, such as `CLAUDE.local.md` |
| `WEAKENED_ENV`, `WEAKENED_FILES` (existing) | (as before) | kit | list `AGENT_SKIP_VERIFY_GATE`, `AGENT_VERIFY_SKIP` and `.agent/allow-test-edits`; health WARNs when the Stop-gate variable or the allow-test-edits file is missing from the lists (it doesn't check `AGENT_VERIFY_SKIP`, but list it anyway) |

## New adapter.sh functions
Each runs in a child bash through `ka_call`, and is optional. Exit 3 means "not the kit's tool": the core's own probe,
install or hint applies.
- `kit_probe_tool <name>`: exit 0 when the tool works, 1 when it doesn't (the one line it prints says why), 3 when it
  isn't the kit's tool.
- `kit_install_tool <name>`: exit 0 installed, 1 failed, 3 not the kit's tool. `kit-info tools --install` calls it.
- `kit_tool_hint <name>`: prints one line on how to fix the tool; exit 3 when it isn't the kit's tool.
- `kit_project_name`: prints the name kit-enable writes for `__PROJECT__` (else the root's basename).
- `kit_config_file <path> <config|deny|allow>` (0.4.0): says which copy of a repo config or policy file the core
  reads (ADAPTER.md, "Approved config"). Only a kit that approves those files defines it.
- `kit_test_globs <root>` (0.4.0): prints test-file globs for that root, which the test guard adds to the globs in
  force. Exit 3 adds nothing; a crash protects every file under the root.
- `kit_isolation <root>` (0.5.0): prints `worktree` or `none` for a repo, read by `kit-info isolation` only under
  `AGENT_ISOLATION=caller`. Exit 0 printing `worktree` or `none` is the answer; exit 3 means `worktree`; any other exit
  or output means `none`, with a warning, and `kit-info health` FAILs. Under `caller` with no `kit_isolation`:
  `worktree`, and health FAILs.
- `kit_review_units <slug> <ship> <base>` (0.9.0): prints the review units still to open for a spec, one a
  line with five tab-separated fields: `<unit> <repo> <branch> <onto> <title>`, the first four non-empty, `<repo>` a repo
  of the run (`.` in a single repo) and `<branch>` and `<onto>` valid branch names. The morning report and
  `kit-status handoff` repeat a template's `unit-step:` block for each (`{{UNIT}}`, `{{UNIT_REPO}}`, `{{UNIT_BRANCH}}`,
  `{{UNIT_ONTO}}`, `{{UNIT_TITLE}}`) and print `spec-step:` blocks once per spec. It runs under a 10 s timeout. Exit 3 or
  undefined gives 0.8.3's steps unchanged (`unit-step:` blocks aren't printed, `spec-step:` reads as `step:`); no lines
  says no unit is left; any other exit, a malformed line or a timeout says the units couldn't be read.

## Renamed commands
The core's agents and skills now install under generic names. A kit that set one of these keys to keep its old,
kit-prefixed name deletes its override (the line in `kit/adapter.conf`) to take the 0.3.0 default.

| key | 0.3.0 default | before |
|---|---|---|
| `SKILL_SPEC` | `spec` | often kit-prefixed, e.g. `/<prefix>-spec` |
| `SKILL_SHIP` | `overstreet` | `ship` until 0.7.0 (often kit-prefixed before 0.3.0, e.g. `/<prefix>-ship`) |
| `SKILL_VERIFY` | `verify` | often kit-prefixed, e.g. `/<prefix>-verify` |
| `SKILL_ONBOARD` | `onboard` | often kit-prefixed, e.g. `/<prefix>-onboard` |
| `SKILL_STATUS` | `kit-status` | each kit's own name (0.2.3's default was `status`) |
| `AGENT_PLANNER` | `planner` | often kit-prefixed, e.g. `<prefix>-planner` |
| `AGENT_TEST_WRITER` | `test-writer` | often kit-prefixed |
| `AGENT_IMPLEMENTER` | `implementer` | often kit-prefixed |
| `AGENT_REVIEWER` | `reviewer` | often kit-prefixed |
| `AGENT_VERIFIER` | `verifier` | often kit-prefixed |
| `AGENT_ISOLATION` (0.5.0; not a name) | `worktree` | new in 0.5.0, not a rename: where the test-writer and implementer run (see New adapter keys); nothing to delete |

`agent-verify` keeps its name. The installer prunes the files it installed under the old names, unless they were
edited. Those it lists on every install until you remove them.

## Files a kit deletes after syncing
| what | the kit's copy, typically | now in the core as |
|---|---|---|
| the metrics command | `metrics` (installed as kit-metrics) | `bin/kit-metrics` |
| the installer's copy, link, render, place, settings and rules-block steps | all of its install script but a call to `core/tools/kit-install.sh` | `tools/kit-install.sh`, `lib/install/` |
| its settings template | `settings.template.json` | `templates/settings.json` plus its `INSTALL_SETTINGS` |
| its tool checker | `check-tools.sh` | `kit-info tools`, with its tools in `CHECK_TOOLS` and adapter.sh |
| its enable script's generic steps | all of it but its own flags and a call to `core/tools/kit-enable.sh` | `tools/kit-enable.sh` |
| its AGENTS.md, CLAUDE.md and pre-commit templates | `templates/` | `templates/repo/` |
| its Stop gate, test guard and shell guard | `lib/hooks/require-verify.sh`, `guard-tests.sh`, `guard-bash.sh` and their test script | `hooks/kit-*.sh`, `lib/kit-common.sh`, `lib/kit-rules.sh` |
| its hook helpers | `lib/hooks/lib-common.sh`, once nothing of its own sources it | `lib/kit-common.sh`, `lib/verify/tools.sh` |
| its verify driver and stack code | `lib/verify`, `lib/vlib/`, its workspace graph script, `lib/semgrep/lang/` | `bin/agent-verify`, `lib/verify/`, `lib/stacks/` |
| its formatter hook | `lib/hooks/format-and-lint.sh` | `hooks/kit-format-and-lint.sh` |
| its e2e mode | its own `mode_e2e` | `lib/verify/e2e.sh` and `lib/slots/` |
| its pipeline agents and skills | `claude/agents/<prefix>-*.md`, its spec, ship, verify, onboard and formal-model skills | `agents/`, `skills/` (rendered) |
| its workflow rules | all of its rules file but its own stack sections | `rules/WORKFLOW-RULES.md` |

## Behaviour changes
- The installer refuses to run as root, inside Claude Code, or without every REQUIRED_TOOLS item (git, jq and
  claude included) on PATH.
- Hook registrations under the install directory are replaced, not added to, and are written with absolute paths.
- Files the kit no longer installs are removed when unedited.
- A kit's settings layer can't carry hooks (use INSTALL_HOOKS) or turn the sandbox off, and INSTALL_SETTINGS_REMOVE
  removes entries from the user's own settings file only, never the core's or the kit's.
- `INSTALL_HOME` may not be, hold or sit inside `~/.config/{{KIT_NAME}}`, `~/.claude/agents` or `~/.claude/skills`.
- A hook command's path is written bare, and single-quoted only when it holds a character outside `[A-Za-z0-9._/+@-]`.
  An `INSTALL_HOME` or a kit hook's script path holding a single quote is refused.
- A settings path that is a list on one side and not a list on the other (say a scalar in the user's own
  settings.json where the core's or the kit's layer has a list) is refused in the check phase, before any write, with
  the path named. So is a kit's settings layer that sets a permissions or sandbox section to null.
- `KIT_NAME` is written in kit/adapter.conf as the plain name itself; one built from another key (`{{KEY}}`) is refused.
- The pre-commit hook refuses the commit when git can't list the staged files, and catches C-quoted paths, names that
  aren't valid UTF-8, and a `.env` symlink replaced by a real file.
- Re-installing no longer adds a blank line before the rules block.
- `kit-info tools --install` installs gitleaks on Linux only, and prints the hint elsewhere.
- `kit-metrics show` no longer creates the file. Bad arguments are refused, and a missing branch is warned about.
- The shell guard and the test guard refuse everything when they can't run (no `jq` or `git`, no adapter, a bad
  adapter line, a payload that isn't JSON), and the shell guard does when a guard rule or a deny or allow line isn't
  a valid pattern. `kit-info health` FAILs on each.
- An agent can't run a file under `ACTIONS_DIR`, under the shell guard or a Hawthorne run's guard; reading one is
  allowed.
- With no `VERIFY_STAMP`, the Stop gate isn't registered, agent-verify writes no stamp, and health WARNs.
- A repo's verify config is parsed, never sourced; the environment wins over it, and reserved names (`PATH`, `BASH_*`,
  …) are ignored with a warning. The js module's dependency stamp moves to `.agent/verify/js/`.
- An unset e2e framework shows under Needs attention in `diff` and before `full`'s summary, and never fails. An
  invalid e2e config fails `e2e` and `full`, and health FAILs.
- The planner puts "e2e: no framework chosen" under plan.md's `## Needs attention`, not its open questions.
- The status skill is `/kit-status`.
- The morning report's actions, and every command an agent gives the user, are numbered copy-ready steps.

## 0.3.0 to 0.3.1
Nothing in the kit changes: no key or function is added, renamed or removed. Sync the release the same way as step 1
above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.3.1.tar.gz --into <the kit's checkout>/core
```
What behaves differently, in brief (CHANGELOG.md has each in full):
- The e2e slot brief lists manifests in `LC_ALL=C` order.
- The installer retries its sandbox probe and keeps `sandbox.failIfUnavailable` true over a true or an unreadable
  setting, unless `KI_ALLOW_SANDBOX_FAIL_OPEN=1`.
- Adjacent ids are redacted, the morning report is redacted like the status report, and a redaction failure is warned
  about at the top of it.
- The js `ts-eval` rule no longer flags `new Function(this, <id>, {...})`.
- A run's sessions get `HAWTHORNE_RUN` and `--disallowedTools=AskUserQuestion`, and preflight requires the flag.
- Settings files that aren't one JSON object are warned about in the dry run and FAIL preflight; `managed-settings.d` drop-ins
  are read.
- The decision log's Unblocked list shows items as written, and confirming a Hawthorne answer keeps one Decided and
  one Unblocked entry.

## 0.3.1 to 0.3.2
Nothing in the kit changes: no key or function is added, renamed or removed. Sync the release the same way, with the
new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.3.2.tar.gz --into <the kit's checkout>/core
```
What behaves differently, in brief (CHANGELOG.md has each in full):
- The kit-status, Hawthorne and Moab locks are files (`.lock`, created with `O_EXCL`), not directories, so parallel
  writes no longer lose updates where `mkdir` isn't atomic. A kit test that checks `[[ ! -d …/.lock ]]` still passes
  but no longer checks anything: make it `[[ ! -e …/.lock ]]`.
- The core's own files no longer trip a client-exposed value check, so a kit that vendors the core needn't list it in
  `VENDORED_PATHS` for that reason.
- `sync-core.sh` names a missing tarball instead of printing its usage line.

## 0.3.2 to 0.4.0
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.4.0.tar.gz --into <the kit's checkout>/core
```
Every key and function below is optional and has a default that keeps 0.3.2's behaviour: a kit that sets none of them
keeps working. (The "New adapter keys" and "New adapter.sh functions" sections above hold the same rows, marked 0.4.0.)

Adapter keys added, in `kit/adapter.conf`:
- `BASE_BRANCH_FALLBACKS` (default `main master`): nothing, unless its repos' base has another name and no
  `origin/HEAD`: list that name, in order, with `master`.
- `VERIFY_STAMP_TRUSTED` (default none): to make the Stop gate trust only a stamp an agent can't forge, a directory
  outside every repo. Needs `VERIFY_STAMP`; the installer then registers `hooks/kit-record-verify.sh` and denies edits
  to the directory.
- `PREFLIGHT_VERIFY` (default `run`): `stamp` makes preflight inside Claude Code check the trusted stamp instead of
  running verify; needs `VERIFY_STAMP_TRUSTED`.
- `VERIFY_KIT_MODES` (default none): one `<mode>|<path>[|user,before-config]` a line, for commands of its own that
  `agent-verify <mode>` runs; never a core mode's name, `help`, `VERIFY_FAST_MODE` or `VERIFY_FULL_MODE`. A
  `before-config` mode runs before repo config is approved, and other kit modes after.
- `TEST_EVIDENCE_EXTRA` (default none): EREs for its test runners' summaries that the default evidence pattern misses;
  none may match the empty string, and each should need a count of at least one.
- `VALUE_EXCLUDE` (default none): path globs (generated files) exempt from `VALUE_RULES` and `IDENTIFIER_PATTERNS`
  only; read from the adapter, never from a repo's config.
- `AUDIT_VALUES` (default `off`): `on` makes `agent-verify audit` check tracked files against `VALUE_RULES` and
  `IDENTIFIER_PATTERNS`.

adapter.sh functions added (each optional, run through `ka_call`):
- `kit_config_file <path> <config|deny|allow>`: a kit that approves a repo's config and policy files prints which copy
  to read, and exits 1 (read nothing), 2 (unapproved) or 3 (not its file) as ADAPTER.md's "Approved config" says. A kit
  that doesn't approve them doesn't define it.
- `kit_test_globs <root>`: prints test-file globs for that root, added to the protected-test globs in force. Exit 3
  adds nothing; any other failure protects every file under the root.

Stack-module verb and plan-line field added (a kit with its own stack module):
- `plan-root <fast|full>` (verb): in a workspace, a module that answers it has its plan run at the workspace root
  before any repo's steps, and its test logs count as evidence. A module without it: nothing runs at the root, as in
  0.3.2.
- `may-be-missing` (a sixth field on a `lint` plan line): exit 127 then prints `SKIPPED: not installed`, warns, and is
  counted in the PASS line. A plan line without it: exit 127 fails, as in 0.3.2.

What a kit must change on sync:
- Nothing, to keep 0.3.2's behaviour. Re-run `kit-info health` (steps 8 and 9 above) after syncing and the installer.
- A kit whose adapter.sh stops loading (an `exit`, a `set -u` trip or a failed `source` at its top level) now gets a
  refusal from the guards and a health FAIL: fix it or the guards refuse every command.
- A kit that has a `VERIFY_KIT_MODES` name equal to its `VERIFY_FAST_MODE` or `VERIFY_FULL_MODE` value, a core mode's
  name or `help` must rename it: `agent-verify` never runs a script for those names, and health FAILs.
- A kit whose `TEST_EVIDENCE_EXTRA` holds a pattern that matches the empty string must tighten it: it is left out, with
  a warning, and health FAILs.
- A kit that sets `VERIFY_STAMP_TRUSTED` re-runs the installer (step 8 above), and must pick the directory outside its
  repos and the user's `~/.config/<kit>/`.
- A kit mode script that runs a stamped `fast` or `full` fails at "write the verify stamp": kit modes never stamp.
- A kit whose test steps need `PROTECTED_TESTS`, `BASE_BRANCH`, `SPECS_DIR` or `LOCAL_DB_HOSTS` from a repo's config in
  the step's environment gets them only if agent-verify's own environment held them: the step reads the config file
  itself, or the user exports the key.

What behaves differently, in brief (CHANGELOG.md has each in full):
- ANSI colour codes are stripped from test logs before the evidence check.
- `agent-verify` prints a `fingerprint:` line before its summary when it wrote a stamp and `VERIFY_STAMP_TRUSTED` is set.
- With `VERIFY_STAMP_TRUSTED` set, the bash guard refuses a command over 131072 characters or with a line over 16384.
- `tests/run.sh` runs its files in parallel (`TEST_JOBS=1` for one at a time).
- Known limits for 0.4.1 are listed at the end of the 0.4.0 CHANGELOG entry.

## 0.4.0 to 0.5.0
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.5.0.tar.gz --into <the kit's checkout>/core
```
Every key, function and command below is optional and has a default that keeps 0.4.0's behaviour, apart from the decide
floor under "What behaves differently". (The "New adapter keys" and "New adapter.sh functions" sections above hold the
same rows, marked 0.5.0.)

New keys, in `kit/adapter.conf`:
- `AGENT_ISOLATION` (default `worktree`): `none` when its repos can't build in a git worktree, so tasks run in place,
  one at a time; `caller` to ask `kit_isolation` per repo.
- `SPECS_TRACKED` (default `yes`): `no` when its specs are personal (never committed, read from the main checkout).
- `HANDOFF_TEMPLATE` (default none): a file of hand-off steps in the morning-actions syntax, for a review system with no
  push.
- `USER_LABEL` (default `user`): the name written as `**Answer (<label>):**` when a decision is answered, e.g.
  `demo-user`. Letters, digits, `.`, `_`, `-`; starts with a letter; at most 32.
- `CHECK_WORKSPACE_REPOS` (default `off`): `on` makes `kit-status --check` run its git checks in each repo of a
  multi-repo workspace.

New functions, commands and tags:
- adapter.sh function `kit_isolation <root>` (optional, run through `ka_call`): prints `worktree` or `none` for a repo,
  read only under `AGENT_ISOLATION=caller`. Exit 0 printing `worktree` or `none` is the answer; exit 3 means
  `worktree`; any other exit or output means `none`, with a warning, and `kit-info health` FAILs. Under `caller` with no
  `kit_isolation`: `worktree`, and health FAILs.
- `kit-info isolation [<dir>]`: prints `worktree` or `none` for the place.
- `kit-info specs-ignored [<dir>]`: checks that git ignores the specs in every repo, and prints each exclude line to
  append.
- `kit-status handoff <slug>`: prints the `HANDOFF_TEMPLATE` steps.
- the `[ask: <who>]` tag on a decision header: names who should answer.

What a kit does to use them:
- A `HANDOFF_TEMPLATE` file: write the steps in the morning-actions syntax, and set the key to its path.
- Personal specs: set `SPECS_TRACKED=no`, then run `kit-info specs-ignored`. Each line it prints is a repo, a tab, and
  an exclude line: append the part after the tab to that repo's `.git/info/exclude` (every line, one per link on the
  way). A `?` there means check that repo by hand. `hawthorne init` prints the same step ready to run. Until then
  `hawthorne preflight` FAILs and `hawthorne init` stops.
- `kit_isolation` for `caller`: define it in `adapter.sh` to print `worktree` or `none` for a root, and set
  `AGENT_ISOLATION=caller`.
- A kit that sets none of these has nothing to change. Re-run `kit-info health` after syncing.

What behaves differently, in brief (CHANGELOG.md has each in full):
- `hawthorne decide` refuses an answer unless the brief's confidence is high or medium, the answer is the brief's own
  recommendation, it is not the deferral, and the header carries no `[ask: <who>]` naming someone else. It applies to
  every kit and has no key to turn it off. A refusal exits 3 and records no answer; a brief it had to file first stays
  in the log as an open entry.
- `kit-status` leaves an `[ask: <who>]` tag out of the question text, and an open entry that names someone other than
  the user (or `USER_LABEL`) is no longer counted as "waiting on you".
- `kit-status decision add` accepts `Confidence: High` in any case and the bold key `**Confidence:** high`.
- `kit-info health` FAILs a value outside each new key's list (`AGENT_ISOLATION`: worktree, none or caller;
  `SPECS_TRACKED`: yes or no; `CHECK_WORKSPACE_REPOS`: off or on; `USER_LABEL` outside
  `^[A-Za-z][A-Za-z0-9._-]{0,31}$`), `caller` with no working `kit_isolation`, and a `HANDOFF_TEMPLATE` it can't read.
- With `CHECK_WORKSPACE_REPOS=on`, a spec with `plan.md` and no status file is a MISMATCH (`kit-status --check` exits 1)
  instead of a note, in a single repo too.
- Known limits for 0.5.0 are listed at the end of the 0.5.0 CHANGELOG entry.

## 0.5.0 to 0.6.0
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.6.0.tar.gz --into <the kit's checkout>/core
```
Every key and command below is optional and has a default that keeps 0.5.0's behaviour, apart from the raw-rebase
refusal under "What behaves differently". (The "New adapter keys" section above holds the same rows, marked 0.6.0.)

New keys, in `kit/adapter.conf`:
- `RUN_FOLD_FIXUPS` (default `off`): `on` lets a run's lead fold the night's own `fixup!` commits with `hawthorne fold`.
- `ENABLE_CORE_FILES` (default `on`): `off` makes `kit-enable` skip the core's AGENTS.md and CLAUDE.md, for repos a team
  owns.
- `ENABLE_PRECOMMIT` (default `hookspath`): `gitdir` puts the pre-commit hook in each repo's git directory and leaves
  the worktree and the git config alone.
- `PROJECT_NOTES_FILE` (default `AGENTS.md`): the file /onboard writes project facts into, relative to the root, such as
  `CLAUDE.local.md`.

New commands (no new adapter.sh function):
- `hawthorne fold <slug> [--repo <r>]`: folds the night's `fixup!` commits. It refuses with exit 2 unless
  `RUN_FOLD_FIXUPS=on`; a refusal inside the fold is exit 3, recorded in the run file.

What a kit does to use them:
- To fold: set `RUN_FOLD_FIXUPS=on`, and run tasks in place (`AGENT_ISOLATION=none`, or `caller` with in-place repos).
  A worktree run's ship branch holds merges, which the fold refuses, so there it never folds.
- For team-owned repos: set `ENABLE_CORE_FILES=off`, and have one `ENABLE_FILES` item of the kit write `ENABLE_MARKER`
  (or the file must exist), or `kit-enable` refuses. Set `ENABLE_PRECOMMIT=gitdir`, and `PROJECT_NOTES_FILE` to the
  notes file the repo keeps.
- With `gitdir`, if a repo already has a hook that git runs, `kit-enable` leaves it alone, writes the core's hook as
  `hooks/<KIT_NAME>-pre-commit` in the git directory, and prints a step. The step adds this one line to the existing
  hook, before any `exit` in it, where `<KIT_NAME>` is the adapter's `KIT_NAME` (`kit-info get KIT_NAME`), with the
  line exactly as enable prints it:

```text
"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit" || exit 1
```

  Put it on a line of its own with nothing before it, no leading spaces: health matches the whole line. When the hooks
  path has no `pre-commit` yet, the step first has you create it with `#!/bin/sh` as its first line and mode 755. The
  hook must be executable.
- To move an enabled repo from `hookspath` to `gitdir`: unset `core.hooksPath` in its local config, delete
  `.githooks/pre-commit` (and `.githooks/` if it's empty), then run `kit-enable` again with `gitdir` (ADAPTER.md has
  it). `kit-enable` never deletes `.githooks/` or unsets the config itself. Commit that deletion (in a repo a team
  owns, through its usual review); until then `kit-info health` FAILs `tree`.
- Drop any overlay rule that allows `git rebase` (an `OVERLAY_ALLOW_CANDIDATES` item, or a rule in an overlay): the
  overlay refuses it now.
- A kit that sets none of these has nothing to change but that. Re-run `kit-info health` after syncing.

What behaves differently, in brief (CHANGELOG.md has each in full):
- A run refuses raw `git rebase` in command position, in any repo and on any branch, as "rewriting history (use
  hawthorne fold)", for every kit and with no key to turn it off. `hawthorne lint-overlay` and `hawthorne overlay
  --add` refuse an overlay rule that allows it.
- Every `hawthorne task <slug> <id> start` records where the spec's ship branch started in each repo, whatever
  `RUN_FOLD_FIXUPS` says. Only the fold reads it.
- `kit-enable` doesn't stage a path it created that git ignores: it lists it as "created (not staged: ignored)" and
  stages the rest. If `git add` itself fails, it lists every path it gave it as "created (not staged: git add
  failed)". In 0.5.0 one ignored path made the whole `git add` fail.
- `kit-info health` FAILs a value outside each key's list (`RUN_FOLD_FIXUPS`: off or on; `ENABLE_CORE_FILES`: on or
  off; `ENABLE_PRECOMMIT`: hookspath or gitdir), and a `PROJECT_NOTES_FILE` that is empty, absolute or has a `..`
  segment.
- With `ENABLE_PRECOMMIT=gitdir`, `kit-info health` also FAILs `pre-commit` for each repo (and, for a relative hooks
  path, each worktree) whose hook neither is the core's nor holds the line above with no `exit` line before it, or that
  is the core's or runs it but isn't executable; and for a hooks directory or companion that resolves outside the git
  directory, or an empty `KIT_NAME`; a `KIT_NAME` that isn't a name FAILs `adapter`. It WARNs on a companion that is
  missing, not executable or not the current render. For a hook that doesn't run the check or isn't executable, it
  prints the fix as a step.
- With `RUN_FOLD_FIXUPS=on`, the overlay allows `hawthorne fold`, and the morning report shows each fold, and an
  optional step that undoes the newest one before you push.
- `hawthorne --help` gains the fold line.
- Known limits for 0.6.0 are listed at the end of the 0.6.0 CHANGELOG entry.

## 0.6.0 to 0.6.1
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.6.1.tar.gz --into <the kit's checkout>/core
```
A patch release: no new adapter key, no new adapter.sh function and no new command. A kit's `adapter.conf` and
`adapter.sh` stay as they are.

What a kit does after syncing:
- Write every Hawthorne overlay again with `hawthorne overlay`, and approve it again. 0.6.1's overlay sets
  `"crossSessionInbound": "refuse"`, and `hawthorne lint-overlay`, `approve`, `start` and `resume` refuse one without
  it, so a run prepared under 0.6.0 doesn't start until it is.
- Re-run `kit-info health` in each enabled repo. With a companion pre-commit
  (`<git hooks dir>/<KIT_NAME>-pre-commit`) that is missing, not executable or not the current render, health now
  FAILs where 0.6.0 WARNed; follow its step (or run `kit-enable` again) to fix it.
- For a repo whose `core.hooksPath` comes from the global or system git config, take the guarded line enable and
  health now print in place of the plain companion line in that shared hook, so repos without the kit keep
  committing.

What behaves differently, in brief (CHANGELOG.md has each in full):
- `hawthorne init` refuses a done task whose recorded branch exists but isn't merged into the run's start point, and
  names both fixes (merge it, or `--from`).
- A plan's current task is set only by a heading whose first word is a task id; bullets and bold lines no longer
  change it.
- Template lines may stack `{{?KEY}}` and `{{!KEY}}` conditions; renders with every key at its default are as 0.6.0's.
- `hawthorne next` gives a `start` field, and the Hawthorne skill cuts a new ship branch from it.
- The rendered implementer and test-writer make one git command per Bash call.
- The run guard is 0.6.0's, unchanged; its fix (K-3) moves to 0.6.2.
- Known limits for 0.6.1 are listed at the end of the 0.6.1 CHANGELOG entry.

## 0.6.1 to 0.6.2
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.6.2.tar.gz --into <the kit's checkout>/core
```
A patch release: no new adapter key, no new adapter.sh function and no new command. A kit's `adapter.conf` and
`adapter.sh` stay as they are.

What a kit does after syncing:
- Reinstall, so `shell-guard` and `test-guard` get `"onFailure": "block"`: a guard that can't start, crashes or times
  out then blocks the call instead of letting it through. It needs Claude Code v2.1.295 or later; `kit-info health`
  WARNs on an installed guard entry without the field, and prints this step:
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```
- Re-run `kit-info health` in each enabled repo. It checks the settings file, not the Claude Code version: a reinstall
  clears the WARN about a guard's `onFailure` even under an older Claude Code, which ignores the field (see 0.6.2's
  Known limits).
- Move any `VERIFY_GRAPHS`, `FORMATTERS`, `SCAN_RULE_PACKS` or `CLIENT_EXPOSED_PREFIXES` set in repo config, local
  config or the environment into the kit's adapter. They read the adapter only now, as verify already did; a value
  set anywhere else is lost, and `kit-info slots` and `diff` stop showing it.
- Rewrite an `EXTRA_FAST_CMD` that names a guard key's `NAME=` (`PROTECTED_TESTS`, `BASE_BRANCH`, `SPECS_DIR`,
  `LOCAL_DB_HOSTS`, `VENDORED_PATHS` or `IDENTIFIER_PATTERNS`), anywhere in it: it exits 2 now, naming the key.
  `make test BASE_BRANCH=x` is one, and so is a `grep 'BASE_BRANCH\s'`. A step's environment holds no repo-config
  guard key either, so a step that read one gets it unset.
- Make the heartbeat notifier (`HAWTHORNE_NOTIFY` or `NOTIFY_CMD`) exit non-zero when nothing was delivered. One that
  exits 0 on failure now shows as sent. `kit-info health` prints one notifier line and sends nothing, and `hawthorne
  init` and `start` warn when the heartbeat is on and no notifier resolves.
- Give a verify mode marked `user` a script with a distinctive file name. The shell guard refuses a script elsewhere
  with the same file name too, and a plain kit mode whose script shares that base name.
- In a run, write the path in place of `git -C "$dir"`: a value holding `$`, a backtick or a backslash is refused.
- A Hawthorne run prepared and approved under 0.6.1 stays approved after syncing, in the checks made for this release:
  `hawthorne lint-overlay` passed a 0.6.1 overlay under 0.6.2, its approval hash was unchanged, and `hawthorne start`
  went ahead. The overlay writer and its templates are 0.6.1's. If `hawthorne start` or `resume` refuses an overlay
  anyway (an allow rule 0.6.2 now forbids, for one), run `hawthorne dry-run` again, then `hawthorne overlay`, then
  approve it again: the overlay is rebuilt from the dry run's file, which 0.6.1 wrote.

What behaves differently, in brief (CHANGELOG.md has each in full):
- The run guard reads a plain `git [-C <path>] commit ...` word by word: a quoted `-n` inside a longer word, or a
  scratch repo on a branch named like the base (except the repo of the hook's own cwd, which always counts as one of
  the run's repos), is no longer refused. Every other line is refused more: the chain `cd sub && git commit` when a
  named directory is one of the run's repos on its base, git spelled with quote marks (`g''it -C <wt>/b`, not plain
  `"git"`), a backslash or `$'...'` pieces, a subcommand spelled with them inside it (`me''rge`; a pair of quotes
  only around it, `'merge'`, is read as the word), a global option's value holding an expansion
  (`git -C "$dir" commit`, `git -C "$dir" status`), an unknown global option, a subcommand that isn't a built-in,
  `$'...'` with an escape that can spell a letter, aliases from another repo's config, and more command positions and
  git spellings.
- The run guard and the gate refuse a line when their own check crashes, where 0.6.1 read a crash as allowed.
- A run refuses the user's Hawthorne and Moab commands behind `systemd-run`, `at`, `batch` and `crontab`, and
  `agent-verify <mode>` and the script of each verify mode marked `user`; the shell guard refuses those in every
  session, also with a split or quoted name, and clearing or setting `CLAUDECODE` beside a user command.
- The shell guard's length cap counts bytes, and its record-hook rule covers the shapes 0.4.1 listed as gaps. The
  env-file rule skips the body of a heredoc whose delimiter is quoted and whose start line is only `cat` or `tee`
  writing one file that isn't an env file; every other line reads as in 0.6.1. A line holding a quote, `$`, a
  bracket, `<` or `>`, a glob, or `history`/`histexpand` stops any further skipping (CHANGELOG.md has why).
- `kit-info health` WARNs on a guard entry without `onFailure`. A hook that is a symlink into the global or system
  hooks directory gets the guarded companion line from `enable` and `health`.
- The config-trust probe answers 99 for more shapes, including a helper that writes `KA__OK` and then exits.
- `kit-info specs-ignored` escapes `[`, `\`, `*` and `?`; `kit-status --line` and `/decide` route an `[ask: <who>]`
  entry to the person it names; `agent-verify e2e` can run a script-only e2e framework through the js module.
- The heartbeat is one compact JSON line, each due heartbeat adds a run note, and the morning report counts the unsent
  ones with their reasons.
- Known limits for 0.6.2 are listed at the end of the 0.6.2 CHANGELOG entry.

## 0.6.2 to 0.7.0
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.7.0.tar.gz --into <the kit's checkout>/core
```
A minor release: three new adapter keys, each defaulting to 0.6.2's behaviour, one changed default (`SKILL_SHIP`), no
new adapter.sh function and several new commands. A kit's `adapter.conf` and `adapter.sh` keep working as they are,
apart from a `SKILL_SHIP` override that sets `ship` (below).

What a kit does after syncing:
- Reinstall, so the pipeline skill is placed as `/overstreet` and the old `skills/ship/SKILL.md` is pruned (or kept
  and listed under Kept, if you edited it):
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```
- Know the three new keys. Each is optional and has a `(0.7.0)` row under "New adapter keys":
  - `REPO_CONFIG_EDIT`, default none (the first `REPO_CONFIG` entry). Set it, to one of the `REPO_CONFIG` entries, in a
    kit that approves only some of its config files, so the "edit this file" hints name the right one.
  - `REPO_DECISIONS_FILE`, default none (`<SPECS_DIR>/decisions.md`). A path relative to the main checkout, with no
    `..` component, where the repo decision log lives.
  - `FORECAST_WORKDAYS`, default none (every day counts). The days kit-status forecasts count, as day names, ranges
    and commas (`mon-fri`, `sun-thu`; `fri-mon` wraps).
  - An invalid value FAILs `kit-info health` `adapter`, naming the key, and commands that read it use the default.
- `SKILL_SHIP` now defaults to `overstreet` (was `ship`). `/ship` is Claude Code's own command, and it pushes: since
  Claude Code 2.1.332 its bundled `ship` skill takes precedence over a user skill of the same name in interactive
  sessions, and it commits, pushes and opens a PR. What to do depends on the kit:
  - A kit with no `SKILL_SHIP` override: nothing to edit. The reinstall above places `/overstreet`.
  - A kit that sets `SKILL_SHIP=ship`: delete the override in `adapter.conf`, then reinstall. It keeps the clash until
    you do, and `kit-info health` WARNs (`skill-name`). A kit that sets `ship-local` or `steward` gets the same WARN.
  - A kit that sets `SKILL_SHIP=overstreet`: delete the override, then reinstall. Nothing changes if you keep it; the
    override is only redundant now.
  - A kit with its own project-level skill named `ship`: rename it. A project skill loses to Claude Code's `/ship` in
    the same way.
  - A kit whose decision log chose generic skill names for `/ship` (an earlier decision that this release changes):
    file the supersession with `kit-status decision add <log> --file <brief> --supersedes D-<n>`, from a brief written
    to a file, in that kit's log.
  - Typing `/ship` from habit still runs Claude Code's built-in in an interactive session. The rename can't stop that;
    kit-status no longer suggests it. Headless Hawthorne runs always loaded the kit's skill, so they were never
    affected.
- Nothing to do for the backlog: no key was added, and nothing in a kit's `adapter.conf` changes. The backlog file
  (`<specs dir>/backlog.md`) is created by the first `kit-status backlog add` in the kit's main checkout. A kit with
  no backlog file sees no change from `kit-status --check`. A Hawthorne run started before this release has no mark, so
  its report says "Not recorded for this run." under Filed for later.
- Nothing to do for tidy or kit-status: `kit-info tidy`, `kit-info bug-report`, `kit-info notify-test`,
  `kit-status --all` and the new optional inputs (a `tasks.md` column, a `done when` column, `bugfix.md`) are used when
  you want them. With none of them, a kit sees 0.6.2's output, apart from the behaviour changes below. To clean up
  stale worktrees, run `kit-info tidy --script` in each enabled repo (or a workspace's root), save what it prints to a
  file, read it, and run it yourself with bash:
```bash
kit-info tidy --script
```
- A Hawthorne run prepared and approved under 0.6.2 stays approved after syncing. `hw_approval_hash` covers the overlay
  file and the run's scope and limits (its tasks, budget, retries, spend cap, delegation, and a campaign stage's
  branches), and `hawthorne start` and `resume` check it and lint the overlay. Between 0.6.2 and 0.7.0 the overlay
  writer, `templates/` and the forbidden list are unchanged, and the run file fields the hash reads are written as
  before. This was read from the code (`git diff` of those files is empty), not run against a scratch overlay. If
  `hawthorne start` or `resume` refuses an overlay anyway, run `hawthorne dry-run` again, then `hawthorne overlay`, then
  approve it again.
- `rules/CORE-RULES.md` gained the sections `## Background work` and `## Backlog`, and the status, hawthorne and decide
  skills and the planner agent have new text; the reinstall above renders them.

What behaves differently, in brief (CHANGELOG.md has each in full):
- Answering a decision (`decided`, `deferred-with-default`, `decided-by-hawthorne`) sets back the tasks blocked by hand
  on exactly that decision and prints `Unblocked by the answer: <ids>`.
- A Hawthorne run parks a task blocked by hand before it started (kind `hand`) instead of importing it as ready, and
  `hawthorne questions` lists the tasks with no verify command and the tasks already blocked.
- `kit-status <slug>` and `--line` for a spec with a directory and no status file print its tasks.md progress and the
  next step, and exit 0, not 2; `--json` still exits 2.
- A milestone with a target and a remaining task blocked by hand is `at-risk`; `kit-status --report` lists a spec in
  `pr-open` as needing reviewers.
- `SKILL_SHIP` defaults to `overstreet`: the pipeline skill installs as `/overstreet`, the skills and kit-status's next
  actions say `/overstreet <slug> ...`, and `kit-info health` WARNs on a `SKILL_*` value of `ship`, `ship-local` or
  `steward`.
- A repo decision log that already exists (`<specs dir>/decisions.md`) now shows on every surface: its open entries on
  the screen and `--line`, its problems in `--check`, and its entries in `--report`.
- New: `kit-status backlog` and the Filed for later section of the morning report and `moab checkin`;
  `kit-status --check` reports problems in the backlog file; `kit-info tidy` and a `WARN tidy` health line for merged
  worktrees idle 7 days or more; `kit-info bug-report`, `kit-info notify-test` and `kit-status --all`.
- Known limits for 0.7.0 are listed at the end of the 0.7.0 CHANGELOG entry.

## 0.7.0 to 0.8.0
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.8.0.tar.gz --into <the kit's checkout>/core
```
A minor release: six new adapter keys, each defaulting to 0.7.0's behaviour, no changed default, no new adapter.sh
function and several new commands. A kit's `adapter.conf` and `adapter.sh` keep working as they are. What can change
what a kit sees with no new input (each below):
- the `EXTRA_FAST_CMD` guard, which now refuses more lines, and any line over 1,024 bytes;
- the reworded task-size line in WORKFLOW-RULES;
- a kit mode named `ratchet`, which now FAILs `kit-info health`;
- a kit `kit_probe_tool` that already answers `semgrep`, which now decides whether semgrep runs;
- a failing scanner in `full`: the later scanners still run, and a `scanners failed:` list comes before the FAIL line
  (with one failure the FAIL line and the exit are as on 0.7.0).

What a kit does after syncing:
- Reinstall, so the agents, skills and rules are rendered with the new text (the reviewer, decide, formal-model,
  planner, implementer, hawthorne, moab and ship files, `rules/WORKFLOW-RULES.md`'s task-size line and
  `rules/CORE-RULES.md`'s new `## Code comments`):
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```
- Know the six new keys. The kit's commands read the installed copy of the adapter, so a key set after the reinstall
  above takes effect at the next one: set the keys first, or reinstall again. Each key is optional and has a `(0.8.0)`
  row under "New adapter keys":
  - `INSTALL_EXTRA_RULES`, default none. A list of `<target>|<header>` items, one per other tool's rules file that the
    installer should write the shared rules into. A kit that copied the shared rules into another tool's file by hand
    sets it (a block item with no header, or a header item for a whole file) and drops that step. A kit that does not
    need it changes nothing.
  - `SCAN_EXCLUDES_UNTRACKED`, default none. Untracked paths, anchored at each repo's root, that semgrep and `audit`'s
    working-tree gitleaks scan skip. A tracked or invalid item is warned about and still scanned, and `full`'s commit
    scan never skips anything. Adapter-only.
  - `SECOND_OPINION_NAME`, default `Codex`; `SECOND_OPINION_CMD`, default `codex review --base <base>`;
    `SECOND_OPINION_ASK_CMD`, default `codex exec "<prompt>"`. A kit that uses another second opinion sets all three;
    an empty command means no second opinion. At the defaults the reviewer behaves as on 0.7.0.
  - `TASK_SIZE_NOTE`, default `~200 changed lines per task`. A kit with a stricter task-size rule sets it, for example
    `~150 changed lines of code and ~150 of tests per task`, instead of editing its own copy of the planner. It must
    not be empty or hold `{{` or a backtick.
  - An invalid value FAILs `kit-info health`, naming the key: a `SECOND_OPINION_CMD` or `SECOND_OPINION_ASK_CMD` with a
    placeholder other than `<base>`, `<repo>` (and `<prompt>` for the ask command), an ask command with no `<prompt>`,
    an empty `SECOND_OPINION_NAME` while a command is set, a `TASK_SIZE_NOTE` that is empty or holds `{{` or a
    backtick, and an invalid `SCAN_EXCLUDES_UNTRACKED` item (`scan-excludes`).
- The `EXTRA_FAST_CMD` guard. A kit's own `EXTRA_FAST_CMD` can now exit 2 on `fast` where it ran before. Nothing changes
  for a line of at most 1,024 bytes that doesn't set or sit next to a guard key (`PROTECTED_TESTS`,
  `BASE_BRANCH`, `SPECS_DIR`, `LOCAL_DB_HOSTS` and the other guard keys):
  - A line over 1,024 bytes exits 2 (0.7.0 had no cap). Move the step into a script file and put its path in
    `EXTRA_FAST_CMD`.
  - A line with a guard key directly before an expansion exits 2, even when it only reads the key. Move the step into
    a script file.
  - The new false refusals (accepted because the guard fails closed; each runs from a script file):
    - `grep "PROTECTED_TESTS$x" f`
    - `printf '%s\n' PROTECTED_TESTS"$x-tail"=value`
    - `echo SPECS_DIR$1`
    - `grep -q '^BASE_BRANCH$' f && echo 'done'` (a regex anchor before a closing quote, then another quote mark later
      on the line)
  - One more, only past the depth limit: a line with a guard key followed by more than 32 levels of nested expansion,
    and then a `{` anywhere on the line followed later by `,` or `..` (quoted or not, closed or not), exits 2. The same
    past 32 levels when a `++` or `--` follows, spelled with quote marks or backslashes inside it. Move the step into
    a script file.
  - The earlier refusals of core-0-8-0-verify (a guard key followed by an assigning operator, `++`, `--`, a brace group
    or a `let` form) apply too, and a step that takes such a word as a read-only argument has to be written another
    way. `agent-verify full` shows the refusal.
  - A kit with its own tests that pin a line over 1,024 bytes, or one of the lines above, as running updates them.
- A kit with a `kit_probe_tool` can now answer exit 4 for a tool that doesn't apply on a machine (`kit-info tools` shows
  it as not applicable), instead of marking it `required` with a note. Nothing is required: with
  `SCAN_EXCLUDES_UNTRACKED` unset, no probe exiting 4, no probe answering `semgrep` and no failing scanner, a
  kit's `full` is as before (a failing scanner: see the list above).
  A kit whose `kit_probe_tool` already answers `semgrep` (any exit but 3) now decides whether `full` and `audit` run
  semgrep, and what `paths` reports as the code scanner: check that answer; exit 3 keeps 0.7.0's `semgrep --version`
  check.
  A module may also answer the new `attention <merge-base>` verb, and the new `counts <lint|typecheck> <dir>` verb.
- A kit mode named `ratchet` now FAILs `kit-info health`, as the core's other mode names do. Rename it.
- To adopt the lint ratchet (optional; with no baseline file, lint and typecheck steps run as before), run this in your
  own shell, review the baseline it writes, and commit it. The file is `lint-baseline.tsv` in the directory of the first
  `REPO_CONFIG` entry (the repo root, when that entry has no directory):
```bash
agent-verify ratchet --accept
```
  The baseline is read only from the merge-base (the base branch's copy), so a branch can't loosen it for itself: the
  baseline a branch commits takes effect once merged.
- A kit that carried its own copy of the reviewer agent to use a different second opinion deletes it and sets
  `SECOND_OPINION_NAME`, `SECOND_OPINION_CMD` and `SECOND_OPINION_ASK_CMD` instead.
- A kit that sets another second opinion allows the command in its own settings, and excludes it from the sandbox
  (`sandbox.excludedCommands`) when it needs a login the sandbox hides, for each command it sets, and lists the tool
  in its own `CHECK_TOOLS`: `kit-info tools` doesn't check it.
- A kit that runs a multi-repo workspace sets `SECOND_OPINION_CMD` to `codex -C <repo> review --base <base>` (`-C` is
  Codex's top-level `--cd`), and changes its allow rule and its `sandbox.excludedCommands` entry to
  `codex -C * review *`, never `codex -C *`. At the default command there is no `<repo>` to fill, so each repo's run
  is the same command.
- The Claude CLI as the second opinion (a `-p` session) is refused inside a Hawthorne run. `hawthorne dry-run` shows it
  as REFUSED, and the reviewer writes `<name> second opinion: NOT RUN`. Outside a run it works.
- A kit whose adapter already holds a value that `kit-info health` now FAILs (a stray `<placeholder>`, an
  `SECOND_OPINION_ASK_CMD` without `<prompt>`, an empty name with a command set) fixes it.
- A kit that pins the old "~200 lines" wording of WORKFLOW-RULES in its own tests updates it: at the default it now
  reads "Small tasks (~200 changed lines per task)". The planner reads as on 0.7.0.
- A Hawthorne run prepared and approved under 0.7.0 stays approved after syncing. `hw_approval_hash` covers the overlay
  file and the run's scope and limits (its tasks, budget, retries, spend cap, delegation, and a campaign stage's
  branches). Between 0.7.0 and 0.8.0 `lib/hawthorne/` changed only in `overlay.sh`, by 17 added lines: the dry run's
  check of the second-opinion commands (`hw_dry_run_second_opinion` and its call and closing sentence in
  `cmd_dry_run`). `hw_approval_hash`, the overlay writer, `cmd_lint_overlay`, `hw_needed`, `policy.sh`, `session.sh`,
  `templates/` and `hooks/` are unchanged, and the run file fields the hash reads are written as before. This was read
  from the code (`git diff` of those files against 0.7.0's release commit), not run against a scratch overlay. A dry
  run repeated under 0.8.0 may show a REFUSED row for a second-opinion command that a run never does. If `hawthorne
  start` or `resume` refuses an overlay anyway, run `hawthorne dry-run` again, then `hawthorne overlay`, then approve it
  again.
- The skills' text changed as well (`skills/hawthorne/SKILL.md` among them), and the reinstall above renders it.
- Check health in each enabled repo (expect no FAIL):
```bash
kit-info health
```

What behaves differently, in brief (CHANGELOG.md has each in full):
- The `EXTRA_FAST_CMD` guard refuses more spellings of a guard key being set, a guard key directly before an expansion,
  and any line over 1,024 bytes; the new false refusals are listed above.
- `agent-verify full` runs every scanner and names every failure (`scanners failed:`, then `FAIL — at "<label>"` and
  `; also failed: ...`), instead of stopping at the first; it asks the kit's semgrep probe first when there is one.
- `kit-info tools` shows an exit 4 probe as `-` with `not applicable here: <line>`, and a successful probe's row ends
  with its first output line.
- `agent-verify diff` and `full` show Needs attention lines from a module's `attention` verb and a `lint baseline` line
  when the baseline file changed.
- `agent-verify ratchet [--accept]` is new, and a failing lint or typecheck step the baseline covers is held (a WARN)
  while no file's count rose.
- The installer keeps an edited file as before and now also writes the kit's version and a diff under
  `~/.config/<KIT_NAME>/pending/`, and refuses more `INSTALL_EXTRA_RULES` items in its check phase.
- `kit-info result-schema` and `kit-info result-check <file>` are new, and a verify run that ends in PASS or FAIL leaves
  `.agent/logs/<mode>-result.json`.
- The reviewer writes a JSON twin of its review, runs the second opinion once per changed repo in a workspace, and
  reports bloat as `[advisory]` lines that never change a verdict; the dry run shows a refused second opinion.
- WORKFLOW-RULES' "Small tasks" line reads "(~200 changed lines per task)" at the default, and CORE-RULES gains
  `## Code comments`.
- Known limits for 0.8.0 are listed at the end of the 0.8.0 CHANGELOG entry.

## 0.8.0 to 0.8.1
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.8.1.tar.gz --into <the kit's checkout>/core
```
A patch release: no new keys, no changed defaults, no new adapter.sh function and no new command; one new flag,
`moab checkin --record --why-file <f>`. A kit's `adapter.conf` and `adapter.sh` stay as they are.

What a kit does after syncing:
- Reinstall, so the reviewer, decide, formal-model and moab files are rendered with the new text:
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```
- Nothing else. A Hawthorne run prepared and approved under 0.8.0 stays approved: the approval hash
  (`hw_approval_hash`, `lib/hawthorne/overlay.sh`) covers the overlay and the run file's tasks, budget, retries,
  `max_usd`, delegation and, for a campaign, each spec's `ship` and `from`; `lib/hawthorne/overlay.sh` and `templates/`
  are 0.8.0's, and 0.8.1 writes none of those fields differently in a run file that already exists.
- Re-run `kit-info health` in each enabled repo if it aborted on 0.8.0 with an unbound or unknown key: it now names
  each such key in a FAIL line and finishes.

What behaves differently, in brief (CHANGELOG.md has each in full):
- `kit-status --check` finds a Moab stage's ship branch from the newest Hawthorne run file naming the spec, when
  `<BRANCH_PREFIX><slug>` doesn't exist; a spec no run file names gets 0.8.0's output.
- `hawthorne init` reads a spec's plan.md from its `--ship` branch first, and prints one stderr line naming the tasks
  that have no verify command (exit 0).
- `moab checkin --record` takes `--why-file <f>` in place of `--why <text>`, for a reason the shell guard would refuse
  on a command line.
- `kit-info health` gives a FAIL line per key that names an unknown key, or itself, and goes on to its summary.
- The SubagentStop gate's message adds one line for a subagent whose lead owns verify; what it blocks is unchanged.
- The reviewer, decide and formal-model bound a second opinion at 10 minutes (the Bash tool's 600000 ms timeout) and
  record one the timeout ends as NOT RUN, without retrying it.
- Known limits for 0.8.1 are listed at the end of the 0.8.1 CHANGELOG entry.

## 0.8.1 to 0.8.2
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.8.2.tar.gz --into <the kit's checkout>/core
```
A patch release: no new keys, no changed defaults, no new adapter.sh function, no new command and no new flag. A kit's
`adapter.conf` and `adapter.sh` stay as they are.

What a kit does after syncing:
- Reinstall, so the hawthorne and moab skills are rendered with the new text:
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```
- Nothing else. A Hawthorne run prepared and approved under 0.8.1 stays approved: the approval hash
  (`hw_approval_hash`, `lib/hawthorne/overlay.sh`) covers the overlay and the run file's tasks, budget, retries,
  `max_usd`, delegation and, for a campaign, each spec's `ship` and `from`; `lib/hawthorne/overlay.sh` and `templates/`
  are 0.8.1's, and 0.8.2 writes none of those fields differently. The two fields it can add to a spec in the run file,
  `review_refused` and `not_ready`, aren't in the hash.

What behaves differently, in brief (CHANGELOG.md has each in full):
- A change report may say RISK where 0.8.1 said LOW for the same branch. It now reads a path with a space, a quote or a
  non-ASCII letter as its real name, and lists both paths of a rename, so risk paths it used to miss count. The Stop hook
  may ask for a verify run for the same reason.
- A `FINGERPRINT_EXCLUDE` that isn't a valid extended regular expression now makes the Stop hook refuse, until the
  pattern is fixed. Before, it hid every change from the hook.
- A run's lead may be told to run the reviewer again: `hawthorne spec <slug> done` exits 2 once when the review's first
  line isn't an approval. The next call finishes the spec either way. If the verdict still isn't an approval, the spec
  stays in phase `review`, and the morning report says **Not ready** above its push steps. Read that review before you
  push.
- `hawthorne init` accepts a done task whose branch was squash-merged or rebased into the start, so renaming or deleting
  such a branch first is needed only when its code changed again after the merge.
- Moab marks most squash-merged and rebased stages as merged by itself. `--merged` still records one it missed.
- `moab status` no longer asks you to merge a stage for a later one that is stacked on it.
- Known limits for 0.8.2 are listed at the end of the 0.8.2 CHANGELOG entry.

## 0.8.2 to 0.8.3
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.8.3.tar.gz --into <the kit's checkout>/core
```
A patch release: no new keys, no changed defaults, no new adapter.sh function, no new command and no new flag. A kit's
`adapter.sh` stays as it is, and so does its `adapter.conf`, unless its `FINGERPRINT_EXCLUDE` is one of those below.

What a kit does after syncing:
- Reinstall, so the Stop hook and `agent-verify` run the new code:
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```
- If the installer stops with `FAIL adapter` and names `FINGERPRINT_EXCLUDE`, fix that line in the kit's `adapter.conf`
  and run it again. Nothing has been written at that point. The pattern either isn't a valid extended regular
  expression, or matches the empty string, and nearly every pattern that does would leave every file out:
  - a stray `|` at the start, at the end or doubled (`x|`, `|x`, `x||y`): delete it;
  - an empty value (`FINGERPRINT_EXCLUDE=`): delete the line to get the default, shown in ADAPTER.md;
  - a pattern that can match nothing at all (`x*`, `.*`, `^`): write what the path must hold, such as `^docs/`;
  - `^$`, which leaves nothing out but is refused all the same: to leave nothing out, use a pattern no path matches,
    such as `^//`.

  Until it's fixed, a synced kit's Stop hook refuses once anything has changed, and `agent-verify fast` and `full` FAIL.
- Nothing else. A Hawthorne run prepared and approved under 0.8.2 stays approved: the approval hash
  (`hw_approval_hash`, `lib/hawthorne/overlay.sh`) covers the overlay and the run file's scope and limits;
  `lib/hawthorne/overlay.sh` and `templates/` are 0.8.2's, and 0.8.3 writes none of those fields differently.

What behaves differently, in brief (CHANGELOG.md has each in full):
- Most checkouts keep their verify stamp. These need one new verify run, because their fingerprint changes:
  - a checkout with a file whose name isn't valid UTF-8, or a file at the repo's root whose name starts with `-`;
  - a kit whose pattern holds non-ASCII characters or starts with `-`, or counts characters (`.`, a bracket, a class)
    over non-ASCII file names. The pattern is now matched byte by byte, as the change list has done since 0.8.2.
- A run that passed `hawthorne preflight` under 0.8.2 in such a checkout needs a new preflight before `init`.
- A kit script that calls `kit_fingerprint` itself must check its exit status: when there is no fingerprint it prints
  nothing and returns non-zero. 0.8.2 printed a hash all the same, usually that of no input, and could exit 0.
- Known limits for 0.8.3 are listed at the end of the 0.8.3 CHANGELOG entry.

## 0.8.3 to 0.9.0
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.9.0.tar.gz --into <the kit's checkout>/core
```
If you have local edits under `INSTALL_HOME`, copy them before this first 0.9.0 install: it can't tell them from the
kit's files over an older install. From the second install on, they are saved to
`~/.config/<KIT_NAME>/pending/install-home/`.

Then reinstall, so the hooks, the rules and the skills are written with the new text:
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```

A minor release. Four new adapter keys, each defaulting to 0.8.3's behaviour, so a kit that sets none keeps it:
- `OVERLAY_STAR_PREFIXES` (default empty): a kit that sets it gives one command prefix a line, and a rule outside the
  core's may end in ` *` only after one of them.
- `OVERLAY_RULE_REFUSE` (default empty): a kit that sets it gives one ERE a line, and a rule outside the core's that
  matches one is refused.
- `OVERLAY_ASK_RULES` (default `allow`): a kit that sets `refuse` has a run refuse a command the user's ask rules cover.
- `NOTIFY_ACTIONS` (default empty): a kit that sets it, for example to `on`, gets the action pushes and Hawthorne's
  halftime push, through the heartbeat's notifier.

The kit's commands read the installed copy of the adapter, so a key set after the reinstall above takes effect at the
next one: set the keys first, or reinstall again.

One key changes kind: `GUARD_HOOK` is now a list a kit adds to. A kit that set it on one line naming an executable file
behaves as before. One default changes, `SECOND_OPINION_ASK_CMD`'s (next). One new adapter.sh function, optional:
`kit_review_units` (ADAPTER.md has its row and the `unit-step:` and `spec-step:` template lines).

The default `SECOND_OPINION_ASK_CMD` is now `codex exec --skip-git-repo-check "<prompt>"`, so /decide, /formal-model
and the reviewer's prompt run work at a multi-repo workspace's root, which isn't a git repo. A kit that sets its own
value is unaffected. A workspace kit whose own value runs `codex exec` adds the flag. A fix for `codex exec` reading
stdin isn't in 0.9.0 (B-124): the default still reads stdin when it's open, because a redirect in the value would take
it out of the sandbox exclusion.

An overlay written by 0.8.3 is refused at start and resume until `hawthorne overlay` and `hawthorne approve` run again.
The run guard's hook entry now carries `onFailure: "block"`, so the guard blocks the call when it can't start, crashes
or times out; a 0.8.3 overlay lacks that field, so it no longer matches what the core writes. Claude Code v2.1.295 or
later acts on the field; an older one ignores it.

The refusal reads "the overlay holds more than allow rules and the kit's own settings", with nothing after it: the
message doesn't name the missing field.

A run's sessions and its gate now work from a private copy of the approved overlay:
- `hawthorne start` and `resume` write it to `~/.local/state/<KIT_NAME>/hawthorne/approved/<key>/<run>/` (directories
  mode 700, files 600), and refuse when they can't, so `~/.local/state` must be writable in the user's own shell. If a
  kit's settings let sandboxed commands write there, take that path out of the sandbox's write list.
- After a re-approval that changed the overlay or the run's scope, `hawthorne resume` (and `moab resume`) refuses until
  it is run with `--new-overlay`, which prints the allow rules added and removed. So does resuming a run that has no
  copy (one 0.8.3 started) when a later run of the same repo has one.
- A change to the overlay, the copy or the recorded approval during a run stops the run before its next session, with
  stop reason `other` and the failed check in the report.
- A script that edits `.agent/hawthorne/settings.json` while a run is going no longer changes what the gate allows.

`hawthorne start` and `resume`, and `moab start` and `resume`, take `--per-session N` (off by default): a fresh lead
session after every N tasks done or parked. The hawthorne skill's text tells the lead what to do at a checkpoint, so
reinstall before using the flag.

`hawthorne start`, `moab start` and `moab resume` now refuse a flag they don't know. They ignored it before, so a script
that passes one must drop it.

A plan whose night must change an existing test now pins the file, instead of you creating `.agent/allow-test-edits`:
- Add a `## Pinned locked edits` table to plan.md, with the columns `file`, `task` and `change`, before
  `hawthorne init`. `init` and `overlay` show the rows, and the approval covers them. In the run, the test guard unlocks
  those files only.
- `hawthorne preflight` and `init` now refuse while `.agent/allow-test-edits` exists in the main checkout, and so does
  `moab prep`, through preflight. `start` and `resume` refuse it even when the kit's `WEAKENED_FILES` doesn't list it.
  Delete the file first. A script that created it before a run must stop doing so.
- A run ignores the file if it appears later, in the test guard and in the shell guard's snapshot rule. Outside a run it
  works as before.
- After `init`, a change to the table makes `start` and `resume` refuse until the run is prepared again.
- A pinned row whose `change` text starts `sum lines:` is now read as bounded to those sources' sum lines. Any other
  text means the whole file.

A run that 0.8.3 started has no approved copy until a 0.9.0 `resume` makes one.

What else a kit's users and scripts should know:
- A script that reads `GUARD_HOOK` from `kit-info --json` must take an array.
- A kit that set `GUARD_HOOK` on two lines got only the last one; now both are asked about every rule. A `GUARD_HOOK`
  that names a directory, or can't be read, now refuses every rule.
- A run may file backlog entries, so the overlay has one more rule, `kit-status backlog add *`.
- The new verbs and lines of the morning report: `hawthorne spec <slug> note <KEY>`, `hawthorne task ... park ...
  --branch <b>`, the template prefixes `{{?NOTE_<KEY>}}` and `{{!NOTE_<KEY>}}`, the variable `{{NOTE_<KEY>}}`, and the
  `unit-step:` and `spec-step:` lines. An action script the night wrote is listed as a step: read it before you run it.
- The run file gains `.approved.in_claude_code`, `.per_session`, `.finished_at_launch`, `.pinned`, `.specs[].notes`, a
  parked task's `.branch` and `.repo`, `.sessions`, `.json_schema` and `.halftime_sent`. When the CLI lists
  `--json-schema`, each lead session is given the core's result schema.
- Two new read-only verbs: `kit-metrics report` and `kit-status estimate <slug>`. `KIT_METRICS_TRANSCRIPTS` is an
  environment variable, not an adapter key; it only moves the transcripts root. `kit-status estimate` now runs the verb,
  so it shadows a spec slugged `estimate`; `kit-status` has no other way to name one.
- AGENTS.md's `--help` ranges moved: `kit-metrics` is `3,16` (was `3,13`) and `kit-status` is `2,44` (was `2,43`).
- Inside Claude Code (`CLAUDECODE` set), `kit-status set <slug> phase approved` and any `set phase` out of `drafting`
  exit 2. The user approves with `kit-status mark <slug> approved` in their own shell. The spec skill says the same.
  Scripts and tests run with `CLAUDECODE` unset aren't affected.
- To turn the action pushes on: set `NOTIFY_ACTIONS=on` in the kit's adapter and run the kit's installer, so the hook is
  written. Then remove your own Notification hook with no matcher from your Claude Code user settings, by hand: it sends
  the `idle_prompt` noise and would still send beside the new hook. The installer doesn't remove it for you. Without the
  key, the hook isn't installed and halftime isn't sent. The pushes go to the heartbeat's notifier, so set `NOTIFY_CMD`
  too if the kit has none.
- A workspace with no repo in it yet has no fingerprint: `agent-verify fast` and `full` FAIL there and write no stamp.
  The Stop gate still lets a session end there while nothing changed. `src/*` doesn't match a directory whose name
  starts with a dot, so a workspace holding only such repos counts as empty.
- A script that reads file names from `change-report.md` sees a tab as `\x09` (and other control bytes the same way).
- A kit function that relied on `kc_repos` returning 1 for a last match that isn't a repo now gets 0.
- `pending/` is replaced whole by each install, so copy what you want out of it before the next one.
- An installer run now refuses when `install-home.sha256` is a link or can't be read, when a file name in the kit or
  under `INSTALL_HOME` holds a newline, and when `~/.config/<KIT_NAME>` can't be read.
- A script that reads `kit-status`'s next action sees the new backlog wording. `ready` in `--json` still lists every
  ready task.
- `moab journal <campaign> add follow-up` is new, and `moab close` files each follow-up in the backlog.
- A stage bullet `- Stack: <a> on <b>` in campaign.md is new; without one, `moab prep` behaves as before.

Check health in each enabled repo (expect no FAIL):
```bash
kit-info health
```

What behaves differently, in brief (CHANGELOG.md has each in full):
- An overlay written by 0.8.3 must be prepared and approved again, and the run guard blocks the call when it fails.
- A run works from the approved copy, stops when the overlay, the copy or the approval changed, and no longer honours
  `.agent/allow-test-edits`; only the files plan.md pins are unlocked.
- `hawthorne start`, `moab start` and `moab resume` refuse a flag they don't know.
- `kit-status set` no longer lets an agent approve a spec.
- The verify stamp and the Stop gate's change list refuse rather than miss a repo or a file, and names with control
  bytes print escaped.
- The default second opinion with a prompt runs at a workspace's root.
- An install saves your local edits under `INSTALL_HOME`, and a failed comparison refuses the install.
- Known limits for 0.9.0 are listed at the end of the 0.9.0 CHANGELOG entry.

## 0.9.0 to 0.9.1
Sync the release the same way as step 1 above, with the new tarball:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.9.1.tar.gz --into <the kit's checkout>/core
```
Then reinstall, so `agent-verify` and `hawthorne` run the new code:
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```
Check health in each enabled repo (expect no FAIL):
```bash
kit-info health
```

A patch release: no new keys, no changed defaults, no new adapter.sh function, no new command and no new flag. A kit's
`adapter.sh` and `adapter.conf` stay as they are.

**A Hawthorne run prepared and approved under 0.9.0 stays approved.** You don't need to run `hawthorne overlay` or
`hawthorne approve` again. The approval hash (`hw_approval_hash_of`, `lib/hawthorne/overlay.sh`) covers the overlay and
the run file's tasks, limits, delegation, campaign branches and pinned edits. It covers neither the kit's version nor the
lead's result schema, the one file under `lib/hawthorne/` that changed. `templates/`, `hooks/` and
`lib/hawthorne/overlay.sh` are 0.9.0's, so the overlay the core expects is the same.

0.9.0 can't start a lead session on Claude Code 2.1.358, which refuses its result schema (B-287). Syncing and
reinstalling 0.9.1 fixes that.

**A repo's `EXTRA_FAST_CMD` can now make `agent-verify fast` and `full` exit 2 where it ran before.** The message is
`agent-verify: EXTRA_FAST_CMD sets <KEY>: a guard key is the repo's own config, not a step's to set`. Some of these
lines did set the key. Others only name it, and are refused because the guard fails closed. For example, 0.9.0 ran each
of these and 0.9.1 refuses it:
- `grep -E '{PROTECTED_TESTS,x}' f`
- `jq '{a, SPECS_DIR}' f`
- `ls x[0-9]; echo PROTECTED_TESTS $e`
- `ls x[0-9]; grep -- PROTECTED_TESTS f`
- `echo ${URL:-http://x}; echo PROTECTED_TESTS $e`
- `echo ${x:0:3}; echo PROTECTED_TESTS $e`
- `grep -q '^BASE_'BRANCH'$' f || X=1`
- `((n = 1)); echo --${e}PROTECTED_TESTS`
- `a=([0]=1); echo PROTECTED_TESTS $e`

CHANGELOG.md's 0.9.1 entry has the full list. If a repo's step is refused, move the command, as it is, into a script
file in that repo, and set the step to run the script, for example:
```
EXTRA_FAST_CMD=bash scripts/verify-extra.sh
```
The guard reads the config line, not the script. The script gets the same environment the line got, so it still gets no
guard key from the repo's config.

What else behaves differently: `tools/release-check.sh`'s scratch directory is named `release-check-XXXXXX`, not
`release-check.XXXXXX`.

Known limits for 0.9.1 are listed at the end of the 0.9.1 CHANGELOG entry.
