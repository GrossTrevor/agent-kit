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

## Unattended runs (/hawthorne)
Started by `hawthorne start` after the user approves an overlay at `/hawthorne prep`. These rules change only this: nobody is
there to answer, so a question never waits. Inside the run's delegation rules, take the recommended option with `hawthorne decide`;
otherwise park the task with its brief. A blocked command parks the task too. Commits stay local. Every other rule, here and in the kit's own,
stands, including never pushing, opening PRs, deploying, or loosening a test. The rest of the night's rules are in the `hawthorne` skill.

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
  Give the user the exact command. Never run `mark` unless the user explicitly asks.
- Every hand-off opens with `kit-status <slug> --line`.
- Forecasts are estimates, labelled with what they're based on. With too little history, say that.
