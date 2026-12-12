# core-0-8-0-lean: lean code, the task-size note, the backlog in the pinned texts

Roadmap rows IA-8 and C-43 (v0.8.0; backlog B-9, B-11), backlog B-54 (roadmap-1-0 D-4 A) and B-102
(core-0-8-0-review D-1 B). Sources: INBOX.md items 8 and 9 (IA-8), the 0.4.0 plan's C-43 row
(`~/kits/core-0.4.0-plan.md:578`), B-54's entry and core-0-8-0-review's review r1 finding 2. Stage S5 of campaign
core-0-8-0 (roadmap-1-0 D-5 A), the fifth of six.

**Status:** approved by the user, 2026-12-12.

**Open decisions:** none. The user confirmed the milestones below at approval (M1 2026-12-12, M2 2026-12-14). Decided at planning (decisions.md): D-1 A (WORKFLOW-RULES' line in T1), D-2 B (R13 deferred, B-105).

**Decided in this spec, no brief needed** (reversible, and inside the roadmap's limits):
- **No knip, vulture or other dead-code tool.** INBOX.md 8 proposed knip in `agent-verify diff`, but IA-8's row is
  lines for agents, an advisory finding and a rule, and knip is a new tool for one stack. It goes in the backlog as an
  idea (filed at approval).
- **The comments rule goes in CORE-RULES.md**, as INBOX.md 9 recommended, so every kit and Codex get it. It sits
  after `## Copy-ready steps` and before `## Unattended runs`, where no locked test's order breaks
  (`tests/test-steps-docs.sh:94-98`, `tests/test-core-rules-background.sh`, `tests/test-core-rules-backlog.sh`).
- **A bloat finding is a finding with status `advisory`,** in the markdown (`- [advisory]`) and in the JSON twin. The
  schema's status enum gains one value; every document valid today stays valid, and the locked schema tests mutate
  with `maybe`, not `advisory` (`tests/test-result-schema-0-8-0.sh:391`). Metrics still count only `- [confirmed]`.
- **The reviewer lists backlog entries; the lead files them.** A reviewer often runs in a worktree, where
  `kit-status` can't write, and a run's overlay doesn't allow `kit-status backlog add` yet (B-58, v0.9.0). So the
  Hawthorne text says what to do when filing is refused, and the check-in files the rest.
- **`TASK_SIZE_NOTE` is required.** An empty value would render a planner with no size rule, so `kit-info health`
  FAILs it. Its default renders the planner byte for byte as today, so the planner's render sums move only where a
  mock sets the key.
- **B-102 needs no default change.** `codex --help` (checked 2026-12-12) has a top-level `-C, --cd <DIR>`, so a
  workspace kit sets `codex -C <repo> review --base <base>`. The core says so and warns; it doesn't pick the value.

**Already decided:**
- roadmap-1-0 D-4 A (B-54 is in v0.8.0, in this spec's attended text pass);
- roadmap-1-0 D-5 A (this is S5, and its pinned text is applied attended before the night);
- roadmap-1-0 D-6 A (this spec sets B-9, B-11, B-54 and B-102 `specced`; release-0-8-0 ticks the rows);
- core-0-8-0-review D-1 B (B-102's fix is here, with no locked edit);
- core-0-8-0-review D-3 C (review r2's four low findings on S4's fix round are fixed here, R17-R20);
- campaign core-0-7-0 D-7 A (no night task owns a locked test or a pinned source; the user edits them at the check-in).

## Context

Agents write more code than a task needs, and nothing in the kit says not to: the implementer has no smallest-change
guidance, and the reviewer drops anything without a failing test or repro, so bloat is dropped by design (INBOX.md 8).
The kit also says nothing about code comments, and agent-written code restates lines and narrates changes (INBOX.md 9).

The planner's "~200 changed lines per task" is fixed text, but kits run stricter rules (the 0.4.0 plan's C-43: a kit
states 150 lines of code and 150 of tests).

The backlog (0.7.0) exists, but the pinned texts that meet unfixed work don't name it: the reviewer's step 8, the
Hawthorne lead's "anything else in a subagent's output", Moab's "Still open" and the ship skill's review step (B-54).
S4's night showed the cost: a confirmed finding stayed unfiled, and an exit criterion failed on it.

And in a workspace, the reviewer's per-repo second opinion can't target each repo at the default command (B-102).

Users: every kit's agents (implementer, reviewer, planner, the leads) and the people who read their reviews. Why now:
v0.8.0 is the release for the agents' text and the reviewer rows (roadmap plan.md "0.8.0"), and S4 just changed the
reviewer and its schema.

## Requirements

### Lean code (IA-8)

R1. THE implementer agent SHALL say: write the least code that does the task; use what the repo, the language's
standard library or the platform already has before adding anything; no abstraction, option or config the task doesn't
ask for; no new dependency unless the spec gives the reason; delete what the change leaves unused; never cut
validation, security, accessibility or error handling to save lines; comments follow CORE-RULES' Code comments.

R2. THE reviewer agent SHALL report bloat (code the branch adds that repeats what the repo, the standard library or
the platform already has, that nothing uses, or that the spec didn't ask for) as `- [advisory]` lines with file:line
and what to reuse or remove, with no repro needed, AND an advisory line SHALL never change the verdict.

R3. THE result schema (`lib/result/schema.json`) SHALL accept a finding whose `status` is `advisory`, requiring only
`status`, `title` and `source`, AND `kit-info result-check` SHALL accept a review holding one (exit 0) and refuse an
advisory missing `title` or `source` (exit 1, naming the path). Every document the 0.8.0 S4 schema accepts SHALL still
be accepted.

R4. CORE-RULES.md SHALL have one `## Code comments` section, after `## Copy-ready steps` and before `## Unattended
runs`, of at most 10 lines with its heading, saying: comment why, not what (a constraint, a trap, a decision citing
D-<n> or the spec, an invariant that isn't obvious); no comment that restates the next line, narrates the change,
labels the obvious or addresses the reviewer; docstrings on public interfaces only; a comment the code now
contradicts is fixed or deleted in the same change; one bad and one good example.

### Task size (C-43)

R5. THE core SHALL have an adapter key `TASK_SIZE_NOTE`, default `~200 changed lines per task`, AND the planner SHALL
render its size line as `- <TASK_SIZE_NOTE>.`, AND WORKFLOW-RULES.md SHALL render "Small tasks (<TASK_SIZE_NOTE>)".

R6. WHEN `TASK_SIZE_NOTE` is at its default THE planner render SHALL be byte-identical to the 0.7.0 planner's on every
mock whose adapter doesn't set it.

R7. IF `TASK_SIZE_NOTE` is empty, or holds `{{` or a backtick, THEN `kit-info health` SHALL print exactly one
`FAIL adapter TASK_SIZE_NOTE …` line and exit 1; otherwise it SHALL print no line for the key.

### The backlog in the pinned texts (B-54)

R8. THE reviewer agent SHALL list everything it found that the branch won't fix (a real but out-of-scope `[dropped]`
line, a known limit) under `## Backlog` at the end of the review file, as `- <kind>: <title>` with one line of detail,
for the lead to file with `kit-status backlog add`.

R9. THE Hawthorne skill SHALL tell the lead that a backlog entry is not a question: file it with `kit-status backlog
add`, AND IF the run refuses that, THEN list it under Known limits in the spec's release-notes.md and its evidence file
for the check-in.

R10. THE Moab skill's check-in SHALL tell the lead to file, with `kit-status backlog add`, what the night listed but
couldn't file (a review's `## Backlog`, release-notes' Known limits, an exit criterion's note).

R11. THE ship skill's review step SHALL send `[advisory]` lines to an implementer only when the fix is small and inside
the task's files, AND SHALL file each `## Backlog` line and each confirmed finding left unfixed with `kit-status
backlog add`.

### A workspace's second opinion (B-102)

R12. ADAPTER.md's `SECOND_OPINION_CMD` row and MIGRATION.md's 0.8.0 notes SHALL tell a multi-repo workspace kit to
set a command that names `<repo>`, with `codex -C <repo> review --base <base>` as the example.

R13. **Deferred (D-2 B, backlog B-105):** S5 ships R12 only; this WARN needs locked-test edits at a later check-in.
WHILE `WORKSPACE_MODE` is `multi-repo-workspace`, IF `SECOND_OPINION_CMD` is non-empty and holds no `<repo>`,
THEN `kit-info health` SHALL print exactly one `WARN adapter SECOND_OPINION_CMD …` line naming `<repo>` and `-C`, and
its exit status SHALL be what it would be without that line. It SHALL print no such line for a single repo, an empty
command or a command holding `<repo>`.

### Review r2's findings on S4 (core-0-8-0-review D-3 C)

R17. WHEN a verify step's label holds any control character below 0x20 THE result file SHALL still be written, and
`result-check` SHALL accept it, with the label coming back whole (r2 finding 1).

R18. WHEN a failing step's label holds a newline or another control character THE result's `summary` SHALL hold one
line, and `result-check` SHALL accept the file (r2 finding 2).

R19. IF the schema holds a `$ref` that isn't `#/$defs/<name>` naming a definition (after decoding `~1` and `~0`),
THEN `result-check` SHALL exit 2 naming it; a `$ref` naming a definition SHALL check as before (r2 finding 3).

R20. IF a document holds a number form outside JSON's grammar (`01`, `+1`, `1.`, `.5`), THEN `result-check` SHALL
exit 2; the same text inside strings SHALL pass (r2 finding 4).

### Holding still

R14. [PROPERTY] For any `TASK_SIZE_NOTE` drawn from a safe alphabet (letters, digits, spaces, `~`, `-`, `,`, `.`,
`(`, `)`), the planner render SHALL hold exactly one line `- <value>.` and otherwise equal the default render with the
default text replaced, and WORKFLOW-RULES' render SHALL hold `Small tasks (<value>)` once. (At least 200 cases.)

R15. [PROPERTY] For any valid review document, adding findings with `status` `advisory` and any title and source
SHALL keep `result-check` at exit 0, and dropping `title` or `source` from one SHALL give exit 1 at that path.
(At least 200 cases.)

R16. WITH every new key at its default, every locked test SHALL pass unchanged, apart from the user's T1 edits.

## What changes, and what must not

- Changes: `agents/implementer.md`, `agents/reviewer.md`, `agents/planner.md`, `skills/hawthorne/SKILL.md`,
  `skills/moab/SKILL.md`, `skills/ship/SKILL.md` (by the user, T1); `lib/adapter.sh`, `ADAPTER.md`, `MIGRATION.md`,
  `tests/mocks/web/kit/adapter.conf` (additions; T2, by day); `bin/kit-info` (health), `lib/result/schema.json`,
  `rules/CORE-RULES.md`, `rules/WORKFLOW-RULES.md`; new test files; this spec's release-notes.md.
- Changes for R17-R20 only (D-3 C): `lib/verify/run.sh` (`av_json`, `av_result`), `lib/result/check.jq`, `bin/kit-info`
  (`cmd_result_check`).
- Must not change: `hooks/`, `lib/kit-rules.sh`, `lib/kit-common.sh`, `lib/hawthorne/` (policy, overlay, gate, guard),
  `lib/install/`, `tools/kit-install.sh`, `templates/settings.json`, the rest of `lib/verify/`, any locked test or
  fixture outside T1, and any existing mock line.

## Out of scope

- knip, vulture, jscpd or any dead-code scan in `agent-verify` (backlog idea, filed at approval).
- Running `/simplify` from the reviewer or the ship skill.
- An overlay rule allowing `kit-status backlog add` in a run (B-58, v0.9.0).
- Changing the default `SECOND_OPINION_CMD` (core-0-8-0-review D-1, option C, not chosen).
- WORKFLOW-RULES' and the ship skill's "Codex" wording (core-0-8-0-review's known limit).

## Milestones

Confirmed by the user at approval, 2026-12-12.

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, pinned text applied and planned, for tonight's stage | 2026-12-12 |
| M2 | core-0-8-0-lean merged into main | 2026-12-14 |
