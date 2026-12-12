# core-0-8-0-lean: design

Command-line tools and text only: no data model, migration, API, server or UI. Nothing here needs a production
action. Base: main after S4 (core-0-8-0-review) is merged; the reviewer text below is S4's.

## 1. The new key (C-43)

`lib/adapter.sh` `KA_KEYS` gains `TASK_SIZE_NOTE|s|~200 changed lines per task|<one line>` (the format of its
neighbours). ADAPTER.md gets a row in the agent-template table; MIGRATION.md a row under 0.8.0's "New adapter keys".
The web mock gets `TASK_SIZE_NOTE=~150 changed lines of code and ~150 of tests per task` (an addition; the kit's
stricter rule, C-43's motivating case). The workspace mock leaves it unset, so its planner render, and its sum,
stay as they are (R6).

Templates: `agents/planner.md:35` becomes `- {{TASK_SIZE_NOTE}}.` (T1, pinned). `rules/WORKFLOW-RULES.md:34`'s
"Small tasks (~200 lines)" becomes "Small tasks ({{TASK_SIZE_NOTE}})" (in T1, D-1 A: `tests/test-pipeline-rules.sh:176-178`
pins WORKFLOW-RULES' key set, so T1 adds the key there too; no test pins "~200 lines": `grep -rn '200 lines' tests/` is empty). Rendered at the default, the rules
line changes from "~200 lines" to "~200 changed lines per task"; release-notes say so.

Health: `bin/kit-info`'s adapter checks gain one function in the style of S4's `health_second_opinion`: an empty
value, `{{` or a backtick FAILs with one line naming the key (R7).

## 2. Lean code (IA-8)

- **Implementer** (pinned): five lines after "Make the task's tests pass…" (pinned-text.md).
- **Reviewer** (pinned): step 6 gains the bloat exception; step 7 gains the `- [advisory]` line format and maps it to
  `status` `advisory` in the JSON twin. The verdict rules don't change: advisories never make a `fix-needed`.
- **Schema** (`lib/result/schema.json`): the finding's `status` enum becomes `["confirmed", "dropped", "advisory"]`.
  `confirmed` still requires `severity` and `dropped` still requires `why`; `advisory` adds no requirement beyond the
  finding's own (`status`, `title`, `source`). `lib/result/check.jq` doesn't change: it reads the enum from the
  schema. ADAPTER.md's "Results" section names the new status in one sentence.
- **CORE-RULES** (a night task): `## Code comments`, after `## Copy-ready steps`:

  ```
  ## Code comments
  - Comment why, not what: a constraint, a trap, a decision (cite D-<n> or the spec), an invariant that isn't obvious.
  - No comment that restates the next line, narrates the change ("Added X", "Now uses Y"), labels the obvious
    ("Loop over users") or addresses the reviewer. History belongs in commits.
  - Docstrings on public interfaces only, one line unless the contract has traps.
  - A comment the code now contradicts is a bug: fix it or delete it in the same change.
  - Bad: `# Increment the retry count` above `retries+=1`. Good: `# The provider refuses retries under 2 s (D-4)`.
  ```

  Seven lines with the heading (R4's limit is 10). The installer copies CORE-RULES as a whole, so every kit and the
  Codex body get it with no installer change.

## 3. The backlog in the pinned texts (B-54)

All four are pinned and applied by the user in T1 (pinned-text.md):
- **Reviewer step 9** (new): the `## Backlog` list in the review file. The reviewer never runs `backlog add` itself,
  because it often runs in a worktree, where `kit-status` can't write.
- **Hawthorne**: after "Anything else in a subagent's output…": file with `kit-status backlog add`; when the run
  refuses it (no overlay rule yet, B-58), list it under Known limits in release-notes.md and the evidence file.
- **Moab step 3**: after "Still open": file what the night listed but couldn't.
- **Ship step 8**: advisories to an implementer only when small and inside the task's files; `## Backlog` lines and
  unfixed confirmed findings filed.

The morning report's "Filed for later" section (`lib/hawthorne/report.sh:330`) already lists what a night filed; it
doesn't change.

## 4. A workspace's second opinion (B-102)

- ADAPTER.md's `SECOND_OPINION_CMD` row and MIGRATION.md's 0.8.0 notes gain one sentence: in a multi-repo workspace,
  set a command that names `<repo>`, such as `codex -C <repo> review --base <base>` (`-C` is Codex's top-level
  `--cd`). The kit's allow rule and `sandbox.excludedCommands` entry must match the new shape: ADAPTER.md's own
  example, `codex review *`, doesn't match `codex -C … review`, so the sentence names `codex -C * review *` (never
  `codex -C *`, which would allow every subcommand).
- **Deferred (D-2 B, B-105):** `kit-info health`: when `WORKSPACE_MODE` is `multi-repo-workspace` and `SECOND_OPINION_CMD` is non-empty with no
  `<repo>`, one `WARN adapter SECOND_OPINION_CMD …` line. A WARN never changes health's exit status (R13).
- The workspace mock keeps the default (no existing mock line changes, and a test can't add one), so tests set the
  value on scratch adapter copies.

## 5. Review r2's findings on S4 (D-3 C, R17-R20)

From `docs/specs/core-0-8-0-review/review-r2.md`, whose repros were lost with the reviewer's worktree; T10 rebuilds
each as a failing test first.
- `av_json` (`lib/verify/run.sh`): escape every character below 0x20, as `\u00XX` where JSON has no short escape, or
  build each step line with `jq -cn --arg`. Either keeps R15's control-copy comparison byte-identical on stdout and
  stderr.
- `av_result`: the summary's label has its control characters replaced by spaces, so the summary stays one line.
- `check.jq` `badrefs`: a `$ref` must be `#/$defs/<name>` with `<name>` (after `~1` → `/`, `~0` → `~`) a key of
  `$defs`; anything else exits 2 naming it.
- `cmd_result_check`: one pass over the raw document's tokens outside strings refuses the bare words and the number
  forms JSON doesn't allow, replacing the current bare-word scan (the reviewer measured it 11.2 s at 2500 steps; the
  single pass, 2.4 s).
These touch files S4 owned; no other behaviour changes, and no guard, hook or installer.

## 6. Failure modes

- A planner render that changes at the default would move the locked render sums: R6 and `test-pipeline-isolation.sh`
  catch it.
- A schema change that narrows what S4 accepted: R3's last sentence and the locked `test-result-schema-0-8-0.sh`.
- A health check that FAILs a valid adapter blocks a kit at `kit-info health`: R7 tests both mocks as
  committed print no line for the key.
- Pinned text that a later night edits: exit criterion 3, checked by `git log` over `agents/` and `skills/`.

Security: nothing is loosened. No guard, hook, overlay rule, forbidden list or installer step changes, so no task
needs the "+1 review". `lib/verify/run.sh` is sourced by every `agent-verify` mode, so R17 and R18's
tests compare a run against a control copy, as S4's R15 did.

## 7. Formal model

None. Nothing here has states or concurrency.

## 8. The user's locked edits (T1)

Applied today, after T2, on the stage branch, by `.agent/actions/11-s5-t1-locked.sh`, which applies a patch the lead
builds from pinned-text.md and commits it as `test(T1)`:
- the six pinned sources, as pinned-text.md shows;
- `TASK_SIZE_NOTE` added to `ADDED_080` in each `tests/test-pipeline*.sh` whose key table scans the planner (the
  lead confirms which when building the patch, by running them);
- one line each in `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`;
- `tests/fixtures/render-0.4.0.sha256`: the sums of implementer, reviewer, Hawthorne, Moab and ship on both mocks, and
  the web planner (11 sums), and a note line.

The lead recounts the locked edit against every test file on the branch's HEAD before building the patch (AGENTS.md).
