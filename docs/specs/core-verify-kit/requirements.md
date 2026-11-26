# core-verify-kit: kit verify modes, a workspace-root plan, and evidence a kit can widen

Piece c of campaign core-0-4-0 (stage S3), shipping in 0.4.0. Plan items C-2, C-3, C-4, C-5 and C-18 of
`~/kits/core-0.4.0-plan.md`, with the reshaping in its Flags (F-3, F-4, F-8, F-14). Neither file ships; this spec
carries what the work needs. It builds on core-config-trust (S1) and core-stamp-trust (S2), which are merged first.

**Approved** by the user on 2026-11-26, as written, with its assumptions (`AUDIT_VALUES` among them) and no dates.

**Open decisions:** none. The assumptions a reviewer should check are listed under "Assumptions" at the end.

**Already decided:** campaign D-1 (A): these five are piece c of 0.4.0. The plan's campaign note: if the planner puts
this over one night, the check-in moves C-18 out first.

## Context

**The problem.** With C-1 and C-15 in place, five gaps still keep a kit on its own agent-verify:
- **C-2.** The modes are fixed (`bin/agent-verify:36`). A kit's daily commands (a baseline, an integration run, the
  user's approval of config) need a second command name. An agent running the approval would defeat it.
- **C-3.** A build that covers every repo of a workspace can only be planned inside one repo, with a `dir` that
  escapes it. On a clean workspace it doesn't run at all.
- **C-4.** A lint step whose tool isn't installed fails `fast` in every package that has it.
- **C-5.** The test-evidence pattern (`lib/verify/evidence.sh:17`) doesn't know some runners' summary lines. With
  `REQUIRE_TESTS=1`, the default, those packages fail `fast`. Colour codes can also hide a summary.
- **C-18.** A generated file that holds identifiers by design fails `full` on every change. `audit` has no pass for a
  kit's `VALUE_RULES` or a repo's `IDENTIFIER_PATTERNS` over the whole tree.

**Who uses it:** kit authors (adapter keys, module verbs), the user (kit modes marked as theirs), and agents running
`fast` and `full`.

**Why now:** the work kit's agent-verify switch (its D-6 and D-7) waits on these, and this is the last piece of 0.4.0.

## Requirements

### Kit verify modes (C-2)
- R1. THE core SHALL have an adapter key `VERIFY_KIT_MODES`, a list. Each item is `<mode>|<path>[|<flags>]`: a mode
  name (`^[a-z][a-z0-9-]*$`), an executable path (`@KIT@` expands), and comma-separated flags from `user` and
  `before-config`. The default is empty, and then only the core's modes exist.
- R2. WHEN `agent-verify`'s first argument is a kit mode THE driver SHALL run the kit's script with every later
  argument unchanged. The environment SHALL hold `ROOT`, `LOGDIR`, `CORE_HOME`, `KIT_DIR` and `AV_MODE`, with the cwd
  at the root, and the script may source `$CORE_HOME/lib/verify/run.sh` for `step`, `note`, `warn` and `finish`.
  agent-verify SHALL exit with the script's status.
