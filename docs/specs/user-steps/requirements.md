# user-steps: copy-ready steps for the user

Inbox item 13. Stage S1 of the core-workflow campaign, sharing the night with core-hooks.

**Decided in the campaign log (`core-workflow`), 2026-11-14:**
- **D-3: A.** core-hooks' shell guard and Hawthorne's forbidden list refuse running a file under `ACTIONS_DIR`
  (`bash`, `sh`, `source`, `.`, or the path itself); reading one stays allowed. T2's rule text says so.
- **D-5: A.** Before S1, the user changes `tests/test-kit-info.sh` once so its two key lists come from
  `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`. T2 adds `ACTIONS_DIR` there.

user-steps D-1 (the fenced step format) and D-2
(`.agent/actions/` per repo, key `ACTIONS_DIR`) are decided: see `decisions.md`.

## Context
Agents tell the user to run things all the time: hand-offs, `needs input:`, `/decide` follow-ups, status answers,
the morning report, `kit-status mark` lines. Six places in the core ask for "the exact command" (CORE-RULES.md:66;
hawthorne SKILL.md:19,53,162; status SKILL.md:16; moab SKILL.md:23), and none of them says what that looks like. So
every agent improvises: a command inline in a sentence, a multi-line chain that carries on after a failure, a
placeholder, or a line of dashes that the chat's Markdown turns into a heading.

**Who:** the one person running the kit, either at the keyboard (chat, bash or zsh, or `!` in the session) or reading
the morning report. The writers are agents (leads, skills) and two scripts (the morning report, and the Moab
check-in that copies it).

**Why now:** it rides in S1, so S3's pipeline templates (core-pipeline) can cite one rule instead of restating it.
Later, item 14 looks for a step block to decide whether a push is worth sending.

## The rule other specs cite: "Copy-ready steps"
The `## Copy-ready steps` section of `rules/CORE-RULES.md`, cited as **CORE-RULES § Copy-ready steps**. Its checker is
`steps_lint` in `lib/steps.sh`. It defines three things:

- **Step block** (D-1): a header line `**Step <n> — <what it does>**`, optionally followed by `(expect: …)`,
  `(optional: <when to skip>)` or `(in your own terminal)`. Then optional prose lines, then a fence: ```` ```bash ````
  for the shell, or ```` ```text ```` for something typed into Claude Code. The fence holds the command and nothing
  else. A `---` line separates steps and opens and closes the list, with a blank line before every `---`. A **manual
  step** (opening a PR in a browser) has a header and prose, and no fence.
- **Action script** (D-2): anything that takes more than one command goes in
  `<ACTIONS_DIR>/<NN>-<slug>.sh`. `ACTIONS_DIR` defaults to `.agent/actions`, relative to the agent's checkout. The
  step block is then `bash <absolute path>`.
- **Generated step:** a step block printed by a core or kit script. It keeps the same shape, but its fence may hold
  several lines, comment lines included, because that script's tests run the block as written.

The full text of the section is in design.md.

## Requirements

### The rule
- R1. THE core SHALL define the format in a `## Copy-ready steps` section of `rules/CORE-RULES.md`. The section holds
  one complete example step block, the action-script rules and the generated-step exception, in at most 330 words as `wc -w` counts them, example included (it loads in every session).
- R2. WHEN an agent gives the user a command to run THE rule SHALL require a step block, never a command only inline in
  a sentence.
- R3. THE rule SHALL require each step block's fence to hold one command, pasteable as it is into bash or zsh. That
  means absolute or `~` paths, arguments quoted where zsh would glob them, and no `$ ` prompt, output or `#` comment.
- R4. IF a value is truly unknown THEN the rule SHALL require the step to say so above the block and to write it as
  `<what goes here>`, the only placeholder form.
- R5. THE rule SHALL require steps to be numbered from 1 in each message, in the order to run them, with `(optional: …)`
  on a step that can be skipped and `(in your own terminal)` on a command that refuses inside Claude Code
  (`hawthorne start`, `moab approve|preflight|start|resume`).
