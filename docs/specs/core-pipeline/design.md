# core-pipeline: design

Sources, read-only, re-read 2026-11-14: the web kit's `claude/agents/web-{planner,test-writer,implementer,reviewer,
verifier}.md`, `claude/skills/{web-spec,web-ship,web-verify,web-onboard,formal-model}/SKILL.md` and
`lib/rules/WEB-RULES.md` (501 lines in all). Line numbers below are those files'.

## Layout

The brief's default layout, plus one new top-level directory, `agents/`, because the core has had no agents until now.

| core path | from the web kit | rendered `name:` |
|---|---|---|
| `agents/planner.md` | `claude/agents/web-planner.md` | `{{AGENT_PLANNER}}` |
| `agents/test-writer.md` | `claude/agents/web-test-writer.md` | `{{AGENT_TEST_WRITER}}` |
| `agents/implementer.md` | `claude/agents/web-implementer.md` | `{{AGENT_IMPLEMENTER}}` |
| `agents/reviewer.md` | `claude/agents/web-reviewer.md` | `{{AGENT_REVIEWER}}` |
| `agents/verifier.md` | `claude/agents/web-verifier.md` | `{{AGENT_VERIFIER}}` |
| `skills/spec/SKILL.md` | `claude/skills/web-spec/SKILL.md` | `{{SKILL_SPEC}}` |
| `skills/ship/SKILL.md` | `claude/skills/web-ship/SKILL.md` | `{{SKILL_SHIP}}` |
| `skills/verify/SKILL.md` | `claude/skills/web-verify/SKILL.md` | `{{SKILL_VERIFY}}` |
| `skills/onboard/SKILL.md` | the generic half of `claude/skills/web-onboard/SKILL.md` | `{{SKILL_ONBOARD}}` |
| `skills/formal-model/SKILL.md` | `claude/skills/formal-model/SKILL.md` | `formal-model` |
| `rules/WORKFLOW-RULES.md` | `lib/rules/WEB-RULES.md`, all but "Browser testing" | (a rules file) |

**The installed name is the rendered `name:`.** Every agent and skill template's frontmatter starts with `name:`, and
core-install installs the rendered file as `~/.claude/agents/<name>.md` or `~/.claude/skills/<name>/SKILL.md`. That
replaces the web kit installer's special case for `status` (it maps the directory to `SKILL_STATUS`), and it already
holds for the core's existing `skills/status/SKILL.md`.

Frontmatter is otherwise kept as the web kit has it: `model:` (opus, or sonnet for the implementer), `tools:`,
`isolation: worktree` for the test-writer and implementer, and `skills: [{{SKILL_VERIFY}}]` where the web kit has
`skills: [web-verify]`.

**Why the workflow rules are a separate file, not more of CORE-RULES.md.** user-steps edits CORE-RULES.md in S1. A
separate file in S3 can't conflict with that, and it keeps CORE-RULES.md about how agents behave (truthfulness, briefs,
steps, runs, status) and WORKFLOW-RULES.md about this pipeline's commands. Both are loaded in every kit.

## Rendering: what the templates rely on

- `{{KEY}}` anywhere in a line. A list key renders as its items joined by `, ` (`bin/kit-info:157`).
- `{{?KEY}}` / `{{!KEY}}` only at the start of a line: the rest of the line stays only when the key is set (or unset).
  There's no inline or block conditional, so a conditional sentence is a line of its own, and a conditional list item
  is a whole item. Templates are written to that, and no change to it is proposed.
- `{{?WORKSPACE}}` is set only in a multi-repo workspace (`bin/kit-info:156`).
- **New: four derived values**, filled by `render_value` (`bin/kit-info:153`) like `CORE_VERSION` and `WORKSPACE`:
  `REVIEW_PATH` is the first item of `REVIEW_PATHS`, and `EVIDENCE_PATH` the first of `EVIDENCE_PATHS`.
  `DENY_COMMANDS_FILE` and `ALLOW_COMMANDS_FILE` are `<directory of ENABLE_MARKER>/deny-commands` and
  `/allow-commands` (just the file name when the marker has no directory), the per-repo policy files core-hooks' shell
  guard reads (its R30 and `kit_config_dir`). They're
  not adapter keys, so a kit can't set them, and they can't disagree with the lists Hawthorne and kit-status read.
  The name check in `cmd_render` (`:169`, `:181`) accepts them the same way it accepts `CORE_VERSION`. `{branch}` and
  `{slug}` stay in the text, and the templates say what they stand for.
- Rendered once per install, not per repo. So anything that varies by repo, such as the e2e framework, is read at
  run time from `kit-info slots e2e` (capability-slots R32), and a render-time key is only the kit's default (see
  "e2e wording").

## Template-key table

Every key the eleven templates use. `tests/test-pipeline.sh` holds this list and checks it both ways (R5). "Owner"
is the spec that registers the key; "existing" means it's in `lib/adapter.sh` today.

| key | owner | default | used in |
|---|---|---|---|
| `AGENT_PLANNER` | existing | `planner` | planner (name, `--by`), ship, WORKFLOW-RULES |
| `AGENT_TEST_WRITER` | existing | `test-writer` | test-writer (name), ship, WORKFLOW-RULES |
| `AGENT_IMPLEMENTER` | existing | `implementer` | implementer (name), ship, WORKFLOW-RULES |
| `AGENT_REVIEWER` | existing | `reviewer` | reviewer (name, `--by`), ship, WORKFLOW-RULES |
| `AGENT_VERIFIER` | existing | `verifier` | verifier (name), ship, verify, WORKFLOW-RULES |
| `SKILL_SPEC` | existing | `spec` | spec (name), ship, WORKFLOW-RULES |
| `SKILL_SHIP` | existing | `ship` | ship (name) |
| `SKILL_VERIFY` | existing | `verify` | verify (name), test-writer and implementer (`skills:`) |
| `SKILL_ONBOARD` | existing | `onboard` | onboard (name, `--by`) |
| `SKILL_STATUS` | existing; default `kit-status` (D-4) | `status` today | WORKFLOW-RULES |
| `KIT_NAME` | existing | `agent-kit` | WORKFLOW-RULES (header) |
| `SPECS_DIR` | existing | `docs/specs` | planner, test-writer, implementer, spec, ship, WORKFLOW-RULES |
| `PROPOSALS_DIR` | existing | `docs/proposals` | implementer, ship |
| `BRANCH_PREFIX` | existing | `ship/` | reviewer, verifier, ship |
| `ENABLE_MARKER` | existing | `.kit/kit.env` | planner, ship, onboard, WORKFLOW-RULES |
| `ENABLE_HINT` | existing | `create {{ENABLE_MARKER}}` | onboard |
| `VERIFY_CMD` | existing | required | every template but spec |
| `VERIFY_FAST_MODE` | existing | `fast` | planner, implementer, ship, verify, onboard, WORKFLOW-RULES |
| `VERIFY_FULL_MODE` | existing | `full` | planner, implementer, verifier, ship, verify, onboard, WORKFLOW-RULES |
| `RISK_REPORT_CMD` | existing | empty | reviewer, verifier, ship, verify, WORKFLOW-RULES (`{{?…}}` and `{{!…}}` lines) |
| `RISK_REPORT_FILE` | existing | `.agent/change-report.md` | reviewer, verifier, verify |
| `REVIEW_UNIT` | existing | `PR` | reviewer, verifier, ship, WORKFLOW-RULES |
| `METRICS_FILE` | existing | `.agent/metrics.csv` | ship (`{{?…}}`: the metrics step) |
| `WORKSPACE` | existing (derived) | set in a workspace | planner, ship (`{{?…}}` lines) |
| `REVIEW_PATH` | **core-pipeline** (derived) | first of `REVIEW_PATHS` | reviewer, verifier |
| `EVIDENCE_PATH` | **core-pipeline** (derived) | first of `EVIDENCE_PATHS` | verifier, ship |
| `TEST_STACK_HINTS` | **core-pipeline** | empty | test-writer (`{{?…}}` line) |
| `WORKTREE_DEPS_NOTE` | **core-pipeline** | empty | implementer (`{{?…}}` line) |
| `REVIEW_CHECKS` | **core-pipeline** | see Adapter keys | reviewer |
| `ONBOARD_STEPS_FILE` | **core-pipeline** | empty | onboard (`{{?…}}` lines) |
| `TOOLS_CHECK_CMD` | **core-pipeline** | empty | onboard (`{{?…}}` and `{{!…}}` lines) |
| `E2E_FRAMEWORK` | capability-slots | empty (D-20, D-21) | test-writer (`{{?…}}` line) |
| `CLIENT_EXPOSED_PREFIXES` | core-verify (kind `a`, words without the trailing `_`) | empty | WORKFLOW-RULES (`{{?…}}` lines) |
| `DENY_COMMANDS_FILE` | **core-pipeline** (derived, from `ENABLE_MARKER`) | `deny-commands` beside the marker | onboard |
| `ALLOW_COMMANDS_FILE` | **core-pipeline** (derived, from `ENABLE_MARKER`) | `allow-commands` beside the marker | onboard |

There's no e2e wording key (reconcile, 2026-11-14): the kind of test comes from the `tests:` line of
`kit-info slots e2e` at run time (capability-slots R34).

The last five are another spec's to define. If the reconcile session settles a different name, this table and the
test's copy of it change with it. A template that names a key nobody registered fails to render (R29), so a
mismatch can't ship quietly.

Not template keys, but text the templates cite, which must stay as their owners spell them: the `agent-verify`
modes `paths`, `e2e`, `formal`, `audit [--accept]` and `--all`; repo config names `BASE_BRANCH`, `SPECS_DIR`,
`TEST_EVIDENCE_REGEX`, `REQUIRE_TESTS`, `ENV_FALLBACK_FROM`, `VENDORED_PATHS`, `RISK_PATHS`, `E2E_FRAMEWORK`,
`E2E_NONE_REASON`; the models directory `formal/`; the log path `.agent/logs/<mode>-NN-<step>.log`; the messages `<pkg> has no unit tests` and
"Test commands ran but printed no test results". All of those are core-verify's or capability-slots'.

**Modes are literal.** The templates write `{{VERIFY_CMD}} paths`, `… e2e`, `… formal` and `… audit`, not a key per
mode. After S2, every kit's `VERIFY_CMD` is the core's `agent-verify` (D-19, D-21), which has all of them. A kit with
another verify command still renders, but the text names modes it may lack. What would change this: a kit that
keeps its own verify command. Then it gets `VERIFY_*_MODE` keys, like the fast and full ones.

## e2e wording

Every e2e mention in the sources, and what it becomes:

| source | today | becomes |
|---|---|---|
| test-writer `:11-14` | "vitest, jest, node:test, playwright, pytest … fast-check / Hypothesis … an e2e test (Playwright or the repo's e2e runner)" | the package's own framework, with `{{?TEST_STACK_HINTS}}` as the kit's hint; e2e from the repo's slot, with `{{?E2E_FRAMEWORK}}` as the kit's default (below) |
| planner `:28-29` | "User-visible journeys get an e2e test task." | the same, in the repo's slot's framework, plus R11 and R12 |
| verifier `:11` | "`agent-verify e2e` when the change touches user journeys, API routes or the database." | the same, plus R14 |
| verify skill `:14` | "docker compose dev services + `test:e2e`" | "the repo's dev services, then its e2e slot's command (`paths` names it); an unchosen framework is reported, never skipped silently" |
| onboard `:17`, `:56` | "test configs (vitest/jest/playwright/pytest)", "If e2e exists: `agent-verify e2e`" | the generic read list plus `ONBOARD_STEPS_FILE`; the new e2e step (R15) |
| onboard `:89-91` | the predecessor kit's CI: "e2e via the repo's `test:e2e` with its compose file" | stays in the web kit (its migration step) |
| WEB-RULES `:20` | "`agent-verify e2e` — dev services + end-to-end tests …" | the same, naming the slot |
| WEB-RULES `:35-44` | Browser testing, the Playwright MCP | stays in the web kit |
| formal-model `:20` | "failing unit or e2e tests" | unchanged (generic) |

The test-writer's e2e lines, as they'll render (the second line only when the kit has a default):

```
   For a user journey the task changes, an e2e test in the repo's e2e framework: `kit-info slots e2e` names it,
   and its `tests:` line says what kind of test to write. It wins over the kit's default.
{{?E2E_FRAMEWORK}}   This kit's default is {{E2E_FRAMEWORK}}.
   If it says no framework is chosen, don't pick one: write the other tests, and name the missing e2e test
   in your final message. If it says `none`, there's no e2e test to write.
