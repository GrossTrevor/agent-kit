# core-pipeline: plan

Stage S3a of the `core-workflow` campaign (core-workflow D-27: A), after capability-slots T1-T3 and before
capability-slots T4-T8 (S3b, whose T8 depends on T4 and T6 here). Input: requirements.md (R1-R29), design.md,
tasks.md (T1-T7), and the decided questions: core-workflow D-1, D-4 (with D-6, its duplicate), D-5/D-7, D-13, D-27;
D-18 to D-21 in the web kit's log; capability-slots D-1. `questions-status-name.md` is answered (D-4: A). This plan
keeps tasks.md's seven ids and their order. Following core-verify D-2: A, each id is tests first and then code, in
one Hawthorne task (see the open question).

## Open questions

- **Brief `docs/proposals/core-pipeline-plan.md` (not filed yet; kit-status assigns its D-id): tasks.md's
  test-only ids can't pass Hawthorne's per-task check.** tasks.md's first and third ids commit only a test that stays
  red until a later id ("fails only on the keys T2 adds", "fails because the templates don't exist yet"). Hawthorne
  merges each task into the stage branch, then needs its verify and `agent-verify fast` to pass there
  (`skills/hawthorne/SKILL.md:116-118`; `lib/hawthorne/run.sh:408` refuses a line that isn't a pass). fast runs every
  `tests/test-*.sh`, so both would park, and so would everything that depends on them. This is the problem
  core-verify D-2 settled for that spec (A). **This plan is written as option A:** every id keeps its number and its
  place in the order. Each id is a test-writer step (a new test file) and then an implementer step, and work moves
  between ids only by scope. The one swap is that WORKFLOW-RULES moves to the third id and the cross-template test
  to the last. The default is safe to take: without an answer, S3a runs this plan as written. The lead files the
  brief from the main checkout with `kit-status decision add core-pipeline --file docs/proposals/core-pipeline-plan.md
  --by planner`, the user answers with `/decide core-pipeline`, and tasks.md's lines are updated to match.
- **Settled by the spec, the logs or the code, noted here so nobody asks again:**
  - *R10 and the workspace mock.* design.md's test line says the framework name is "in neither mock's" test-writer.
    capability-slots T2 (merged first tonight) adds `E2E_FRAMEWORK=bats` to the workspace mock, so that line is
    out of date. R10 itself holds. The unset side is the web mock. The set side is the workspace mock (`bats`) and
    a scratch copy of the web mock with `E2E_FRAMEWORK=playwright` appended.
  - *`E2E_FRAMEWORK` in onboard.* capability-slots design §7 and its T8 (S3b) expect onboard to have a
    `{{?E2E_FRAMEWORK}}` kit-default line. design.md's key table lists the key under test-writer only. R5 compares
    keys as a set, not per template, so T6 adds the line and the table needs no change.
  - *`eslint-disable` in the verify skill.* The web kit's `web-verify/SKILL.md:36` lists `.skip`, `@ts-ignore`,
    `eslint-disable`, … and design.md keeps that line word for word. R8's whole-word grep catches `eslint` in it.
    The same list is in CORE-RULES.md's Truthfulness section, so T5 points there instead. That keeps the meaning,
    and the campaign's delegation covers wording.
  - *Repros in the reviewer.* `web-reviewer.md:21` puts repros "under `.agent/review/`", which R8 forbids
    (`\.agent/(review|evidence)/`). T4 puts them beside `{{REVIEW_PATH}}`. That's the same directory in every kit
    that keeps the default.
  - *`TOOLS_CHECK_CMD`'s default.* core-install T10 (S4) changes it to `kit-info tools`, along with its fixture line.
    Under D-1, T1's test is locked once committed. So it checks that the key exists and is kind `s`, but doesn't pin
    its default as empty. `tests/test-kit-info.sh` already compares every default with the fixture.
  - *`ACTIONS_DIR` isn't in the template-key table.* So no template names `{{ACTIONS_DIR}}` (T7's R5 check would
    fail). Ship's cleanup (R17) says "an action script, as CORE-RULES.md's step format says", and the rendered
    CORE-RULES.md carries the directory.
  - *`WORKSPACE` at render time* comes from `WORKSPACE_MODE` alone (`kc_multi`, `lib/common.sh:22`). The workspace
    renders need `KIT_ADAPTER` pointed at the workspace mock, and no scratch workspace directory.
  - *`PIPELINE_ONLY`.* It isn't needed under option A, because each template task has its own test file. The
    cross-template test (T7) always runs in full.
  - *Line references.* design.md's `bin/kit-info:153/157/169/181` are now `render_value` at `:301` and the two name
    checks at `:317` and `:329`. T2 edits only those. The header and its `sed -n '3,19p'` range belong to
    capability-slots T3.
  - *`CLIENT_EXPOSED_PREFIXES`* is on main: `lib/adapter.sh:53` (kind `a`), `ADAPTER.md:86`, and the web mock's
    `MOCKPUB`. The workspace mock doesn't set it.
