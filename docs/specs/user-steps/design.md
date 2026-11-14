# user-steps: design

This spec adds one rule (CORE-RULES § Copy-ready steps), one adapter key (`ACTIONS_DIR`) and a small library
(`lib/steps.sh`: a checker and the emitters). The morning report and the core's skills are brought into line with the
rule. Hawthorne's logic doesn't change; only how its Morning actions section is laid out.

The brief's default layout holds, with one addition: `lib/hawthorne/report.sh` and `lib/steps.sh`. The exit criterion
"templates/morning-actions.txt uses it" can't be met by the template alone, because the report wraps the template's
lines in its own fence (`report.sh:115-143`), so the report has to emit the step blocks.

## Components touched

| file | change | owner task |
|---|---|---|
| `lib/steps.sh` (new) | `steps_lint`, `steps_count`, `STEPS_HEADER_ERE`, the emitters | T1 |
| `tests/test-steps.sh` (new) | unit and property tests for `lib/steps.sh` | T1 |
| `lib/adapter.sh` | one `KA_KEYS` line: `ACTIONS_DIR` | T2 |
| `ADAPTER.md` | the `ACTIONS_DIR` row | T2 |
| `tests/mocks/workspace/kit/adapter.conf` | one added line, `ACTIONS_DIR=.agent/for-you` (D-1: additions only) | T2 |
| `rules/CORE-RULES.md` | the new section, and line 66 | T2 |
| `skills/{hawthorne,moab,status,decide}/SKILL.md` | point to the rule; examples as step blocks | T2 |
| `tests/test-steps-docs.sh` (new) | the rule's text, the examples, renders, the key | T2 |
| `lib/hawthorne/report.sh` | the Morning actions layout, and the template's `step:` and `note:` prefixes | T3 |
| `templates/morning-actions.txt` | `step:` lines | T3 |
| `ADAPTER.md` | the template grammar under "The morning-actions template takes" | T3 |
| `README.md` | the layout lines for `lib/steps.sh` | T3 |
| `tests/test-steps-report.sh` (new) | real reports on both mock kits, linted and compared | T3 |

## The rule: text for `rules/CORE-RULES.md`
It goes after "Decision briefs" and before "Unattended runs", at about 310 words (`wc -w`). Line 66, "Give the user the exact
command.", becomes "Give the user the command as a step (Copy-ready steps)." The section's text is between the
4-backtick fences below, which are not part of it:

`````markdown
## Copy-ready steps
Every command you give the user is a numbered step, wherever it appears (hand-offs, `needs input:`, `/decide`, status,
`kit-status mark`), and never only inline in a sentence.

````
---

**Step 1 — Push the ship branch** (expect: `branch 'ship/x' set up to track 'origin/ship/x'`)
```bash
git push -u origin ship/x
```

---
````
- **One command per block,** pasteable into bash or zsh as is: absolute or `~` paths, globs quoted, no `$ ` prompt,
  output or `#` comment. A truly unknown value: say so above the block, and write `<what goes here>`.
- A blank line before every `---`, or Markdown turns the line above into a heading.
- Number steps in the order to run them, from 1 in each message. Mark `(optional: <when>)`, and mark
  `(in your own terminal)` on a command that refuses inside Claude Code. Claude Code input (`/decide x`) goes in a
  `text` fence. A step done by hand (a PR in the browser) has no fence: say what to do, and where.
- **More than one command** (`&&`, `;`, `|`, a second line) goes in an action script. Write it with the file tool,
  never a heredoc, to `{{ACTIONS_DIR}}/<NN>-<slug>.sh` in your checkout (NN: the next free number). It holds
  `#!/usr/bin/env bash`, `set -euo pipefail`, a header comment on what it does and what success looks like, an `echo`
  before each command, and no secrets. The step says what it runs, and its block is `bash <absolute path>`. Only the
  user runs action scripts (the shell guard refuses yours).