```

What capability-slots gives (reconciled with its R9, R24, R27, R28, R32 and R34): `E2E_FRAMEWORK` as an adapter key
(core default empty, the web kit's `playwright`); `kit-info slots e2e`, whose state is a framework and its command,
`none` and its reason, or "no framework chosen", with a `tests:` line naming the kind of test; the same state in
`agent-verify paths`; `kit-info slots suggest e2e`; and the onboarding brief, printed ready to file by
`kit-info slots brief e2e`. The onboard skill names that command.

## What each template changes from its source

Common to all: `docs/specs/<slug>/` → `{{SPECS_DIR}}/<slug>/`; `agent-verify` → `{{VERIFY_CMD}}`; `fast` and
`full` → `{{VERIFY_FAST_MODE}}` and `{{VERIFY_FULL_MODE}}`; `--by web-<agent>` → `--by {{AGENT_*}}`; "PR" →
`{{REVIEW_UNIT}}` wherever it means what the user opens; "kit-enabled web repo" → "kit-enabled repo". Everything
else is kept word for word unless listed. Wording may be tightened where the meaning stays (campaign delegation).

**planner** (`web-planner.md`)
- `:7-8`: "the repo's `SPECS_DIR` in `.kit/verify.env` may move it" → "the repo's own `SPECS_DIR`, in
  `{{ENABLE_MARKER}}`, wins".
- `:17`: adds `{{?WORKSPACE}}` "In a workspace, each `owns` path starts with its repo's directory, relative to the
  workspace root."
- `:28-29`: e2e, as above (R11, R12). The new `## Needs attention` heading sits after `## Open questions`.
- `:31-34`, `:35-45`: kept exactly (the Task index columns and the `phase planned` step, R20).