- **Requirements with no verifiable check beyond wording:** R9-R18 are checked as wording in the rendered prompt,
  which is all a template test can see (requirements.md says so). Whether agents act on that wording shows first in
  the web kit's slimming night.
- **Production actions:** none. Nothing deploys, migrates or touches a hosted service (design.md, "Security and
  privacy").

## Needs attention

- **The night's length (an estimate).** It's based on the journal's S2 lessons: `agent-verify fast` takes about 19
  min, a test-writer 5-22 min, an implementer 3-10 min, and core-pipeline's wrap-up (full about 20 min, review,
  verifier) about an hour. With those, the ten S3a tasks take about 7-8h against a 6h night. The run will probably
  checkpoint around T5 or T6, before core-pipeline's wrap-up. D-27 already split the stage, so this isn't reopened
  here. The check-in moves what's left.
- **e2e.** No user journey in a browser, so there's no `agent-verify e2e` task. A template's end-to-end check is a
  render under both mock kits, which every test below does. This repo has no e2e slot: `kit-info slots` arrives
  with capability-slots T3 tonight.

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. fast is `EXTRA_FAST_CMD=tests/run.sh`:
  every `tests/test-*.sh`, then shellcheck. Each task's `verify` ends in `agent-verify fast`. That's the run
  Hawthorne's step 5 asks for, so the lead runs it once, not twice. Tasks don't run `full`. The lead runs
  `agent-verify full` on the stage branch at the wrap-up, in the background while the reviewer reads.
- **Tests first, inside each id.** The test-writer writes the *tests* files and commits them as `test(<id>): …`.
  Then the implementer writes the *code* files and commits them as `feat(<id>): …`. `kit-status --check` reads
  those subjects. The guard refuses any agent an Edit of a test file that exists on the branch HEAD (journal, S2g).
  So a committed test can't be corrected or extended later in the stage. A missing case goes in a new
  `tests/test-pipeline-*.sh` file. A wrong assertion goes to the user, never around it, with no `.skip` and no
  loosening.
  - **Tests pin what the spec pins, and no more.** That means rendered key values, R19/R20's exact strings, headings,
    and the phrases listed under each task below (taken from design.md and capability-slots design §7). Tests don't
    pin whole sentences the implementer words. Read phrases from flattened text (newlines and runs of blanks as one
    space), as `tests/test-steps-docs.sh` does, because prose wraps mid-phrase. Copy its `flat`, `section` and
    step-list helpers. Never source another `test-*.sh`, because that runs it.
- **Cross-spec order (capability-slots T1-T3 first).** `kit-status` refuses another spec's ids, so the Task index
  can't hold these dependencies. Each task states them under `deps`, and this is what the lead does:
  - Init the run with capability-slots before core-pipeline. `hawthorne next` takes the first unfinished spec that
    has a ready task (`lib/hawthorne/run.sh:351`), so all of capability-slots T1-T3 run first. Stack core-pipeline's
    ship branch on capability-slots' S3a branch (`--from`, journal 2026-11-15). Its first task cuts that branch only
    after T1-T3 are done.
  - If any of capability-slots T1-T3 parks, T1, T2, T4, T6 and T7 here can't pass. T1 and T2 share its files, and
    T4, T6 and T7 render `{{E2E_FRAMEWORK}}`. Park them with it. T3 and T5 need nothing from it.
  - What each task needs from it:
    - capability-slots T1: the `E2E_FRAMEWORK` and `E2E_FRAMEWORK_DIRS` rows in `lib/adapter.sh` and the D-5
      fixtures;
    - capability-slots T2: the workspace mock's `E2E_FRAMEWORK=bats`, and the web mock's `E2E_FRAMEWORK_DIRS` line;
    - capability-slots T3: `bin/kit-info` (`slots`, the health lines, the header and its `--help` range),
      `ADAPTER.md` (`### Capability slots`, `### Repo config keys`) and `AGENTS.md` (the help range).
