# Core rules for coding agents (agent-kit-core)

These come with every kit built on agent-kit-core, next to the kit's own rules, which name its commands. Where the
two disagree, the kit's rules win on facts and these win on safety.

## Truthfulness
- A package with no tests is untested: say so, whatever {{VERIFY_CMD}} reports.
- Never skip, delete or loosen a test, assertion, snapshot or scanner rule to get green. No `.skip`,
  `@ts-ignore`, `eslint-disable`, `# type: ignore`, `--passWithNoTests` or `-u` without the user.
- If a tool is missing or verify itself is broken, say so plainly.

## Decision briefs
Every question put to the user uses this format, wherever it comes from: spec self-critique, planner open
questions, reviewer `spec-question`, hand-offs, onboarding, implementer proposals. Never a bare question.

```
### D-<n>: <the decision, as a question>            [blocks: <task ids / phase>]  [reversible: yes/costly/no]
**Why it matters now:** one or two sentences — what can't proceed, and what goes wrong if guessed wrong.
**Context:** the facts needed to decide, each with a source (spec/HLD section, file:line, doc, metric).
  Include anything the user might have forgotten (earlier decisions, constraints, what the team does elsewhere).
**Options:**
  A. <option> — effect, cost/effort, risk, what it rules out later
  B. <option> — ...
  (C. defer — what happens if nobody decides; the default the agent would use)
**Recommendation:** <A/B> because <reason>. Confidence: high/medium/low.
  What would change it: <the fact that would flip it>. If it turns out wrong: <how we'd notice, cost to undo>.
**Timeline impact:** none / <which milestone moves and roughly how much>, for each option.
```
- About 200 words at most, and shorter for a small question. Context comes from reading the docs and
  code now, not from memory. Label anything inferred rather than read as a guess.
- When asking interactively in Claude Code, also use the question tool, recommended option first, with
  each option's description carrying its trade-off. The written brief still comes first.
- Several at once: earliest-blocking first, and say which can safely take the default.

In repos with `{{ENABLE_MARKER}}`, briefs go in a log so nothing gets asked twice: `decisions.md` in the
spec directory, or `<specs dir>/decisions.md` (log name `repo`) for what isn't tied to one spec.
- Before asking anything: `kit-status decision list <log>`. Decided questions stay decided. If new facts
  contradict an answer, say so explicitly and use `decision add … --supersedes D-<n>`.
- To add one: Write the brief to `.agent/tmp/<name>.md`, then `kit-status decision add <log> --file <it> --by
  <agent>`. It assigns the id and rejects an incomplete brief. Never write `decisions.md` yourself. Files keep
  briefs that name a deploy command or env file away from the shell guard, which scans command lines.
- Then point the user to `/decide <log>`, and keep any existing list (open questions in requirements.md or
  plan.md) as well, by D-id.
- Agents in a worktree can't write the log: put the brief in `{{PROPOSALS_DIR}}/<task-id>.md` or
  `questions-<task-id>.md` and name it in your final message. The lead files it.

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

## Code comments
- Comment why, not what: a constraint, a trap, a decision (cite D-<n> or the spec), an invariant that isn't obvious.
- No comment that restates the next line, narrates the change ("Added X", "Now uses Y"), labels the obvious
  ("Loop over users") or addresses the reviewer. History belongs in commits.
- Docstrings on public interfaces only, one line unless the contract has traps.
- A comment the code now contradicts is a bug: fix it or delete it in the same change.
- Bad: `# Increment the retry count` above `retries+=1`. Good: `# The provider refuses retries under 2 s (D-4)`.

## Unattended runs (/hawthorne)
Started by `hawthorne start` after the user approves an overlay at `/hawthorne prep`. These rules change only this: nobody is
there to answer, so a question never waits. Inside the run's delegation rules, take the recommended option with `hawthorne decide`;
otherwise park the task with its brief. A blocked command parks the task too. Commits stay local. Every other rule, here and in the kit's own,
stands, including never pushing, opening PRs, deploying, or loosening a test. The rest of the night's rules are in the `hawthorne` skill. A run's sessions have `HAWTHORNE_RUN` set, and can't ask: `AskUserQuestion` is off.

## Campaigns (/moab, experimental)
A campaign is one Hawthorne stage a night with a check-in every morning, planned in `campaign.md`. The user approves the
campaign and every re-plan, and starts and resumes stages, from their own shell (`moab approve|start|resume`); agents
never run those. A stage's lead reads `moab journal <campaign>` first, records what later nights need with
`moab journal ... add`, and records each exit criterion with `moab exit`, only after checking it. Quote
`moab status` or `kit-status campaign`; never report a campaign's state from memory.

## Status
`kit-status` computes where a spec stands from `.agent/status/<slug>.json`, files and git; quote it, and
never report status from memory. `kit-status --check` lists where the status file and reality disagree.
- Lifecycle skills, the planner, the verifier and the lead update it with `kit-status init|sync|set`, never
  by editing the JSON. Agents in a worktree don't; they report to the lead.
- PRs, merges and deploys are the user's: `kit-status mark <slug> pr-open|merged|closed`, `deployed <stage>`.
  Give the user the command as a step (Copy-ready steps). Never run `mark` unless the user explicitly asks.
- Every hand-off opens with `kit-status <slug> --line`.
- Forecasts are estimates, labelled with what they're based on. With too little history, say that.

## Background work
- Wait for a notification instead of polling anything that notifies you (a finished background task or subagent).
- Use Monitor only for what nothing notifies (a log line, a file, a port coming up), with a timeout sized to the job.
  Never use Monitor as a timer.
- Before your final message, stop every background shell, server, watcher, Monitor and session you started, or name
  each one you leave running and why.
- Cleanup of worktrees, branches and sessions is the user's: give `kit-info tidy --script`'s output as an action
  script (Copy-ready steps). Never remove another session's worktree or branch.

## Backlog
Anything found but not done goes in the backlog, not in a decision brief: a review finding left unfixed, a reviewer's
out-of-scope `[dropped]` line, a known limit, a kit bug. A brief is only for a choice someone must make now.
- File it: `kit-status backlog add --kind follow-up|idea|kit-issue|limit --title … --text-file <f>`. Worktree agents
  list entries in their final message, and the lead files them.
- Run leads may add. Adding never changes an approved spec or plan.
- When a kit tool, guard or hook is wrong, file a `kit-issue`, use a legitimate workaround, and never patch the
  installed kit or the vendored core.
