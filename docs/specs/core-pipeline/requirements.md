# core-pipeline: the pipeline's agents, skills and workflow rules as core templates

Campaign `core-workflow`, stage S3 (shared with capability-slots). Brief: `docs/specs/core-workflow/specs-brief.md`.

**Decisions:** D-4 (campaign log, decided 2026-11-14): the status skill is `/kit-status`, so the core's
`SKILL_STATUS` default becomes `kit-status` (T2). D-5 (decided 2026-11-14): before S1, `tests/test-kit-info.sh` is
changed once so its expected key lists come from `tests/fixtures/kit-info-defaults.tsv` and `-full.tsv`; T2 adds its
keys there. D-13 (decided 2026-11-14, A): /onboard writes `E2E_FRAMEWORK` without asking when the kit's default and
the detected surface agree (capability-slots R30); R15 follows it. No decision is open. Decided ones this spec follows:
D-18 (names), D-19 (`agent-verify` stays), D-20 (an unset e2e slot is reported, never a hard fail), D-21 (layers), all
in the web kit's log; D-1 and D-2 in `core-workflow`.

## Context

The spec-to-ship pipeline is five subagents (planner, test-writer, implementer, reviewer, verifier), five skills
(spec, ship, verify, onboard, formal-model) and the rules that say what "done" means. Today all of it lives in the web
kit (`claude/agents/`, `claude/skills/`, `lib/rules/WEB-RULES.md`), under `web-` names, and it hardcodes the web
kit's stack: Playwright, vitest, `node_modules`, `test:e2e`, the web kit's config file names. The work kit needs the
same pipeline and keeps its own copy, so every fix is made twice or drifts.

Who it's for:
- **The user** runs `/spec`, `/ship` and `/onboard` in every kit and should see the same pipeline, with the same names
  (D-18), whichever kit is installed.
- **Kit authors** describe their stack through adapter keys and get the pipeline rendered for it, rather than
  copying and editing prompts.
- **The agents** read the rendered prompts. What they're told about e2e must match the repo they're in, not the kit
  that installed them, because a repo's e2e framework (the capability-slots e2e slot) is chosen per repo.

Why now: S3 of the campaign. S1 moves the hooks and S2 moves `agent-verify`, so after S2 the core has everything
these prompts refer to except the prompts themselves.

What "every e2e or Playwright mention becomes a template key" means here (design.md, "e2e wording"): every
framework-specific word (Playwright, `test:e2e`, the runner, the browser tooling) comes from a key or from the
repo's e2e slot at run time. The word "e2e" itself, and `agent-verify e2e` (the mode's name, which core-verify
owns), stay as text.

## Requirements

Requirements about what an agent does (R9–R18) are checked as wording in the rendered prompt, which is all a test of
a template can see. Whether agents act on it shows when the pipeline runs, first in the web kit's slimming night.

### Templates and names
- R1. THE core SHALL ship the five agents as templates `agents/planner.md`, `agents/test-writer.md`,
  `agents/implementer.md`, `agents/reviewer.md` and `agents/verifier.md`. Each one's frontmatter `name:` SHALL be its
  `AGENT_*` key (`{{AGENT_PLANNER}}` and so on), and any `skills:` entry SHALL name a skill through its `SKILL_*` key.
- R2. THE core SHALL ship the skills as templates `skills/spec/`, `skills/ship/`, `skills/verify/`, `skills/onboard/`
  and `skills/formal-model/` (each a `SKILL.md`). The first four SHALL take their `name:` from `SKILL_SPEC`,
  `SKILL_SHIP`, `SKILL_VERIFY` and `SKILL_ONBOARD`. `formal-model` keeps its literal name, which D-18 doesn't rename.
- R3. THE core SHALL ship `rules/WORKFLOW-RULES.md`, a rules template holding the generic halves of the web kit's
  rules: the definition of done, production, data and secrets, monorepos, and how work flows. Browser testing stays
  in the web kit.
- R4. WHEN any template from R1–R3 is rendered with `kit-info render` against either mock kit (`tests/mocks/web`,
  `tests/mocks/workspace`), or against a copy of the web mock with `E2E_FRAMEWORK` set, THE render SHALL exit 0, and
  the output SHALL contain no `{{`.
- R5. [PROPERTY] Every key that R1–R3's templates name, as `{{KEY}}`, `{{?KEY}}` or `{{!KEY}}`, SHALL be in
  design.md's template-key table. A key a template names that isn't in that table SHALL fail a test, and so SHALL a
  table entry no template uses.