- **Shared files, one task at a time.** Each one appends; none rewrites what the other spec wrote:

  | file | capability-slots (S3a) | this plan |
  |---|---|---|
  | `lib/adapter.sh` | T2: two `KA_KEYS` rows | T1: five rows as one block right after `EVIDENCE_DOCUMENTED`, and the `SKILL_STATUS` default |
  | `tests/fixtures/kit-info-defaults.tsv`, `-full.tsv` | T2: two lines each | T1: five lines each, right after `EVIDENCE_DOCUMENTED`; `SKILL_STATUS` in defaults only |
  | `tests/mocks/web/kit/adapter.conf` | T2: appends `E2E_FRAMEWORK_DIRS` | T1: appends five lines at the end |
  | `tests/mocks/web/kit/` | T2: new `e2e/mockwright.conf` | T1: new `onboard-steps.md` |
  | `tests/mocks/workspace/kit/adapter.conf` | T2: appends `E2E_FRAMEWORK=bats` | nothing |
  | `bin/kit-info` | T3: header, `slots`, health, dispatch | T2: `render_value` and the name check in `cmd_render` only |
  | `ADAPTER.md` | T3: `### Capability slots`, `### Repo config keys`, two rows | T1: the rows and a `### Pipeline templates` table; T2: `## Skills and rules` |
  | `README.md` | nothing | T7: the layout block and "What it holds" |
  | `AGENTS.md` | T3: the `kit-info` help range | nothing |
- **Rules for every task** (from the journal):
  - Write templates and tests with the file tools (Write/Edit), never a heredoc on a command line. They name `git
    push`, `.env` files and `kit-status mark`, which the session's guards scan for. Commit subjects don't name those
    either. A grep pattern on a command line mustn't name a cloud provider or the git flag that skips hooks.
  - Each new `tests/test-*.sh` sources `tests/lib.sh`, is executable, and shows `100755` in `git ls-files -s` before
    the commit.
  - Run `shellcheck -x -S style` on each shell file you touch, and grep your files for `[0-9]{12}` (test-clean
    refuses twelve-digit runs).
  - Capture output first, then grep (`pipefail`). Tests call `kit-info` from `$CORE/bin` (`tests/lib.sh` puts it
    first on PATH) and need no git history. They never read the web kit's repo: they pin the text they port.
  - Synthetic tool names only in mocks (`mock-check-tools`, `mocktest`). No mock value names an e2e framework,
    because R10 checks that the web mock's test-writer names none.
- **Words the template sources must not hold** (R8, design.md "Words a template must not hold"): every test greps
  its own template sources with `grep -niwE` over that list, and for the paths `docs/specs`, `docs/proposals`,
  `\.kit/`, `\.agent/(review|evidence)/` and `change-report\.md`. It also checks for the D-18 names and the
  literal-slash-command ERE `(^|[^A-Za-z0-9_{}.-])/(spec|ship|verify|onboard|status)\b`. For capability-slots T8
  (S3b), the sources also hold no whole-word `playwright|hurl|bats|maestro` outside a line that uses
  `{{E2E_FRAMEWORK}}`.
- **The three adapters every render test uses** (R4): the web mock, the workspace mock, and `$WORK/webe2e/kit/`, a
  copy of `tests/mocks/web/kit/` with `E2E_FRAMEWORK=playwright` appended. Each template must render with exit 0, a
  non-empty output and no `{{` left.

## Tasks

### T1: The five pipeline keys and the status skill's default
- `goal`: register `TEST_STACK_HINTS`, `WORKTREE_DEPS_NOTE`, `REVIEW_CHECKS`, `ONBOARD_STEPS_FILE` and
  `TOOLS_CHECK_CMD`, change `SKILL_STATUS`'s default to `kit-status` (D-4), and add their docs rows, mock values
  and D-5 fixture lines
- `requirements`: R27, R28; core-workflow D-4, D-5
- `size`: M (about 150 lines: 5 rows and 1 changed in `KA_KEYS`, 5 mock lines, a mock steps file of about 8 lines,
  10 fixture lines and 1 changed, about 12 in ADAPTER.md, and a test of about 110)