**test-writer** (`web-test-writer.md`)
- `:11-14`: as in "e2e wording". The stack hint renders as
  `{{?TEST_STACK_HINTS}}   In this kit that's usually {{TEST_STACK_HINTS}}.`; the property test uses "the stack's
  property-testing library".
- `:21-22`: the subject `test(<task-id>): <summary>` kept exactly (R19).
- `:25-26`: the questions path → `{{SPECS_DIR}}/<slug>/questions-<task-id>.md`.
- New, after `:20`: "If the user will have to run something, list the commands in your final message; the lead
  writes the steps (CORE-RULES.md)" (R18).

**implementer** (`web-implementer.md`)
- `:12`: `docs/proposals/<task-id>.md` → `{{PROPOSALS_DIR}}/<task-id>.md`.
- `:18-19`: the `node_modules` sentence → "Don't install dependencies by hand in a worktree." plus
  `{{?WORKTREE_DEPS_NOTE}}  {{WORKTREE_DEPS_NOTE}}` (the web kit sets the `node_modules` sentence).
- `:27-28`: the subject `feat(<task-id>): <summary>` kept exactly (R19). The same R18 line as the test-writer.

**reviewer** (`web-reviewer.md`)
- `:3`, `:7`: "before it becomes a PR" → "… a {{REVIEW_UNIT}}".
- `:11-12`: `{{?RISK_REPORT_CMD}}` "Run `{{RISK_REPORT_CMD}}` and read `{{RISK_REPORT_FILE}}`. …"; `{{!RISK_REPORT_CMD}}`
  "This kit has no change report: find risk paths, dependency changes and deleted tests in the diff yourself." (R24)
