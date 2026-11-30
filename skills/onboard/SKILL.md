---
name: {{SKILL_ONBOARD}}
description: Onboard a repo (single app or monorepo) to the kit after it is enabled. Read it like a new engineer, write {{PROJECT_NOTES_FILE}} and REVIEW.md, make the fast checks pass with tests provably running, choose the e2e framework, audit existing code, and list outward-facing commands.
---
# /{{SKILL_ONBOARD}}

Run once per repo, on a clean base branch, after the repo is enabled ({{ENABLE_HINT}}). You're onboarding agents the
way you'd onboard a new engineer. Nothing here deploys, pushes or touches a hosted database. Every command you give
the user is a copy-ready step in CORE-RULES.md's step format.

## 0. Where am I
`{{VERIFY_CMD}} paths`: packages and how they depend on each other, package manager, Python projects, deploy config
files found, tools.
{{?TOOLS_CHECK_CMD}}A tool shown broken or missing: give the user the fix line from `{{TOOLS_CHECK_CMD}}` as a step, and carry on with what works.
{{!TOOLS_CHECK_CMD}}A tool shown broken or missing: give the user its install command as a step, and carry on with what works.
{{?ONBOARD_STEPS_FILE}}This kit adds steps: read `{{ONBOARD_STEPS_FILE}}` now and follow each where it says.

## 1. Read
README, existing AGENTS.md / CLAUDE.md / REVIEW.md and rules files, every package's manifest (scripts, dependencies),
type-checker and test configs, framework config, the data layer (schema, migrations, seeds), auth setup, CI
workflows, deploy config, the committed env example files, recent history (`git log --oneline -30`).
Never open real `.env` files.

## 2. Write {{PROJECT_NOTES_FILE}} (project facts only, under ~150 lines)
Fill the {{PROJECT_NOTES_FILE}} the kit created when the repo was enabled (or merge into the existing file):
- what the app is, who uses it, the main user journeys (e.g. student vs admin)
- layout: each app/package, what it owns, the dependency direction, where shared types/API contracts live
- stack and conventions: how a new page/route/table/component is added; testing approach (unit,
  property-based for invariants, e2e for journeys)
- data: local database setup, migrations, seed data; which hosted databases exist (names only) and that agents
  never touch them
- deploy: where each app deploys and how (names only); whether agents may make preview deploys
  (default: no)
- "never" rules and known traps
{{?NOTES_IN_AGENTS}}Make CLAUDE.md contain `@AGENTS.md` (keep any extra Claude-specific notes below it).
Project-specific rules that apply only to some files go in the repo's rules files.

## 3. Write REVIEW.md
Keep the generic priorities from the template and add project-specific ones at the top (e.g. "a
student must never see another student's data", "grades are only written by admins").

## 4. Make the fast checks true
`{{VERIFY_CMD}} {{VERIFY_FAST_MODE}} --all` must pass and every package with code must show test results:
- Packages flagged "has no unit tests", and code the checks don't cover (`paths` lists it as not checked): tell the
  user; don't invent tests or project files during onboarding.
- If test output isn't recognized, set `TEST_EVIDENCE_REGEX` in `{{ENABLE_MARKER}}`.
- Base branch not found (`paths` warns): set `BASE_BRANCH`, or commits aren't seen as changes.
- Tests or builds that read `.env` fail inside the sandbox, which hides real `.env` files: set `ENV_FALLBACK_FROM`
  to the committed env example files. Don't ask for `.env` access.
- Steps run with `CI=true`, as in a CI service. If a build fails only because of that and the repo's CI works
  around it, report it as a real gap; don't copy the workaround.
- A sandboxed command's `localhost` is its own: e2e and contract scripts must start the servers they
  call within the same command, not rely on a dev stack started elsewhere.
- A stack with no typecheck or lint step: propose one, show the diff, and the user decides.
Then `{{VERIFY_CMD}} {{VERIFY_FULL_MODE}} --all` should pass. If a framework is chosen below: `{{VERIFY_CMD}} e2e`.

## 5. Choose the e2e framework
Run `kit-info slots`. For each required slot that's unfilled, file a brief, as below for e2e.
The repo's e2e slot decides which framework runs e2e. What `kit-info slots e2e` prints at run time wins over the kit's
default, which is only a hint for a repo that hasn't chosen.
{{?E2E_FRAMEWORK}}This kit's default e2e framework is {{E2E_FRAMEWORK}}. It fills the slot only for a repo that hasn't chosen one.
Run `kit-info slots suggest e2e`: it looks at the repo and names the framework it fits.
- If the repo's own config already filled or declined the slot, keep it: say what `kit-info slots e2e` prints and
  file nothing.
- Write `E2E_FRAMEWORK=<name>` into `{{ENABLE_MARKER}}` only when the kit's default fills the slot and the suggestion
  agrees with it. Then run `kit-info slots e2e` again and say what it prints.
- Otherwise (the slot is unfilled and there is no default, or the suggestion differs, or the repo has no e2e at all) run `kit-info slots brief e2e`,
  write what it prints to a file, and file it: `kit-status decision add repo --file <brief> --by {{SKILL_ONBOARD}}`.
  Don't choose for the user.

## 6. Audit existing code
`{{VERIFY_CMD}} audit`. Show the user the audit report (redacted). Real secrets or committed
`.env` files go first in your report. Vendored or generated code goes in `VENDORED_PATHS`. Don't fix
existing code now. After the user has seen it: `{{VERIFY_CMD}} audit --accept`.

## 7. Outward-facing commands
The kit already blocks production deploys, publishing, production migrations, hosted databases and
`.env` reads. Look for anything project-specific that acts on shared or production systems: seed or
cleanup scripts for hosted databases, scripts that send email/SMS/push to real users, payment or webhook
replays, admin scripts. Add an execution-anchored regex for each to `{{DENY_COMMANDS_FILE}}` (the file
shows the pattern), and list them under "Never" in {{PROJECT_NOTES_FILE}}. If the user wants agents to make preview
deploys, the user adds the exact allowed command to `{{ALLOW_COMMANDS_FILE}}` themselves, given as a step.

## 8. Risk paths and config
Defaults already cover migrations, auth, access rules, API routes, env/config, CI and deploy config.
Add project-specific risky paths to `RISK_PATHS` (EREs, optionally `label=ERE`) in `{{ENABLE_MARKER}}`,
e.g. `grading=^apps/admin/src/grading/`, billing, permission tables. Set `BASE_BRANCH` if it isn't detected.

Secret files with other names (`keys.env`, `prod.env`, `secrets.json`) are blocked in shell commands and
commits, but the sandbox only hides the standard `.env` names. List each one for the user as a step, so the user can
add `Read(<path>)` to the deny rules in Claude Code's settings (which also apply to the sandbox).

## 9. Report
What you wrote, the fast and full results over everything, packages without tests, the audit summary (anything
that looks like a real secret first), deny-list entries added, risk paths added, open questions, and
the exact files staged for the user to review and commit. Don't commit; the user reviews what is staged.
Open questions are decision briefs (CORE-RULES.md) in the repo-level log: `kit-status decision add repo
--file <brief> --by {{SKILL_ONBOARD}}`, and point the user to `/decide repo`. Existing specs with no status file show up
in `kit-status`; list them for the user rather than inventing their status.

End with the steps, in that order, for example:

---

**Step 1 — Review the staged files**
```bash
git diff --cached
```

---

**Step 2 — Add the secret-file deny rules** (optional: when step 8 found any)
Add `Read(<path>)` for each secret file to the deny rules in Claude Code's settings.

---

**Step 3 — Answer the open decisions**
```text
/decide repo
```

---