- `milestones`: none
- `verify`: `bash tests/test-pipeline-keys.sh && agent-verify fast`
- `owns`:
  - tests (test-writer):
    - `tests/test-pipeline-keys.sh` (new). With no adapter: each key exists with its kind (`s`, but `REVIEW_CHECKS`
      is `a`) and a description. The defaults are empty for `TEST_STACK_HINTS`, `WORKTREE_DEPS_NOTE` and
      `ONBOARD_STEPS_FILE`, and `REVIEW_CHECKS` is design.md's seven items in its order, none with a comma.
      `SKILL_STATUS` gives `kit-status`. `TOOLS_CHECK_CMD` exists, kind `s`, with no pinned default (see Open
      questions). With the web mock, each value reads back, and `REVIEW_CHECKS` is the seven items followed by the
      mock's item. With the workspace mock, the five are at their defaults. On a `$WORK` copy of each mock,
      `kit-info health --no-verify` prints no `WARN adapter unknown key` line naming any of the five (R28). ADAPTER.md
      has a `| \`<KEY>\` |` row for each key, and `SKILL_STATUS`'s row says `kit-status`;
    - `tests/mocks/web/kit/adapter.conf`: append `TEST_STACK_HINTS=mocktest or mockunit; mockprop for properties`,
      `WORKTREE_DEPS_NOTE=In a worktree, fast links the main checkout's mock_deps on first run (same lockfile).`,
      `REVIEW_CHECKS=mock bundle leaks`, `ONBOARD_STEPS_FILE=@KIT@/kit/onboard-steps.md` and
      `TOOLS_CHECK_CMD=mock-check-tools` (D-1: additions only);
    - `tests/mocks/web/kit/onboard-steps.md` (new, synthetic): a few steps that name made-up tools only;
    - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`: five lines each, right after
      the `EVIDENCE_DOCUMENTED` line, in the order above, with their default values (`REVIEW_CHECKS` as the seven
      items joined by ` ;; `, `TOOLS_CHECK_CMD` empty). In the defaults file, the `SKILL_STATUS` line becomes
      `kit-status`. The full kit's adapter is inside the locked `tests/test-kit-info.sh`, so its lines carry the
      defaults too.
  - code (implementer):
    - `lib/adapter.sh`: the five rows, as one block right after `EVIDENCE_DOCUMENTED`, in the fixtures' order. The
      `SKILL_STATUS` row's default becomes `kit-status`;
    - `ADAPTER.md`: the `SKILL_STATUS` row (default `kit-status`, the name of the CLI whose output it explains; the
      "pick another" note goes). Add a `### Pipeline templates` table after `### Reviews` with the five rows, from
      design.md's "Adapter keys" table (what each is, its default, that it's read at render time and by no hook).
- `deps` (must merge first): none in this spec. Cross-spec: capability-slots T2 and T3, which edit the same
  `lib/adapter.sh`, fixtures, web mock and ADAPTER.md.
- `risk`: medium. `lib/adapter.sh` and `ADAPTER.md` are risk paths (`adapter`). A fixture line out of `KA_KEYS` order
  fails the locked `tests/test-kit-info.sh`. The `SKILL_STATUS` default changes the installed name of the core's
  status skill in any kit that doesn't set it. The web kit sets `web-status`, and `test-contract.sh:76` reads the web
  mock's `mw-status`, unchanged.

### T2: The derived render values
- `goal`: `kit-info render` fills `{{REVIEW_PATH}}` and `{{EVIDENCE_PATH}}` (the first item of `REVIEW_PATHS` and
  `EVIDENCE_PATHS`), and `{{DENY_COMMANDS_FILE}}` and `{{ALLOW_COMMANDS_FILE}}` (`<directory of ENABLE_MARKER>/deny-commands`
  and `/allow-commands`, or just the name when the marker has no directory). None of the four is settable in an
  adapter. ADAPTER.md's "Skills and rules" says so.
