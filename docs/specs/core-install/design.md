# core-install: design

Requirement ids (R*) are in requirements.md. The web kit's files are cited as they were on 2026-11-14 (commit
`c90a556`). Scope follows `core-install` D-1 = C.

## What moves and what stays

| source (web kit) | moves into the core | stays in the web kit |
|---|---|---|
| `install.sh` §1 (:26-45): copy `lib/` to the share dir, link the commands, render `CORE-RULES.md` | copying the kit directory (now staged and swapped), linking every core `bin/*`, rendering every core `rules/*.md` (R6-R9) | nothing: it becomes one call to `core/tools/kit-install.sh` |
| `install.sh` §2 (:47-69): `place()` with the hash manifest | `place()` as `ki_place`, plus a prune for files no longer installed (R15-R20) | its own agents and skills, if any are left after core-pipeline, through `INSTALL_CLAUDE_DIR` |
| `install.sh` §3 (:71-99): the bwrap probe, the template, the jq merge | the probe, the merge, a core base layer, and registering the hooks from `hooks/kit-hooks.json` (R21-R29) | its settings layer, `INSTALL_SETTINGS` |
| `install.sh` §4 (:101-111): `put_block` into `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md` | `put_block` as `ki_put_block`, named by `KIT_NAME` and fixed for blank lines and broken markers (R11-R14) | `INSTALL_RULES=@KIT@/rules/WEB-RULES.md` (Browser testing only, after core-pipeline) |
| `install.sh` :113-120 | running the tools report (R36) | its next-steps text |
| `claude/settings.template.json` | the generic rules, as `templates/settings.json` | everything else, as its settings layer |
| `check-tools.sh` (74) | the runner as `kit-info tools [--install]`; the probes, installers and hints for git, jq, claude, bwrap, gitleaks and semgrep (R30-R35) | its tools as `CHECK_TOOLS` lines, plus `kit_probe_tool`, `kit_install_tool` and `kit_tool_hint` for node, pnpm, yarn, uv, ruff, docker, tlc, chromium, the Playwright MCP and codex |
| `enable-repo.sh` (208) | the main-checkout check (:32), write-if-missing with the placeholders (:37-41), CLAUDE.md's import note (:105-107), the BASE_BRANCH note (:93-102), the pre-commit hook and `core.hooksPath` (:109-113), the excludes (:114-119), staging and the report (:200-208) (R37-R45) | the `--ci` workflow (:122-198) and the earlier kit's migration (:43-89), in a short `enable-repo.sh` that runs its migration, calls `core/tools/kit-enable.sh`, then writes its CI workflow |
| `lib/templates/` | `AGENTS.md` (made generic), `CLAUDE.md` and `pre-commit` (made generic), as `templates/repo/` | `REVIEW.md`, `verify.env.template`, `deny-commands`, through `ENABLE_FILES` |
| `lib/metrics` (24) | all of it, as `bin/kit-metrics`, with its paths from adapter keys (R46-R50) | its `OVERLAY_ALLOW_CANDIDATES` line for `kit-metrics log *` |
| `lib-common.sh:110-175` (the probes) | gitleaks', semgrep's and the generic ones (see Interfaces: core-verify may own them) | the Playwright MCP and Chromium probes (core-hooks, design.md:28) |

## Components

```
tools/kit-install.sh        the installer: flags, the check phase, then the write phase (about 150 lines)
tools/kit-enable.sh         enabling a repo or workspace (about 130 lines)
tools/release-check.sh      R56
lib/install/common.sh       ki_expand (~/ to $HOME), ki_tilde (the ~/ form), ki_safe_dir (R7), ki_warn, ki_die
lib/install/place.sh        ki_place, ki_prune, the manifest (R15-R20)
lib/install/settings.sh     ki_settings_layers, ki_settings_merge, ki_hooks_json, ki_sandbox_fail_closed (R21-R29)
lib/install/settings.jq     the merge itself
lib/install/block.sh        ki_put_block (R11-R14)
lib/install/tools.sh        ki_tools_run, ki_probe, ki_install, ki_hint (R30-R35), called by kit-info tools
templates/settings.json     the core's base settings layer
templates/repo/AGENTS.md  templates/repo/CLAUDE.md  templates/repo/pre-commit
bin/kit-metrics             R46-R50
bin/kit-info                + `tools [--install]`: a dispatch line and its help lines
lib/adapter.sh              twelve new keys in KA_KEYS, three functions in KA_FUNCTIONS, METRICS_FILE's description
MIGRATION.md  .gitattributes  VERSION  CHANGELOG.md  ADAPTER.md  README.md  AGENTS.md
```

`tests/run.sh` already shellchecks `lib/*/*.sh`, `tools/*.sh` and `bin/*`. `templates/repo/pre-commit` isn't on that
list, and `tests/run.sh` is locked, so `tests/test-enable.sh` runs shellcheck on it itself when shellcheck is on PATH.
The `ki_*` names above are part of this spec, because the tests source them. Private helpers are the implementer's to
name.

