# agent-kit-core

The generic part of a personal agent kit for Claude Code and Codex. Kits vendor a pinned, checksummed release of it
and describe themselves through an adapter ([ADAPTER.md](ADAPTER.md)); the core never names a kit, a company or a host.

What it holds:

- **Hawthorne** (`bin/hawthorne`, `skills/hawthorne/`): the unattended overnight run. `/hawthorne prep` clears every
  question and permission prompt while the user is at the keyboard; the run never asks, decides only inside the
  delegation rules, parks the rest, commits locally only, and writes a morning report.
- **kit-status** (`bin/kit-status`, `skills/status/`): where each spec stands, computed from files and git, with a
  forecast labelled as an estimate; and the decision log, `decisions.md`, that `/decide` (`skills/decide/`) walks.
- **kit-info** (`bin/kit-info`): the adapter's keys, health checks and credential checks.
- **Core rules** (`rules/CORE-RULES.md`): decision briefs, unattended runs and status, for every kit.

## Layout

```
VERSION  ADAPTER.md  CHANGELOG.md
bin/        kit-info  hawthorne  kit-status
hooks/      the run's two hooks: the gate (PermissionRequest) and the guard (PreToolUse)
lib/        adapter.sh  common.sh  hawthorne/  status/
skills/     hawthorne/  decide/  status/        (templates, rendered by the kit's installer)
rules/      CORE-RULES.md                         (template)
templates/  morning-actions.txt                   (the default)
tests/      run.sh, the contract tests, and two mock adapters
tools/      make-release.sh  sync-core.sh  core-check.sh
```

## Working on it

`tests/run.sh` runs everything: the contract tests against both mock adapters, and shellcheck when it's on PATH
(`UV_TOOL_DIR=$TMPDIR/uv-tools uvx --from shellcheck-py shellcheck -x -S style <files>` works without installing it).
Scripts are Bash with `set -uo pipefail`, and shellcheck-clean.

A release: bump `VERSION`, add a `CHANGELOG.md` entry, commit, then `tools/make-release.sh`. Copy
`dist/agent-kit-core-<ver>.tar.gz` and its `.sha256` to the kit, and run the kit's `tools/sync-core.sh` on it.