- `requirements`: R21 (the derived paths), R23, R29
- `size`: M (about 110 lines: about 15 in `bin/kit-info`, about 12 in ADAPTER.md, a test of about 85)
- `milestones`: none
- `verify`: `bash tests/test-pipeline-render.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-pipeline-render.sh` (new). The cases:
    - with the web mock, a scratch template renders `{{REVIEW_PATH}}` as `.agent/review/{branch}.md`,
      `{{EVIDENCE_PATH}}` as `.agent/evidence/{branch}.md`, and `{{DENY_COMMANDS_FILE}}` and
      `{{ALLOW_COMMANDS_FILE}}` as `.kit/deny-commands` and `.kit/allow-commands`. With the workspace mock, the last
      two are `.wskit/…`;
    - a scratch adapter with two `REVIEW_PATHS` and two `EVIDENCE_PATHS` lines renders the first of each. One with
      `ENABLE_MARKER=kit.on` renders `deny-commands` and `allow-commands`. `{{?EVIDENCE_PATH}}` keeps its line;
    - the derived policy path matches `kit_config_dir` (`lib/kit-common.sh:35`) for the same marker, relative to the
      root;
    - a scratch `adapter.conf` naming `EVIDENCE_PATH`, `REVIEW_PATH`, `DENY_COMMANDS_FILE` or `ALLOW_COMMANDS_FILE`
      gets a `WARN adapter unknown key` line for it from `kit-info health --no-verify`, and the render still prints
      the derived value (R23);
    - `{{NO_SUCH_KEY}}`, inline and as `{{?NO_SUCH_KEY}}`, still exits 2 and names the key (R29).
  - code (implementer):
    - `bin/kit-info`: four cases in `render_value` (`:301`), and the two name checks in `cmd_render` (`:317`, `:329`)
      accepting exactly those four as well as `CORE_VERSION` and `WORKSPACE`. One small helper for the check is
      fine. Nothing else in the file: the header and its range are capability-slots T3's;
    - `ADAPTER.md`, `## Skills and rules` only:
      - `agents/*.md` and `rules/WORKFLOW-RULES.md` are templates too;
      - the four derived values, and that a kit can't set them;
      - a template's rendered `name:` is the name it's installed under.
- `deps` (must merge first): T1 (ADAPTER.md). Cross-spec: capability-slots T3 (`bin/kit-info`).
- `risk`: medium. `bin/kit-info` serves every kit's installer and health check. The name check must widen by exactly
  four names, and R29 must still refuse every other unknown key. Render runs at install, not in a hook, so a
  subshell per value is acceptable.

### T3: The workflow rules
- `goal`: `rules/WORKFLOW-RULES.md`, the generic halves of the web kit's rules: the definition of done; production,
  data and secrets; monorepos; how work flows. Browser testing stays in the web kit.
- `requirements`: R3, R4, R7 and R8 (for this file), R21, R24 (its part)
- `size`: M (about 145 lines: a template of about 45, a test of about 100)
- `milestones`: none
- `verify`: `bash tests/test-pipeline-rules.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-pipeline-rules.sh` (new). The cases:
    - it renders under the three adapters (R4);
    - the header names `mock-web-kit` and `.kit/mock.conf` (web), and `mock-workspace-kit` and `.wskit/kit.conf`
      (workspace);
    - the four sections are there and "Browser testing" isn't. The zsh `bash -c` sentence is gone, and so is any
      `test:e2e` and the MCP;
    - "How work flows" names every agent and skill by its rendered value: `mw-planner` and `/mw-status` on the web
      mock; `ws-planner`, `test-writer` and `/ws-status` on the workspace mock. The text says "opens the PR" (web) and
      "opens the CR" (workspace);
    - the definition of done has `mock-verify fast` and `mock-verify full` (web), and `ws-verify quick` and
      `ws-verify release` (workspace). `mock-verify e2e` is named with `kit-info slots e2e`;
    - on the web mock there's `mock-verify diff` and a client-exposed line naming `MOCKPUB`. On the workspace mock
      there's no `diff` command, "This kit has no change report" is there, and there's no client-exposed line (R24);
    - the Monorepos section matches the web kit's `WEB-RULES.md:47-49`, pinned in the test as text, with
      `agent-verify` read as the rendered `VERIFY_CMD` (`mock-verify`, `ws-verify`);
    - the source passes the word, path, D-18 and slash-command greps above (R7, R8).
  - code (implementer): `rules/WORKFLOW-RULES.md` (new), per design.md's "WORKFLOW-RULES" list.
- `deps` (must merge first): none. It names only keys on main today.
- `risk`: medium. `rules/` is a risk path (`rules`). These are the rules every kit loads. The production, data and
  secrets rules must move unweakened. A key may only add a sentence (the client-exposed prefixes).

### T4: The five agent templates
- `goal`: `agents/planner.md`, `agents/test-writer.md`, `agents/implementer.md`, `agents/reviewer.md` and
  `agents/verifier.md`, per design.md's "What each template changes" and capability-slots design §7's e2e text
- `requirements`: R1, R4, R6, R7, R8, R9-R14, R16 (verifier), R18, R19, R20 (planner, reviewer, verifier), R21,
  R23, R24 (reviewer, verifier); capability-slots R32-R35 as wording
- `size`: L (about 340 lines: templates of about 170, a test of about 170). Not split: the lead fixed the ids, and
  capability-slots T8 depends on this id for all of `agents/`.
