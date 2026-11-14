# Brief for the six core-workflow specs

Six `/web-spec` sessions write these specs in parallel, in this repo, on main. Read this first, then the sources it
names. A seventh session reconciles them before anyone approves one (D-2: all six are approved before S1).

## Read first
- `docs/specs/core-workflow/campaign.md`: goal, definition of done, scope limits, stages and their exit criteria, and
  delegation. Your spec must make its stage's exit criteria checkable.
- `docs/specs/core-workflow/decisions.md`: D-1 (what a night may change under `tests/`) and D-2.
- `~/kits/web-agent-kit/docs/specs/decisions.md`: D-18 to D-22 are decided. D-18 is the generic names, D-19 says
  `agent-verify` keeps its name, D-20 is the unset e2e slot, D-21 is which layer holds each default, and D-22 is work-kit adoption.
- `~/kits/INBOX.md`: triage item 12 (what moves, the capability slots, the approach and risks). Also item 13 for
  `user-steps` and item 1 for `core-hooks`. Its file:line references are from 2026-11-13; re-check them.
- This repo's `AGENTS.md` (rules for changing the core) and `ADAPTER.md` (the adapter contract today).
- The web kit, read-only: `~/kits/web-agent-kit` (`lib/hooks/`, `lib/verify`, `lib/vlib/`, `lib/tools/`,
  `lib/semgrep/`, `claude/agents/`, `claude/skills/`, `lib/rules/`, `lib/templates/`, `lib/metrics`, `install.sh`,
  `enable-repo.sh`, `check-tools.sh`, `scripts/test-*.sh`). Never write there.

## Who owns what
Each spec owns its directory, `docs/specs/<slug>/`, and nothing else. It describes the core files it will create or
change. The layout below is the default; a spec that wants a different one says why in design.md.

| spec | stage | moves or builds | proposed core paths |
|---|---|---|---|
| user-steps | S1 | Item 13: the copy-ready step format in CORE-RULES; the core's own skills and `templates/morning-actions.txt` use it | `rules/CORE-RULES.md`, `skills/{hawthorne,moab,status,decide}/`, `templates/` |
| core-hooks | S1 | `require-verify.sh` (with item 1's fix as it is), `guard-tests.sh`, `guard-bash.sh` (the baseline production guards; kits add to them), `lib-common.sh`; ports `scripts/test-require-verify.sh` | `hooks/kit/`, `lib/kit-common.sh`, new `tests/test-*.sh` |
| core-verify | S2 | `lib/verify` and every mode, the step runner, the verify stamp, the scanners' engine, `format-and-lint.sh`; JS and Python as opt-in stack modules (with `ws-graph.mjs` as the JS module's graph) | `bin/agent-verify`, `lib/verify/`, `lib/verify/stacks/` |
| core-pipeline | S3 | The five agents and the spec, ship, verify, onboard (its generic half) and formal-model skills, as templates with D-18's names; WEB-RULES' generic sections become a core rules template | `agents/`, `skills/<name>/`, `rules/` |
| capability-slots | S3 | The slot mechanism (contract, default, required choice), the list of slots and which layer fills each (D-21), and the e2e slot (`E2E_FRAMEWORK`, D-20, the onboarding brief, the e2e wording the templates take) | `lib/slots.sh` or as designed; ADAPTER.md's slot section |
| core-install | S4 | The install mechanics (the settings merge with the hooks' registration, hash-skip, the CLAUDE.md/AGENTS.md block), `kit-metrics`, `MIGRATION.md`, `VERSION` 0.3.0 and its changelog entry | `lib/install/`, `tools/`, `MIGRATION.md` |

Ordering, written now and built in this order: capability-slots is designed now but built in S3, so S1's guard lists
and S2's stack modules and formatter follow its contract as plain adapter keys with defaults. S3 adds the generic
"unfilled slot" reporting. core-install registers the hooks that core-hooks defines, so core-hooks states each hook's
event and matcher as data.

## Every spec's design.md has these two sections
1. `## Adapter keys`: a table of every new key, with columns key | default | layer (core / web kit / work kit, per D-21) |
   read by | read by a hook? (then parse-once, no subshell). The reconcile session merges these tables into one contract.
2. `## Interfaces with the other core-workflow specs`: what this spec gives the others (keys, files, functions, the
   stamp format, template keys), and what it expects from them, naming the spec. Leave nothing implicit.

## Rules
- Nothing kit-specific or personal: no person's, employer's or internal tool's name, no host, no account id.
  `tests/test-clean.sh` checks tracked files, and these specs will be committed. Say "the web kit" and "the work kit".
- Write in the generic names (D-18): `/spec`, `/ship`, `/onboard`, `/verify`, `/status`, and the agents `planner`,
  `test-writer`, `implementer`, `reviewer`, `verifier`. `agent-verify` keeps its name (D-19).
- Size: your stage is one night of 6 hours. S1 and S3 each hold two specs, so those share the night. Keep tasks to about
  200 lines each, tests first. Tasks name their files and their verify command (`tests/run.sh`, or one test file).
- D-1: tests go in new `tests/test-*.sh` files; mock kits (`tests/mocks/*/kit/`) take additions only. Every guard
  gets a blocked and an allowed case against both mock kits.
- Milestones: none. The campaign's budget governs, so leave the table's rows empty and say so.
- Questions: check `kit-status decision list <slug>` and `kit-status decision list core-workflow` first. A question
  that touches another spec goes in the campaign log, `core-workflow`; one that touches only yours goes in your own.
- Don't run `moab`, `hawthorne`, `install.sh` or `sync-core.sh`. Don't edit campaign.md, ADAPTER.md or any code; only
  your spec directory. Work in the main checkout, not a worktree (kit-status won't write from one). Five other
  sessions share this checkout: don't commit, and run no git command that changes the tree or index (`add`, `stash`,
  `checkout`, `switch`, `reset`, `restore`, `clean`). Stop when the spec is ready for approval, and don't set it approved: that comes
  after the reconcile session.