- `:14-15`: "Look for: {{REVIEW_CHECKS}}." The web kit adds `XSS` and `secrets in client bundles`.
- `:16-24` (Codex): kept, with `agent-verify paths` → `{{VERIFY_CMD}} paths`.
- `:27`: `.agent/review/<branch>.md` → `{{REVIEW_PATH}}`, "where `{branch}` is `{{BRANCH_PREFIX}}<slug>`".
- `:28-31`: verdicts and prefixes kept exactly (R20).

**verifier** (`web-verifier.md`)
- `:3`: "before a PR" → "before a {{REVIEW_UNIT}}". `:8`: `ship/<slug>` → `{{BRANCH_PREFIX}}<slug>`.
- `:11`: e2e as R14. `:14`: the change report as for the reviewer (R24).
- `:15`, `:16`, `:25-26`: `{{REVIEW_PATH}}` and `{{EVIDENCE_PATH}}`.
- `:17-18`: the first-line forms kept exactly (R20).
- `:22`: "what the user must do themselves (…), as copy-ready steps in CORE-RULES.md's step format" (R16).

**spec** (`web-spec/SKILL.md`)
- `:3`: "in a kit-enabled repo by writing … under {{SPECS_DIR}}/<slug>/". `:5`: `# /{{SKILL_SPEC}} <feature or bug>`.
- `:7`: "Produce `{{SPECS_DIR}}/<slug>/` (the repo's own `SPECS_DIR` wins)."
- `:41`: "… as copy-ready steps in CORE-RULES.md's step format" (R16).
- `:47`: "(Kiro does this)" → "(some editors do)". `:42` keeps `/formal-model`, which isn't renamed.

**ship** (`web-ship/SKILL.md`)
- `:5`: `# /{{SKILL_SHIP}} <spec slug>`. `:9`: "(otherwise /{{SKILL_SPEC}})". `:11`: "`.kit/`" → "the repo's kit config
  (`{{ENABLE_MARKER}}`)".