- R3. IF a kit mode has the `user` flag AND (`CLAUDECODE` is set OR stdin or stdout isn't a terminal) THEN the driver
  SHALL refuse with exit 2 before running anything, saying the user runs it from their own shell.
- R4. A mode without `before-config` SHALL run after the repo config has been resolved (core-config-trust) and loaded,
  so an unapproved config refuses it as it refuses `fast`. A mode with `before-config` SHALL run before both. IF
  `before-config` appears without `user` THEN the driver SHALL refuse that mode (exit 2), and `kit-info health` SHALL
  FAIL.
- R5. [PROPERTY] A kit mode SHALL never write `VERIFY_STAMP` or the trusted stamp. A name equal to a core mode (`fast`,
  `full`, `e2e`, `formal`, `diff`, `audit`, `paths`) SHALL never run the kit's script, and SHALL be a `kit-info health`
  FAIL.
- R6. `kit-info health` SHALL FAIL for an item that isn't `<mode>|<path>[|<flags>]`, a path that isn't executable, or
  an unknown flag. `agent-verify --help` SHALL list the kit's modes after the core's text, each with its flags.
- R7. An unknown mode SHALL still exit 2, as in 0.3.2.

### Workspace-root plan (C-3)
- R8. WHEN `agent-verify fast` or `full` runs at a workspace root THE driver SHALL first ask each `VERIFY_STACKS`
  module `plan-root <fast|full>` with the workspace root as cwd, and run the plan lines it prints, with `dir` relative
  to the workspace root, before any per-repo step. It does this once a run, and only when some repo has changed
  source or `--all` was given.
- R9. Exit 3 from `plan-root` SHALL mean the module doesn't provide it, and an exit other than 0 or 3 SHALL fail the
  run at a step naming the module and verb. A failing root step SHALL stop the run before the per-repo steps.
- R10. Logs of `test` and `suite` steps from `plan-root` SHALL count as test evidence, as per-repo ones do.
- R11. [PROPERTY] With no module providing `plan-root`, a workspace run SHALL be as 0.3.2's, including "nothing to
  check" on a clean workspace. In repo mode, `plan-root` SHALL never be called.

### Lint steps that may be missing (C-4)
- R12. A plan line of kind `lint` MAY end with one more tab-separated field, exactly `may-be-missing`. The plan check
  SHALL reject that field on any other kind.
- R13. WHEN a `may-be-missing` lint step exits 127 THE driver SHALL print `SKIPPED: not installed (<label>)` for that
  step and add a summary warning, and the PASS line SHALL add `<n> step(s) skipped: not installed`.
- R14. [PROPERTY] Any exit other than 0 and 127 from a `may-be-missing` step, and 127 from any step without the field,
  SHALL fail as in 0.3.2. The field can come only from a module's plan, never from repo config.

### Evidence a kit can widen (C-5)
- R15. THE core SHALL have an adapter key `TEST_EVIDENCE_EXTRA`, a list of EREs, default empty. Each is OR-ed onto
  `TEST_EVIDENCE_DEFAULT`. A repo's `TEST_EVIDENCE_REGEX` still replaces the whole pattern, defaults and extras.
- R16. THE evidence check SHALL strip ANSI escape sequences from a log before matching it.
- R17. IF a `TEST_EVIDENCE_EXTRA` entry isn't a valid ERE THEN `kit-info health` SHALL FAIL naming it, and the run
  SHALL warn and leave that entry out. A bad entry never makes evidence easier to find.
- R18. ADAPTER.md's example entries SHALL require a count of at least one where the format has one (plan F-4), for
  example `Tests run: [1-9]`.

### Value excludes and the audit value pass (C-18)
- R19. THE core SHALL have an adapter key `VALUE_EXCLUDE`, a list of path globs relative to the repo root, default
  empty. A path it matches is exempt from the kit's `VALUE_RULES` and the repo's `IDENTIFIER_PATTERNS` in `full`'s
  value scan, and from nothing else.
- R20. [PROPERTY] `VALUE_EXCLUDE` SHALL never exempt a path from the tracked or added `.env` checks or the
  client-exposed name check (`CLIENT_EXPOSED_PREFIXES`). No repo config key exempts anything (plan F-8).
- R21. THE core SHALL have an adapter key `AUDIT_VALUES`, `off` or `on`, default `off`. With `on`, `audit` SHALL check
  every tracked file against `VALUE_RULES` (after `VALUE_ALLOW` and `FAKE_IDS`, as `full` does) and
  `IDENTIFIER_PATTERNS`, honouring `VALUE_EXCLUDE` and `VENDORED_PATHS` as `full` does. It SHALL write one row per hit,
  `values\t<label>\t<file>\t<line>`, never the value, and the rows go through `--accept` like every other row.
- R22. With `AUDIT_VALUES=off`, `audit`'s output and files SHALL be byte-identical to 0.3.2's.

### Interface and documentation
- R23. `lib/adapter.sh` SHALL have the four keys in `KA_KEYS`. ADAPTER.md SHALL document them (Verification, and the
  scanner keys), the `plan-root` verb in the verb table, and the sixth plan-line field in the plan-line table.
- R24. MIGRATION.md SHALL have a `## New adapter keys` row for each, marked `(0.4.0)`. The kit-info fixtures SHALL
  carry them, a mock SHALL set each, and the workspace mock's `stack-demo.sh` SHALL provide `plan-root`. A mock value
  that would change a locked test's result goes in a scratch copy instead (as core-stamp-trust R25).
- R25. `bin/agent-verify`'s `--help` range SHALL stay `3,20` (AGENTS.md), or the range and AGENTS.md change together.
- R26. The spec's CHANGELOG lines SHALL be in `docs/specs/core-verify-kit/release-notes.md`.

### Every task
- R27. As core-config-trust R27 to R29.

## What changes, and what must not

Changes: `bin/agent-verify`, `lib/verify/run.sh`, `lib/verify/stacks.sh`, `lib/verify/workspace.sh`,
`lib/verify/evidence.sh`, `lib/verify/scan.sh`, `lib/verify/audit.sh`, `lib/verify/modes.sh` (only if the kit-mode
dispatch needs a hook point there), `lib/adapter.sh`, `bin/kit-info`, ADAPTER.md, MIGRATION.md, the kit-info
fixtures, the mocks (additions only), and new test files.

Must not change: any 0.3.2 behaviour with the four keys at their defaults and no module providing `plan-root`; the
core modes' names and output; the stamps' writers; any existing test file.

## Out of scope
- The change report's `attention` verb (C-21), scanner excludes (C-23) and `full` running every scanner (C-24):
  tier 2, later.
- A repo config key for value excludes (plan F-8).
- What a kit's own modes do. The core only dispatches them.

## Milestones

| id | milestone | target |
|---|---|---|

No dates: the campaign's budget is the only deadline, and its stage S3 is this spec.

## Assumptions
These are the spec's own choices, not the plan's. Say if one is wrong before approving.
- **`AUDIT_VALUES` is a new opt-in key (R21, R22).** The plan has the audit value pass on whenever `VALUE_RULES` is set,
  and says no kit's output changes. But the web mock sets `VALUE_RULES`, and the locked `tests/test-verify-audit.sh`
  pins audit's exact rows (its R33 case) on a repo with a tracked line that matches it. So an always-on pass would fail
  that test. The alternative is your edit to that locked test.
- A kit mode gets every argument after its name unchanged (R2), so `approve-config --yes` reaches the kit's script.
  Core modes keep their own parsing.
- A repo's `TEST_EVIDENCE_REGEX` replaces the extras too (R15), so it stays the whole pattern, as today.
- A `may-be-missing` skip prints `SKIPPED: not installed`, not `SKIPPED BY`, so it doesn't stop core-stamp-trust's
  record (its R4). The step is reported as not run, loudly, which is what plan F-3 asks.
