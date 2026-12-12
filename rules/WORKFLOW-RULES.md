# Workflow rules for coding agents in a {{KIT_NAME}} repo

Applies to every coding agent in every repo; only the Definition of done below is limited to a repo with {{ENABLE_MARKER}}. Project facts live in the repo's AGENTS.md
(and any review notes and rule files it points to). When they conflict with this file, they win on facts and this
file wins on safety. Truthfulness, decision briefs, unattended runs and status are in CORE-RULES.md, installed next
to this file and loaded with it. Both apply; this file names the commands.

## Definition of done
In a repo with {{ENABLE_MARKER}}, `{{VERIFY_CMD}}` is the only definition of done:
- `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}`: the quick checks on the packages your change affects (changed packages AND everything that depends on them). Run it often.
- `{{VERIFY_CMD}} {{VERIFY_FULL_MODE}}`: the fast checks plus the slower ones, and the scanners on what your branch adds (static rules, secrets, committed env files).
{{?CLIENT_EXPOSED_PREFIXES}}  Under `{{VERIFY_CMD}} {{VERIFY_FULL_MODE}}`, a secret-looking name after a client-exposed prefix ({{CLIENT_EXPOSED_PREFIXES}}) is flagged.
{{?RISK_REPORT_CMD}}- `{{RISK_REPORT_CMD}}`: change report: affected packages, risk paths, dependency changes, deleted tests. Put its "Needs attention" items first in hand-offs, right after the opening status line.
{{!RISK_REPORT_CMD}}- This kit has no change report. Say what your change touches in the hand-off, and name any risky path (migrations, auth, API, config, CI, deploy).
- `{{VERIFY_CMD}} e2e`: dev services and end-to-end tests, for anything touching user journeys, API or DB. `kit-info slots e2e` says what the kit runs there.
- `{{VERIFY_CMD}} formal`: formal models, when the change touches a modelled area.
- `{{VERIFY_CMD}} paths`: run it first in a repo you don't know.
Paste the final summary line before claiming completion; a Stop hook enforces it. Output is one line per step; read the log path a failure prints instead of re-running.

## Production, data and secrets
- Never deploy, promote, publish or migrate production. Preview deploys only if the repo's AGENTS.md says so. A guard blocks the common commands; anything similar that isn't blocked is still off-limits.
- Databases: local or throwaway only. Never point a migration, reset or seed at a hosted database.
- Never read real `.env` files; use `.env.example` for variable names.
{{?CLIENT_EXPOSED_PREFIXES}}- Never put secrets in client-exposed variables ({{CLIENT_EXPOSED_PREFIXES}}).
- Synthetic data only in tests and seeds. No real user data, ever.
- Never push, merge or open a {{REVIEW_UNIT}} yourself; the user does.

## Monorepos
- Changes to a shared package affect every app that depends on it; {{VERIFY_CMD}} checks them all.
- Shared types, schemas, API contracts and migrations change first, in their own task.
- A change that spans apps lands as one branch, with the shared change and every consumer updated together.

## How work flows
spec (`{{SPECS_DIR}}/<slug>`, /{{SKILL_SPEC}}) → plan ({{AGENT_PLANNER}}) → tests first ({{AGENT_TEST_WRITER}}) → implement in worktrees ({{AGENT_IMPLEMENTER}}) → review with a Codex second opinion ({{AGENT_REVIEWER}}) → verify and evidence bundle ({{AGENT_VERIFIER}}) → the user opens the {{REVIEW_UNIT}}. Small tasks ({{TASK_SIZE_NOTE}}), each linked to its spec. The user answers open decisions with /decide and asks where things stand with /{{SKILL_STATUS}}.
