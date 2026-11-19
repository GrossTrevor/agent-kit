# agent-kit-core

The generic part of a personal agent kit for Claude Code and Codex. Kits vendor a pinned, checksummed release of it
and describe themselves through an adapter ([ADAPTER.md](ADAPTER.md)); the core never names a kit, a company or a host.

What it holds:

- **Hawthorne** (`bin/hawthorne`, `skills/hawthorne/`): the unattended overnight run. `/hawthorne prep` clears every
  question and permission prompt while the user is at the keyboard; the run never asks, decides only inside the
  delegation rules, parks the rest, commits locally only, and writes a morning report.
- **Moab** (`bin/moab`, `skills/moab/`, experimental): a campaign over several nights, one Hawthorne stage a night,
  with a ten-minute check-in each morning. `/moab plan` writes `campaign.md` with the user (goal, done, budget,
  one-night stages with exit criteria, risks, rollback, delegation); `/moab checkin` clears last night and prepares
  tonight. Preflight before every stage pulls the base and checks the budget, the Claude login and the kit's
  credentials, and a FAIL means the stage doesn't start. The `moab` launcher only wraps `hawthorne start`.
- **kit-status** (`bin/kit-status`, `skills/status/`): where each spec stands, computed from files and git, with a
  forecast labelled as an estimate; and the decision log, `decisions.md`, that `/decide` (`skills/decide/`) walks.
- **The pipeline** (`agents/`, `skills/{spec,ship,verify,onboard,formal-model}/`, `rules/WORKFLOW-RULES.md`): the five
  agents, the five skills and the workflow rules, as templates a kit renders with its adapter.
- **kit-info** (`bin/kit-info`): the adapter's keys, health checks and credential checks.
- **Core rules** (`rules/CORE-RULES.md`): truthfulness, decision briefs, unattended runs and status, for every kit.

## Layout

```
VERSION  ADAPTER.md  CHANGELOG.md  AGENTS.md (for agents changing the core)
bin/        kit-info  hawthorne  kit-status  moab  agent-verify
hooks/      the run's two hooks: the gate (PermissionRequest) and the guard (PreToolUse)
            kit-*.sh  the kit's four hooks (Bash guard, test guard, verify-stamp Stop gate, format-and-lint)
            kit-format-and-lint.sh  formats and lints a file after an edit
            kit-hooks.json  their registry
lib/        adapter.sh  common.sh  steps.sh  kit-common.sh  kit-rules.sh  slots.sh  slots/  hawthorne/  status/  moab/
            verify/  the agent-verify modes   stacks/  one module per language stack
agents/     planner.md  test-writer.md  implementer.md  reviewer.md  verifier.md  (templates)
skills/     hawthorne/  moab/  decide/  status/  spec/  ship/  verify/  onboard/  formal-model/
            (templates, rendered by the kit's installer)
rules/      CORE-RULES.md  WORKFLOW-RULES.md      (templates)
templates/  morning-actions.txt (the default)  campaign.md (what /moab plan starts from)
tests/      run.sh, the contract tests, two mock kits (mocks/web, mocks/workspace) and a stub lead
tools/      make-release.sh  sync-core.sh  core-check.sh
```

## Working on it

`tests/run.sh` runs everything: the contract tests against both mock adapters, and shellcheck when it's on PATH
(`UV_TOOL_DIR=$TMPDIR/uv-tools uvx --from shellcheck-py shellcheck -x -S style <files>` works without installing it).
Scripts are Bash with `set -uo pipefail`, and shellcheck-clean.

A release: bump `VERSION`, add a `CHANGELOG.md` entry, commit, then `tools/make-release.sh`. It builds from the
committed tree only, reproducibly. Copy `dist/agent-kit-core-<ver>.tar.gz` and its `.sha256` to the kit, then:

```bash
core/tools/sync-core.sh agent-kit-core-<ver>.tar.gz --into <kit>/<dir>/core   # the first time, from an extracted copy
```

It checks the checksum and every file's, replaces `core/` wholesale and runs the core's tests there. In the kit's own
checks, `core/tools/core-check.sh` fails if anyone edited the vendored copy, and `core/tests/run.sh` reruns the
contract tests. A change to the core is made here and released, never in a kit.

## Writing an adapter

Start from `tests/mocks/web/kit/` (one repo) or `tests/mocks/workspace/kit/` (several repos under one directory),
put `kit/` next to `core/`, and read [ADAPTER.md](ADAPTER.md). Then, from a repo or workspace the kit is enabled in:
`kit-info` shows every key and where its value came from, `kit-info health` checks the setup, and
`kit-info forbidden` lists what a run may never do.