- `:14`, `:17`, `:21`, `:37`, `:50`, `:52`: `ship/<slug>` → `{{BRANCH_PREFIX}}<slug>`.
- `:18`, `:23-25`, `:41`, `:43`: agents by key. `:33`: `docs/proposals/` → `{{PROPOSALS_DIR}}/`.
- `:39-40`: the change report, conditional (R24).
- `:45-50`, the hand-off: the evidence file is `{{EVIDENCE_PATH}}` (R22). The push, open-the-{{REVIEW_UNIT}} and
  `kit-status mark` commands are copy-ready steps, numbered in the order to run them (R16).
- `:51`: `{{?METRICS_FILE}}11. **Log:** \`kit-metrics log <slug>\`.` (kit-metrics moves into the core in S4,
  core-install).
- `:52-55`: the cleanup is one action script, as CORE-RULES.md's step format says for more than one command, and
  its step block is the one command that runs it (R17). The reason stays: `git worktree remove/prune` fails in the
  sandbox.
- Workspace, `{{?WORKSPACE}}` lines (R25): at `:10-13` (each repo a task touches is clean and on its base), `:17` (the
  branch is made in each of them), `:35` (merges per repo) and `:52` (cleanup per repo).

**verify** (`web-verify/SKILL.md`)
- `:3`: "in a kit-enabled repo". The mode table's rows:
  - `{{VERIFY_FAST_MODE}}`: "typecheck, lint and unit tests from each stack module the repo turns on, in affected
    packages (changed and their dependents); checks tests really ran".
  - `{{VERIFY_FULL_MODE}}`: "fast + build + property and mutation tests where defined + the code scanners, a secret
    scan of the branch's commits, risky values in added lines".
  - `e2e [filter]`: as in "e2e wording".
  - `paths`: "packages, dependency graph, stack modules, slots, tools, config".
  - `{{?RISK_REPORT_CMD}}`: the `diff` row, "change report → `{{RISK_REPORT_FILE}}`".
- `:25`: "`semgrep isn't working … ran ruff only`" → "a scanner that couldn't run is named in the summary: its rules
  didn't run; say so".
- `:26-27`, `:29-32`: kept (core-verify keeps the message and the keys). The change-report section is conditional.
- `:43`: `web-verifier` → `{{AGENT_VERIFIER}}`.

**formal-model**: `:3` "of a web app" → "of a system". `:19`: `{{VERIFY_CMD}} formal <area>`. Otherwise unchanged.

**WORKFLOW-RULES** (`WEB-RULES.md`)
- `:1-9`, the header: "Workflow rules ({{KIT_NAME}})", for every coding agent in every repo; only the Definition
  of done is limited to a repo with `{{ENABLE_MARKER}}` (D-2: A). Project facts win on facts and these rules win on safety. They're loaded with CORE-RULES.md
  and the kit's own rules, and all of them apply. The zsh `bash -c` sentence (`:5-6`) goes: CORE-RULES.md's step
  format, from user-steps, covers how commands reach the user.
- `:11-24`, Definition of done: modes as in the verify skill. The `diff` item is `{{?RISK_REPORT_CMD}}`. The
  client-exposed scan is its own `{{?CLIENT_EXPOSED_PREFIXES}}` line.
- `:26-33`, Production, data and secrets: kept, except the client-exposed sentence, which becomes
  `{{?CLIENT_EXPOSED_PREFIXES}}- Never put secrets in client-exposed variables ({{CLIENT_EXPOSED_PREFIXES}}).`, and
  "open PRs" → "open a {{REVIEW_UNIT}}".
- `:46-49`, Monorepos: kept word for word.
- `:51-55`, How work flows: every name by key; "/web-status" → `/{{SKILL_STATUS}}`; "opens the PR" → "opens the
  {{REVIEW_UNIT}}".
- `:35-44`, Browser testing: not in the core. The web kit's WEB-RULES.md keeps only that section and a one-line
  header.

## Onboarding: what stays in the web kit

