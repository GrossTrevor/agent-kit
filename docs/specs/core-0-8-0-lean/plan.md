# core-0-8-0-lean: plan

IA-8, C-43, B-54 and B-102 (backlog B-9, B-11, B-54, B-102) and review r2's four findings on S4 (core-0-8-0-review
D-3 C), for Moab campaign core-0-8-0's stage S5: one unattended Hawthorne night, 10 h budget, one foreground task at a
time (roadmap-1-0 D-5 A). Branch `ship/core-0-8-0-s5-core-0-8-0-lean`, cut from main at `56b6df0` (the approved
spec). Inputs: requirements.md (R1-R20, milestones M1 and M2), design.md (§1-§8), tasks.md (T1-T11), pinned-text.md,
campaign.md (S5's exit criteria). `kit-status decision list core-0-8-0-lean` has D-1 and D-2 (decided); none of the repo log's
(D-1 to D-9, all decided) bears on this spec. core-0-8-0-review D-1 B and D-3 C are this spec's inputs, and D-2
revisits one clause of D-1 B on a new fact.

**By day:** T2 is committed (`e07fce8`). T1 is the user's locked edit, `.agent/actions/11-s5-t1-locked.sh`, which
applies `.agent/actions/11-s5/t1-locked.patch` and commits it as `test(T1)`, before the stage is prepared. **The night
runs T4, T6, T8, T11 and T9**: each of the first four folds tasks.md's test task into its implementation task (Needs
attention 1), so its test-writer commits `test(<id>)` and its implementer `feat(<id>)`.

Every line reference below is to `e07fce8`, or to a scratch copy of it with T1's patch applied (`git archive` into a
scratch directory, no git history): 337 files under `tests/`, 330 of them `tests/test-*.sh`.

## Decisions

All decided before the night; `kit-status decision list core-0-8-0-lean` has them.
- **Reviewer step 7's wording (the planner's brief 1):** the lead kept "(`kind` `review`)." whole and made the
  advisory clause its own sentence (`ca9ef7b`, pinned-text.md), so `tests/test-review-keys-0-8-0.sh:107` (R16) still
  matches. Same meaning; no further locked file. No brief filed: it changed no requirement.
- **D-1 A:** T1 also changes `rules/WORKFLOW-RULES.md:34` to "Small tasks ({{TASK_SIZE_NOTE}})" and adds the key to
  `tests/test-pipeline-rules.sh:176-178`'s list, which pins the file's key set. No night task owns WORKFLOW-RULES.md.
- **D-2 B:** R13's workspace WARN is deferred (backlog B-105): the workspace mock is exactly the case it warns, and two
  locked tests compare health output whole. T6 ships R12's ADAPTER.md and MIGRATION.md guidance only, and adds no line
  to `kit-info health` for `SECOND_OPINION_CMD`.

## Needs attention

1. **Test tasks are folded into their implementation tasks.** Hawthorne runs the test-writer and then the implementer
   for every plan task, merges it, and runs the task's verify line plus `agent-verify fast` on the ship branch
   (`skills/hawthorne/SKILL.md:120-140`). tasks.md's T3, T5, T7 and T10 add tests that fail until T4, T6, T8 and T11
   land, so alone each would fail, retry and park. As in S4's plan (Needs attention 12 there), they fold: T4 = tasks.md
   T3+T4, T6 = T5+T6, T8 = T7+T8, T11 = T10+T11. The index's `tasks.md` column maps them.
2. **The branch is red until T1 lands.** `agent-verify fast` at `e07fce8` ended `VERIFY fast: FAIL — at "extra:
   tests/run.sh"` (328 of 331): `tests/test-kit-info.sh` and `tests/test-steps-docs.sh` need T1's fixture lines, and
   `tests/test-hawthorne-guard-r6-0-6-2.sh`'s 3 s control was load from a second run at the same time. T1 clears the
   first two (Recount).
3. **`agent-verify fast` takes about 15 minutes here** (AGENTS.md), past the 600 s foreground limit: start it with
   `run_in_background` and wait for the notification. The verify lines below leave it out: Hawthorne's step 5 runs
   `fast` after each verify line (S4's plan did the same), which saves about 15 minutes a task. Two agent-verify runs never share a checkout.
4. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`agent-verify e2e`, `npx playwright
   test`: UI journeys and HTTP endpoints). This spec changes agent text, `kit-info health`, `kit-info result-check`,
   `agent-verify`'s result writer and docs (design.md: "Command-line tools and text only"). No UI journey or HTTP
   endpoint changes. Each new test drives `$CORE/bin/kit-info` or a sourced `lib/verify/run.sh` end to end on scratch
   copies of both mocks.
