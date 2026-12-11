# core-0-8-0-review: any reviewer, one output schema

Roadmap rows C-27, IA-6.1 and IA-11.1 (v0.8.0; backlog B-6, B-7, B-8), from the 0.4.0 plan's C-27 and INBOX.md 6a
and 11a. Stage S4 of campaign core-0-8-0 (roadmap-1-0 D-5 A), the fourth of six.

**Status:** approved by the user, 2026-12-11.

**Open decisions:** none. The user confirmed the milestones below at approval (M1 2026-12-11, M2 2026-12-13).

**Decided in this spec, no brief needed** (reversible, and inside the roadmap's limits):
- **The keys are adapter keys only**, read from the kit's `adapter.conf` at render time, never from a repo's config
  file. INBOX.md 11a put `REVIEWER` in `.kit/verify.env`, but that file sits in the repo, where an agent can write.
  The second opinion runs outside the sandbox (the kit's `excludedCommands`), so a command an agent could edit
  would be a way out of the sandbox. The adapter sits in the installed kit, outside the repo.
- **No wrapper script.** INBOX.md 11a's `kit-second-opinion` would run every reviewer through one command, and the
  sandbox exclusion would then have to cover that script and whatever it runs. Instead, the reviewer runs the
  configured command itself, as it does `codex review` today, so a kit's exclusion still names the real tool.
- **Placeholders are `<base>`, `<repo>` and `<prompt>`**, not the 0.4.0 plan's `{base}` and `{repo}`. The agent
  fills them in, as it already fills in `<base>` and `<slug>`, and the default then renders exactly
  `codex review --base <base>`, which `tests/test-pipeline-agents.sh:280` pins.
- **"One output schema for every reviewer" is the review result, not the second opinion's raw output.** `codex
  review` takes no schema, and Claude's `--json-schema` takes the schema's text on the command line rather than a
  file. So the reviewer (the Claude subagent) writes every finding, its own and the second opinion's, into the one
  schema. Passing the schema to the second opinion (`--output-schema`, INBOX.md 6a) goes in the backlog.
- **Claude as the second opinion inside a Hawthorne run is refused, not supported.** The run policy refuses a
  nested Claude session (`lib/hawthorne/policy.sh:120`). This spec keeps that rule, and shows the refusal at the
  dry run (R7) so it isn't first met at night. Nothing is loosened (campaign.md Risks).
- **The reviewer's Hawthorne dry-run row appears only when the command is refused** (R7, R8). This keeps every
  other kit's dry run byte-identical, which the locked `tests/fixtures/hawthorne-overlay-0.5.0.txt` pins.

**Already decided:**
- roadmap-1-0 D-4 A (these rows are in v0.8.0);
- roadmap-1-0 D-5 A (this is S4, one spec a night, and its pinned text is applied attended before the night);
- roadmap-1-0 D-6 A (this spec sets B-6, B-7 and B-8 `specced`; release-0-8-0 ticks the rows);
- roadmap-1-0 D-7 A (IA-6.1 covers review and verify results only; the Hawthorne lead's `--json-schema` is B-74);
- campaign core-0-8-0 D-7 A (S4 runs tonight; the spec, its approval and the pinned text are done today);
- campaign core-0-7-0 D-7 A (no night task owns a locked test or a pinned source; the user edits them at the check-in).

## Context

The reviewer agent, /decide and /formal-model hard-code Codex: `codex review --base <base>`, `codex exec "…"` and the
words "Codex second opinion" (`agents/reviewer.md:17-26`, `skills/decide/SKILL.md:36-40`,
`skills/formal-model/SKILL.md:24-25`). A kit whose users don't have Codex, or who want another model family as the
second opinion, can't change that without editing the core. In a multi-repo workspace, the lead must run the second
opinion repo by repo after a `cd` (0.4.0 plan, C-27's interim note).

Results are free text. A review is a markdown file whose first line is the verdict, and a verify run is a summary
line on stdout. Later rows need structured results: the decision second opinion (IB-1, v0.10.0) and the Codex host
adapter (IA-11.2) both read results that every tool writes in the same shape (roadmap plan.md "0.8.0").

Users: kit authors, who choose the second opinion in their adapter, and the agents and scripts that read review and
verify results. Why now: the work kit still carries its own copy of the reviewer for this, and v0.8.0 is the
release for the reviewer and agent-verify rows (roadmap plan.md "0.8.0").

## Requirements

### The second opinion's keys (C-27, IA-11.1)

R1. THE core SHALL have three adapter keys, read only from the kit's adapter:
- `SECOND_OPINION_NAME`, default `Codex`: what reviews and skills call the second opinion;
- `SECOND_OPINION_CMD`, default `codex review --base <base>`: the reviewer's second opinion on committed work;
- `SECOND_OPINION_ASK_CMD`, default `codex exec "<prompt>"`: a second opinion that takes a prompt, for the
  reviewer's REVIEW.md run, /decide and /formal-model.

Each key SHALL have a row in ADAPTER.md and in MIGRATION.md's "New adapter keys", a line in both kit-info fixtures,
and a value in a mock kit.

R2. WHEN the three keys are at their defaults:
- the rendered reviewer SHALL contain `codex review --base <base>` and `Codex second opinion: NOT RUN`
  (`tests/test-pipeline-agents.sh:280-281`, unchanged);
- /decide and /formal-model SHALL render `codex exec "<prompt>"`, with the prompts they carry today.

R3. [PROPERTY] WHEN all three keys are set to values that don't name Codex, THE rendered reviewer, /decide and
/formal-model SHALL contain no `codex` (any case), and SHALL name the configured commands and name wherever 0.7.0
named Codex's.

R4. WHEN `SECOND_OPINION_CMD` is empty, THE rendered reviewer SHALL say that the kit configures no second opinion.
It SHALL tell the reviewer to write `Second opinion: NONE (not configured)` in the review file, and SHALL hold no
second-opinion command.

WHEN `SECOND_OPINION_ASK_CMD` is empty, THE rendered /decide SHALL say there is no second opinion, /formal-model
SHALL hold no audit line, and the reviewer SHALL hold no prompt-taking run.

R5. WHILE the kit is a multi-repo workspace, THE rendered reviewer SHALL tell the reviewer to run the second opinion
once per changed repo, with that repo's path as `<repo>` (C-27).

R6. IF any of these holds, THEN `kit-info health` SHALL FAIL, naming the key and why:
- `SECOND_OPINION_CMD` holds a placeholder other than `<base>` and `<repo>`;
- `SECOND_OPINION_ASK_CMD` holds a placeholder other than `<prompt>`, `<base>` and `<repo>`;
- `SECOND_OPINION_ASK_CMD` is set without `<prompt>`;
- either command is set while `SECOND_OPINION_NAME` is empty.

A placeholder is `<` and a lowercase letter, then lowercase letters or hyphens, then `>`. The defaults and both mock
kits SHALL pass.

### The Hawthorne dry run (IA-11.1 in a run)

R7. WHEN `hawthorne dry-run` runs, THE dry run SHALL check each non-empty second-opinion command, with `<base>`
filled as the run's base, `<repo>` as `.` and `<prompt>` as `x`, against what a run never does. A refused command
SHALL appear as a REFUSED row naming its key, counted in "refused or denied". The dry run SHALL also say that the
reviewer will write `<name> second opinion: NOT RUN` for it.

R8. WHEN no second-opinion command is refused, THE dry run's output SHALL be byte-identical to 0.7.0's for the
same kit and run. No change SHALL be made to `lib/hawthorne/policy.sh`, the guards, the gate, the overlay's rules,
the kit hooks or the installer.

### One result schema (IA-6.1)

R9. THE core SHALL ship one JSON Schema for review and verify results, `lib/result/schema.json`, whose
`schema` field is `agent-kit-result/1` (design §3). `kit-info result-schema` SHALL print it.

R10. WHEN `kit-info result-check <file>` runs, THE kit-info SHALL exit 0 when the schema accepts the file. It SHALL
exit 1 when the schema refuses it, printing one line per problem with its JSON path and the reason. It SHALL exit 2
for a usage error or a file it can't read or parse.

R11. [PROPERTY] `kit-info result-check` SHALL accept every valid document built from design §3's fields. It SHALL
refuse every document with one rule broken: a required field missing, an unknown field, a value outside its enum,
a `kind` and `verdict` that don't belong together, or a wrong type. The property test SHALL run at least 200
generated cases.

R12. IF the schema file holds a keyword the checker doesn't implement, THEN `kit-info result-check` SHALL exit 2 and
name the keyword. It SHALL never accept a file it couldn't check in full.

### The verify result (IA-6.1)

R13. WHEN an agent-verify mode ends in a `VERIFY <mode>: PASS…` or `VERIFY <mode>: FAIL…` line, THE agent-verify
SHALL write `<mode>-result.json` in its log directory. That is `kind` `verify`, `verdict` `pass` or `fail`, the
summary line without colour codes, and one entry per step (label, kind, status, log path), and it passes
`kit-info result-check`. `agent-verify diff` and `agent-verify paths` write none.

R14. [PROPERTY] THE agent-verify SHALL remove `<mode>-result.json` before its first step, so a result file with
`verdict` `pass` exists only if the run that wrote it exited 0.

R15. agent-verify's stdout, stderr and exit status SHALL be unchanged from 0.7.0 on both mocks, in `fast` and `full`,
passing and failing. IF the result file can't be written, THEN agent-verify SHALL print one warning line on stderr,
and the exit status SHALL stay the same.

### The review result (IA-6.1)

R16. THE reviewer SHALL write the same review as JSON beside its review file (the review file's path with its
extension replaced by `.json`, `kind` `review`). It SHALL run `kit-info result-check` on that file until it exits 0.
The markdown file SHALL keep its verdict first line and its exact `- [confirmed]` and `- [dropped]` prefixes, which
`kit-status --check` and metrics read.

### Docs, notes and what holds

R17. ADAPTER.md SHALL document:
- the three keys and their placeholders;
- that a kit's settings must allow its second-opinion commands and exclude them from the sandbox when they need
  their login, as the web kit does for `codex review *` and `codex exec *`;
- the result schema, the two `kit-info` verbs and the verify result file.

`kit-info`'s header SHALL list the two verbs, with the `--help` range adjusted. `release-notes.md` SHALL list the
behaviour changes, and the test files taken from the diff.

R18. With the three keys at their defaults, every locked test SHALL pass unchanged on both mocks, apart from the
user's T1 edits (design §9).

## What changes and what must not

- **Changes:**
  - `lib/adapter.sh`, `ADAPTER.md`, `MIGRATION.md` and the mocks' `adapter.conf` (additions);
  - `agents/reviewer.md`, `skills/decide/SKILL.md` and `skills/formal-model/SKILL.md`, by the user (T1);
  - `bin/kit-info` (health, `result-schema`, `result-check`), the new `lib/result/`, `lib/verify/run.sh` and
    `lib/hawthorne/overlay.sh` (the dry run only);
  - new test files;
  - by the user: `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv`,
    `tests/fixtures/render-0.4.0.sha256` and one line of `tests/test-pipeline-agents.sh`.
- **Must not change:**
  - the guards and hooks (`hooks/`, `lib/kit-rules.sh`, `lib/kit-common.sh`), `lib/hawthorne/policy.sh`, the gate,
    the installer (`tools/kit-install.sh`, `lib/install/`) and `templates/settings.json`;
  - `WORKFLOW-RULES` and every other rules file, the ship skill and every other agent or skill;
  - agent-verify's output, `kit-status`, `kit-metrics` and every other locked test.

## Out of scope

- Passing the schema to the second opinion (`codex exec --output-schema`, `claude -p --json-schema`): backlog.
- The Hawthorne lead's structured output (B-74, v0.9.0; roadmap-1-0 D-7 A).
- `kit-status`, `kit-metrics` or the morning report reading the JSON results. They keep reading the markdown and the
  summary line.
- Rewording WORKFLOW-RULES' "review with a Codex second opinion", which `tests/test-pipeline-review.sh:72` pins, and
  the ship skill's "Claude + Codex review" description: backlog.
- Checking that the configured second-opinion tool is installed (`kit-info tools`). A kit that changes reviewer
  lists the tool in its own `CHECK_TOOLS`, as the web kit lists codex.
- Host adapters (IA-11.2, IA-11.3) and Hawthorne on other hosts.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, pinned text applied and planned, for tonight's stage | 2026-12-11 |
| M2 | core-0-8-0-review merged into main | 2026-12-13 |
