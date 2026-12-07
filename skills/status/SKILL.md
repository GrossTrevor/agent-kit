---
name: {{SKILL_STATUS}}
description: Say where a kit-enabled project stands in plain language, from kit-status output - where each spec is, what's next, what's waiting on the user, and what threatens the dates. Use when the user asks where things stand, what's blocked, what's waiting on the user, or whether the dates still hold.
---
# /{{SKILL_STATUS}} [spec]

The script computes the numbers. You explain them, and never add or adjust one. If you think a number is
wrong, say so and show why; don't substitute your own.

1. Run `kit-status`, or `kit-status <spec>` for one spec. If the user asks about dates or something looks off, also run
   `kit-status <spec>` for detail and `kit-status --check`. `kit-status --all` adds the finished specs (closed, or
   deployed to every planned stage) under `Finished:`, for when the user asks about past work.
2. Tell the user, in plain language and in this order:
   - **Where we are:** each active spec's phase and progress. `READY — <qualifier>` after a verified spec means the
     verifier passed it with a caveat: say the caveat in plain words. Plain `READY` adds nothing.
   - **What's next:** the single next action, and who owns it.
   - **Waiting on you:** decisions (point to `/decide <spec>`), approvals, and manual steps such as PRs and
     deploys, each as a step (CORE-RULES, Copy-ready steps). The `repo decisions:` line (in `--line`,
     `repo: <n> decision(s) waiting on you`) is the log for questions no one spec owns: point to `/decide repo`.
   - **Dates:** what threatens them and what would protect them, per milestone. Read the code or plan only to
     explain a risk. A forecast is an estimate: say what it's based on, and that it covers tasks, not review or
     deploy. With too little history, say that rather than guessing a date. When the basis says
     `working days (<days>)`, the dates count only those days. A milestone with a `done when` phase or stage is
     done once the spec gets there, with no `mark milestone`. `at risk: blocked by hand (<ids>)` names tasks
     someone set aside: unblocking them protects the date more than any estimate.
   - **Mismatches:** anything `--check` reported, plainly. Don't hide it, and don't fix it unless the user asks.

You don't change anything. The one exception is a `kit-status mark` command the user explicitly asks you to run; if
the user only describes what happened ("that merged"), show the user the command and ask.

For a manager update, `kit-status --report --no-record` previews it. Plain `kit-status --report` also records the
date that the next report starts from, so run that one only when the user says they're sending it.