- R6. WHEN a step takes more than one command (a chain with `&&`, `;` or `|`, or more than one line) THE rule SHALL
  require an action script, written with the file tool and never with a shell heredoc. It holds
  `#!/usr/bin/env bash`, `set -euo pipefail`, a header comment saying what it does and what success looks like, and an
  `echo` before each command, and never a secret. It goes at `<ACTIONS_DIR>/<NN>-<slug>.sh`, where NN is the next free two-digit number.
  The step says in one line what the script runs, and its block is `bash <absolute path>`.
- R7. THE rule SHALL say that action scripts are the user's to run, that an agent never runs one, and that the shell
  guard refuses it (core-workflow D-3: A; core-hooks builds the guard rule and the forbidden-list entry).
- R8. WHILE an agent reports to a lead (a subagent, or an agent in a worktree) THE rule SHALL require it to list the
  commands in its final message and not to write action scripts or number steps. The lead writes those.
- R9. WHEN an agent first gives shell steps in a session THE rule SHALL require it to say once that a step can be run in
  the session by typing `! ` before it, except for steps marked `(in your own terminal)`.
- R10. WHEN an agent relays a generated step THE rule SHALL require it to keep the lines, number and order exactly as
  printed.

### The key
- R11. THE adapter SHALL have a key `ACTIONS_DIR` (kind `s`, default `.agent/actions`): a directory relative to the
  repo or workspace root. `kit-info` prints it, `kit-info render` fills `{{ACTIONS_DIR}}`, and CORE-RULES names the
  directory through it.

### The checker
- R12. `lib/steps.sh` SHALL provide `steps_lint [--generated] <file|->`. On a conforming input it exits 0 and prints
  nothing. Otherwise it prints one `<line>: <problem>` per violation and exits 1. It checks the header form;
  numbering that runs from 1 with no gaps; a header followed, after optional prose, by a ```` ```bash ```` or
  ```` ```text ```` fence or by a manual step's prose; every fence closed; a body that isn't empty; a one-line body
  without `--generated`; no body line starting `$ `; no body line starting `#` without `--generated`; a blank line
  before every `---`; and `---` before every header and after the last step. Fences that no header precedes are
  ignored.
- R13. [PROPERTY] `steps_lint` SHALL accept every well-formed step list a generator builds (1–9 steps; bash, text or
  manual; with or without prose and expect/optional notes). For each single mutation it SHALL fail and name the
  mutated line: a removed blank line before `---`, a second body line without `--generated`, a `$ ` prompt, a skipped
  number, an unclosed fence, or a missing `---` after the last step.
- R14. `lib/steps.sh` SHALL provide `steps_count <file|->`, which prints how many step headers its input holds (0 when
  none). Item 14 will use it later. It also provides the emitters the report uses: `steps_reset`, `steps_step`,
  `steps_body` and `steps_end`, whose output passes `steps_lint --generated`.
- R15. `lib/steps.sh` SHALL need nothing beyond bash and the coreutils and awk the core already uses, and SHALL hold no
  state outside the variables it names.

### The morning report and its template
- R16. WHEN `hawthorne report` writes `## Morning actions` THE report SHALL present every command in generated step
  blocks, numbered from 1 across the whole section in the order to run them. `steps_lint --generated` SHALL pass on
  that section for every scenario: remote, no remote, workspace, a campaign stage, partial, and with and without
  evidence.
