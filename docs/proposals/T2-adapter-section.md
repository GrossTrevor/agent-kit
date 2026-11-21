# core-install T2: the ADAPTER.md section tests/test-install-mocks.sh was checked against

The test-writer's reference for the implementer. Insert everything between the two rules below into ADAPTER.md,
right after `### Health`'s table and before `## adapter.sh`. The test reads the section from its heading to the next
`#`, `##` or `###` heading, so keep it one `###` section (`####` inside it is fine). It checks:
- a row starting `` | `KEY` | `` for each of the twelve keys, whose default cell (the second column) holds KA_KEYS'
  default items in backticks, in order, or starts `empty` / `none` when KA_KEYS' default is empty. A bar inside a cell
  is written `\|`;
- a row starting `` | `kit_probe_tool <...>` | ``, `kit_install_tool` and `kit_project_name`, the first two saying
  `exit 3` or `exits 3`;
- `kit_tool_hint` in backticks, `` `hooks/kit-hooks.json` `` in backticks, and the words "relative to the kit".

---

### Install, tools and enable

`tools/kit-install.sh` installs a kit into the user's home, `kit-info tools` probes the tools it needs, and
`tools/kit-enable.sh` turns it on in a repo or workspace. None of these keys is read by a hook. `@KIT@` is the
directory holding `kit/`, and a `~/` stays in the value until the installer expands it.

| key | default | |
|---|---|---|
| `INSTALL_HOME` | `~/.local/share/{{KIT_NAME}}` | where the installer puts the kit (its `core/` and `kit/`); an earlier install of the same kit there is replaced. It must be the kit's own directory under `$HOME`, never `$HOME`, a shared directory such as `~/.claude` or `~/.local/share`, or an ancestor of one |
| `INSTALL_BIN` | `~/.local/bin` | where the installer links the core's commands and the kit's own; `kit-info tools --install` puts it first on PATH for its probes |
| `INSTALL_LINKS` | empty | list: `name\|path`, a command to link into `INSTALL_BIN` and the executable file it runs, relative to the kit directory |
| `INSTALL_RULES` | empty | list: the kit's rules files (paths under `@KIT@`), read between the core's `WORKFLOW-RULES.md` and `CORE-RULES.md` in the shared-rules block |
| `INSTALL_SETTINGS` | empty | a JSON file: the kit's settings layer, over the core's `templates/settings.json`. Its lists add to the core's; it can't carry `hooks` or set `sandbox.enabled: false` |
| `INSTALL_SETTINGS_REMOVE` | empty | list: `dotted.path\|entry`, an entry the installer removes from that list in the user's settings, such as a command the kit no longer excludes from the sandbox |
| `INSTALL_CLAUDE_DIR` | empty | a directory whose `agents/*.md` and `skills/*/` are installed as they are, after the core's rendered ones. Two sources for one destination stop the install |
| `INSTALL_HOOKS` | empty | a hooks file of the kit's own, registered after the core's `hooks/kit-hooks.json` (below) |
| `INSTALL_CODEX_RULES` | `~/.codex/AGENTS.md` | the Codex rules file the installer writes its block into. Set it empty (`INSTALL_CODEX_RULES=`) to leave Codex alone |
| `CHECK_TOOLS` | `git required`, `jq required`, `claude required`, `bwrap required needed for Claude Code's sandbox (Linux only; skipped elsewhere)`, `gitleaks required secret scanning: agent-verify and the pre-commit hook`, `semgrep optional agent-verify's code scanner` | list the kit adds to: `<name> <required\|optional> [note]`, whitespace-separated. `kit-info tools` probes each by running it; a later item for a name replaces an earlier one |
| `ENABLE_FILES` | `@CORE@/templates/repo/AGENTS.md AGENTS.md`, `@CORE@/templates/repo/CLAUDE.md CLAUDE.md` | list the kit adds to: `<template> <destination>`, the destination relative to the repo (or workspace) root. A kit's item for the same destination replaces the core's |
| `ENABLE_EXCLUDES` | `.agent/`, `/.claude/worktrees/` | list the kit adds to: lines `kit-enable` adds to each repo's `info/exclude`, under a `# <KIT_NAME>` comment |

**The hooks file.** The installer registers the core's `hooks/kit-hooks.json`, then the kit's `INSTALL_HOOKS` file.
Both are schema 1: `{"schema": 1, "hooks": [{"id", "event", "matcher", "script", "timeout", "needs"}]}`. In the core's
file `script` is relative to the core; in the kit's it is relative to the kit directory (the one holding `kit/`), and
must name an executable file there. `matcher` and `timeout` may be null; a timeout is a positive whole number of
seconds. `needs` lists adapter keys that must be set, and an entry whose keys aren't is skipped and reported. The
events a hook may use are `PreToolUse`, `PostToolUse`, `Stop`, `SubagentStop`, `UserPromptSubmit`, `Notification`,
`SessionStart`, `SessionEnd` and `PreCompact`; `PermissionRequest` is refused. Another schema, a missing or
non-executable script, an unknown event or a bad timeout stops the install. Each entry becomes one group in
`~/.claude/settings.json`, with an absolute command path into `INSTALL_HOME`.

**Functions** (in `adapter.sh`, run with `ka_call` in a child bash; see below):

| function | |
|---|---|
| `kit_probe_tool <name>` | probes one `CHECK_TOOLS` tool: exit 0 means it works; exit 1 means it doesn't, and the one line printed says why; exit 3 means it isn't the kit's tool, so the core probes it |
| `kit_install_tool <name>` | installs one tool for `kit-info tools --install`: exit 0 installed, 1 failed; exit 3 means it isn't the kit's tool, so the core's installer (if it has one) runs |
| `kit_project_name` | prints the project's name, which `kit-enable` puts for `__PROJECT__` in its templates. Undefined: the root directory's name |

`kit-info tools` asks the kit's function first for each tool, and uses the core's own probe, installer or hint only when
the function isn't defined or exits 3. For a missing tool's fix line it asks `kit_tool_hint <tool>` (listed under
adapter.sh below), the same lookup `agent-verify` uses.

---
