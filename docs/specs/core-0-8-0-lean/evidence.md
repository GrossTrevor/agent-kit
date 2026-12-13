READY — NEEDS ATTENTION: review.md line 1 still reads `fix-needed` (both r1 findings fixed and rechecked by the verifier, fix round not re-reviewed); risk paths `ADAPTER.md`, `lib/adapter.sh`, `rules/CORE-RULES.md`, `rules/WORKFLOW-RULES.md`; no JSON twin for review r1; `kit-status --check` has 4 mismatches (the status file's ship branch is `ship/core-0-8-0-lean`; review line 1)

# Evidence: core-0-8-0-lean (campaign core-0-8-0, stage S5)

Branch `ship/core-0-8-0-s5-core-0-8-0-lean`, HEAD 43409e6, base `main` (merge-base fb46006, which is main's tip). Spec
`docs/specs/core-0-8-0-lean/` (requirements.md R1-R20, design.md, plan.md, tasks.md, pinned-text.md, decisions D-1 A and
D-2 B, release-notes.md). Tasks covered: T2 (by day, e07fce8), T1 (the user's locked edits, 81b67c9), and T4, T6, T8,
T11 and T9 at night, then the review r1 fix round (936b5c5 test, ee00da9 fix, merged as 43409e6). `kit-status
core-0-8-0-lean --line`: `tasks in progress · 7/7 tasks · M1 2026-12-12 tasks done`.

Affected: `bin/kit-info` (health, `result-check`), `lib/adapter.sh`, `lib/result/schema.json`, `lib/result/check.jq`,
`lib/verify/run.sh` (`av_json`, `av_result` only), `agents/implementer.md`, `agents/planner.md`, `agents/reviewer.md`,
`skills/hawthorne/SKILL.md`, `skills/moab/SKILL.md`, `skills/ship/SKILL.md`, `rules/CORE-RULES.md`,
`rules/WORKFLOW-RULES.md`, ADAPTER.md, MIGRATION.md, the web mock's adapter, three fixtures and tests (29 files,
1421 insertions, 34 deletions).

The verifier put this file together from the lead's `agent-verify full` run on HEAD. It didn't rerun `fast`, `full` or
`e2e`. It did rerun `agent-verify diff`, both review r1 repro scripts and `tests/test-lean-keys-r1-0-8-0.sh` on HEAD.

## Needs attention

1. **Change report: RISK** (`agent-verify diff`, run by the verifier on HEAD, 29 files). Its risk paths:
   - **adapter**: `ADAPTER.md`
   - **adapter**: `lib/adapter.sh`
   - **rules**: `rules/CORE-RULES.md`
   - **rules**: `rules/WORKFLOW-RULES.md`

   All four are in the spec. `lib/adapter.sh` adds one `KA_KEYS` entry, `TASK_SIZE_NOTE` (T2), and changes nothing
   else. ADAPTER.md gains the key's row, the advisory sentence in Results (T4) and B-102's guidance (T6).
   CORE-RULES.md gains `## Code comments` (T8). WORKFLOW-RULES.md changes one line to `Small tasks
   ({{TASK_SIZE_NOTE}})` (T1, by D-1 A). No dependency changes and no deleted tests.
2. **review.md line 1 still reads `fix-needed`.** Review r1 had two confirmed low findings, and one fix round fixed
   both (see "Review and fix round"; the verifier reran each repro on HEAD). Nobody re-reviewed the fix round.
   AGENTS.md asks for one only when a fix touches a guard, a hook or the installer. This one touched `bin/kit-info`'s
   `health_task_size` and release-notes.md. Health gates the installer and Hawthorne's preflight, but it isn't
   one of those three. `kit-status --check` reads line 1 as "not approved".
3. **No JSON twin for review r1.** Reviewer step 7 (S4's R16) says to write a `.json` twin next to the review and
   check it with `kit-info result-check`. Neither `.agent/review/` nor the spec directory holds one for this branch.
   The review markdown is complete. It's a gap in reviewer practice, not a product defect, but it means this branch's
   own review didn't exercise the new `advisory` status in practice.
4. **`kit-status --check core-0-8-0-lean`: 4 mismatches** (after the verifier set phase `verified`):
   - T2 and T1 are "marked done, but no branch was recorded and no commit named '(T2)'/'(T1)' exists on
     ship/core-0-8-0-lean". Both commits are on the real stage branch (`e07fce8 feat(T2)`, `81b67c9 test(T1)`).
   - "phase is verified, but ship/core-0-8-0-lean doesn't exist".
   - "phase is verified, but the review verdict is 'fix-needed'" (Needs attention 2).

   The first three are one cause: the status file's ship branch, `ship/core-0-8-0-lean`, differs from the stage
   branch, `ship/core-0-8-0-s5-core-0-8-0-lean`. The status file is the lead's to fix. A note also says the evidence
   is in the spec directory, while overstreet names `.agent/evidence/`. It's in the spec directory to follow S4's
   evidence, as the lead asked.
5. **"untested: file" ×17** is the core's usual accounting. No stack module maps `lib/`, `bin/` or `tests/` files to
   tests, so every changed non-doc file is listed: 5 product files, 4 fixture and mock files, 8 test files.
   `tests/run.sh` is the test step and ran every test file. Every changed product file has a new test file (table
   below).
6. **Must-not-change paths are untouched except the allowed exception.** `git diff --name-only main...HEAD` shows
   nothing under `hooks/`, `lib/hawthorne/` or `lib/install/`. It also shows no change to `lib/kit-rules.sh`,
   `lib/kit-common.sh`, `tools/kit-install.sh` or `templates/settings.json`. In `lib/verify/`, only `run.sh` changes,
   in two hunks (`av_json` and `av_rec`/`av_result`): the R17-R20 exception (core-0-8-0-review D-3 C). The locked
   edits are T1's alone: `tests/test-pipeline.sh`, `tests/test-pipeline-agents.sh`, `tests/test-pipeline-rules.sh`
   and the three fixtures.

## Verify

- `VERIFY full: PASS (7 steps; untested: 17 files)`, run by the lead on HEAD 43409e6. The logs date from 13:33, and
  HEAD was committed at 13:13. `tests/run.sh` ran 336 tests: `# tests 336`, `# pass 336`, `# fail 0`, and
  `ok - shellcheck (421 files)`.
- The new files and their test counts:

  | file | tests |
  |---|---|
  | `test-result-advisory-0-8-0.sh` | 501 |
  | `test-lean-keys-0-8-0.sh` | 214 |
  | `test-core-rules-comments-0-8-0.sh` | 155 |
  | `test-result-r2-fixes-0-8-0.sh` | 1142 |
  | `test-lean-keys-r1-0-8-0.sh` | 46 |

- The locked files T1 edited: `test-pipeline-agents.sh` (430), `test-pipeline-rules.sh` (133), `test-pipeline.sh`
  (297).
- The locked tests the tasks name all pass: `test-kit-info.sh` (183), `test-kit-health-precommit.sh` (181),
  `test-review-keys-0-8-0.sh` (287), `test-result-schema-0-8-0.sh` (663), `test-review-fixes-0-8-0.sh` (88),
  `test-verify-result-0-8-0.sh` (666), `test-migration.sh` (238), `test-steps-docs.sh` (147),
  `test-core-rules-backlog.sh` (101), `test-core-rules-background.sh` (42), `test-install.sh` (146),
  `test-install-rules.sh` (90), `test-pipeline-skills.sh` (216), `test-pipeline-isolation.sh` (516) and
  `test-clean.sh` (3).
- The other steps:
  - test evidence was found in every test step;
  - semgrep found no new findings;
  - gitleaks scanned 16 commits and found no leaks;
  - nothing risky in the added lines.
- Its one warning: `no stack module checks this repo: nothing was typechecked, linted or tested`. That's the core's
  usual state: `tests/run.sh` (`EXTRA_FULL_CMD`) is the test step.
- `agent-verify diff`, rerun by the verifier: `CHANGE REPORT: RISK (29 files, 21 needing attention)` and `VERIFY
  diff: report written` (Needs attention 1).
- Rerun by the verifier on HEAD: `bash tests/test-lean-keys-r1-0-8-0.sh` gave `# tests 46`, `# pass 46`,
  `# fail 0`. The file is mode 100755.
- e2e: not applicable. `kit-info slots e2e` gives the kit's Playwright slot, for UI journeys and HTTP endpoints. This
  spec changes agent text, `kit-info health`, `kit-info result-check`, `agent-verify`'s result writer and docs. No UI
  journey or HTTP endpoint changes (plan.md Needs attention 4).
- formal: nothing under `formal/` is touched. Mutation score: not available, because the core has no mutation step.

## Requirements to tests

| req | covered by |
|---|---|
| R1 | `test-lean-keys-0-8-0.sh`: the implementer's lean sentences in both mocks' renders, read by phrase. `test-pipeline-agents.sh` (T1, locked) pins the source text |
| R2 | `test-lean-keys-0-8-0.sh`: the reviewer's step 6 bloat exception and step 7 `- [advisory]` line in both renders; `test-review-keys-0-8-0.sh` (R16 there) still passes with step 7's reworded sentence |
| R3 | `test-result-advisory-0-8-0.sh`: advisory with status, title and source only, and with optional fields, exits 0; missing `title` or `source` exits 1 naming the path; S4's valid documents still pass, and `confirmed` without `severity` and `dropped` without `why` still exit 1. `test-result-schema-0-8-0.sh` (locked) passes. **ADAPTER.md's Results sentence is checked by reading only** |
| R4 | `test-core-rules-comments-0-8-0.sh`: one `## Code comments` between Copy-ready steps and Unattended runs, at most 10 lines, every phrase, `Bad:` and `Good:`, no `{{`, carried into the installed CORE-RULES.md and the Codex body on both mocks. Locked `test-steps-docs.sh`, `test-core-rules-backlog.sh` and `test-core-rules-background.sh` pass |
| R5 | `test-lean-keys-0-8-0.sh`: the planner's `- <note>.` at the default and the web mock's value; WORKFLOW-RULES' `Small tasks (<note>)` once; `test-kit-info.sh` with T1's fixture lines; `test-pipeline-rules.sh` (D-1 A's list). **The ADAPTER.md and MIGRATION.md rows are checked by reading only** (`test-migration.sh` checks the defaults column) |
| R6 | `test-lean-keys-0-8-0.sh`: the workspace planner equals the render of its adapter with the key written out at the default, byte for byte; the locked render sums (`render-0.4.0.sha256`, T1) pin the default render |
| R7 | `test-lean-keys-0-8-0.sh`: empty, `{{` and backtick values give exactly one `FAIL adapter TASK_SIZE_NOTE` line each, exit 1, and otherwise the valid output; both mocks and the property's values print no line. `test-lean-keys-r1-0-8-0.sh` (fix round): `{{NOT_A_KEY}}`, `{{TASK_SIZE_NOTE}}`, `{{KIT_NAME}}` and `a {{KIT_NAME}} b` each give one FAIL line, exit 1, and no "unbound variable" |
| R8 | `test-lean-keys-0-8-0.sh`: reviewer step 9's `## Backlog` sentence in both renders |
| R9 | `test-lean-keys-0-8-0.sh`: the Hawthorne skill's backlog sentence (file it; Known limits when refused) |
| R10 | `test-lean-keys-0-8-0.sh`: the Moab check-in's filing sentence |
| R11 | `test-lean-keys-0-8-0.sh`: the ship skill's advisory and backlog sentences |
| R12 | `test-lean-keys-0-8-0.sh`: ADAPTER.md's `SECOND_OPINION_CMD` row and MIGRATION.md's 0.8.0 row name `<repo>`, `codex -C <repo> review --base <base>` and `codex -C * review *` |
| R13 | **Deferred (D-2 B, B-105).** No WARN is added. `test-lean-keys-0-8-0.sh` names R13 only to keep it out, and the locked `test-review-keys-0-8-0.sh` and `test-kit-health-precommit.sh` comparisons pass unchanged |
| R14 | `test-lean-keys-0-8-0.sh` `[PROPERTY]`: at least 200 safe-alphabet values, one `- <value>.` line, otherwise equal to the default render, `Small tasks (<value>)` once |
| R15 | `test-result-advisory-0-8-0.sh` `[PROPERTY]`: at least 200 seeded cases, 1-5 advisory findings stay at exit 0, and dropping `title` or `source` gives exit 1 at that path |
| R16 | `tests/run.sh` in `full`: every locked test passes on HEAD with every new key at its default, and the only locked edits are T1's (Needs attention 6). `test-result-advisory-0-8-0.sh` also rechecks S4's documents |
| R17 | `test-result-r2-fixes-0-8-0.sh`: 31 labels, each with one of 0x01-0x1f, give a written result, exit 0 from `result-check`, and the label back whole (NUL is B-106) |
| R18 | `test-result-r2-fixes-0-8-0.sh`: a failing label with a newline and each other control character gives a one-line `summary` and passes `result-check`; stdout, stderr and exit equal a no-op-writer control copy |
| R19 | `test-result-r2-fixes-0-8-0.sh`: `#/$defs/step/properties` and an undefined `#/$defs/a~1b` exit 2 naming the `$ref`; a defined `a/b` and `#/$defs/step` check normally; the locked `test-review-fixes-0-8-0.sh` `$ref` cases pass |
| R20 | `test-result-r2-fixes-0-8-0.sh`: `01`, `+1`, `1.`, `.5` and `-01` exit 2 ("isn't one JSON document"), the same text inside strings exits 0, and `-0`, `1e5`, `1E+2`, `0.5e-3` and `-1.5` don't exit 2; the locked Infinity and NaN cases pass |

Every requirement is covered except R13, which D-2 B deferred. Some text is checked only by reading: the ADAPTER.md
and MIGRATION.md wording for R3, R5 and R12 (R12's phrases are also tested), the must-not-change paths (by diff), and
release-notes.md. The release notes' "Test files" list matches `git diff --name-only main...HEAD -- tests/` (12 files,
including the fix round's `test-lean-keys-r1-0-8-0.sh`). The verifier checked this after the fix round.

## Review and fix round

Review r1 was done by Claude, with a Codex second opinion: **run**. Both `codex review --base main` and `codex exec
"Review the diff against main per REVIEW.md. Report only bugs you can demonstrate."` completed. The verdict was
`fix-needed`: 2 confirmed (both low) and 7 dropped. It's in `docs/specs/core-0-8-0-lean/review.md` (7d10e00), with
repro scripts `.agent/review/core-0-8-0-lean-repro-task-size.sh` and `-repro-release-notes.sh`. One fix round
followed: test 936b5c5, fix ee00da9, merged as 43409e6.

- **F1 low, fixed:** `health_task_size` checked the expanded value.
  - Before: `{{NOT_A_KEY}}` or `{{TASK_SIZE_NOTE}}` aborted health with `v: unbound variable`, and `{{KIT_NAME}}`
    passed silently.
  - Now: it looks for `{{` in the raw adapter value, and `ka_val`'s failure is silenced into that FAIL line.
  - The verifier reran the repro on HEAD. Every `{{…}}` value (`{{ lines per task`, `{{KIT_NAME}}`, `~200 lines in
    {{KIT_NAME}}`, `{{NOT_A_KEY}}`) gives exit 1 with exactly one `FAIL adapter TASK_SIZE_NOTE holds {{` line, with
    no abort. The default gives exit 0 with no line.
  - `test-lean-keys-r1-0-8-0.sh` pins it (46/46).
- **F2 low, fixed:** release-notes.md said the Hawthorne and Moab skills send advisory lines. The line now names only
  the ship skill, with R11's "inside the task's files". The verifier reran the repro on HEAD: the old phrase is gone,
  and the skills' advisory counts are still hawthorne 0, moab 0, ship 1.

No re-review of the fix round (Needs attention 2).

## Known limits and follow-ups

From release-notes.md's Known limits (B-105 and B-106 were filed at planning):
- **B-105:** R13's workspace WARN for a `SECOND_OPINION_CMD` without `<repo>` is deferred (D-2 B). Workspace kits get
  the ADAPTER.md and MIGRATION.md guidance only.
- **B-106:** a bash string can't hold NUL, so R17 covers 0x01-0x1f.
- **The `[[:cntrl:]]` widening:** the summary blanking also turns DEL (0x7f) into a space, and C1 characters too in a
  UTF-8 locale. That's wider than R18's "below 0x20", and the summary is still one line.
- **Agent text only:** the lean and comment rules are agent text. Nothing measures them, and `[advisory]` lines never
  change a verdict.

The reviewer's `## Backlog` items are **not filed yet**, because `kit-status backlog add` isn't available to the run.
The morning check-in files them:
- **follow-up:** an adapter value naming an unknown key aborts `kit-info health` in `health_second_opinion` too
  (`SECOND_OPINION_NAME={{NOT_A_KEY}}` gives `name: unbound variable`, `bin/kit-info:864`). This is S4's code and is on
  main. Fix it by checking `ka_val`'s status in every health function, or with one health check for unknown key
  references.
- **follow-up:** `kit-info result-check`'s string-blanking `gsub` is roughly quadratic: 18.6 s at 2500 steps, and more
  than 5 minutes at 10000. A single `match(…; "g")` over string and word tokens took 3.6 s on the same document.
- **idea:** `refkey` accepts `~2` and other escapes RFC 6901 doesn't define (`#/$defs/a~2b` resolves to a key `a~2b`).
  It could refuse `~` followed by anything but `0` or `1`.
- **limit:** a verify step label with invalid UTF-8 comes back from the result file with U+FFFD, not whole. jq
  replaces the bad bytes, and this predates the branch.

One more thing the verifier saw while rerunning F1's repro: `kit-info render` still exits 0 and renders the planner's
size line as `- .` when `TASK_SIZE_NOTE={{NOT_A_KEY}}`. R7 asks only for health to catch it, and health now does.
It's a candidate follow-up for the check-in, not a finding against this spec.

## What the user must do

Nothing to deploy, migrate or configure. Before the PR:
1. At the morning check-in, file the four backlog items above with `kit-status backlog add`. The lead writes the
   steps.
2. Optionally ask for a re-review of the fix round, so review.md's line 1 can become `approve`. Otherwise accept
   `fix-needed` on line 1 with both findings fixed as recorded here.
3. Have the lead fix the status file's ship branch, so `kit-status --check` clears its branch mismatches (Needs
   attention 4).
4. Then the Hawthorne morning report writes the steps: push the ship branch, open its PR into main, and `kit-status
   mark core-0-8-0-lean pr-open`. Merging is the user's.

## What could go wrong after merge

Most of the change is agent text and additive. The `TASK_SIZE_NOTE` default renders the planner byte for byte as
0.7.0, which the locked render sums pin. The schema only widens its status enum.

The real risks are in two places:
- **`kit-info health`.** It gates the installer and Hawthorne's preflight, so a wrong FAIL on a valid adapter would
  stop every kit. Both mocks as committed are pinned to print no `TASK_SIZE_NOTE` line, and the property's 200 values
  print none either. If one slipped through, it would show as a `FAIL adapter TASK_SIZE_NOTE` line at install or
  preflight. The way back is to revert `health_task_size`; there's no state to migrate.
- **`lib/verify/run.sh`.** Every `agent-verify` mode sources it, and `av_json` and `av_result` changed for R17 and R18.
  A bug that printed to stdout or changed the exit status would change every kit's `VERIFY` line and the Stop hook's
  stamp. The control-copy comparisons in `test-result-r2-fixes-0-8-0.sh` and `test-verify-result-0-8-0.sh` guard
  against that. The way back is to revert T11's `run.sh` hunks.

The stricter `result-check` (R19, R20) reads only the core's own schema and documents the core wrote, so a refusal
there would show as an exit 2 in a test or a reviewer's twin check.

Open decisions (`kit-status decision list core-0-8-0-lean --open`): none. D-1 and D-2 are decided.
