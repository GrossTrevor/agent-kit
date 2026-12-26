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
  forecast labelled as an estimate; `kit-status estimate <slug>`, which turns the repo's own history into time, cost and seven-day-limit ranges per run mode with a recommendation; the decision log, `decisions.md`, that `/decide` (`skills/decide/`) walks; and the backlog of work found but not done, `kit-status backlog`.
- **kit-metrics** (`bin/kit-metrics`, `lib/metrics/`): `log` and `show` keep one row per shipped spec; `report` reads run files,
  streams, that file and transcripts and prints runs, tasks by size, tokens by model, attended sessions and reviews as
  markdown or `--json`; `context` reads transcripts and prints start, peak and tool-result tokens (an estimate) of main
  sessions and each subagent type. `report` and `context` write nothing, and exit 3 when a source isn't recognised.
- **The pipeline** (`agents/`, `skills/{spec,ship,verify,onboard,formal-model}/`, `rules/WORKFLOW-RULES.md`): the five
  agents, the five skills (the pipeline skill is installed as `/overstreet`
  unless the kit's `SKILL_SHIP` says otherwise) and the workflow rules, as templates a kit renders with its adapter.
- **kit-info** (`bin/kit-info`): the adapter's keys, health checks and credential checks.
- **Core rules** (`rules/CORE-RULES.md`): truthfulness, decision briefs, unattended runs and status, for every kit.

## Layout

```
VERSION  ADAPTER.md  CHANGELOG.md  MIGRATION.md (moving a kit to this release)  AGENTS.md (for agents changing the core)
bin/        kit-info  hawthorne  kit-status  moab  agent-verify  kit-metrics
hooks/      the run's two hooks: the gate (PermissionRequest) and the guard (PreToolUse)
            kit-*.sh  the kit's hooks (Bash guard, test guard, Stop gate, pass recorder, format-and-lint, action-notify)
            kit-format-and-lint.sh  formats and lints a file after an edit
            kit-hooks.json  their registry
lib/        adapter.sh  common.sh  steps.sh  redact.sh  kit-common.sh  kit-rules.sh  slots.sh  plan-pins.sh  slots/  hawthorne/  status/  metrics/  moab/  result/
            verify/  the agent-verify modes   stacks/  one module per language stack
            install/  the installer's steps (place, hooks, settings, rules block, tools)
agents/     planner.md  test-writer.md  implementer.md  reviewer.md  verifier.md  (templates)
skills/     hawthorne/  moab/  decide/  status/  spec/  ship/  verify/  onboard/  formal-model/
            (templates, rendered by the kit's installer)
rules/      CORE-RULES.md  WORKFLOW-RULES.md      (templates)
templates/  morning-actions.txt (the default)  campaign.md (what /moab plan starts from)
            settings.json  the core's settings layer   repo/  what kit-enable writes (AGENTS.md, CLAUDE.md, pre-commit)
tests/      run.sh, the contract tests, two mock kits (mocks/web, mocks/workspace) and a stub lead
tools/      make-release.sh  release-check.sh  sync-core.sh  core-check.sh
            kit-install.sh  puts a kit on this machine   kit-enable.sh  turns it on in a repo or workspace
            agent-eval.sh  eval/  sizes the kit's text, and runs and compares agent eval sweeps on synthetic tasks
```

## Working on it

`tests/run.sh` runs everything: the contract tests against both mock adapters, and shellcheck when it's on PATH
(`UV_TOOL_DIR=$TMPDIR/uv-tools uvx --from shellcheck-py shellcheck -x -S style <files>` works without installing it).
Scripts are Bash with `set -uo pipefail`, and shellcheck-clean.

A release: bump `VERSION`, add a `CHANGELOG.md` entry, commit, then `tools/release-check.sh`. It builds the release
from a scratch clone, syncs it into a scratch copy of the web mock kit (running the release's own tests), installs it
under a scratch `HOME` and enables a scratch repo, and writes nothing else. Then `tools/make-release.sh`. It builds from
the committed tree only, reproducibly, and leaves `docs/specs/` out (`.gitattributes`). Copy `dist/agent-kit-core-<ver>.tar.gz` and its `.sha256` to the kit, then:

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