| step (web-onboard) | core `skills/onboard` | web kit's `ONBOARD_STEPS_FILE` |
|---|---|---|
| intro `:7-8` | yes: "after the repo is enabled ({{ENABLE_HINT}})"; nothing deploys, pushes or touches a hosted database | |
| 0 Where am I `:11-13` | yes. A broken tool: `{{?TOOLS_CHECK_CMD}}` its fix line from `{{TOOLS_CHECK_CMD}}`, or `{{!TOOLS_CHECK_CMD}}` its install command, either way as a step (R16). `{{?ONBOARD_STEPS_FILE}}` "This kit adds steps: read `{{ONBOARD_STEPS_FILE}}` now and follow each where it says." | the check-tools browser items (Chromium, the Playwright MCP) |
| 1 Read `:16-20` | the generic list: README, agent docs, every package's manifest and test config, framework config, data layer (schema, migrations, seeds), auth, CI, deploy config, env example files, `git log --oneline -30`; never real `.env` | the stack's file names: `package.json`, `tsconfig`, vitest/jest/playwright/pytest configs, next/vite/nuxt/astro/svelte, prisma/drizzle/supabase/firebase |
| 2 AGENTS.md `:23-34` | yes, word for word, except "the template enable-repo.sh created" → "the AGENTS.md the kit created when the repo was enabled" | |
| 3 REVIEW.md `:37-38` | yes | |
| 4 Make fast true `:41-56` | no-tests and not-checked code; `TEST_EVIDENCE_REGEX`; `BASE_BRANCH`; `ENV_FALLBACK_FROM`; `CI=true`, generic (a build that fails only under it, where CI works around it, is a real gap); sandbox `localhost`; "a stack with no typecheck or lint step: propose one, show the diff, the user decides"; then `{{VERIFY_FULL_MODE}} --all`, and `e2e` when a framework is chosen | the CRA example; turbo/nx and `JS_FAST_CMD`; the `typecheck`/`lint` scripts in `package.json` |
| new: e2e slot | yes (R15) | |
| 5 Audit `:59-61` | yes | |
| 6 Outward-facing commands `:64-69` | yes, with `{{DENY_COMMANDS_FILE}}`; the user adds any allowed command to `{{ALLOW_COMMANDS_FILE}}` themselves, given as a step (R16) | |
| 7 Risk paths `:72-80` | yes, `RISK_PATHS` in `{{ENABLE_MARKER}}`. The `Read(<path>)` deny rules are steps for the user (R16) | the example `grading=^apps/admin/…` may stay as is; it's generic |
| 8 Predecessor-kit migration `:82-92` | no | all of it |
| 9 Report `:95-100` | yes, `--by {{SKILL_ONBOARD}}`, `/decide repo`; "the exact files staged" as a step (R16) | |

## Copy-ready steps (user-steps)

The templates don't restate the format. They say "as copy-ready steps in CORE-RULES.md's step format" at each place
in R16, which covers one command per block, a script for more than one command, and steps numbered in run order.
Worktree agents (test-writer, implementer) list commands for the lead instead (R18), which is user-steps' rule for
agents that report to a lead (its R8). user-steps ships the linter, `steps_lint` in `lib/steps.sh` (S1), so
`tests/test-pipeline.sh` runs it on the step blocks in the rendered ship, verifier, spec and onboard, and checks that
each of them names CORE-RULES.md's step format.

## Words a template must not hold

