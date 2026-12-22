---
name: {{SKILL_SPEC}}
description: Start any new feature or bug fix in a kit-enabled repo by writing a three-file spec (EARS requirements, design, tasks) under {{SPECS_DIR}}/<slug>/ and getting the user's approval before planning.
---
# /{{SKILL_SPEC}} <feature or bug>

Produce `{{SPECS_DIR}}/<slug>/` (the repo's own `SPECS_DIR` setting wins, if it has one). If it already exists, continue it. Ask
the user clarifying questions FIRST when intent, scope, users or acceptance criteria are unclear, as
decision briefs (CORE-RULES.md), after checking `kit-status decision list <slug>` and `decision list repo`
for what's already decided.

Start tracking it: `kit-status init <slug> --title "<feature>"` (safe to re-run).

## Dates
Ask the user for target dates, or none, while writing the spec. Propose milestones that fit this work, such
as "design approved", "skeleton deployed to dev" or "feature X in beta". Say what each one means, and offer
"no dates" as an option. Don't invent a date the user didn't give.

## requirements.md
- Context: the user problem, which users (e.g. students vs admins), and why now.
- Numbered EARS requirements: `R1. WHEN <trigger> THE <system> SHALL <response>.` Also `WHILE`,
  `IF … THEN`. Mark invariants `[PROPERTY]` — each becomes a property-based test (e.g. "[PROPERTY] R4.
  A student SHALL never be able to read another student's submissions.").
- Which apps/packages change and which must not.
- Out of scope.
- For bugs, `bugfix.md`: current behavior, expected behavior, repro, the violated requirement.
- `## Milestones`, a table `kit-status` reads. Target is `YYYY-MM-DD` or `none`; with no milestones, leave
  the table's rows empty and say so.
  ```
  | id | milestone | target |
  |---|---|---|
  | M1 | Skeleton deployed to dev | 2026-12-01 |
  ```

## design.md
- Components touched per app/package; data model and migration changes; API contracts (request and
  response types); shared-package changes and every consumer they affect.
- Authorization: who may do what, enforced where (server, not just UI).
- A `## State machine` section for anything with states (workflows, submissions, jobs).
- Failure modes; security and privacy notes; anything that needs a production action the user must take
  (hosted DB migration, env var, deploy setting), written as copy-ready steps in CORE-RULES.md's step format.
- Which parts deserve a formal model (/formal-model) and why.

## tasks.md
Ordered checklist: shared/interface changes first, tests before implementation for each component,
each task naming the files it owns and its verify command. Start each line with its task id, as
`- [ ] T1: …`, so a box ticked outside the pipeline, as some editors do, counts for that task.

## Finish
Self-critique: contradictions, requirements without a check, missing error and permission cases,
conflicts with {{PROJECT_NOTES_FILE}}. Each open question becomes a D-entry in `decisions.md` (CORE-RULES.md) and is
also listed by D-id at the top of requirements.md. Run `kit-status sync <slug>`. Then stop and ask the user to
approve, opening with `kit-status <slug> --line` and pointing the user to `/decide <slug>` if any are open.
Don't plan or code until the user approves. Approval is the user's: give them `kit-status mark <slug> approved` as a
step, to run in their own terminal or here after `! `. Never approve for them: `kit-status set <slug> phase approved`
refuses inside Claude Code.