- R17. [PROPERTY] THE command lines inside the Morning actions fences (comments included, in order) SHALL be exactly the
  lines 0.2.3 printed for the same run state, wherever the kit's template has no `step:` line. Only the prose comments
  that 0.2.3 printed inside a fence (`# once it's merged:`, `# deploy …`, `# this repo has no remote …`,
  `# once it's merged, the next check-in …`, and a workspace's `# <repo>` lines) move into step headers and
  prose. The cleanup block's comment lines stay.
- R18. THE morning-actions template SHALL accept two line prefixes. `step: <title>` starts a step, and `note: <text>`
  adds a prose line to the current step, or to the spec's section when no step has started yet. The existing
  `{{?EVIDENCE}}` and `{{!EVIDENCE}}` prefixes apply first, and placeholders are filled in titles and notes. A step with
  no command lines is a manual step.
- R19. IF a kit's template has no `step:` line THEN the report SHALL render it as one generated step titled
  `Send <ship> for review`, holding the template's lines as today, so the kits' current templates and both mock kits'
  keep working unchanged.
- R20. THE core's `templates/morning-actions.txt` SHALL use `step:` lines: switch to the ship branch, push it, and open
  the review unit (a manual step naming the base and title, plus the evidence file when there is one).
- R21. THE report SHALL put each `kit-status mark` line, each local review and merge line, and each workspace `cd` line
  in its own step. Deploy steps are marked `(optional: skip if you don't deploy this)`. The cleanup is one generated
  step under the existing `### Clean up merged worktree branches` heading, as its first ```` ```bash ```` block.

### The skills and rules that ask for commands
- R22. Every place in `rules/CORE-RULES.md` and `skills/{hawthorne,moab,status,decide}/SKILL.md` that tells the agent to
  give the user a command SHALL point to Copy-ready steps. The phrase "the exact command" SHALL no longer appear in
  them, and the hawthorne and moab skills' own examples of user commands (`hawthorne start`, `moab approve`,
  `moab start`) SHALL be step blocks that pass `steps_lint`.
- R23. `/hawthorne report` and `/moab checkin` SHALL say to relay the morning actions' step blocks as printed (R10).

### What must not change
- R24. Every existing test under `tests/` SHALL pass unchanged (D-1). Hawthorne's state, decisions, stop conditions and
  forbidden list, Moab and kit-status SHALL behave as before. Only the layout of the Morning actions section changes.
- R25. `tests/test-clean.sh` SHALL pass, so nothing kit-specific or personal goes in.
- R26. Every core template SHALL still render on both mock kits with no unknown `{{KEY}}`.

What a script can't check: whether agents follow R2–R10 in chat. Tests check that the rule says it (R1, R22) and that
its examples pass the checker. Following it is a matter for review.

## What changes, and what must not
- **Changes:** `rules/CORE-RULES.md`, `skills/{hawthorne,moab,status,decide}/SKILL.md`, `templates/morning-actions.txt`,
  `lib/steps.sh` (new), `lib/hawthorne/report.sh` (the layout of `hw_actions_for`, `hw_local_actions` and
  `hw_section_actions`, and the cleanup's wrapping), `lib/adapter.sh` (one key line), `ADAPTER.md` (the key row and the
  template grammar), `README.md` (the layout lines), new tests `tests/test-steps.sh`, `tests/test-steps-docs.sh` and
  `tests/test-steps-report.sh`, and one added line in `tests/mocks/workspace/kit/adapter.conf`.
- **Must not change:** existing test files, `lib/status/`, `lib/moab/`, `bin/`, `hooks/`, `lib/hawthorne/{run,policy,
  overlay,session}.sh`, and the web kit.

## Out of scope
- The web kit's ship skill and WEB-RULES (its "wrap multi-line snippets in `bash -c`" line). core-pipeline's templates
  replace them in S3, and the web kit's slimming night removes the old copies.
- Item 14's notifications. This spec only provides `steps_count`.
- The "Blocked command" blocks in the report's Needs you section. They record what was blocked; they aren't steps.
- Listing or cleaning old action scripts, and listing them across repos.
- Changing `kit-status`'s own "Next:" lines.
- The guard against agents running action scripts: core-hooks builds it (core-workflow D-3: A, its R31a and R31b).

## Milestones
None: the campaign's budget governs (specs-brief). The table is left empty on purpose.

| id | milestone | target |
|---|---|---|