- `milestones`: none
- `verify`: `bash tests/test-pipeline-agents.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-pipeline-agents.sh` (new). The cases:
    - **R4, R6, frontmatter.**
      - All five render under the three adapters. Each starts `---`, then `name:`: `mw-planner` … `mw-verifier`
        on the web mock; `ws-planner`, `test-writer`, `ws-implementer`, `reviewer` and `verifier` on the workspace
        mock;
      - `model:` and `tools:` are kept. The test-writer and implementer have `isolation: worktree`, and their
        `skills:` names `verify`, the rendered `SKILL_VERIFY`.
    - **R9.** Planner, test-writer and verifier hold `kit-info slots e2e` and "wins over the kit's default".
    - **R10.**
      - The test-writer names `playwright` in the webe2e render and `bats` in the workspace render, on the line
        with "This kit's default is";
      - the web mock's test-writer holds no whole-word `playwright`, `mockwright`, `bats`, `hurl` or `maestro`.
    - **R11, R12.**
      - The planner holds `## Needs attention`, the literal `e2e: no framework chosen` and `## Open questions` as
        separate headings, and says it files a decision in the repo log when none is open;
      - for `none` it says to quote the slot's reason in plan.md.
    - **R13.** The test-writer says not to pick a framework and to "name the missing e2e test".
    - **R14.** The verifier holds `mock-verify e2e`, `e2e: no framework chosen` with `NEEDS ATTENTION`, and quoting
      the reason for `none`.
    - **R16.** The verifier says "CORE-RULES.md's step format", and any step list in it passes `steps_lint`
      (`lib/steps.sh`).
    - **R18.** The test-writer and implementer say "the lead writes the steps".
    - **R19, R20.** These exact strings:
      - test-writer: `test(<task-id>): <summary>`; implementer: `feat(<task-id>): <summary>`;
      - planner: `| id | size | deps | milestones | goal |` and `kit-status set <slug> phase planned`;
      - reviewer: `approve`, `fix-needed`, `spec-question`, `- [confirmed]` and `- [dropped]`;
      - verifier: `READY`, `READY — NEEDS ATTENTION:`, `NOT READY:`, `kit-status set` with `link`, and `phase verified`.
    - **R21, R23.**
      - The reviewer and verifier render `.agent/review/{branch}.md`, the verifier `.agent/evidence/{branch}.md`;
      - `{branch}` is explained as `ship/<slug>` (web) or `feature/<slug>` (workspace);
      - the planner and test-writer have `docs/specs/<slug>/` (web) or `specs/<slug>/` (workspace), and the
        implementer has `docs/proposals/<task-id>.md`.
    - **R24.** On the workspace mock, the reviewer and verifier have no `diff` command, and "This kit has no change
      report" is there. On the web mock, `mock-verify diff` is there.
    - **Kit lines.**
      - "In this kit that's usually" with the mock's `TEST_STACK_HINTS`, and the mock's `WORKTREE_DEPS_NOTE`, on the
        web mock only;
      - the reviewer's "Look for:" holds the seven defaults and `mock bundle leaks` (web);
      - the planner's workspace line ("each `owns` path starts with its repo's directory") on the workspace mock only.
    - **Sources.** The word, path, D-18, slash-command and capability-slots T8 greps above.
  - code (implementer): the five `agents/*.md` (new). Use design.md's lines, and capability-slots §7 for the
    planner, test-writer and verifier e2e text. Use the phrases above word for word. Repros go beside
    `{{REVIEW_PATH}}`. Codex and each `model:` stay literal.
- `deps` (must merge first): T1 and T2 for the keys and derived values. Cross-spec: capability-slots T2
  (`E2E_FRAMEWORK`), and T3 for the workspace mock's value being on the branch.
- `risk`: medium. Every kit's agents read these. R19 and R20's strings feed `kit-status --check` and Hawthorne's plan
  reader, so a changed subject or column loses tasks silently. capability-slots T8 (S3b) tests this id's output
  tomorrow.

### T5: The spec, verify and formal-model skills
- `goal`: `skills/spec/SKILL.md`, `skills/verify/SKILL.md` and `skills/formal-model/SKILL.md`, per design.md
- `requirements`: R2, R4, R6, R7, R8, R9 (verify), R16 (spec), R20 (spec), R21, R24 (verify)
- `size`: L (about 235 lines: templates of about 125, a test of about 110). Not split: the ids are fixed, and the
  three skills share one test's render setup.