5. **T9's test-file list:** `git diff --name-only main...HEAD -- tests/` (the merge-base, `56b6df0` today, which is
   tasks.md's "stage's merge-base"). `main...HEAD` stays right if Moab's preflight merges main into the stage branch.
   It lists T1's locked edits (two test files, three fixtures) beside the four new test files; release-notes.md names
   both groups separately. Recheck it after every fix round.
6. **What the code must keep (pre-scan constraints), for T6 and T11:**
   - **Health prints nothing for a valid `TASK_SIZE_NOTE`** (no PASS line): `tests/test-kit-health-precommit.sh:968-1018`
     compares health on both mocks with a pinned `kit-info`, and `tests/test-review-keys-0-8-0.sh:338-356` compares
     whole outputs. The check is a new function beside `health_second_opinion` (`bin/kit-info:839-866`), called next to
     it (`:639`), reading with `ka_val` (no subshell per key). One `hline FAIL adapter "TASK_SIZE_NOTE …"` line per bad
     value, saying why.
   - **R19 (`lib/result/check.jq:11-24`, `badrefs`):** today `#/$defs/step/properties` passes (it names an object). The
     fix decodes `~1` and `~0` in the one segment after `#/$defs/` and requires a key of `$defs`; the locked cases in
     `tests/test-review-fixes-0-8-0.sh:31-51` (typo, remote, `#/$defs/step/type`, `#/properties/steps` exit 2 naming the
     `$ref`, with no problem line; `#/$defs/step` still checks) must keep passing.
   - **R20 (`bin/kit-info:1079-1100`, `cmd_result_check`):** jq 1.8.1 here accepts `01`, `+1`, `1.`, `.5` and `-01`
     (checked). The single pass replaces the bare-word scan at `:1085-1088` and keeps its message, "isn't one JSON
     document", and exit 2 for bare `Infinity`, `-Infinity` and `NaN` (`tests/test-review-fixes-0-8-0.sh:115-126`).
     Valid forms stay accepted: `-0`, `0`, `1e5`, `1E+2`, `0.5e-3`, `-1.5`. T10 pins both sides.
   - **R17 (`lib/verify/run.sh:28-32`, `av_json`):** a bash string can't hold NUL, so a label can hold 0x01-0x1f, not
     0x00. T10 tests those 31; R17's "any control character below 0x20" is met for every label a run can have.
   - **R18 (`av_result`, `run.sh:39-55`):** only the summary's control characters become spaces; the label in `steps`
     comes back whole (R17). stdout, stderr and exit are unchanged (the control-copy comparison of
     `tests/test-verify-result-0-8-0.sh`, R15 there).
7. **Words the run's guard refuses on a command line** (CLAUDE.local.md): an env file's name, a path into `.kit/`, git's
   hook-skipping flag, the user's Moab commands, a cloud provider's name, and the Claude CLI's bare name as an argument.
   Tests write scratch adapters and `.kit/` or `.wskit/` files from inside the test script; no verify line below holds
   any of these words.
8. **Backlog, filed by the lead at planning:** B-105 (R13's WARN, D-2 B), B-106 (R17's NUL, a `limit`). T9 lists both
   under Known limits.

## Locked-file pre-scan (campaign core-0-7-0 D-7 A, recounted for this stage)

`PROTECTED_TESTS` locks every `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh`; the run's
test guard locks `tests/*`. None of the four new test files exists yet. No night task owns a locked test, fixture,
render sum, existing mock line, or `agents/*.md` or `skills/*/SKILL.md` source.

Run on the scratch copy (T1 applied):
- `tests/test-review-keys-0-8-0.sh`: 8 of 287 (R16) failed from T1's first patch: fixed by the reworded step 7.
  A trial WARN failed 7 more; R13 is deferred (D-2 B).
- `tests/test-kit-health-precommit.sh`: 2 of 181 fail with a trial WARN (D-2 B).
- `tests/test-pipeline-rules.sh`: 1 of 133 failed with `{{TASK_SIZE_NOTE}}` in WORKFLOW-RULES: T1 edits its list (D-1 A).
- the whole `tests/run.sh`: see "Recount" at the end.