- Reporting to a lead (a subagent, a worktree): list the commands. The lead writes the steps and scripts.
- The first time you give shell steps in a session, say one can be run here by typing `! ` first.
- A script's own steps (the morning report's) may hold several lines: relay them exactly as printed, numbers included.
`````

core-workflow D-3 is A, so "Only the user runs action scripts." carries "(the shell guard refuses yours)". That's T2's
only dependency on D-3.

## Skill edits (T2)

| file:line (today) | today | becomes |
|---|---|---|
| hawthorne :19 | "or give the user the exact command" | "or give it to the user as a step (CORE-RULES, Copy-ready steps)" |
| hawthorne :53-56 | "print the one command" and a bare fence with `hawthorne start` | a step block: `**Step 1 — Start the night** (in your own terminal)` with a `bash` fence |
| hawthorne :80 | "park the task with the exact command" | "park the task with the command as it was blocked" |
| hawthorne :152 | "Write the exact command to a file" | "Write the blocked command, as it was, to a file" |
| hawthorne :162 | "the morning actions as exact commands for the user to run" | "the morning actions' step blocks exactly as printed: numbers, lines and order" |
| moab :23 | "Give the user the exact command." | "Give each as a step marked `(in your own terminal)` (CORE-RULES, Copy-ready steps)." |
| moab :46, :61, :67 | `moab approve <campaign>`, `moab start <campaign>` inline | step blocks, marked `(in your own terminal)` |
| moab :55 | "Show the ones the report lists" | "Relay the report's step blocks as printed" |
| status :16 | "with the exact command for each" | "each as a step (CORE-RULES, Copy-ready steps)" |
| decide :53 | "give the user that command" | "give it as a step" |
| decide :60-61 | "the exact command (usually `/{{SKILL_SHIP}} <spec>`)" | "as a step in a `text` fence (usually `/{{SKILL_SHIP}} <spec>`)" |

The examples in the skills keep their `<campaign>` placeholders, because a skill describes the step, and the agent
fills in the value when it gives it.

## `lib/steps.sh` (T1)
Sourced. It defines functions and `STEPS_N` and nothing else (R15), and needs only bash and awk.

```bash
STEPS_HEADER_ERE='^\*\*Step ([1-9][0-9]*) — [^*]+\*\*( .*)?$'   # the em dash, U+2014, between spaces
steps_lint [--generated] <file|->   # exit 0 silent; else "<line>: <problem>" lines, exit 1
steps_count <file|->                # number of lines matching STEPS_HEADER_ERE
steps_reset                         # STEPS_N=0: call at the start of each numbered list (a message, a report section)
steps_step <title> [<prose line>...]  # prints "", "---", "", the header for step STEPS_N+1, then each prose line
steps_body <lang>                   # prints a <lang> fence (bash or text) around stdin's lines
steps_end                           # prints "", "---", "": closes the list
```
- `steps_step` strips `*` from the title, so a spec title can't break the header.
- The emitters keep `STEPS_N` in the caller's shell. Inside `$(...)` the count is lost, so callers run them directly
  (the report does).
- Problems `steps_lint` names, word for word: `no blank line before ---`, `no --- before step N`, `step N: expected
  step M`, `malformed step header`, `step N: fence must be bash or text`, `step N: empty block`, `step N: more than one
  line`, `step N: a $ prompt`, `step N: a # comment`, `step N: text after the block`, `step N: neither a block nor what
  to do`, `unclosed fence`, `no --- after the last step`.

## State machine: the checker
`steps_lint` reads its input line by line (awk), in one of six states.

| state | line | goes to | problem |
|---|---|---|---|
| out | ```` ``` ```` or longer, of any language | ignored fence (closed only by the same marker) | |
| out | a header | head | if the last non-blank line isn't `---`: `no --- before step N`; if it isn't numbered next: `step N: expected step M` |
| out | starts `**Step ` but isn't a header | out | `malformed step header` |
| head, prose | ```` ```bash ```` or ```` ```text ```` | fence | |
| head, prose | any other fence | fence | `fence must be bash or text` |
| head, prose | `---` | out | from head: `neither a block nor what to do` (a manual step needs prose) |
| head, prose | other text | prose | |
| fence | ```` ``` ```` | after | `empty block` if it had no lines |
| fence | a body line | fence | `more than one line` (unless `--generated`), `a $ prompt`, `a # comment` (unless `--generated`) |
| after | `---` | out | |
| after | other text | after | `text after the block` |
| any | `---` with a non-blank line just before it (outside a fence) | (as above) | `no blank line before ---` |
| end of input | in fence | | `unclosed fence` |
| end of input | the last step not followed by `---` | | `no --- after the last step` |

## The morning report (T3)
`hw_section_actions` calls `steps_reset` once, so the numbers run across the whole section. Each spec's section
keeps its `### <slug>` heading and its Partial, Stacked and Evidence lines, then a list of steps closed by `steps_end`.
A new line follows the opening sentence: "Blocks with `#` lines are for bash; in zsh, run `setopt interactivecomments`
first." The report's own comments move into headers and prose, and its command lines stay byte for byte (R17).

