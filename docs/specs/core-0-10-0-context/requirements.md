# core-0-10-0-context: the context diet

Stage S2 of the campaign `docs/specs/core-0-10-0/campaign.md`: roadmap row IA-2 (B-29). It depends on S1, whose harness
measures it.

**+1 review:** T2's overlay line. Nothing else here changes a guard, a hook, the overlay or the installer.

Open decisions: none. In `decisions.md`: D-1 A (the brief format moves behind `kit-status decision template`) and D-2 A (five
skill descriptions are shortened, by the user). In `docs/specs/core-0-10-0/decisions.md`: D-3 A (at least 30% less text, and
the sweep's drop rules).

Defaults taken, for the user to correct at approval:
- The 30% counts what `tools/agent-eval.sh size` counts: the rendered rules and the descriptions of agents and skills. A
  kit's own rules files, a repo's AGENTS.md and the bodies of skills and agents aren't in it.
- Shorter command output (`--brief` flags, INBOX.md 2, phase 2) and this repo's own 20.8 KB AGENTS.md stay out. Both go to
  the backlog.

## Context

- The core's always-loaded text is 15,330 bytes at 0.9.1, about 3,800 tokens: CORE-RULES 8,902, WORKFLOW-RULES 3,040, and
  3,388 of descriptions. Main sessions in this repo start at a median of about 56,600 tokens (`kit-metrics context`,
  2026-12-26). So the gain is less text competing for attention in every session and helper, not a much smaller start.
- "Decision briefs" is the largest section (2,621 bytes), and is needed only when a question is asked.
- The Hawthorne and Moab sections repeat what their skills say. A night's helper agents don't load those skills, so what binds
  a helper has to stay in the rules.
- Tests pin much of the rest word by word: `test-steps-docs.sh`, `test-pipeline-rules.sh`, `test-pipeline-review.sh` and
  the three `test-core-rules-*` files.
- A prototype of the whole change measures 10,697 bytes, 30.2% less. Its drafts are
  `docs/proposals/core-0-10-0-context-rules-draft.patch` and `-locked-edit.patch`.

The readers are every agent in a repo with the kit. The user gets the same questions, steps and status lines as before.

## Requirements

### Size

R1. THE core's always-loaded text, as `tools/agent-eval.sh size` measures it on the stage branch, SHALL be at most 10,731 bytes
(70% of 0.9.1's 15,330).

R2. EACH change to the text SHALL be its own commit, so that one can be reverted alone after the sweep: the brief format, the
Unattended runs section, the Campaigns section, the Status section, the Copy-ready steps section, WORKFLOW-RULES, and the
descriptions (the user's).

### The decision-brief format

R3. WHEN an agent runs `kit-status decision template` THE command SHALL print, on stdout with exit 0, the format and the
filing rules that CORE-RULES.md's "Decision briefs" section holds at 0.9.1, with the kit's own enable marker, specs directory
and proposals directory filled in.

R4. THE command SHALL write nothing, and SHALL work in a linked worktree, in a workspace, and before any decision log exists.

R5. IF the command gets an argument THEN it SHALL refuse with exit 2 and a usage line.

R6. [PROPERTY] A brief made by filling every placeholder of the printed format SHALL pass `kit-status decision add`, and the
format printed as it is, unfilled, SHALL be refused.

R7. CORE-RULES.md SHALL keep, in its "Decision briefs" section: every question to the user is a brief and never a bare question;
run `kit-status decision list <log>` first; decided questions stay decided; run `kit-status decision template` for the
format; point the user to `/decide <log>`.

R8. WHILE a Hawthorne run is on, THE run's overlay SHALL allow exactly `kit-status decision template`, so that an agent can
write the brief of a task it parks. It SHALL allow nothing else that it didn't before.

### The other sections

R9. CORE-RULES.md's "Unattended runs" section SHALL keep what binds every agent in a run: nobody answers, so never ask or wait;
a question or a blocked command parks the task with its brief; commits stay local; every other rule stands. It SHALL point
at the `hawthorne` skill for the rest.

R10. EVERY rule removed from the always-loaded text SHALL still be said in the place the text points at: the `hawthorne` or
`moab` skill as it is today, `kit-status --help`, or the printed format. The stage's `release-notes.md` SHALL list each
removed rule with that place. A rule with no such place stays.

R11. [PROPERTY] No heading of CORE-RULES.md or WORKFLOW-RULES.md SHALL be renamed, removed or moved, on either mock kit.

### Descriptions

R12. THE five shortened descriptions (decide, hawthorne, moab, onboard, status) SHALL each keep the skill's slash command, where
it named one, and what the user would say to want it. EVERY agent and skill description SHALL be one line of valid YAML: no
`: ` or ` #` inside an unquoted value.

### What must not change

R13. No agent source, no skill body, no adapter key, and no default SHALL change. `kit-status decision add`, `answer`, `list` and
`show` SHALL behave as in 0.9.1.

R14. EVERY locked test SHALL pass unchanged. The one locked edit is the user's, before the stage: the five descriptions and
their ten sums in `tests/fixtures/render-0.4.0.sha256`.

### Proof

R15. BEFORE S2 merges, the user SHALL run a sweep on the stage branch's text, and `compare --rule diet` against the baseline SHALL
say KEEP. On DROP, the change behind the loss is reverted, and R1 is measured again.

## Out of scope
- `--brief` output for `kit-status`, `decision list` and `hawthorne report`; this repo's AGENTS.md; kits' own rules files; turning
  off connectors. The first two go to the backlog.
- The brief structure for agents (S4).

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, on main | 2026-12-26 |
| M2 | S2 finished overnight | 2026-12-27 |
| M3 | After-sweep says KEEP, and S2 merged | 2026-12-28 |