- `milestones`: none
- `verify`: `bash tests/test-pipeline-skills.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-pipeline-skills.sh` (new). The cases:
    - **R4, R6.** All three render under the three adapters. `name:` is `mw-spec`, `verify` and `formal-model` (web),
      and `spec`, `verify` and `formal-model` (workspace). The headings are `# /mw-spec <feature or bug>` and so on.
    - **spec.**
      - It has `docs/specs/<slug>/` (web) or `specs/<slug>/` (workspace);
      - it says "CORE-RULES.md's step format", and any step list in it passes `steps_lint` (R16);
      - R20: the `## Milestones` table and a task line starting `- [ ] T1:`;
      - it says "some editors do", has no "Kiro", and keeps `/formal-model`.
    - **verify.**
      - The mode table has `fast`/`full` (web) or `quick`/`release` (workspace), `e2e [filter]` and `paths`;
      - the `diff` row and `.agent/change-report.md` appear only on the web mock. The workspace mock has "This kit
        has no change report" (R24);
      - it holds `kit-info slots e2e` and "wins over the kit's default" (R9), and the rendered `AGENT_VERIFIER`
        (`mw-verifier` / `verifier`);
      - it points to CORE-RULES.md for the never-loosen list and holds no `eslint`.
    - **formal-model.** It has `mock-verify formal <area>` and "of a system".
    - **Sources.** The word, path, D-18 and slash-command greps above.
  - code (implementer): the three `SKILL.md` files (new).
- `deps` (must merge first): none. They name only keys on main today.
- `risk`: low-medium. These are prompts, not code. The verify skill is what agents read about done, so it must keep
  core-verify's modes, config names and messages exactly as design.md lists them.

### T6: The ship and onboard skills
- `goal`: `skills/ship/SKILL.md`, and `skills/onboard/SKILL.md` with onboarding's generic half only (design.md
  "Onboarding: what stays in the web kit"), including the e2e step (R15, D-13: A)
- `requirements`: R2, R4, R6, R7, R8, R9 (onboard), R15, R16 (ship, onboard), R17, R21, R22, R24 (ship), R25, R26
- `size`: L (about 320 lines: templates of about 170, a test of about 150). Not split: the ids are fixed, and
  capability-slots T8 depends on this id for onboard.
- `milestones`: none
- `verify`: `bash tests/test-pipeline-ship.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-pipeline-ship.sh` (new). The cases:
    - **R4, R6.** Both render under the three adapters. `name:` is `mw-ship` and `onboard` (web), and `ws-ship` and
      `onboard` (workspace). The heading is `# /mw-ship <spec slug>`, with "(otherwise /mw-spec)".
    - **ship.**
      - It has `ship/<slug>` (web) or `feature/<slug>` (workspace), the agents by key, and `docs/proposals/`;
      - R22: `.agent/evidence/{branch}.md` is the only evidence path it names;
      - R16: it says "CORE-RULES.md's step format", it holds at least one step list, and every list passes
        `steps_lint`. The push, open-the-PR (web) or CR (workspace) and `kit-status mark` commands are steps;
      - R17: the cleanup is one step whose block is a single `bash <path>` line, called an action script, and the
        sandbox reason stays (`git worktree remove/prune`);
      - the `kit-metrics log` step is there (`METRICS_FILE` has a default);
      - R24: on the workspace mock there's no `diff` command and "This kit has no change report" is there; on the web
        mock, `mock-verify diff` is;
      - R25: on the workspace mock, "in each repo" covers the clean tree, the branch, the merges and the cleanup.
        It's not on the web mock.
    - **onboard.**
      - "This kit adds steps: read" with the web mock's `onboard-steps.md` path, on the web mock only (R26);
      - `mock-check-tools` on the web mock, with the install-command line in its place on the workspace mock;
      - `run mock-enable` / `run wsctl enable`, and `.kit/deny-commands` with `.kit/allow-commands` (web) or `.wskit/…`
        (workspace);
      - R15:
        - the step runs `kit-info slots suggest e2e`;
        - it says to write `E2E_FRAMEWORK=` only when the slot is filled by the kit's default and the suggestion
          agrees;
        - otherwise it files `kit-info slots brief e2e` with `kit-status decision add repo --file` and `--by onboard`.
      - R9: it holds `kit-info slots e2e` and "wins over the kit's default";
      - the `{{?E2E_FRAMEWORK}}` kit-default line, as capability-slots §7 has it, is in the webe2e and workspace
        renders only;
      - `mock-verify full --all`, `/decide repo`, and "CORE-RULES.md's step format", with any step list passing
        `steps_lint` (R16).
    - **Sources.** The word, path, D-18, slash-command and capability-slots T8 greps above.
  - code (implementer): `skills/ship/SKILL.md` and `skills/onboard/SKILL.md` (new). The web kit's steps 8 (the
    migration from an earlier kit) and the stack's file names stay out.