- R6. WHEN a template is rendered, THE frontmatter `name:` SHALL equal the kit's value for that key: for example
  `mw-planner` with the web mock and `ws-planner` with the workspace mock. Where a mock leaves the key unset, it's the
  D-18 default: the workspace mock sets no `AGENT_TEST_WRITER`, so its test-writer renders as `test-writer`.
- R7. [PROPERTY] No file under `agents/`, `skills/`, `rules/` or `templates/` SHALL contain a pre-D-18 name
  (`/web-spec`, `/web-ship`, `/web-onboard`, `/web-verify`, `/web-status`, `web-planner`, `web-test-writer`,
  `web-implementer`, `web-reviewer`, `web-verifier`), nor a literal slash command for a renamed skill (`/spec`,
  `/ship`, `/verify`, `/onboard`, `/status` written out rather than through its key).

### Stack neutrality and the e2e slot
- R8. [PROPERTY] No pipeline template SHALL contain a stack- or tool-specific word outside a key's value. The test's
  list is in design.md ("Words a template must not hold"); it includes Playwright, vitest, jest, pytest, fast-check,
  Hypothesis, `node_modules`, `package.json`, `test:e2e`, docker, Chromium and the client-exposed prefixes.
- R9. THE planner, test-writer, verifier, verify and onboard templates SHALL tell the agent to read the repo's e2e
  slot at run time (`kit-info slots e2e`, as capability-slots R32 defines it; `agent-verify paths` shows the same
  state), and SHALL say that this wins over the kit's default.
- R10. WHERE the kit sets `E2E_FRAMEWORK`, THE rendered test-writer SHALL name the kit's default framework
  (`{{E2E_FRAMEWORK}}`), and SHALL take the kind of test from the `tests:` line of `kit-info slots e2e` at run time
  (capability-slots R34); there is no wording key. WHERE the kit doesn't set it, THE rendered test-writer SHALL hold
  no framework name at all.
- R11. WHEN a spec changes a user journey AND the repo's e2e slot reports no framework chosen, THE planner SHALL plan
  no e2e task, and SHALL name the repo's e2e decision under a `## Needs attention` heading in plan.md. That D-id is
  the open repo-level one if it exists; otherwise the planner files one, in the repo log, from capability-slots'
  onboarding brief. The heading SHALL be separate from `## Open questions`, so planning isn't blocked (D-20: never
  silent, not a hard fail).
- R12. WHEN the repo's e2e slot is `none`, THE planner SHALL plan no e2e task and quote the slot's reason in plan.md.
- R13. WHEN a task changes a user journey AND the repo's e2e slot reports no framework chosen, THE test-writer SHALL
  NOT pick a framework. It SHALL write the task's other tests and name the missing e2e test in its final message.
- R14. WHEN the change touches user journeys, API routes or the database, THE verifier SHALL run `agent-verify e2e`
  if a framework is chosen. IF none is chosen, THEN it SHALL list `e2e: no framework chosen` among the first line's
  NEEDS ATTENTION items. IF the slot is `none`, THEN it SHALL quote the slot's reason in the evidence.
- R15. THE onboard skill SHALL have an e2e step that runs `kit-info slots suggest e2e`, which detects the repo's
  surface (web UI, HTTP API, CLI, mobile, other), and then follows capability-slots R30 (core-workflow D-13: A):
  - WHEN the slot is filled only by the kit's default AND the suggestion agrees, the agent SHALL write
    `E2E_FRAMEWORK=<it>` into the repo's config, staged with the other onboarding files, and name it in the hand-off;
  - WHEN the slot is unfilled, OR the suggestion disagrees, the agent SHALL file capability-slots' onboarding brief in
    the repo log (`kit-info slots brief e2e`) and write `E2E_FRAMEWORK` only after the user answers it.

### Copy-ready steps for the user
- R16. Every place a template tells an agent to give the user commands SHALL require CORE-RULES.md's step format, as
  user-steps defines it. That covers the ship hand-off, the verifier's "what the user must do", the spec skill's
  production actions, and onboarding's tool fixes, deny-rule and allow-file additions and report. A template SHALL
  NOT restate the format; it names CORE-RULES.md.
- R17. THE ship skill's worktree cleanup, which is more than one command, SHALL be handed off as an action script, as
  CORE-RULES.md's step format says for more than one command.
- R18. THE test-writer and implementer templates, which run in worktrees and report to the lead, SHALL follow
  CORE-RULES.md's rule for agents that report to a lead: they list commands, and the lead writes any step.

### What other parts read, kept exact
- R19. THE rendered implementer and test-writer SHALL keep the commit subjects `feat(<task-id>): <summary>` and
  `test(<task-id>): <summary>` exactly, because `kit-status --check` reads them (core AGENTS.md).
