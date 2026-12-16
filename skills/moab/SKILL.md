---
name: moab
description: Experimental. A campaign over several nights. /moab plan writes the campaign with the user (goal, done, budget, one-night stages, risks, rollback, delegation). /moab checkin is the ten-minute morning check-in that clears last night and prepares tonight's Hawthorne stage. Also /moab status, stop, resume and close. Use for /moab, or when the user wants work bigger than one night to run unattended night after night.
---
# /moab plan <campaign> | checkin <campaign> | status | stop | resume | close  (experimental)

Named after the desert beyond the trail. A campaign is a chain of nights. Each night is one Hawthorne stage, and every
morning the user checks in for about ten minutes. Hawthorne's rules hold on every night: you are the lead there, and the
`hawthorne` skill says how. This skill is the daytime part.

The `moab` script owns the campaign's state (`.agent/moab/<campaign>/`): stages, budget, preflight, exit criteria, the
journal. Never edit that directory; read what the script prints and do what it says. These defaults are locked, and a
campaign can only make them stricter:
- One stage a night. Each ends in its own branch and a review for the user. Never one long campaign branch.
- The next stage starts from the base after the user merges, or stacks on the last stage's branch if the user chose that.
- A check-in every morning. `UNATTENDED_NIGHTS: 2` lets one night in two skip it, and only after a clean night: nothing
  parked, nothing medium- or high-risk decided, every exit criterion passed. Never more than two nights.
- Every stage passes preflight first (approval, days and money left, the Claude login and the kit's credentials for the
  whole night, the base pulled and merged in, verify on the base). A FAIL means the stage doesn't start.

You never approve a campaign, a spec or a stage for the user, and you never run their commands for them. From their own
shell, the user runs `moab approve`, `moab preflight`, `moab start` and `moab resume`. The script refuses them inside
Claude Code. Give each as a step marked `(in your own terminal)` (CORE-RULES, Copy-ready steps).

---
## /moab plan <campaign>
With the user, on the base branch, in one sitting. The goal is a campaign that runs without needing to ask anything.

1. `moab plan <campaign>` writes `{{SPECS_DIR}}/<campaign>/campaign.md` from the template, or lints the existing one. Keep
   the headings and bullet labels, because the script reads them.
2. Fill it in with the user, one section at a time:
   - **Goal** and **Definition of done**, with checks a script could run.
   - **Scope limits**.
   - **Budget**: days (check-ins included), hours a night, and optionally USD a night and in total.
   - **Stages**, each one night of work. A stage covers specs (`slug`, or `slug: T1 T2` for some tasks) and has
     dependencies and exit criteria that can be checked at the end of the night.
   - **Risks**, **Rollback**, and **Delegation** (what may be decided overnight and what must be parked).
   - **Decisions up front**.

   A stage too big for one night gets split, not stretched.
3. A stage whose spec doesn't exist yet: write it with `/{{SKILL_SPEC}}`, and the user approves it there. A campaign
   never approves its own specs.
4. Every open question goes through `kit-status decision add <campaign>` as a decision brief, then `/decide <campaign>`.
   `moab approve` refuses while one is open.
5. `moab lint <campaign>` until it passes, then `moab init <campaign>`. Then tell the user to read campaign.md and run
   this step. Their approval of S1's overlay at the next step is the first check-in.

   ---

   **Step 1 — Approve the campaign** (in your own terminal)
   ```bash
   moab approve <campaign>
   ```

   ---
6. Prepare the first night as in check-in step 6.

## /moab checkin <campaign>
Every morning, about ten minutes. `moab checkin <campaign>` prints everything in order. Go through it with the user:

1. **Last night.** Summarise the stage's outcome and its morning report (`/hawthorne report`), in plain words.
2. **Parked and decided-for-you.** Walk the parked items and the overnight decisions with `/decide`, one at a time. A
   parked task usually needs a decision, or a change to the plan or spec.
3. **Morning actions.** Relay the report's step blocks as printed. It lists: reviews to open (or, in a repo with no remote, the local merge),
   worktrees and branches to clean up, `kit-status mark` lines. The user does these. Ask which reviews they have
   merged. Moab sees a merge into the base in git by itself, and most squash and rebase merges too; `--merged` at step 7 is for one it missed.
   Also go through **Still open**: questions filed in the night that block nothing, such as review follow-ups.
   Then the backlog: **Filed for later** shows what the night filed. File what it listed but couldn't (a review's
   `## Backlog`, release-notes.md's Known limits, an exit criterion's note) with `kit-status backlog add`.
4. **Journal.** Read what the stage recorded since the last check-in (`moab journal <campaign>`). A lesson or dead end
   that changes a later stage is a re-plan: propose the edit to campaign.md, and make it only with the user's yes. The
   user then runs this step, because the approval is of campaign.md as it is now.

   ---

   **Step 1 — Approve the changed campaign** (in your own terminal)
   ```bash
   moab approve <campaign>
   ```

   ---
5. **Course check.** Stages done, day of the budget, spend, the forecast and its basis, and preflight failures. If the
   campaign is slipping, propose the cut, split or extra days now, as a decision brief.
6. **Tonight.** `moab prep <campaign>` (add `--stack` only if the user chose to stack on an unmerged stage). It runs
   Hawthorne's preflight, init, dry run and overlay for the next stage. Read the dry run and overlay with the user the
   way `/hawthorne prep` does, and ask with the question tool. Only on a yes: `hawthorne approve <run>`. Then give the
   user the start command:

   ---

   **Step 1 — Start tonight's stage** (in your own terminal)
   ```bash
   moab start <campaign>
   ```

   ---
7. **Record it**, and end on one line: `moab checkin <campaign> --record --verdict on-track|at-risk|off-track --why
   "<reason>" [--merged S1,S2]`. A reason holding punctuation (a semicolon, a bracket, commas) never goes on the command
   line: write it as one line with the Write tool to `.agent/tmp/why.md` and pass `--why-file <f>` in place of `--why`.
   Print the line it prints, which is on track, at risk or off track, and why. If step 6
   refused because a stage isn't merged and the user merged it by squash or rebase, record first, then prepare.

## A night's stage (you as Hawthorne's lead)
Before the first task, read the campaign's journal: `moab journal <campaign>`. While working, record what the next
nights need to know with `moab journal <campaign> add decision|lesson|dead-end|quirk --text "..."`. Use a file through
`--file` for text that names a deploy command or env file. Before finishing, check each exit criterion and record it:
`moab exit <campaign> <stage> <n> pass|fail --note "..."`. Never mark a criterion as passing without checking it.

## /moab status <campaign> | stop | resume | close
- `moab status <campaign>` (or `kit-status campaign`): stages, days, spend, forecast, and what's waiting on the user.
  Quote it. Never report a campaign's state from memory.
- `moab stop <campaign>`: the running stage finishes its step and checkpoints, and the campaign pauses. Then
  `moab resume <campaign>` from the user's shell continues it.
- `moab close <campaign>` once every stage has finished, or when the user ends it early. It writes `final-report.md`
  and `lessons-proposal.md`, then archives the state. Walk the user through the lessons. Edit `AGENTS.md` or
  `CLAUDE.local.md` only for the ones the user approves, and show the diff.
