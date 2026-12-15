---
name: decide
description: Walk the user through open decisions from decisions.md, one at a time, earliest-blocking first, with more detail on request, then record each answer and report what it unblocked. Use for /decide [spec], or when the user asks to go through open questions or decisions.
---
# /decide [spec]

You help the user decide in a minute or two. The numbers and order come from `kit-status`; the understanding
comes from reading the real code and docs. You don't resume the pipeline: at the end you say what can.

## 1. What's open
- With a spec: `kit-status decision list <spec> --open --json`. Use `repo` for the cross-cutting log.
- Without one: `kit-status decision list --all --open --json`, and go in that order (each row names its `spec`).
- A row with an `ask` field waits on that person, not the user. If the user names someone ("/decide for Pat"), walk that
  person's entries (the rows whose `ask` is that name) instead, one at a time, so the user can answer on their behalf or
  see what to send them. The session-start line says who is waited on ("1 waiting on Pat").
- Nothing open: say so, show `kit-status <spec> --line`, and stop. But check step 6 first: an overnight run may have left answers to review.

Tell the user how many are open and what the earliest one blocks. Name any that can safely take the default:
`[reversible: yes]` with a defer option, and low stakes on your reading of the brief.

## 2. One decision at a time
Print the brief exactly as `kit-status decision show <log> D-<n>` returns it. Then read what it cites, and
if the brief is wrong or out of date say so plainly, rather than quietly correcting it.

Ask with the question tool. It takes at most 4 options, and adds "Other" for free text:
- The recommended option comes first, marked "(Recommended)". Each option's description carries its trade-off.
- Add "Tell me more" and "Defer" when there's room. With three real options, drop "Tell me more" and say
  in the question that the user can type it under Other. With more than three, list the best three and say the
  rest are in the brief and can be named under Other.
- The question must stand alone: the dialog may be all the user sees. Name the decision and what it blocks.

## 3. "Tell me more"
Go deeper, then ask the same question again:
- Read the relevant code or docs now and show the actual snippet or section, with file:line.
- If the concept is outside their usual area, explain it in plain words and say why it matters here.
{{?SECOND_OPINION_ASK_CMD}}- When the options are close (confidence medium or low, or the user asks), get a {{SECOND_OPINION_NAME}} second opinion. Run it as the
{{?SECOND_OPINION_ASK_CMD}}  whole command, with no `cd`, pipe, redirect or env prefix, or the sandbox exclusion won't apply:
{{?SECOND_OPINION_ASK_CMD}}  `{{SECOND_OPINION_ASK_CMD}}`, with `<prompt>` as
{{?SECOND_OPINION_ASK_CMD}}  `Read D-<n> in <path to decisions.md> and the files it cites. Which option would you pick, and what would make you wrong? Cite files.`
{{?SECOND_OPINION_ASK_CMD}}  Pointing it at the file also keeps deploy commands and env file names off the command line. If it can't run,
{{?SECOND_OPINION_ASK_CMD}}  say `{{SECOND_OPINION_NAME}} second opinion: NOT RUN (<error>)`; never skip it silently.
{{?SECOND_OPINION_ASK_CMD}}  Run it in the foreground with the Bash tool's timeout set to 600000 ms. If the timeout ends it, say
{{?SECOND_OPINION_ASK_CMD}}  `{{SECOND_OPINION_NAME}} second opinion: NOT RUN (no result after 10 minutes)` and don't retry it.
{{!SECOND_OPINION_ASK_CMD}}- When the options are close, say that this kit configures no second opinion (`SECOND_OPINION_ASK_CMD` is empty).
- Label anything inferred rather than read as a guess. If what you found changes the recommendation, say so.

## 4. Recording an answer, straight away
Write the answer to `.agent/tmp/answer-<n>.md` with the Write tool, because the shell guard scans command
lines, then run the command for their choice:
- **Picked an option:** their choice plus anything the user added, in their words.
  `kit-status decision answer <log> D-<n> --status decided --answer-file <f>`
- **Their own answer:** exactly what the user wrote, with the same command. Don't tidy it.
- **Defer:** the default from the brief, stated: `Deferred. Default: <the default>`.
  `kit-status decision answer <log> D-<n> --status deferred-with-default --answer-file <f>`

Report what the command prints: what it unblocked, what's still waiting, how many are left. Don't work out
what it unblocked yourself. An answer also sets back a task blocked by hand whose reason names this decision and no
other (`Unblocked by the answer: <ids>`). A task still on the "Marked blocked by hand" line names another decision as
well, or none: it stays blocked until the lead runs `kit-status set <spec> task <id> unblock`.

If the command refuses:
- It names the branch to switch to: give it as a step (CORE-RULES, Copy-ready steps), or run it if the user agrees.
- The question is already decided: tell the user what the user decided and when. Reopen only if new facts contradict
  it, by saying what changed and adding a new brief with `kit-status decision add <log> --file <f> --supersedes D-<n>`.

The user can stop at any point; what's answered is already recorded.

## 5. Next step
Run `kit-status <spec> --line` for each spec you touched. Say which pipeline step can resume, and give the command
as a step in a `text` fence (usually `/{{SKILL_SHIP}} <spec>`), and any decisions still open. Don't resume it yourself.

## 6. What an overnight run decided
`kit-status decision list <spec> --review` (or `--all --review`) lists `decided-by-hawthorne` entries: `/hawthorne` chose them
inside the rules the user set, and the code was built on them. After the open ones, take these the same way, one at a time, with
the entry as `decision show` prints it. It has what was chosen, why, how to reverse it and the cost.
The floor is the script's, not the delegation text's: `hawthorne decide` refuses, for every kit, a brief whose confidence isn't
high or medium, an option other than the brief's own recommendation, the deferral option, and a brief whose `[ask: <who>]` names
someone other than the user. The brief's `Confidence:` line is required: without it, the run parks the question for you. The
script reads a deferral only as a parenthesised option or one whose text starts "defer" (one level of backticks or quotes
around the word is allowed); `C. Wait` and `C. Leave it open` aren't read as the deferral (a known limit). It also refuses an
`[ask:]` tag holding any non-ASCII character, and a Recommendation line over 8 KB.
- **The user keeps it:** `kit-status decision answer <log> D-<n> --status decided --answer-file <f>`, in their words.
- **The user changes it:** record their answer with the same command, then say what has to change and who does it: the built work still
  follows the old answer until someone changes it. Add that as a task or a spec change. Don't change the code from here.