| today, inside the spec's fence | becomes |
|---|---|
| the template's lines, with no `step:` line | `Step n — Send <ship> for review`, a `bash` block of those lines (in a workspace: `… in <repo> for review`) |
| the template's lines, with `step:` and `note:` | one step per `step:`, with `note:` lines as its prose, and a manual step when there are no commands |
| `# <repo>`, `cd <repo>` (workspace) | `Step n — Go to <repo>`, block `cd <repo>` |
| `cd <main>` (workspace) | `Step n — Go back to the workspace root`, block `cd <main>` |
| `# this repo has no remote, so the review is yours, locally: read …` | prose under `Step n — Read the change`, block `git diff <onto>...<ship>` |
| `git switch <onto> && git merge --no-ff --no-edit <ship>` | `Step n — Merge it into <onto>`, the same one line |
| `kit-status mark <slug> pr-open` | `Step n — Record that the <REVIEW_UNIT> is open` |
| `# once it's merged:` and `kit-status mark <slug> merged` | `Step n — Once it's merged, record it` |
| `# deploy to <b> (…see the evidence file), then:` and `kit-status mark <slug> deployed <b>` | `Step n — Once it's deployed to <b>, record it (optional: skip if you don't deploy this)`, with the prose "The kit doesn't know this repo's deploy command: see the evidence file." |
| the same, with no stages known | as above, with `deployed <stage>` and prose saying to put the stage's name in place of `<stage>` |
| `# once it's merged, the next check-in picks it up: moab checkin <camp>` | a manual step, `Step n — Once it's merged, the next check-in picks it up`, with the prose "`moab checkin <camp>` sees the merge." |
| `# the kit's morning-actions template is missing: <tpl>` | a prose line in the spec's section; no step |
| the cleanup fence | `Step n — Remove the night's merged worktrees and branches`, the same lines (comments included) as the first `bash` block under `### Clean up merged worktree branches` |

The cleanup stays one block because `tests/test-contract.sh:195` runs that first block as written, and D-1 locks that
test. `hw_cleanup_lines` still runs in `$(...)` and returns lines. The caller emits the step.

### The template grammar (`hw_actions_for`)
Each line goes through these steps, in order:
1. The `{{?EVIDENCE}}` and `{{!EVIDENCE}}` prefixes.
2. Placeholders: `{{SHIP}}`, `{{BASE}}`, `{{SLUG}}`, `{{TITLE}}`, `{{EVIDENCE}}`, `{{EVIDENCE_Q}}`, `{{REPO}}`,
   `{{REVIEW_UNIT}}`.
3. The prefix: `step: <title>` closes the current step and opens one; `note: <text>` adds prose (to the spec's section,
   if no step has opened yet); any other line is a command line of the current step.

A template with no `step:` line is one step, with the default title. The prefixes aren't `{{...}}` on purpose:
`kit-info render` rejects unknown `{{KEY}}`s, and core-pipeline's "every template renders" check must not trip on
this one.

The core's new `templates/morning-actions.txt`:
```
step: Switch to {{SHIP}}
git switch {{SHIP}}
step: Push it
git push -u origin {{SHIP}}
step: Open a {{REVIEW_UNIT}} from {{SHIP}} into {{BASE}}, titled "{{TITLE}}"
{{?EVIDENCE}}note: Describe it with {{EVIDENCE}}.
```
That's the same three actions as today, with the comment now a manual step.

### An example: a web-mock spec with a remote and evidence, and the mock's old-style template
````
### nightly
Evidence: `.agent/evidence/ship/nightly.md`

---

**Step 1 — Send ship/nightly for review**
```bash
git switch ship/nightly
git push -u origin ship/nightly
gh pr create --base main --head ship/nightly --title "nightly" --body-file .agent/evidence/ship/nightly.md
```

---

**Step 2 — Record that the PR is open**
```bash
kit-status mark nightly pr-open
```

---

**Step 3 — Once it's merged, record it**
```bash
kit-status mark nightly merged
```

---

**Step 4 — Once it's deployed, record the stage** (optional: skip if you don't deploy this)
The kit doesn't know this repo's deploy command or stages: see the evidence file, and put the stage's name in place of `<stage>`.
```bash
kit-status mark nightly deployed <stage>
```

---
````

## Data model and API
There's no data model and no stored state. One key (below). The API is `lib/steps.sh`'s functions, as above.

## Authorization
Agents write steps and action scripts, and only the user runs them (R7). Nothing new is allowed. Under D-3 (A),
core-hooks makes "never run one" a rule in its shell guard and in Hawthorne's forbidden list. Action scripts live in
the git-excluded `.agent/`, so they're never committed or released.

## Failure modes
- **The template is missing:** a prose line, and no steps for that spec. Today it's a comment in a fence.
- **`step:` with an empty title:** it takes the default title.
- **A spec title holding `*`:** the emitter strips it.
- **Two sessions pick the same NN in one checkout:** the slug differs, so the names do too. With the same NN and the
  same slug, the Write tool refuses to overwrite a file it hasn't read.