- R20. THE rendered planner SHALL keep the `## Task index` table's columns (`| id | size | deps | milestones | goal |`)
  and its last step, `kit-status set <slug> phase planned`. The reviewer SHALL keep its first-line verdicts
  (`approve`, `fix-needed`, `spec-question`) and its `- [confirmed]` and `- [dropped]` prefixes. The verifier SHALL
  keep its first-line forms (`READY`, `READY — NEEDS ATTENTION: …`, `NOT READY: …`) and its `kit-status set … link`
  and `phase verified` steps. The spec skill SHALL keep the `## Milestones` table and the `- [ ] T1: …` task lines.
- R21. THE templates SHALL take paths from keys: `SPECS_DIR`, `PROPOSALS_DIR`, `BRANCH_PREFIX`, `ENABLE_MARKER`,
  `RISK_REPORT_FILE`, and the review and evidence paths through the derived values `REVIEW_PATH` and
  `EVIDENCE_PATH` (R23).
- R22. THE ship skill's hand-off SHALL name the evidence path the verifier writes (`EVIDENCE_PATH`), not a second
  spelling of it.
- R23. WHEN a template names `{{REVIEW_PATH}}` or `{{EVIDENCE_PATH}}`, `kit-info render` SHALL fill in the first item of
  `REVIEW_PATHS` or `EVIDENCE_PATHS`. A kit SHALL NOT be able to set either one in its adapter: an `adapter.conf` line
  naming one is an unknown key.
- R24. WHERE `RISK_REPORT_CMD` is empty, THE rendered templates SHALL drop each step that runs it, and SHALL say that
  this kit has no change report, as the hawthorne skill does today.
- R25. WHILE in a multi-repo workspace (`{{?WORKSPACE}}`), THE ship skill SHALL make the integration branch, check the
  clean tree, merge and clean up in each repo a task touches.

### Onboarding, split
- R26. THE core onboard skill SHALL hold the generic steps listed in design.md ("Onboarding: what stays in the web
  kit"). WHERE `ONBOARD_STEPS_FILE` is set, it SHALL tell the agent to read that file at the start and follow its
  steps where it says. The web kit's own steps go in that file, which the web kit writes when it slims.

### Keys
- R27. Every new adapter key SHALL have a default in `lib/adapter.sh`, a row in ADAPTER.md, a test case in a new
  `tests/test-*.sh` (D-1: `tests/test-kit-info.sh` is locked), a line in both `tests/fixtures/kit-info-*.tsv`
  files (D-5), in the key's `lib/adapter.sh` order, and a value in at least one mock kit, added without changing an existing mock line.
- R28. WHEN `kit-info health` runs with either mock kit, THE output SHALL have no `WARN adapter unknown key` line for
  a key this spec adds.
- R29. IF a template names a key that isn't registered, THEN `kit-info render` SHALL keep failing with exit 2 and
  name the key, the same as today; this spec doesn't loosen it.

## What changes, and what must not

Changes (all in this repo): new `agents/`, `skills/{spec,ship,verify,onboard,formal-model}/`,
`rules/WORKFLOW-RULES.md`; `lib/adapter.sh` (new keys); `bin/kit-info` (the two derived values); ADAPTER.md and
README.md; additions to `tests/mocks/*/kit/`; new `tests/test-pipeline-keys.sh` and `tests/test-pipeline.sh`.

Must not change: `bin/hawthorne`, `bin/moab`, `bin/kit-status`, `lib/hawthorne/`, `lib/moab/`, `lib/status/`, `hooks/`,
`skills/{hawthorne,moab,status,decide}/` (user-steps owns their edits in S1), `rules/CORE-RULES.md` (user-steps),
any existing test file, any existing mock line, and anything outside this repo.

## Out of scope

- Installing the templates: rendering them, placing them under `~/.claude/`, hash-skip, the CLAUDE.md and AGENTS.md
  block. That's core-install, which this spec gives a file list (design.md, Interfaces).
- The slot mechanism, the e2e wording table and the onboarding brief: capability-slots. `agent-verify`'s modes and
  messages: core-verify. The guards and their deny and allow files: core-hooks.
- Slimming the web kit (a separate night in its own repo): deleting its copies, cutting WEB-RULES.md down to browser
  testing, and writing its `ONBOARD_STEPS_FILE`. design.md says what those hold, so that night has a list.
- Making the Codex second opinion, or each agent's model, pluggable (inbox items 10 and 11). Both stay as the web kit
  has them.
- Any change to what Hawthorne, Moab or kit-status do, or to the core skills that exist today.
- Item 9's comment-hygiene lines.

## Milestones

None: the campaign's budget governs (specs brief), so the table has no rows.

| id | milestone | target |
|---|---|---|