## The installer's sequence

**Check phase** (writes nothing, R2). It runs:
1. the flags; root (with `id -u`, so tests can stub it, rather than bash's `EUID`); `CLAUDECODE`; `REQUIRED_TOOLS` on
   PATH; `KIT_NAME`'s shape;
2. `kit-info health --no-verify` from the source kit's core, with `KIT_ADAPTER` unset;
3. resolving and checking `INSTALL_HOME` and `INSTALL_BIN` (R7);
4. every link path (R8);
5. `INSTALL_RULES` (R10);
6. a dry render of every core rules file, agent and skill into a scratch directory. This catches unknown `{{KEY}}`s,
   and builds the destination map, so collisions surface here (R15, R17);
7. reading `hooks/kit-hooks.json` and `INSTALL_HOOKS`, then checking them (R22, R23);
8. `INSTALL_SETTINGS` (R24);
9. parsing the existing `~/.claude/settings.json` (R28);
10. computing the merged settings. With `--print-settings`, it prints them here and exits 0 (R3).

**Write phase:**
1. Copy the kit directory to `<INSTALL_HOME>.new.XXXXXX` (a sibling), then move the old install aside, move the new one
   in, and remove the old (R6). This is the same swap `sync-core.sh` does.
2. Create the config dir and the policy files, if they're missing.
3. Make the links.
4. Render the core rules with the installed copy's `kit-info` (`@KIT@` is now the installed path).
5. Place agents and skills; prune; write the new manifest.
6. Back up and write `~/.claude/settings.json` (a temp file, then `mv`).
7. Write the two blocks.
8. Print the summary.
9. Run `kit-info tools` as a report (R36).

After the check phase's dry render, a failure in the write phase can only be I/O. The summary then says which step
failed, and a re-run finishes the job (R29).

## Data formats

### Hooks: `hooks/kit-hooks.json` (core-hooks owns it, its R42)
This spec reads schema 1 as core-hooks defines it (core-hooks design.md, "Registration"):
`{"schema": 1, "hooks": [{"id", "event", "matcher", "script", "timeout", "needs"}]}`.
- `script` is relative to the core.
- `matcher` and `timeout` may be null.
- `needs` lists adapter keys that must be set.

`INSTALL_HOOKS` names a file of the same schema, with `script` relative to the kit directory.

Events accepted: `PreToolUse`, `PostToolUse`, `Stop`, `SubagentStop`, `UserPromptSubmit`, `Notification`,
`SessionStart`, `SessionEnd` and `PreCompact`. `PermissionRequest` is refused (R23). core-hooks' own test allows
only PreToolUse, Stop and SubagentStop. core-verify's formatter hook is PostToolUse, so that test has to widen; a
reconcile item.

For `INSTALL_HOME=~/.local/share/<kit>`, the shell guard's entry becomes:
```json
{ "matcher": "Bash", "hooks": [ { "type": "command", "command": "/home/<user>/.local/share/<kit>/core/hooks/kit-guard-bash.sh" } ] }
```
The paths are absolute, which is what core-hooks expects (its design.md:373). The web kit's old `$HOME/…/hooks/…`
entries are dropped by the merge (R26), so the change of form leaves no duplicates.

The path stays bare unless it holds a character outside `[A-Za-z0-9._/+@-]`; then it is single-quoted
(`'/home/a b/.local/share/<kit>/core/hooks/kit-guard-bash.sh'`), so a shell doesn't split it and the guard can run
(S4b review F4, repro r7: unquoted, every guard exits 127, which doesn't block). An `INSTALL_HOME` holding a single
quote is refused in the check phase. `ours` matches both forms (core-install D-7: A; it supersedes D-6).

### The manifest
`~/.config/<KIT_NAME>/installed.sha256`, unchanged in format: `<64 hex> <absolute path>`. The path is everything after
the first space, and that's the fix for paths with spaces (R19). The old reader used awk `$2`. It is rewritten on
every install, sorted by path.

### Settings layers
`templates/settings.json`, the core's base. These rules are generic to every kit: the secrets baseline (D-21),
pushing and force, and the verify command.
```json
{
  "permissions": {
    "allow": ["Bash(agent-verify *)", "Read(**/.agent/logs/**)"],
    "deny":  ["Read(**/.env)", "Read(**/.env.local)", "Read(**/.env.*.local)", "Read(**/.env.development)",
              "Read(**/.env.production)", "Read(**/.env.staging)", "Read(~/.ssh/**)", "Edit(~/.claude/settings.json)",
              "Bash(git push --force *)", "Bash(git push -f *)", "Bash(git reset --hard origin*)"],
    "ask":   ["Bash(git push *)", "Bash(gh pr create *)", "Bash(gh pr merge *)"]
  },
  "sandbox": { "enabled": true },
  "worktree": { "baseRef": "head" }
}
```
The generated layer adds `Edit(<INSTALL_HOME>/**)` and `Edit(~/.config/<KIT_NAME>/**)`, written with `~/`, so that the
web kit's denies are the same strings as today's. It also adds `.hooks` and `.sandbox.failIfUnavailable`.

The layers combine with the same union rules as the merge with the user's file. Lists are unions; for anything else,
the later layer wins. A kit can't set `sandbox.enabled: false` or carry `hooks` (R24), and `failIfUnavailable` always
comes from the generated layer.

**The web kit's settings layer** is the template minus the base:
- `permissions.defaultMode: auto`;
- the `codex review *`/`codex exec *` allows;
- the denies for its cloud CLI's credentials, `~/.config/gh/**`, `~/.codex/auth.json` and `**/.kit/allow-commands`;
- the deploy-CLI asks (`vercel` to `heroku`);
- `sandbox.excludedCommands`, `network.allowedDomains` and `filesystem.allowWrite`.

Its `INSTALL_SETTINGS_REMOVE=sandbox.excludedCommands|codex` carries the clean-up `install.sh:90` hard-codes. The
slimming night checks the result with `diff <(jq -S . ~/.claude/settings.json) <(kit-install.sh --print-settings | jq -S .)`,
which should show only the hook paths changing.

### The merge (lib/install/settings.jq, sketch)
```jq
# $o: the user's settings ({} if none); $n: the layers combined; $own: INSTALL_HOME's prefixes, absolute and $HOME/;
# $rm: [{path: [...], value: ...}] from INSTALL_SETTINGS_REMOVE
def u(a; b): ((a // []) + (b // [])) | unique;
def firsts: reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end);   # dedupe, keep order
def ours: [.hooks[]?.command] as $c | ($c | length) > 0 and all($c[]; . as $x | any($own[]; . as $p | $x | startswith($p)));
.[0] as $o | .[1] as $n
| ($o * $n)
| .permissions.allow = u($o.permissions.allow; $n.permissions.allow)        # and deny, ask
| .sandbox.filesystem.allowWrite = u(...) | .sandbox.excludedCommands = u(...) | .sandbox.network.allowedDomains = u(...)
| reduce $rm[] as $r (.; setpath($r.path; (getpath($r.path) // []) - [$r.value]))
| (if $o.sandbox.enabled == false then .sandbox.enabled = false else . end)
| .hooks = ([$o.hooks, $n.hooks] | map(keys? // []) | add | unique) as $ks
           | reduce $ks[] as $k ({}; .[$k] = ((($n.hooks[$k] // []) + (($o.hooks[$k] // []) | map(select(ours | not)))) | firsts))
```
This is `install.sh:80-95`, plus three changes:
- **The `ours` filter** removes the web kit's old registrations, once its hooks move. Otherwise those entries would
  point at scripts the swap removed. A hook that can't run doesn't block, so the Stop gate would silently stop.
- **`firsts`** keeps core-hooks' order (the core's groups, then the kit's) where `unique` would sort.
- **`$rm`** applies `INSTALL_SETTINGS_REMOVE`, to `$o` only, before the union (core-install D-4: A). The sketch above
  applies it after the union, which let a kit's remove item delete the core's own denies (S4b review F3, repro r5);
  T20 moves it.

### The shared-rules block
```
<user's text, trailing blank lines trimmed>
                                   ← exactly one blank line, if there's text above
<!-- <KIT_NAME>:begin -->
@~/.local/share/<kit>/rules/WORKFLOW-RULES.md      (Claude: imports. Codex: the files' contents, in the same order)
@~/.local/share/<kit>/rules/<INSTALL_RULES files>
@~/.local/share/<kit>/rules/CORE-RULES.md
<!-- <KIT_NAME>:end -->
```
The order is core-pipeline's. The block goes at the end of the file, as today. `install.sh:105-106` added a blank line
on every run. R13 and R29 catch that, and the trimming is the fix. Markers are matched as whole lines.

### Tools: `CHECK_TOOLS` and the adapter functions
`CHECK_TOOLS` is a list the kit adds to. Each item is `<name> <required|optional> [note]`, whitespace-separated,
because a list default can't hold `|` (`lib/adapter.sh` splits defaults on it). A later item for the same name
replaces an earlier one. The core's default:
```
git required
jq required
claude required
bwrap required needed for Claude Code's sandbox (Linux only; skipped elsewhere)
gitleaks required secret scanning: agent-verify and the pre-commit hook
semgrep optional agent-verify's code scanner
```
The adapter functions are run with `ka_call`, in a child bash:
- `kit_probe_tool <name>`: exit 0 means it works. Exit 1 means it doesn't, and the one line printed says why. Exit 3
  means it isn't the kit's, so the core probes it.
- `kit_install_tool <name>`: exit 0 means installed; 1 means it failed; 3 means it isn't the kit's.
- `kit_tool_hint <name>`: prints one fix line; 3 means it isn't the kit's. core-verify registers it in S2 (D-12: A),
  and `lib/verify/tools.sh`'s `reinstall_hint` asks it; `kit-info tools` uses that same lookup.

The web kit's "semgrep or ruff, one is enough" rule (`check-tools.sh:60-63`) goes into its `kit_probe_tool`.

Output keeps `check-tools.sh`'s shape:
- a header, `Tools (probed, not just found):`;
- one `  %-10s %-10s %s` row per tool;
- then `Needs attention: …` with exit 1, or `All required tools work.` with exit 0.

`--install` puts `INSTALL_BIN` first on PATH for its probes, as today (`check-tools.sh:11`), and R35's check uses the
user's own PATH.

### Enable: `ENABLE_FILES`, `ENABLE_EXCLUDES`, `kit_project_name`
`ENABLE_FILES` is a list the kit adds to. Each item is `<template> <destination relative to the root>`. The core's
default:
```
@CORE@/templates/repo/AGENTS.md AGENTS.md
@CORE@/templates/repo/CLAUDE.md CLAUDE.md
```
The web kit adds `@KIT@/templates/verify.env.template .kit/verify.env`, `@KIT@/templates/deny-commands .kit/deny-commands`
and `@KIT@/templates/REVIEW.md REVIEW.md`. Its own AGENTS.md template, if it keeps one, replaces the core's.

`templates/repo/AGENTS.md` is the web kit's template made generic. It keeps the same sections. "the web agent kit's
rules" becomes "the kit's rules", and "/web-onboard" becomes `/{{SKILL_ONBOARD}}`.

`templates/repo/pre-commit` is `lib/templates/pre-commit` with two changes:
- the hard-coded `.kit/verify.env` exception becomes `__CONFIG_ENV_FILES__`. kit-enable fills it with the
  `REPO_CONFIG` paths ending `.env`, space-separated, and the hook compares them as fixed strings;
- the install hint becomes `{{KIT_NAME}}: kit-info tools --install`.

`ENABLE_EXCLUDES` is a list the kit adds to. The core's are `.agent/` and `/.claude/worktrees/`; the web kit adds
`/.playwright-mcp/`. Each is written with a `# <KIT_NAME>` comment line above it.

`kit_project_name` is optional. It prints the name for `__PROJECT__`; the web kit's reads `package.json`
(`enable-repo.sh:34`).

**In a workspace** (`WORKSPACE_MODE=multi-repo-workspace`):
- the root's files (the marker, AGENTS.md, CLAUDE.md) are written at `<dir>`;
- the pre-commit hook, `core.hooksPath` and the excludes go into each repo `kc_repos` lists;
- nothing at the root is staged, since it isn't a repo;
- the BASE_BRANCH note is skipped: each repo's base is its own, and the report says so.

That shape is designed from `tests/mocks/workspace`, which is the guess D-1 accepted.

### The metrics file
The header is unchanged:
`date,spec,branch,commits,files,added,removed,change_level,review_findings_confirmed,review_minutes,escaped_defects`.
The slug follows kit-status' rule (`^[a-z0-9][a-z0-9._-]*$`, `lib/status/store.sh:43`), so no field can hold a comma.

## kit-metrics

`bin/kit-metrics` sources `lib/adapter.sh` and `lib/common.sh`, and uses `kc_find_root`, `kc_main`, `kc_repos`,
`main_root` and `base_ref` as they are (core-hooks confirms these are all it needs). It reads `METRICS_FILE`,
`BRANCH_PREFIX`, `RISK_REPORT_FILE`, `RISK_LEVEL_REGEX` and `REVIEW_PATHS` (`{slug}` and `{branch}` filled in). It adds
no keys.

In a workspace, each repo with the branch adds its numbers. Its header comment doubles as `--help`.

## tools/release-check.sh

1. Make a scratch dir with `mktemp -d` and remove it on exit, unless `KEEP=1`.
2. `git clone -q <repo> <scratch>/src`, then `git -C <scratch>/src checkout -q --detach <HEAD sha>`. A dirty tree
   gets a note: only committed work is checked.
3. `<scratch>/src/tools/make-release.sh`.
4. Lay out a scratch kit: `<scratch>/kit/kit/` as a copy of `tests/mocks/web/kit/`, and `<scratch>/kit/core` as
   the target.
5. `sync-core.sh <tarball> --into <scratch>/kit/core`. This checks the checksums, runs the release's own
   `tests/run.sh` (several minutes) and reads the mock adapter.
6. Put a `claude` stub first on PATH, then run
   `env -u CLAUDECODE HOME=<scratch>/home <scratch>/kit/core/tools/kit-install.sh`. Then check:
   - every `kit-hooks.json` entry is registered, or reported skipped;
   - the block is in `CLAUDE.md`;
   - `kit-status` is linked.
7. Run `kit-enable.sh` on a fresh scratch repo, and check the marker, AGENTS.md, the pre-commit hook and the excludes.
8. Print `release-check: PASS <ver> (<n> files, sha256 <…>)`, or the step that failed, and exit 0 or 1.

It never writes `dist/` in the repo. Because it lives in `tools/`, the release's `tests/run.sh` never runs it, so it
can't recurse. It has no test of its own. Running it is the evidence, and the hand-off says so.

## MIGRATION.md (draft; S4 writes the file from this)

```markdown
# Moving a kit to agent-kit-core 0.3.0

## Adopting it
<copy-ready steps in user-steps' format (CORE-RULES.md, from S1): check the .sha256; sync-core.sh into <dir>/core;
edit kit/adapter.conf per the tables below; move tool and enable logic into adapter.sh; delete the files below;
run the kit's checks and core/tests/run.sh; re-run the kit's installer; `kit-info health`; `kit-info tools`.>

## New adapter keys
| key | default | layer | what a kit does |
|---|---|---|---|
| INSTALL_HOME | ~/.local/share/{{KIT_NAME}} | core | nothing, unless it installs elsewhere |
| INSTALL_BIN | ~/.local/bin | core | nothing |
| INSTALL_LINKS | (none) | kit | one `name\|path` a line, for the kit's own commands |
| INSTALL_RULES | (none) | kit | its own rules files, read between the core's workflow rules and CORE-RULES |
| INSTALL_SETTINGS | (none) | kit | its settings layer: its old template minus the core's base |
| INSTALL_SETTINGS_REMOVE | (none) | kit | entries its old installer cleaned up by hand |
| INSTALL_CLAUDE_DIR | (none) | kit | a directory of agents/ and skills/ it still installs as they are |
| INSTALL_HOOKS | (none) | kit | a kit-hooks.json of its own hooks |
| INSTALL_CODEX_RULES | ~/.codex/AGENTS.md | core | empty, to leave Codex alone |
| CHECK_TOOLS | git, jq, claude, bwrap, gitleaks (required); semgrep (optional) | core; kits add | a line per tool of its own |
| ENABLE_FILES | AGENTS.md, CLAUDE.md from templates/repo/ | core; kits add | its config and REVIEW.md templates |
| ENABLE_EXCLUDES | .agent/, /.claude/worktrees/ | core; kits add | its own tool output dirs |
| SKILL_STATUS (changed) | kit-status | core | delete its override (D-4) |
| ACTIONS_DIR | .agent/actions | core | nothing; set it to keep the user's action scripts elsewhere (user-steps) |
| GUARD_PROD_RULES | (none; the core's built-in rules always apply) | core; kits add | its own hosting or deploy CLIs, as `label\|re:<ERE>` or `label\|cmd:<words>` lines (a kit that moved from its own guard copies its provider rules here) |
| GUARD_DESTRUCTIVE_DB | (none; built-in ORM entries) | core; kits add | nothing, unless its stack has another destructive tool |
| GUARD_LOCAL_DB_HOSTS | (none; built-in local names) | core; kits add | nothing, unless it names a local host differently |
| GUARD_SNAPSHOT_RULES | (none; built-in snapshot-rewrite rule) | core; kits add | nothing, unless its test runner has another rewrite flag |
| PROTECTED_TEST_GLOBS | (none; built-in test globs) | core; kits add | its stack's test-file globs the built-ins miss |
| VERIFY_STACKS | (none) | kit | `js` and/or `py`, or a path to its own module |
| VERIFY_GRAPHS | (none) | kit | `<stack>\|<command>` when it has a better package graph |
| FORMATTERS | (none) | kit | the modules that format edited files (`js`, `py`, or its own) |
| SCAN_RULE_PACKS | (none) | kits add | its own semgrep rule pack paths |
| CLIENT_EXPOSED_PREFIXES | (none) | kits add | its framework's client-exposed variable prefixes, without the trailing `_` |
| VALUE_RULES | (none) | kits add | `<label>\|<ERE>` for identifiers it must never commit |
| VALUE_ALLOW | (none) | kits add | documented fake values those rules would match |
| TEST_STACK_HINTS | (none) | kit | one line naming its test frameworks, for the test-writer |
| WORKTREE_DEPS_NOTE | (none) | kit | one line on dependencies in a worktree, for the implementer |
| REVIEW_CHECKS | seven generic review checks | core; kits add | its stack's checks (no commas in an item) |
| ONBOARD_STEPS_FILE | (none) | kit | a file of extra onboarding steps |
| TOOLS_CHECK_CMD | kit-info tools (changed by T10; empty in S3) | core | delete its own line |
| E2E_FRAMEWORK | (none: a required choice, reported when unset) | kit default; repo wins | its default framework, if any |
| E2E_FRAMEWORK_DIRS | @CORE@/lib/slots/e2e | core; kits add | a directory of its own framework files |
| VERIFY_BIN (changed) | (as before) | kit | `@CORE@/bin/agent-verify`, with `VERIFY_CMD=agent-verify` and `RISK_REPORT_CMD=agent-verify diff` |
| GUARD_HOOK (changed) | (as before) | kit | `@CORE@/hooks/kit-guard-bash.sh` |
| VERIFY_STAMP (existing) | (none) | kit | set it (e.g. `.agent/verify-stamp`), or the Stop gate is off and health WARNs |
| WEAKENED_ENV, WEAKENED_FILES (existing) | (as before) | kit | list `AGENT_SKIP_VERIFY_GATE`, `AGENT_VERIFY_SKIP` and `.agent/allow-test-edits`, or health WARNs |

## New adapter.sh functions
kit_probe_tool, kit_install_tool, kit_tool_hint (exit 3: not the kit's; added in S2), kit_project_name.

## Renamed commands
| key | 0.3.0 default | before |
|---|---|---|
| SKILL_SPEC / SKILL_SHIP / SKILL_VERIFY / SKILL_ONBOARD | spec / ship / verify / onboard | often kit-prefixed, e.g. /<prefix>-spec |
| SKILL_STATUS | kit-status | each kit's own name |
| AGENT_PLANNER / _TEST_WRITER / _IMPLEMENTER / _REVIEWER / _VERIFIER | planner / test-writer / implementer / reviewer / verifier | often kit-prefixed |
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
- A kit's settings layer can't carry hooks (use INSTALL_HOOKS) or turn the sandbox off.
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
```

`tests/test-migration.sh` checks that the shipped file has no `RECONCILE` marker left. The reconcile session
(2026-11-14) filled the rows from `docs/specs/core-workflow/reconcile.md`; S4 re-checks them against what S1 to S3
shipped. D-10 to D-12 settled the rows that waited on them.

## State machine

There's no persistent state beyond the manifest. Each destination file goes through one decision per install.

| destination | manifest hash for it | action | manifest afterwards |
|---|---|---|---|
| missing | any | write | new hash |
| equals the new content | any | none | new hash |
| differs, and matches the manifest | the old hash | overwrite (we wrote it, the user didn't edit it) | new hash |
| differs, matches no manifest hash (or no line) | other / none | **keep**, list as edited | the old line, if there was one |

Prune, for each manifest path that isn't a destination this time:

| file | action | manifest afterwards |
|---|---|---|
| missing | none | dropped |
| matches the manifest hash, under `~/.claude/{agents,skills}/` | delete; `rmdir` the skill dir if it's left empty | dropped |
| edited, or outside those two dirs | **keep**, list it as "no longer installed, edited: remove it yourself" | kept |

kit-enable has the simpler rule: a file that exists is never touched (R44).

## Authorization
- **kit-install:** the user only. It refuses as root and when `CLAUDECODE` is set. Under Claude Code, the sandbox
  also denies writing `~/.claude/settings.json` (seen in this session's sandbox configuration), and the base layer
  denies the `Edit` tool there and in the install dirs. An agent could unset `CLAUDECODE`, so that refusal is a speed
  bump, and the sandbox is the backstop. Forbidding the installer in Hawthorne runs would change Hawthorne (must
  park), so this spec doesn't.
- **kit-enable:** the user, as today (`enable-repo.sh` has no guard). It writes only missing files in the repo, its
  git config `core.hooksPath` and `info/exclude`, and commits nothing.
- **kit-info tools:** anyone. Without `--install`, it writes nothing. `--install` writes only in `INSTALL_BIN` and the
  user's tool manager (uv, pipx, pip `--user`). It never uses sudo, and prints the sudo command instead, as
  `check-tools.sh` does.
- **kit-metrics:** anyone in a kit-enabled repo. It writes only `METRICS_FILE` in the main checkout.
- **release-check:** anyone, including a night's lead. It writes only in its scratch directory.
- **The policy:** a kit can only add permission rules, never remove the core's (R21), and it adds hooks only through
  the checked registration (R22-R24).

## Failure modes
- **A misconfigured `INSTALL_HOME`** (`~`, `~/.config`) or `KIT_NAME` (`..`): refused before anything is removed
  (R2, R7).
- **A copy failing halfway:** the staged swap keeps the old install (R6).
- **A template with an unknown key:** the dry render refuses, in the check phase for install and before any write for
  enable (R15, R38).
- **An existing `settings.json` that's broken:** refused, and left untouched (R28).
- **A hook script missing in the kit, or a typo'd event:** refused (R22). Unchecked, the hook would just not run.
- **A hook whose `needs` aren't set** (e.g. no `VERIFY_STAMP`): skipped and reported (R22). It isn't registered to fail
  on every call.
- **The renamed skills (D-18, D-4):** old names are pruned when unedited. Edited ones are listed every time.
- **A block marker without its partner:** that file is skipped with a warning (R14), never truncated. The old awk
  would have dropped everything after a lone begin marker.
- **No network during `--install`:** each install fails on its own. The tool shows `MISSING` or `BROKEN` with its
  hint, and the rest go on.
- **A kit function that hangs:** `ka_call` gives no timeout. The tools runner wraps each probe in `timeout 60`.
- **Two installs, or enables, at the same time:** not supported, and not detected.
- **Two kits on one machine:** see Out of scope.
- **The release check failing in sync's test run:** it prints the failing test lines that sync-core passes through,
  and exits 1.

## Security and privacy
- No secrets anywhere. The settings backup holds only what `settings.json` held, next to it.
- The pre-commit hook keeps the web kit's protection: no real env file and no secret gitleaks finds gets committed.
- `--install` downloads gitleaks only from its release URL, at the pinned version, and the uv installer only from its
  own site, as today. This spec adds no new download source.
- MIGRATION.md and every example name no kit, person, host or account (R51, R58). Old command names are written as
  `/<prefix>-spec`.

## What the user does after S4 (no production systems are involved)
In order, after reviewing and merging the stage branch(es):
1. Build the release from main with `tools/make-release.sh` (D-22).
2. Run the web kit's slimming night (a separate Hawthorne night, in its repo).
3. Copy the tarball and its `.sha256` to the work machine, sync there and follow MIGRATION.md (D-22).

The hand-off gives these as copy-ready steps.

## Formal model
None. Each script is one sequential process run by one user. The property tests (R7, R13, R18, R20, R23, R27, R29,
R44) cover the invariants, and nothing here has interleavings worth TLA+.

## Adapter keys

| key | default | layer (D-21) | read by | read by a hook? |
|---|---|---|---|---|
| `INSTALL_HOME` | `~/.local/share/{{KIT_NAME}}` | core | kit-install | no |
| `INSTALL_BIN` | `~/.local/bin` | core | kit-install, kit-info tools | no |
| `INSTALL_LINKS` | empty (list: `name\|path`) | web kit / work kit | kit-install | no |
| `INSTALL_RULES` | empty (list of paths under `@KIT@`) | web kit: `@KIT@/rules/WEB-RULES.md` | kit-install | no |
| `INSTALL_SETTINGS` | empty (a JSON file) | web kit: its settings layer | kit-install | no |
| `INSTALL_SETTINGS_REMOVE` | empty (list: `dotted.path\|entry`) | web kit: `sandbox.excludedCommands\|codex` | kit-install | no |
| `INSTALL_CLAUDE_DIR` | empty (a dir with `agents/`, `skills/`) | web kit / work kit, if they keep any | kit-install | no |
| `INSTALL_HOOKS` | empty (a kit-hooks.json file) | web kit / work kit | kit-install | no |
| `INSTALL_CODEX_RULES` | `~/.codex/AGENTS.md` | core (a kit sets it empty to skip) | kit-install | no |
| `CHECK_TOOLS` | the six lines above (kind `a`: kits add) | core; web kit adds its stack's tools; work kit its build tool | kit-info tools | no |
| `ENABLE_FILES` | the two lines above (kind `a`) | core; web kit adds verify.env, deny-commands, REVIEW.md | kit-enable | no |
| `ENABLE_EXCLUDES` | `.agent/`, `/.claude/worktrees/` (kind `a`) | core; web kit adds `/.playwright-mcp/` | kit-enable | no |
| `METRICS_FILE` (exists) | `.agent/metrics.csv` | core | kit-metrics; its description becomes "one row per shipped spec" | no |

**Functions added to `KA_FUNCTIONS`:** `kit_probe_tool`, `kit_install_tool` and `kit_project_name`. `kit_tool_hint` is
already there from core-verify T2 (D-12: A); this spec's `kit-info tools` asks it.

**Mocks (additions only):**
- the web mock sets `INSTALL_LINKS`, `INSTALL_RULES`, `INSTALL_SETTINGS`, `INSTALL_SETTINGS_REMOVE`,
  `INSTALL_CLAUDE_DIR`, `INSTALL_HOOKS`, one `CHECK_TOOLS` line, one `ENABLE_FILES` line and one `ENABLE_EXCLUDES`
  line, and defines `kit_probe_tool` for a synthetic tool;
- the workspace mock sets `INSTALL_HOME` and `INSTALL_CODEX_RULES=`, and defines none of the functions.

Every name is synthetic. No hook reads any of these keys. The config dir is fixed, so core-hooks needs no key from
this spec.

## Interfaces with the other core-workflow specs

**Gives:**
- **To every spec:** `MIGRATION.md`'s tables. The reconcile session adds each spec's keys, deleted files and behaviour
  changes to the draft above. S4 writes them, and `test-migration.sh` fails if a `KA_KEYS` key is missing.
- **To every spec:** the release. S4 renames `## Unreleased` in `CHANGELOG.md` to `## 0.3.0 (<date>)`, bumps `VERSION`
  and adds `.gitattributes`.
- **To core-hooks:** registering `hooks/kit-hooks.json` as its Interfaces ask:
  - exactly what the file says;
  - an entry with unset `needs` skipped and reported;
  - the core's groups before the kit's for an event;
  - never the Hawthorne hooks;
  - absolute paths;
  - the old registrations replaced.
  Also the config dir `~/.config/<KIT_NAME>/`, created with its two policy files when missing.
- **To core-verify:** `bin/agent-verify` linked like every core `bin/*`; its formatter hook registered from its
  `kit-hooks.json` entry; `Bash(agent-verify *)` and `Read(**/.agent/logs/**)` in the base layer.
- **To core-pipeline:**
  - rendering and placing the eleven templates by its layout table and R15's key rule;
  - the block order it gives (WORKFLOW-RULES, the kit's, CORE-RULES);
  - the prune for renamed files;
  - `kit-metrics log` for `/ship`'s metrics step;
  - `kit-info tools` as `TOOLS_CHECK_CMD`'s default: T10 changes it, and its defaults-fixture line, when the command
    exists (core-pipeline leaves it empty in S3).
- **To user-steps:** `kit-enable` writes `.agent/` to the excludes. If `ACTIONS_DIR` lives elsewhere, user-steps says so.

**Expects:**
- **From core-hooks (S1):**
  - `hooks/kit-hooks.json`, schema 1, as its design.md has it;
  - its shell guard reading the fixed `~/.config/<KIT_NAME>/` (its R30);
  - its test (R42) widened to allow `PostToolUse` once core-verify adds the formatter;
  - its MIGRATION.md rows (design.md:413-420).
- **From core-verify (S2):**
  - `bin/agent-verify`;
  - a `kit-hooks.json` entry for `format-and-lint.sh`;
  - the tool probes in `lib/verify/tools.sh` (`probe_tool`, `reinstall_hint`, `semgrep_spec`, for gitleaks and
    semgrep). `lib/install/tools.sh` sources that file and adds only git, jq, claude and bwrap, so there's one copy
    (reconcile, 2026-11-14).
- **From core-pipeline (S3):**
  - the templates at its layout table's paths, with frontmatter `name:` from the keys;
  - `rules/WORKFLOW-RULES.md`;
  - the reviewer's `- [confirmed] …` lines in its `REVIEW_PATHS` file (kit-metrics counts them);
  - `/ship` calling `kit-metrics log <slug>`;
  - `SKILL_STATUS`'s default changed to `kit-status` (D-4, its T2);
  - `TOOLS_CHECK_CMD` registered with an empty default, which T10 changes to `kit-info tools`.
- **From user-steps (S1):** the copy-ready step format in CORE-RULES.md, used by MIGRATION.md's "Adopting it" and
  this stage's hand-off. Also its `ACTIONS_DIR` key, for the keys table.
- **From capability-slots (S3):** its keys (`E2E_FRAMEWORK`, `E2E_CMD`, `E2E_NONE_REASON` and the other slots) for the
  keys table. If a slot's tool should be checked (e.g. the chosen e2e framework's binary), capability-slots says
  which `CHECK_TOOLS` line it implies. The installer reads no slot.
- **From S1 to S3:** each stage adds its CHANGELOG bullets under `## Unreleased`. If one doesn't, S4 writes them from
  that stage's merge commits.

## Self-critique (2026-11-14, revised for D-1 = C)
- **D-5 is decided (A).** `tests/test-kit-info.sh` checks the exact key list (test-kit-info.sh:68), so T2 adds its
  twelve keys' fixture lines, in `KA_KEYS` order, once the user's one-time edit is on main.
- **Core AGENTS.md vs D-1 (campaign):** a new key's case goes in `tests/test-install-keys.sh`, not
  `tests/test-kit-info.sh`.
- **`.gitattributes`:** INBOX item 12 planned it; it isn't in the repo. T18 adds it, and approving this spec is the OK.
  Until it lands, a release built from main ships the specs.
- **Behaviour changes for the web kit** are all in MIGRATION.md's draft:
  - `claude` must be on PATH to install;
  - the installer refuses inside Claude Code;
  - hooks are re-registered with absolute paths;
  - files no longer installed are pruned;
  - the blank lines before the block stop growing;
  - gitleaks installs on Linux only;
  - the semgrep-or-ruff rule moves into the kit's function.
  The slimming night checks the settings with `--print-settings`, and the tools with `kit-info tools`.
- **Each requirement has a check:** R1 to R55, R57 and R58 are covered by T1 to T18. R56 is checked only by running it
  (T19), and that's stated. R54's "covers all six specs" is a review judgement; the test checks the heading.
  R33's real downloads can't run in the test sandbox, so they're tested against stubbed `curl` and `uv`.
- **The `CLAUDECODE` refusal is a speed bump.** The sandbox is the backstop (see Authorization).
- **The workspace enable shape is a guess** (D-1 accepted it). If it's wrong, the work kit keeps its own enable, and
  `kit-enable.sh` goes unused there. Little is lost.
- **Size:** 19 tasks, two stages (D-1; core-workflow D-14: A): S4a is T1-T12 (keys, placement, settings, block,
  tools, installer), S4b is T13-T19 (enable, metrics, migration, release check).
- **Where this spec was written:** in a worktree (`.claude/worktrees/core-install-spec`), because this session's
  harness refused edits in the shared checkout. Copy it to main after each revision.