Read, per task:
- **T4 (`lib/result/schema.json`, ADAPTER.md):** `tests/test-result-schema-0-8-0.sh:125` compares `result-schema`
  with the file itself, and mutates with `maybe` (`:208`, `:391`), not `advisory`. No test pins ADAPTER.md's
  Results wording (`:312-314`).
- **T6 (`bin/kit-info` health, ADAPTER.md, MIGRATION.md):** Needs attention 6, D-1 and D-2.
  `tests/test-migration.sh` checks MIGRATION.md's key rows against `KA_KEYS` (the defaults column; a longer
  description is fine). `tests/test-kit-info.sh:117`: no adapter FAIL on a well-formed adapter.
- **T8 (`rules/CORE-RULES.md`):** `tests/test-steps-docs.sh:94-98` (Copy-ready steps between Decision briefs and
  Unattended runs; at most 330 words, which ends at the next `## `), `:117` (steps_lint over the whole file: the new
  section holds no fence and no `**Step` line); `tests/test-core-rules-backlog.sh` (Backlog last, Background work first
  after Status); `tests/test-core-rules-background.sh`; `tests/test-hawthorne-session-env.sh:140-150` (Unattended runs
  after Decision briefs); `tests/test-kit-info-tidy-review-fixes.sh:143-154` (Background work's size). A section
  between Copy-ready steps and Unattended runs keeps all of them. No `{{` (CORE-RULES is rendered).
- **T11 (`lib/verify/run.sh`, `lib/result/check.jq`, `bin/kit-info` `cmd_result_check`):** Needs attention 6.
  `tests/test-verify-result-0-8-0.sh` (R13-R15, the control copy), `tests/test-review-fixes-0-8-0.sh`,
  `tests/test-result-schema-0-8-0.sh`. The harnesses that source `lib/verify/*.sh` under `set -u` (S4's plan, Needs
  attention 8) still apply: read only `MODE` and `LOGDIR` at top level, every other variable as `${X:-}`.
  `tests/run.sh:35` shellchecks `lib/*/*.sh`.
- **T9:** docs under `docs/specs/` only; `tests/test-release-files.sh` checks that `docs/specs/` isn't shipped.

## Every task

- A new test file:
  - is mode 100755 (`git ls-files -s` after `git add`);
  - is `shellcheck -x -S style` clean from the repo root under 0.11 (SC2329 split from SC2317; SC2154 flags names set by
    `printf -v`);
  - passes `bash tests/test-clean.sh`: no run of twelve digits (write `touch -d @<epoch>`), email addresses only at
    `@example.com`, `@example.org` or `@example.invalid`;
  - needs no git history beyond scratch repos it builds in `$WORK`, and measures no time.
- Tests source `tests/lib.sh`, run under its scratch `HOME`, call the core by path (`$CORE/bin/kit-info`,
  `$CORE/bin/agent-verify`), cover both mocks copied to `$WORK`, and put stubs first on PATH for semgrep, gitleaks, bwrap,
  codex and claude (plus node and make, the mocks' `REQUIRED_TOOLS`, where health runs). A scratch adapter replaces the
  web mock's key line rather than appending a second one. Capture output first, then grep (`pipefail`); never read a loop
  from `< <(cmd)` where empty would look like success. Synthetic data only. Properties use a fixed seed, print it on
  failure, and run at least 200 cases.
- A test file, once committed, is locked: a wrong test gets a new file, never an edit or a `git reset`.
- Before committing: the task's verify line, then its "locked tests to run".
- Git: one git command per Bash call; commit named paths only, never `-A` or `.`. Subjects `test(Tn): …`, `feat(Tn): …`,
  `docs(Tn): …`. Commit before reporting. Never resume a subagent with `SendMessage`.
- In a worktree, `tests/test-clean.sh` scans untracked files too (`.agent/` logs included).

## Tasks

### T1: The user's locked edits (by the user, today; done once `test(T1)` is committed)
- verify: `bash tests/test-pipeline-agents.sh && bash tests/test-pipeline-skills.sh && bash tests/test-pipeline.sh && bash tests/test-pipeline-isolation.sh && bash tests/test-kit-info.sh && bash tests/test-review-keys-0-8-0.sh && bash tests/test-pipeline-rules.sh && bash tests/test-kit-health-precommit.sh`
- goal: the pinned implementer, planner, reviewer, Hawthorne, Moab and ship text (pinned-text.md), `TASK_SIZE_NOTE` in
  `ADDED_080` of the two key tables that scan the planner, one line in each kit-info fixture, 11 render sums with a
  note, and (D-1 A) WORKFLOW-RULES' line with the key in `tests/test-pipeline-rules.sh`'s list
- requirements: R1, R2, R5, R6, R8, R9, R10, R11, R16
- size: M (13 files, 42 added and 18 removed lines)
- milestones: M1, M2
- owns: `agents/implementer.md`, `agents/planner.md`, `agents/reviewer.md`, `skills/hawthorne/SKILL.md`,
  `skills/moab/SKILL.md`, `skills/ship/SKILL.md`, `rules/WORKFLOW-RULES.md`, `tests/test-pipeline.sh`,
  `tests/test-pipeline-agents.sh`, `tests/test-pipeline-rules.sh`, `tests/fixtures/kit-info-defaults.tsv`,
  `tests/fixtures/kit-info-full.tsv`, `tests/fixtures/render-0.4.0.sha256`
- how: the user runs `.agent/actions/11-s5-t1-locked.sh`. It checks the branch, a clean tree, that `feat(T2)` is on the
  branch and `test(T1)` isn't, applies `.agent/actions/11-s5/t1-locked.patch`, and commits `test(T1): …`.
- deps: T2
- risk: high. Pinned agent and skill text and locked tests, applied attended and recounted (Recount).

### T2: Register `TASK_SIZE_NOTE` (done by day, `e07fce8`)
- verify: `bash tests/test-migration.sh && bash tests/test-steps-docs.sh` (passes once T1 is in)
- goal: `TASK_SIZE_NOTE` in `KA_KEYS` (default `~200 changed lines per task`), its ADAPTER.md and MIGRATION.md rows, and
  the web mock's value
- requirements: R5
- size: S (4 added lines)
- milestones: M1, M2
- owns: `lib/adapter.sh`, `ADAPTER.md`, `MIGRATION.md`, `tests/mocks/web/kit/adapter.conf` (additions)
- deps: none
- risk: medium. The adapter's key list, which every kit reads. Committed: `lib/adapter.sh:124`, `ADAPTER.md:349`,
  `MIGRATION.md:140`, `tests/mocks/web/kit/adapter.conf:83`.

### T4: The advisory status: tests, then the schema and ADAPTER.md's sentence (tasks.md T3 and T4)
- verify: `bash tests/test-result-advisory-0-8-0.sh && bash tests/test-result-schema-0-8-0.sh && bash tests/test-review-fixes-0-8-0.sh && bash tests/test-verify-result-0-8-0.sh`
- goal: the finding's `status` enum becomes `["confirmed", "dropped", "advisory"]`, with no new requirement for
  `advisory`; ADAPTER.md's Results names it
- requirements: R3, R15, R16
- size: M (about 150 test lines, about 5 changed lines of code)
- milestones: M2
- owns: `tests/test-result-advisory-0-8-0.sh` (new; the test-writer), `lib/result/schema.json` (`:58`), `ADAPTER.md`
  (Results, `:312-314`)
- tests (the test-writer, first):
  - a review with one and with several `advisory` findings (status, title, source only; and with the optional fields)
    passes `kit-info result-check` (exit 0);
  - an advisory without `title`, and one without `source`, exits 1 with a problem line at `.findings[<i>].title` or
    `.source`;
  - every example document that `tests/test-result-schema-0-8-0.sh` builds as valid (rebuilt here, not sourced) still
    passes; a `confirmed` without `severity` and a `dropped` without `why` still exit 1;
  - [PROPERTY] at least 200 cases, fixed seed: a valid review plus 1-5 advisory findings with titles and sources drawn
    from printable ASCII and a few multibyte letters stays at exit 0; dropping `title` or `source` from one of them gives
    exit 1 naming that path.
- notes: `lib/result/check.jq` doesn't change (it reads the enum). The `if`/`then` blocks for `confirmed` and `dropped`
  (`schema.json:70-77`) stay as they are. `tests/test-result-schema-0-8-0.sh:125` compares `result-schema` with the
  file itself, and mutates with `maybe`, not `advisory`.
- locked tests to run: `tests/test-clean.sh`
- deps: T1
- risk: medium. An API contract (the result schema); widening only, pinned by R3's last sentence and the locked schema
  test.

### T6: `TASK_SIZE_NOTE`'s health check and B-102's guidance: tests, then code and docs (tasks.md T5 and T6)
- verify: `bash tests/test-lean-keys-0-8-0.sh && bash tests/test-kit-info.sh && bash tests/test-pipeline-rules.sh && bash tests/test-kit-health-precommit.sh && bash tests/test-review-keys-0-8-0.sh`
- goal: R7's FAIL line; R12's sentence in ADAPTER.md's `SECOND_OPINION_CMD` row and MIGRATION.md's 0.8.0 row; the
  renders and pinned text pinned by a new test. No WARN (D-2 B).
- requirements: R1, R2, R5, R6, R7, R8, R9, R10, R11, R12, R14
- size: L (about 240 test lines, about 20 changed lines of code and docs; one test file, can't usefully split)
- milestones: M2
- owns: `tests/test-lean-keys-0-8-0.sh` (new; the test-writer), `bin/kit-info` (health only: a new `health_task_size`
  beside `health_second_opinion`, `:839-866`, one call near `:639`), `ADAPTER.md` (`:347`, the `SECOND_OPINION_CMD`
  row), `MIGRATION.md` (`:138`, the `SECOND_OPINION_CMD` 0.8.0 row)
- tests (the test-writer, first; renders with `$CORE/bin/kit-info render <template> <out>`, `KIT_ADAPTER` on scratch
  copies):
  - **R5, R6:** the planner holds `- ~200 changed lines per task.` once at the default, and the web mock's
    `- ~150 changed lines of code and ~150 of tests per task.`; the workspace planner equals the render of the
    committed adapter with the key written out at its default, byte for byte; WORKFLOW-RULES holds
    `Small tasks (<value>)` once, at the default and the web value;
  - **R14:** [PROPERTY] at least 200 values from the safe alphabet (letters, digits, spaces, `~`, `-`, `,`, `.`, `(`,
    `)`): the planner has exactly one `- <value>.` line and otherwise equals the default render with the default text
    replaced; WORKFLOW-RULES holds `Small tasks (<value>)` once;
  - **R7:** `kit-info health --no-verify` with the key empty, holding `{{`, and holding a backtick: exactly one `FAIL
    adapter TASK_SIZE_NOTE …` line each, exit 1, and otherwise the valid output line for line; both mocks as committed
    and the property's values print no line naming the key;
  - **R12:** ADAPTER.md's `SECOND_OPINION_CMD` row and MIGRATION.md's 0.8.0 row name `<repo>`, `codex -C <repo> review
    --base <base>` and `codex -C * review *`;
  - **pinned text:** R1's, R2's (step 6's bloat exception and step 7's `- [advisory]` line), R8's (step 9, `## Backlog`),
    R9's, R10's and R11's sentences in the renders of both mocks, read by phrase from flattened text.
- notes:
  - R12's sentence: in a multi-repo workspace, set a command naming `<repo>`, such as `codex -C <repo> review --base
    <base>` (`-C` is Codex's top-level `--cd`); the allow rule and `sandbox.excludedCommands` entry become `codex -C *
    review *`, never `codex -C *` (design §4).
  - No PASS line, no line when valid (Needs attention 6). `tests/test-migration.sh` checks MIGRATION.md's key rows
    against `KA_KEYS` (the defaults column; a longer description is fine). `tests/test-kit-info.sh:117`: no adapter FAIL
    on a well-formed adapter.
  - `rules/WORKFLOW-RULES.md` is T1's (D-1 A); this task doesn't touch it.
- locked tests to run: `tests/test-migration.sh`, `tests/test-pipeline-keys.sh`, `tests/test-kit-hooks-health.sh`,
  `tests/test-clean.sh`
- deps: T1, T4 (`ADAPTER.md`: T4 → T6)
- risk: medium. `kit-info health` gates the installer and Hawthorne's preflight; a FAIL on a valid adapter would stop
  every kit. Both mocks as committed are pinned to print no FAIL.

### T8: CORE-RULES' `## Code comments`: tests, then the section (tasks.md T7 and T8)
- verify: `bash tests/test-core-rules-comments-0-8-0.sh && bash tests/test-steps-docs.sh && bash tests/test-core-rules-backlog.sh && bash tests/test-core-rules-background.sh`
- goal: design §2's seven lines, after `## Copy-ready steps` (`rules/CORE-RULES.md:47`) and before `## Unattended runs`
  (`:76`)
- requirements: R4
- size: M (about 110 test lines, 8 added lines of rules)
- milestones: M2
- owns: `tests/test-core-rules-comments-0-8-0.sh` (new; the test-writer), `rules/CORE-RULES.md`
- tests (the test-writer, first): exactly one `## Code comments`, after `## Copy-ready steps` and before `## Unattended
  runs`; at most 10 lines with its heading (trailing blank lines dropped); by phrase, case-insensitive, from the
  flattened section: why not what; a constraint, a trap, a decision citing `D-<n>` or the spec, a non-obvious
  invariant; no comment that restates the next line, narrates the change, labels the obvious or addresses the
  reviewer; docstrings on public interfaces only; a comment the code contradicts is fixed or deleted in the same
  change; one `Bad:` and one `Good:` example; no `{{`. A scratch install of both mocks (as
  `tests/test-core-rules-backlog.sh` does it) carries the section in the installed CORE-RULES.md and in the Codex
  body, which ends with it.
- notes: `tests/test-steps-docs.sh:94-98` (Copy-ready steps between Decision briefs and Unattended runs; at most 330
  words, which ends at the next `## `), `:117` (steps_lint over the whole file: the new section holds no fence and no
  `**Step` line); `tests/test-core-rules-backlog.sh` (Backlog last, Background work first after Status);
  `tests/test-hawthorne-session-env.sh:140-150` (Unattended runs after Decision briefs);
  `tests/test-kit-info-tidy-review-fixes.sh:143-154` (Background work's size).
- locked tests to run: `tests/test-hawthorne-session-env.sh`, `tests/test-kit-info-tidy-review-fixes.sh`,
  `tests/test-install.sh`, `tests/test-install-rules.sh`, `tests/test-clean.sh`
- deps: T1
- risk: medium. Every kit's and Codex's rules body changes; the installer copies the file whole, unchanged.

### T11: Review r2's four findings: tests, then the fixes (tasks.md T10 and T11)
- verify: `bash tests/test-result-r2-fixes-0-8-0.sh && bash tests/test-verify-result-0-8-0.sh && bash tests/test-review-fixes-0-8-0.sh && bash tests/test-result-schema-0-8-0.sh`
- goal: design §5: `av_json` escapes every control character below 0x20 (`\u00XX` where JSON has no short escape, no
  subshell, no jq per call) or builds each line with `jq -cn --arg`; `av_result`'s summary has control characters as
  spaces; `badrefs` accepts only `#/$defs/<name>` naming a key of `$defs` after `~1`/`~0` decoding; `cmd_result_check`'s
  one pass over tokens outside strings refuses bare words and non-JSON number forms (exit 2)
- requirements: R17, R18, R19, R20 (the R17-R20 exception: `lib/verify/run.sh`, `lib/result/check.jq`, `bin/kit-info`
  `cmd_result_check`)
- size: L (about 250 test lines, about 50 changed lines of code; one test file, can't usefully split)
- milestones: M2
- owns: `tests/test-result-r2-fixes-0-8-0.sh` (new; the test-writer), `lib/verify/run.sh` (`av_json`, `av_result`),
  `lib/result/check.jq` (`badrefs`), `bin/kit-info` (`cmd_result_check` only, `:1079-1100`)
- tests (the test-writer, first; S4's harness shape, `tests/test-review-fixes-0-8-0.sh:55-90`: a sourced `run.sh` in a
  child bash, both mocks' adapters; each case fails before the fix):
  - **R17:** a passing run whose step label holds each control character 0x01-0x1f (31 labels; NUL can't be in a bash
    string, B-106): the result is written, `result-check` exits 0, `.steps[0].label` comes back whole;
  - **R18:** a failing run whose label holds a newline, and each other control character: `summary` is one line
    (control characters as spaces), `result-check` exits 0;
  - **R17-R18 control:** stdout, stderr and exit equal a scratch core copy's whose `av_result` is a no-op appended to its
    `run.sh` (as `tests/test-verify-result-0-8-0.sh` does);
  - **R19:** scratch core copies with a `$ref` of `#/$defs/step/properties` (exit 2, naming it), `#/$defs/a~1b` with no
    `a/b` definition (exit 2) and with one (checks: exit 0 or 1 by the document), and `#/$defs/step` (checks as before);
  - **R20:** `01`, `+1`, `1.`, `.5` and `-01` as a value in a valid document: exit 2, "isn't one JSON document"; the same
    text inside strings: exit 0; `-0`, `1e5`, `1E+2`, `0.5e-3`, `-1.5` as numbers where the schema allows them: not
    exit 2.
- notes: Needs attention 6. No other behaviour changes; no guard, hook or installer. The harnesses that source
  `lib/verify/*.sh` under `set -u` (S4's plan, Needs attention 8) still apply: read only `MODE` and `LOGDIR` at top
  level, every other variable as `${X:-}`. `tests/run.sh:35` shellchecks `lib/*/*.sh`.
- locked tests to run: `tests/test-verify-core.sh`, `tests/test-verify-stacks.sh`, `tests/test-verify-stamp.sh`,
  `tests/test-verify-audit.sh`, `tests/test-clean.sh`
- deps: T1, T6 (`bin/kit-info`: T6 → T11)
- risk: medium. `lib/verify/run.sh` is sourced by every `agent-verify` mode; the control-copy tests pin its output.

### T9: Release notes (last)
- verify: `agent-verify full` (by the lead on the stage branch, after the merge; `full` doesn't run in a worktree)
- goal: `release-notes.md`: CHANGELOG lines (the key and its default; the lean, comments, advisory and backlog text;
  B-102's guidance; R17-R20's fixes), the behaviour change (WORKFLOW-RULES' rendered line reads "~200 changed lines per
  task" at the default), MIGRATION text, the new test files and T1's locked edits from `git diff --name-only
  main...HEAD -- tests/`, and Known limits (B-105, B-106)
- requirements: R16 (the record), all (the summary)
- size: M (about 80 lines)
- milestones: M2
- owns: `docs/specs/core-0-8-0-lean/release-notes.md` (new)
- notes: docs under `docs/specs/` only; `tests/test-release-files.sh` checks that `docs/specs/` isn't shipped.
- deps: T4, T6, T8, T11
- risk: low. Docs only; release-0-8-0 copies them.

## Task index

| id | size | deps | milestones | goal | tasks.md |
|---|---|---|---|---|---|
| T1 | M | T2 | M1,M2 | The user's locked edits: pinned text, WORKFLOW-RULES, ADDED_080, fixtures, render sums | T1 |
| T2 | S | - | M1,M2 | Register TASK_SIZE_NOTE (done, e07fce8) | T2 |
| T4 | M | T1 | M2 | Advisory status: tests, schema and ADAPTER.md | T3, T4 |
| T6 | L | T1,T4 | M2 | TASK_SIZE_NOTE health and B-102 guidance: tests, code and docs | T5, T6 |
| T8 | M | T1 | M2 | CORE-RULES Code comments: tests and section | T7, T8 |
| T11 | L | T1,T6 | M2 | Review r2's four fixes: tests and code | T10, T11 |
| T9 | M | T4,T6,T8,T11 | M2 | Release notes | T9 |

T2 is done (`e07fce8`); T1 is the user's, done once its `test(T1)` commit lands, before the stage is prepared.

## DAG

```mermaid
graph TD
  T2["T2 key (done)"] --> T1["T1 locked edits (user)"]
  T1 --> T4["T4 advisory"]
  T1 --> T6["T6 health and guidance"]
  T4 --> T6
  T1 --> T8["T8 Code comments"]
  T1 --> T11["T11 r2 fixes"]
  T6 --> T11
  T4 --> T9["T9 release notes"]
  T6 --> T9
  T8 --> T9
  T11 --> T9
```

## Recount

`tests/run.sh` on a scratch clone of `ca9ef7b` with the final T1 patch applied (13 files, the reworded step 7 and D-1 A's two
lines), no trial code: `# tests 331`, `# pass 331`, `# fail 0`, shellcheck clean (416 files). The first patch failed
`tests/test-review-keys-0-8-0.sh` (R16, the step 7 wording); the planner's run also saw the notifier-hang timing check
fail under load (16 of 16 alone).