- `deps` (must merge first): T1 (`ONBOARD_STEPS_FILE`, `TOOLS_CHECK_CMD`, the mock's steps file) and T2
  (`EVIDENCE_PATH`, `DENY_COMMANDS_FILE`, `ALLOW_COMMANDS_FILE`). Cross-spec: capability-slots T2 (`E2E_FRAMEWORK`).
- `risk`: medium. The ship hand-off is what the user pastes: push, mark and cleanup. Onboard writes a repo's config,
  and D-13 lets it write `E2E_FRAMEWORK` without asking only when the default and the detection agree.
  capability-slots T8 (S3b) tests onboard tomorrow.

### T7: The cross-template checks and the README
- `goal`: one test over all eleven templates (render, the key table both ways, names, the D-18 and slash-command
  greps, the forbidden words), and README.md's layout block and "What it holds" gaining `agents/`, the five skills
  and WORKFLOW-RULES
- `requirements`: R4, R5, R6, R7, R8 across all templates; S3a exit criteria 2-4 for this spec
- `size`: M (about 160 lines: about 15 in README.md, a test of about 145)
- `milestones`: none
- `verify`: `bash tests/test-pipeline.sh && agent-verify fast`. fast runs `tests/run.sh`, which covers T3-T6 together
  and `tests/test-clean.sh`
- `owns`:
  - tests (test-writer): `tests/test-pipeline.sh` (new). The cases:
    - **Layout.** The eleven layout files exist, and `agents/` holds no other `.md`.
    - **R4.** Every template renders under the three adapters, with no `{{` left. This is the stage's "no unknown
      `{{KEY}}`" criterion.
    - **R5.** The keys the eleven sources name, as `{{KEY}}`, `{{?KEY}}` or `{{!KEY}}`, equal design.md's 34-key
      table exactly, both ways. The table is pinned in the test.
    - **R6.** Every `name:` against each mock's values.
    - **R7.**
      - The campaign's D-18 grep over `bin lib hooks skills templates rules` prints nothing. This is the stage's
        criterion;
      - the same grep over `agents` prints nothing;
      - the slash-command ERE over `agents skills templates rules` prints nothing.
    - **R8.** The word and path greps over the eleven sources.
    - **README.** README.md names `agents/`, the five skills and `WORKFLOW-RULES.md`.
  - code (implementer): `README.md`, the layout block (an `agents/` line, plus the `skills/` and `rules/` lines) and
    one "What it holds" bullet. Nothing else.
- `deps` (must merge first): T3, T4, T5, T6. Cross-spec: capability-slots T2 (the renders need `E2E_FRAMEWORK`).
- `risk`: low-medium. README is docs. The test pins the key table, so a later rename of a template key fails it
  loudly (R5, R29), and with D-1 that change needs the user. No later campaign task renames one: core-install T10
  changes only `TOOLS_CHECK_CMD`'s default, and capability-slots T8 only adds a test.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | - | Five pipeline keys and the kit-status default |
| T2 | M | T1 | - | Derived render values REVIEW_PATH, EVIDENCE_PATH, DENY and ALLOW files |
| T3 | M | - | - | WORKFLOW-RULES template |
| T4 | L | T1,T2 | - | Five agent templates |
| T5 | L | - | - | Spec, verify and formal-model skills |
| T6 | L | T1,T2 | - | Ship and onboard skills |
| T7 | M | T3,T4,T5,T6 | - | Cross-template checks and README |

## DAG

capability-slots T1-T3 run first in the night (dashed: cross-spec, not in the Task index).

```mermaid
graph TD
  subgraph capability-slots
    CS1[CS T1 test: slots] --> CS2[CS T2 registry and keys] --> CS3[CS T3 kit-info slots]
  end
  CS2 -.-> T1
  CS3 -.-> T1
  CS3 -.-> T2
  CS2 -.-> T4
  CS2 -.-> T6
  CS2 -.-> T7
  T1[T1 keys] --> T2[T2 derived values]
  T1 --> T4[T4 agents]
  T2 --> T4
  T1 --> T6[T6 ship, onboard]
  T2 --> T6
  T3[T3 WORKFLOW-RULES] --> T7[T7 cross-template test, README]
  T4 --> T7
  T5[T5 spec, verify, formal-model] --> T7
  T6 --> T7
  T4 -.-> CS8[CS T8, S3b]
  T6 -.-> CS8
```
