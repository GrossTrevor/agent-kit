---
name: {{SKILL_VERIFY}}
description: How to prove work is done in a kit-enabled repo with {{VERIFY_CMD}} (modes, how to read its output, and what never to do when a check fails).
---
# Verifying work

`{{VERIFY_CMD}}` is the only definition of done. "The code looks right" is not.

| Mode | When | What it runs |
|---|---|---|
| `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}` | after each meaningful change; before stopping | typecheck, lint, unit tests in affected packages (changed + their dependents) and Python projects; checks tests really ran |
| `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}} --all` | after config changes; onboarding | the same in every package |
| `{{VERIFY_CMD}} {{VERIFY_FULL_MODE}}` | before review | fast + build + property/mutation tests (where defined) + scanners on what your branch adds (static rules, secrets, risky values in added lines) |
| `{{VERIFY_CMD}} e2e [filter]` | user journeys, API, DB | the repo's dev services, then its e2e slot's command (`paths` names it); an unchosen framework is reported, never skipped silently |
| `{{VERIFY_CMD}} formal [model]` | modelled areas | TLC; the real config must pass and the mutant must FAIL |
{{?RISK_REPORT_CMD}}| `{{RISK_REPORT_CMD}}` | before review | change report → `{{RISK_REPORT_FILE}}` |
| `{{VERIFY_CMD}} audit [--accept]` | onboarding | whole-repo scan of existing code (redacted) |
| `{{VERIFY_CMD}} paths` | first, in any new repo | packages, dependency graph, tools, config |

## The e2e slot
Ask the repo which e2e framework it chose: `kit-info slots e2e` prints its state and command. What it says at
run time wins over the kit's default, which is only a hint for a repo that hasn't chosen.

## Reading output
One line per step; full output in `.agent/logs/<mode>-NN-<step>.log`. A failure prints the last 40
lines and the log path — read the log rather than re-running with `-v`. Warnings are repeated in
the summary:
- `<pkg> has no unit tests` → that package's changes are untested; say so.
- A scanner that isn't working, or ran only a fallback → the rules it skipped didn't run; say so.
- "Test commands ran but printed no test results" fails by default (`REQUIRE_TESTS=1`): the runner
  found no tests or its output isn't recognized (set `TEST_EVIDENCE_REGEX` if it's the latter).

{{?RISK_REPORT_CMD}}## Change report
{{?RISK_REPORT_CMD}}Level NONE / LOW / RISK. "Needs attention" lists migrations, auth/permissions, access rules, API
{{?RISK_REPORT_CMD}}routes, env/config, CI, deploy config, dependency changes and deleted tests. Each needs a reason from
{{?RISK_REPORT_CMD}}the spec, and goes first in the hand-off.
{{!RISK_REPORT_CMD}}This kit has no change report. Say what changed, and why, in the hand-off, and name anything that touches
{{!RISK_REPORT_CMD}}migrations, auth, API, config, CI, deploy or dependencies.

## When a check fails
- Fix the first failure, rerun. Don't batch-guess.
- Never skip, delete or loosen a test, snapshot, assertion or rule to get green. CORE-RULES.md's Truthfulness
  list names what that covers. Existing tests and snapshots are locked by a hook; if one is wrong, stop and
  explain why.
- An install failure after adding a dependency usually means the lockfile wasn't updated.
- A blocked command (deploy, publish, hosted database, env file) is a stop sign: ask the user.
- If verify itself is broken, say so plainly.

## Status
A passing run isn't a phase change by itself. `{{AGENT_VERIFIER}}` records the phase with
`kit-status set <slug> phase verified` on `READY…`; agents in worktrees leave status to the lead.
`kit-status --check` shows how stale the last passing run is, and flags source that changed since.