- **A script left in a worktree that cleanup removes:** worktree agents don't write scripts (R8), so this happens only
  to a background session that leaves its own worktree, which it named in its report.
- **Pasting a generated multi-line block with `#` lines into zsh:** the intro line says to `setopt
  interactivecomments`. Chat blocks hold no comments (R3).
- **Pasting a later step from another directory:** in a workspace, every repo's steps begin with a `cd` step. A
  single repo's steps assume its root, as today.
- **The checker itself is wrong:** the property test (R13) and the linting of real reports (R16) catch it.

## Security and privacy
- The step format adds no content beyond what the report and the agents print today: no secrets, and action scripts
  never hold one (R6).
- Notifications aren't touched; ADAPTER.md's content-free rule holds.
- The convention does make a guard tripwire easier to miss: a script under a known path that runs blocked commands.
  core-workflow D-3 (A) answers it with a guard rule on that path.

## Production actions for the user
None. Nothing here deploys, migrates or needs an env var.

## Formal model
None is needed. There's no concurrency and no state over time; the checker is a deterministic parser, covered by
property tests.

## Adapter keys

| key | default | layer (D-21) | read by | read by a hook? |
|---|---|---|---|---|
| `ACTIONS_DIR` | `.agent/actions` (kind `s`) | core | `kit-info render` (CORE-RULES, and core-pipeline's templates later); `kit-info` | **yes** (D-3: A): core-hooks' shell guard and Hawthorne's `policy.sh`, once per process through `ka_val` (parse-once, no subshell) |

Its own cases go in a new test file (`tests/test-steps-docs.sh`), because D-1 locks `tests/test-kit-info.sh`. That
file's two exact key lists (:68, :197) read their rows from fixtures under core-workflow D-5 (A): T2 adds the key's
line to `tests/fixtures/kit-info-defaults.tsv` and to `-full.tsv`, in `KA_KEYS` order. The mock value goes in
`tests/mocks/workspace/kit/adapter.conf`, so the test sees a non-default value honoured.

## Interfaces with the other core-workflow specs
**This spec gives:**
- **Everyone:** the rule, cited as "CORE-RULES § Copy-ready steps"; the key `ACTIONS_DIR`, and `{{ACTIONS_DIR}}` in
  templates; `lib/steps.sh`'s `steps_lint [--generated]` for tests that check a template's example steps.
- **core-pipeline:** its spec, ship, verify and onboard templates and the generic rules template cite the rule rather
  than restate it. Every command they tell the agent to hand to the user is a step: ship's push-and-PR hand-off (the
  web kit's ship SKILL.md:48,54 today), and onboard's list of outward commands. The rules template drops WEB-RULES'
  "wrap multi-line snippets in `bash -c`" line, which the action-script rule replaces. Their tests can lint the step
  blocks in rendered templates with `steps_lint`. Suggestion: also check that "the exact command" doesn't appear, as
  this spec does.
- **core-hooks:** the key `ACTIONS_DIR`. Hook messages to agents, such as the test guard's "touch
  .agent/allow-test-edits", stay as they are, and an agent relays them to the user as steps. Under D-3 (A), core-hooks
  adds the action-script rule to its shell guard (its R31a) and to Hawthorne's forbidden list (its R31b,
  `lib/hawthorne/policy.sh`, a core-only addition), with blocked and allowed cases on both mock kits.
- **core-install:** a MIGRATION.md row for `ACTIONS_DIR` (core layer, default `.agent/actions`). Changelog lines: the
  morning report's new layout; the template's `step:` and `note:` prefixes (old templates still render, as one step);
  CORE-RULES' new section, about 310 more words in every session.
- **capability-slots:** `ACTIONS_DIR` is a plain key, not a slot.
- **core-verify:** nothing.
- **Item 14 (after the campaign):** `steps_count` and `STEPS_HEADER_ERE`, to tell whether a last message holds steps.

**This spec expects:**
- **core-pipeline:** that it renders `{{ACTIONS_DIR}}` like any key, and doesn't restate the format.
- **core-install:** the MIGRATION.md row and the changelog lines above.
- **core-hooks:** the D-3 rules, reading `ACTIONS_DIR` with `ka_val`, in its shell guard and in `policy.sh`.
- **The S1 order (reconcile, 2026-11-14):** user-steps T1, T2, then core-hooks T1 to T9, then user-steps T3. Both
  specs edit `lib/adapter.sh`, `ADAPTER.md`, `README.md`, the workspace mock and the D-5 fixtures, one task at a time,
  and core-hooks T6 and T9 read `ACTIONS_DIR`, which T2 adds. The merged contract
  (`docs/specs/core-workflow/reconcile.md`) says where each key's fixture lines go.
