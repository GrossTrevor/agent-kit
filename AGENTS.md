# AGENTS.md — agent-kit-core

Read by Claude Code (via CLAUDE.md), Codex and other agents working on the core itself. What the core is, its layout
and how to release it are in README.md; the adapter contract is ADAPTER.md.

## Where you are

- **In this repo** (the source): change things here, add tests, release with `tools/make-release.sh`. Never push, tag
  or publish; the user does.
- **In a kit's `core/` directory** (a vendored release): never edit it. `core-check.sh` fails the kit's checks if you do,
  and the next sync throws the edit away. Make the change in this repo, release it, and sync the release into the kit.
  A fix the kit needs today goes in the kit's adapter if the contract allows it; otherwise say so and stop.

## Rules for changes

- **Nothing kit-specific.** The core never names a kit, a person, an employer, an internal tool, a host or an account id.
  Everything a kit differs on is an adapter key (ADAPTER.md lists them all) or an adapter function. `tests/test-clean.sh`
  checks the words it knows; it can't know them all, so read what you write.
- **The adapter is parsed, never sourced.** `lib/adapter.sh` reads `kit/adapter.conf` once when it's sourced, caches
  every key, and `ka_val` reads a value without a subshell. Hooks run on every tool call, so keep them free of
  subshells per key. A kit's functions (`adapter.sh`) only ever run in a child bash, through `ka_call`.
- **A kit can only add to what a run may never do.** The core's forbidden list comes first, then `OVERLAY_FORBIDDEN`.
  `PROTECTED_PATHS` joins the run's own controls. A broken pattern, or a guard hook that can't run, refuses
  everything and makes `kit-info health` FAIL. Keep both of those fail-closed.
- **A forbidden-command change needs a case on both sides** in `tests/test-contract.sh`, like any guard. Commit
  messages that merely mention a command must keep passing; the command-position part of `HW_C`
  (`lib/hawthorne/policy.sh`) is there for that.
- **New adapter keys** get a default, a row in ADAPTER.md, a case in `tests/test-kit-info.sh`, and a value in at least
  one mock kit. An unknown `{{KEY}}` in a template is an error, so a renamed key can't ship silently.
- Each `bin/` script's header comment doubles as its `--help` (`sed -n`: `hawthorne` `2,28`, `kit-status` `2,32`,
  `kit-info` `3,18`). Adjust the range when the header changes length.

## kit-status (`bin/kit-status` → `lib/status/`)

`kit-status` dispatches; `store.sh` holds paths, the lock, and safe reads and writes; `write.sh` has `init`/`sync`/`set`/`mark`;
`decisions.sh` the log; `render.sh`, `check.sh` and `report.sh` the outputs. The arithmetic is jq (`view.jq`: DAG,
critical path, forecast, next action; `render.jq`; `report.jq`), because it's date maths and graph walking. Every output
starts from `view_json`, so screens, checks and reports can't disagree.
- **State is `.agent/status/<slug>.json` in the main checkout, not next to the spec.** If it were tracked, it would dirty
  the tree the ship skill needs clean and differ by branch. `decisions.md` is tracked and can sit on a ship branch, so
  `spec_cat` reads the live copy and `dec_write_guard` refuses a write that would fork it.
- **Linked worktrees read but never write** (`require_writable`): the lead records what agents report.
- **`--check` relies on subjects** (`feat(<task-id>)`, `test(<task-id>)`), because worktree branches get deleted after
  merging. Kits' agents must keep those subjects.
- **Passing text:** kits' guards scan command lines, so briefs and reasons that name a deploy command or env file go
  through `--file`, `--answer-file` and `--reason-file`. Test fixtures hit this too; edit them with the file tools.

## Hawthorne (`bin/hawthorne` → `lib/hawthorne/`, `hooks/`)

`run.sh` owns the state in `.agent/hawthorne/run-<ts>.json` (rendered to `.md` after every change) and what the lead
asks and tells it. `overlay.sh` handles the dry run, overlay and approval, `session.sh` the launcher and supervisor,
and `report.sh` the morning report. `policy.sh` says what a run may never do, and the two hooks share it.
- **The script owns anything that must hold when the model doesn't:** retry counts, stop conditions, the reversibility
  floor on decisions, the report. Keep it that way. A new rule goes in the script or a hook, and the skill only says
  how to use it.
- **`hawthorne-gate.sh` and `hawthorne-guard.sh` exist only in a run's overlay,** never in a kit's settings. Allow rules
  can't beat `ask` rules, so the gate (`PermissionRequest`) is what answers prompts. It doesn't fire for background
  subagents (their calls are denied), so only one foreground task runs at a time. `dontAsk` denies before the hook
  runs, so the run uses `--permission-mode auto`. Don't "fix" either without re-probing Claude Code.
- **Nothing in the core can turn a run's sandbox off.**
- In a multi-repo workspace, every git step (tree, base, refs, task branches, cleanup, morning actions) is per repo.
  Test both shapes: `tests/mocks/web` and `tests/mocks/workspace`.

## Traps

- Under `pipefail`, `cmd | grep -q` fails when grep exits early (SIGPIPE). Capture first, then grep. And
  `x=$(fn_that_dies)` doesn't stop the script: write `|| exit 2`.
- `tests/run.sh` also runs inside a kit, on the vendored copy, where the core is a plain directory in someone else's
  repo. Tests must not need this repo's git history.