`tests/test-pipeline.sh` greps the template sources (not the rendered output: a kit's values may hold these) with
`grep -niwE`, for: `playwright`, `vitest`, `jest`, `pytest`, `fast-check`, `hypothesis`, `node_modules`,
`package\.json`, `pnpm`, `npm`, `yarn`, `tsconfig`, `eslint`, `ruff`, `semgrep`, `prisma`, `drizzle`, `supabase`,
`firebase`, `nuxt`, `astro`, `svelte`, `vite`, `turbo`, `docker`, `chromium`, `test:e2e`, `NEXT_PUBLIC_`, `VITE_`,
`REACT_APP_`, `EXPO_PUBLIC_`, `enable-repo\.sh`, `check-tools\.sh`, `verify\.env`. Product and personal names are `tests/test-clean.sh`'s job, not this list's. It also greps
for paths that must come from keys: `docs/specs`, `docs/proposals`, `\.kit/`, `\.agent/(review|evidence)/`,
`change-report\.md`. Semgrep is on the list even though core-verify may run it, because the templates say "the code
scanners" and let `paths` name them.

## Tests

D-1: two new files, no edits to existing tests; mocks get added lines only. `tests/test-kit-info.sh` checks the exact
key list (`:68`, `:197`), so T2 also adds each new key to both `tests/fixtures/kit-info-*.tsv` files (D-5), in the order
`lib/adapter.sh` lists them; the fixture files exist from before S1.

`tests/test-pipeline-keys.sh` (T1)
- With an empty adapter: `kit-info get` gives each new key's default (R27), and `SKILL_STATUS` gives `kit-status` (D-4).
- With each mock: the mock's values, `REVIEW_CHECKS` as the default items followed by the mock's, and no
  `WARN adapter unknown key` (R28).
- `{{REVIEW_PATH}}` and `{{EVIDENCE_PATH}}` render as the first list item: with the web mock, and with a scratch adapter
  that sets two `EVIDENCE_PATHS` (R23). `EVIDENCE_PATH=x` in a scratch `adapter.conf` is an unknown key.
- A template naming `{{NO_SUCH_KEY}}` still exits 2 and names it (R29).

`tests/test-pipeline.sh` (T3). `PIPELINE_ONLY=<prefix>` limits it to templates under that path (`agents/`,
`skills/ship`, …), so each template task can verify alone; `tests/run.sh` runs it with no filter.
- Every template from the layout renders, with exit 0 and no `{{` left, under three adapters: the web mock, the
  workspace mock (from a scratch workspace, so `WORKSPACE` is set), and a scratch copy of the web mock with
  `E2E_FRAMEWORK=playwright` appended (R4).
- The keys the sources name equal the table above, both ways (R5).
- Rendered `name:` against each mock's values (R6).
- The D-18 grep, over `agents bin lib hooks skills templates rules`, which is the campaign's list plus `agents`, and
  the literal-slash-command grep `(^|[^A-Za-z0-9_{}.-])/(spec|ship|verify|onboard|status)\b` over `agents skills
  templates rules` (R7). Both print nothing on today's tree (checked 2026-11-14). The forbidden words and paths,
  over the eleven template sources only, since the existing core skills aren't this spec's (R8).
- The run-time e2e lines are in planner, test-writer, verifier, verify and onboard (R9). The framework name is in the
  E2E-set test-writer and in neither mock's (R10). The `## Needs attention` and `none` instructions are in the planner
  (R11, R12), the R13 sentence in the test-writer, the NEEDS ATTENTION wording in the verifier (R14), and the e2e
  step in onboard (R15).
- The step-format reference, and `steps_lint` on their step blocks, in ship, verifier, spec and onboard (R16), an action script in
  ship's cleanup (R17), and the lead line in the test-writer and implementer (R18).
- The exact strings of R19 and R20 in the rendered output.
- Rendered under the workspace mock (no `RISK_REPORT_CMD`): no `diff` command, and the "no change report" sentence,
  in reviewer, verifier, ship, verify and WORKFLOW-RULES. Under the web mock: `mock-verify diff` (R24).
- `{{?WORKSPACE}}` lines in ship under the workspace mock only (R25). The `ONBOARD_STEPS_FILE` line in onboard under
  the web mock only (R26).

## Adapter keys

| key | default | layer (D-21) | read by | read by a hook? |
|---|---|---|---|---|
| `TEST_STACK_HINTS` | empty | web kit sets "vitest, jest, node:test or pytest; fast-check or Hypothesis for properties"; work kit its own | test-writer template, at render | no |
| `WORKTREE_DEPS_NOTE` | empty | web kit sets "In a worktree, `fast` links the main checkout's node_modules on first run (same lockfile)." | implementer template, at render | no |
| `REVIEW_CHECKS` | list, the kit adds: `authorization gaps (client and server side)`, `data loss in migrations`, `injection`, `secrets in output or logs`, `cross-package breakage`, `races`, `tests that assert implementation details` | core; the web kit adds `XSS`, `secrets in client bundles` | reviewer template, at render | no |
| `ONBOARD_STEPS_FILE` | empty | web kit: `@KIT@/…/onboard-steps.md`, written when it slims | onboard template, at render | no |
| `TOOLS_CHECK_CMD` | empty | web kit: its `check-tools.sh` | onboard template, at render | no |
| `SKILL_STATUS` (existing) | `kit-status` (D-4; `status` today) | core; the web kit drops its `web-status` line when it slims | installer, status skill | no |
| `REVIEW_PATH`, `EVIDENCE_PATH`, `DENY_COMMANDS_FILE`, `ALLOW_COMMANDS_FILE` | derived, not settable | core | `kit-info render` | no |

`TOOLS_CHECK_CMD` stays empty in S3. core-install adds `kit-info tools` in S4 (its D-1: C) and then changes this
default to `kit-info tools` and its line in `tests/fixtures/kit-info-defaults.tsv`, so the web kit can drop its line;
no S3 template names a command that doesn't exist yet. T2 changes one existing fixture line, `SKILL_STATUS`'s default
(D-4); every other fixture edit is an addition.

`REVIEW_CHECKS` items hold no commas, because a list renders joined by `, `. Mock values (additions only): the web
mock sets `TEST_STACK_HINTS`, `WORKTREE_DEPS_NOTE`, one extra `REVIEW_CHECKS` item, `ONBOARD_STEPS_FILE` and
`TOOLS_CHECK_CMD`, all with synthetic tool names. The workspace mock sets none of them, so the tests cover both sides
of every conditional line.

## Interfaces with the other core-workflow specs

**Gives**
- core-install: the eleven template paths in the layout table, the rule that the rendered `name:` is the installed
  name, and that `rules/WORKFLOW-RULES.md` is rendered and loaded next to CORE-RULES.md and the kit's own rules
  (order: WORKFLOW-RULES, the kit's, CORE-RULES, as the web kit loads WEB-RULES before CORE-RULES today). For
  `MIGRATION.md`: the renamed commands (`/<prefix>-spec` → `/{{SKILL_SPEC}}`, and so on, and `/<prefix>-status` →
  `/kit-status`, D-4; MIGRATION.md names no kit, so the old names are written with the kit's prefix as a placeholder), the five new keys, and the web kit files the slimming night deletes: `claude/agents/web-*.md`,
  `claude/skills/{web-spec,web-ship,web-verify,web-onboard,formal-model}/`, and all of WEB-RULES.md but Browser
  testing. core-install also keeps the hash-skip, so a user's edited agent isn't overwritten.
- capability-slots: the places that take e2e wording (the "e2e wording" table) and the exact keys they read.
- user-steps: the R16 call sites, as more users of its format.
- core-verify: the modes, config names and messages listed under the template-key table, which the templates cite.

**Expects**
- capability-slots: `E2E_FRAMEWORK`; `kit-info slots e2e` with its three states and `tests:` line; and
  `kit-info slots brief e2e`. Its T1–T3 (the key and the `kit-info slots` command) come before T3 here in S3, or the
  templates can't render. From core-verify (S2): `CLIENT_EXPOSED_PREFIXES` (kind `a`).
- core-hooks: where the per-repo deny and allow files live (`kit_config_dir`, its R30), which this spec renders as the
  derived `DENY_COMMANDS_FILE` and `ALLOW_COMMANDS_FILE`; and the Stop gate WORKFLOW-RULES mentions ("a Stop hook
  enforces it").
- core-verify: `agent-verify` with `fast`, `full`, `diff`, `paths`, `e2e`, `formal`, `audit` and `--all`; `paths`
  listing the stack modules and slots; the config names and messages above, unchanged.
- user-steps: CORE-RULES.md's step format, including what agents that report to a lead do (its R8), and `steps_lint`.
- core-install: `kit-metrics` in the core (S4); ship names it conditionally on `METRICS_FILE`.

## State machine

None: templates and render-time values hold no state.

## Failure modes

- **A key another spec renamed.** The template fails to render, exit 2, naming it (R29), and `tests/test-pipeline.sh`
  fails. It can't ship quietly.
- **A kit default contradicting the repo's slot**, such as the web kit defaulting to Playwright in a CLI repo
  that chose bats. The templates say the run-time `kit-info slots e2e` wins (R9). The kit's default is only a hint line.
- **Rendered prose naming a mode the kit's verify lacks** (a kit not on `agent-verify`). It renders and reads wrong;
  see "Modes are literal" for what changes then.
- **Lost meaning in the move.** A web-kit instruction dropped rather than moved. The per-template table above lists
  every changed line, and the slimming night diffs the web kit's prompts against the rendered core ones.
- **`kit-status --check` losing tasks** if a subject changed. R19 pins them, and the test checks the exact strings.

## Security and privacy

No new runtime input: templates render from the kit's adapter at install time. The production, data and secrets
rules move unweakened, and a key can only add a sentence (the client-exposed prefixes). `tests/test-clean.sh` covers
the new files, and the forbidden-words list keeps tool and product names out. Nothing here needs a production action.

## Formal model

None: no concurrency or state.

## Choices made without asking (campaign delegation: layout, wording)

- WORKFLOW-RULES as its own file, not CORE-RULES (see Layout). What would change it: wanting one rules file per kit.
- The Codex second opinion and each agent's `model:` stay literal (inbox items 10 and 11 are out of scope).
- The planner's unset-e2e flag doesn't block planning (R11), reading D-20's "never silent, not a hard fail".
- Modes literal, not keys (see the template-key table).
- The kit's onboarding extras as a file the agent reads at run time, since render has no include. The alternative,
  a second kit-owned onboard skill, splits one procedure across two commands.
