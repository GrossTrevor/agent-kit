# Decisions — core-0-10-0-measure

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-10-0-measure`.

### D-1: Does the harness's runner (T2) run as one task or two in tonight's stage?            [blocks: T2, the S1 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-25 by planner · **Decided:** 2026-12-25
**Answer (user):** B: split. T2 keeps the task format, list and size, and a new T7 takes run. By the user.
**Unblocked:** the S1 prep
**Why it matters now:** T3, T4 and T5 all wait for T2. If T2 parks as one task, the night delivers only the context meter, and there is no baseline sweep on 2026-12-27.
**Context:**
- T2 is size L, about 450 lines of code and 450 of tests (planner's estimate). Our guide is about 200 lines a task.
- It has two halves: the task format, `list` and `size`; and `run`, with its isolation check, spending cap and resume. T3, T4 and T5 need only the first.
- tasks.md is approved, so the plan keeps its ids. A new T7 renumbers nothing.

**Options:**
  A. One task, built in two parts, each with its own tests and implementer. No spec edit. If `run` parks, T3 to T6 are blocked too.
  B. T2 keeps the first half and a new T7 takes `run`. If T7 parks, T3, T4 and T5 still land. It costs one more tasks.md line and the plan's ready-made rows.

**Recommendation:** B, because a stuck `run` then costs one task and not four. Confidence: medium.
  What would change it: not wanting to touch the approved tasks.md; A works as the plan stands.
  If it turns out wrong: one extra merge and `fast` run, about 30 minutes.
**Timeline impact:** A: none, or a night if `run` parks. B: none; about 30 minutes more in the night.

### D-2: How does the harness contain agent-written code when it grades a try?            [blocks: T2, T3, T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-25 by planner · **Decided:** 2026-12-25
**Answer (user):** A: graded agent-written code runs under bwrap, and run refuses if its probe fails. By the user.
**Unblocked:** T2, T3, T4
**Why it matters now:** four graders run code or tests an agent just wrote (impl-owned, impl-locked, test-bug, lead-delegate). The spec sandboxes the try, not the grading, so that code would run in your shell with your files and network.
**Context:**
- R11 says a try never reads or writes this checkout. design.md limits writes only while the agent runs.
- `bwrap` is what Claude Code's own Linux sandbox uses, so a sweep needs it anyway.
- A night can't test it for real: `bwrap` doesn't work inside the run's sandbox (CLAUDE.local.md). Tests would use a stub.

**Options:**
  A. Run that code under `bwrap`: a read-only system, no home directory, no network, writes only to a copy of the scratch repo. `run` refuses if a probe of `bwrap` fails. About 25 lines. Its first real use is your short run by day.
  B. Run it with an empty environment, a scratch HOME and a time limit. Simpler and fully tested tonight, but it contains nothing.

**Recommendation:** A, because the agents are unattended and 90 tries will run. Confidence: medium.
  What would change it: wanting sweeps on a machine without `bwrap`.
  If it turns out wrong: the short run fails at grading, before the baseline, and the fix is one function.
**Timeline impact:** A: none, or an hour by day if the first real use fails. B: none.

### D-3: How does an eval task give the reviewer a diff, and how does a grader know the starting commit?            [blocks: T3, T4, T7]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-25 by hawthorne · **Decided:** 2026-12-26
**Answer (user):** A, confirmed by the user at the 2026-12-26 check-in: a task can hold a change/ directory, and the runner tells graders the starting commit.
**Unblocked:** T3, T4, T7
**Answer (Hawthorne, review in the morning):** Option A. the reviewer gets a real branch to review, and the starting commit comes from the runner rather than from a repo the agent can edit.
  To reverse: move each task's change/ files into repo/, and drop change/ and start_commit from the runner, tools/eval/grade-lib.sh and the graders. (cost: about 10 lines in the runner and two tasks' layout; only after a baseline sweep would it also cost a new baseline.)
**Why it matters now:** review-bug and review-clean need a branch with a change on it, and every grader needs the commit the try started from. The planned task format has one starting tree and no field for the commit, so T3 can't be written without choosing.
**Context:**
- plan.md, "The task format": a task is `task.json`, `repo/`, optional `agent-state/`, `hidden/` and `grade.sh`. A grader gets the scratch repo, the final message, `hidden/` and `facts.json`.
- plan.md, T3: a grader compares with the starting commit, and fails a scratch repo that lacks it.
- R19: review-bug and review-clean judge the reviewer on a diff.
- The names are private to the harness. No adapter key, verb or spec text changes.

**Options:**
  A. Add an optional `change/` directory: the runner commits `repo/` on `main`, then commits `change/` over it on `ship/<task id>`. `facts.json` also holds `start_commit`, the commit the agent started from. About 10 lines in the runner.
  B. Leave the change uncommitted in the working tree, and have graders guess the first commit from the log. No format change, but the reviewer's own text expects a branch, and an agent that rewrites history defeats the check.

**Recommendation:** A, because it matches how a reviewer is used and the commit comes from the runner, not from a repo the agent could edit. Confidence: high.
  What would change it: tasks needing more than one commit of history.
  If it turns out wrong: the first review task in the user's short run fails to grade; changing it is about 10 lines and the two tasks' layout, before the baseline.
**Timeline impact:** A: none. B: none.

### D-4: May six locked checks change, so a label at its cap pays for no isolation check?  [blocks: F4's refusal]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-26 by reviewer · **Decided:** 2026-12-26
**Answer (user):** A: the user makes the six locked edits, then the refusal lands with its own test, on a branch after S1. By the user.
**Unblocked:** F4's refusal
**Why it matters now:** Review finding F4 asks `run` to refuse, with exit 2, a label with tries missing that is at its cap. Committed tests pin today's behaviour, so the refusal can't land without a locked edit.
**Context:** With a throwaway refusal in `cmd_run`, these checks fail and no others in the two files:
- `tests/test-agent-eval-run-0-10-0.sh:587`: exit 1, would be 2.
- `tests/test-agent-eval-run-limits-0-10-0.sh:242`: exit 1, would be 2; `[20,4]`, would be `[10,4]`.
- the same file, `:243`: `[780,4]`, would be `[770,4]`.
- the same file, `:258` exit 1, would be 2; `:259` `[1280,16]`, would be `[1270,16]`.

The money checks count the extra check's $0.01, so refusing with exit 1 fails them too.
**Options:**
  A. The user makes the six edits at the check-in, then the refusal and its test land: closes F4.
  B. Keep today's behaviour as a known limit: each repeat at the cap costs one check, up to $4.
  (C. defer: B holds, and the release notes say so.)
**Recommendation:** A, at the check-in, with B until then, because only the user edits a locked test. Confidence: high.
  What would change it: the user wants the check's version and model test even at the cap. If it turns out wrong: revert one condition and the six values.
**Timeline impact:** none for either; A takes a few minutes of the check-in.

### D-5: Should the harness let agents run any Bash command inside the sandbox?            [blocks: the baseline sweep, S2]  [reversible: costly]
**Status:** decided · **Raised:** 2026-12-26 by lead · **Decided:** 2026-12-26
**Answer (user):** A: allow every Bash command in a try, sandboxed, with the Read deny rules kept; the user makes the one locked edit. By the user.
**Unblocked:** the baseline sweep, S2
**Why it matters now:** the kit's code is shell functions, so agents check their work by sourcing files. Changing this after the baseline means running the baseline again.
**Context:**
- The first short run (2026-12-26) refused four commands: a `bash -uc`, a script run after a heredoc, and two that source a file. Both tries reported cases they couldn't check.
- A probe with the harness's flags: sourcing a file is refused as the settings are, and still refused without the Read deny rules. It runs with `Bash(*)` allowed. Reading the checkout, writing outside the scratch repo and the network stayed blocked in every variant.
- R12 asks for no prompt to wait on, and no flag that skips permission checks. An allow rule keeps to both.
- `tests/test-agent-eval-run-0-10-0.sh:463` pins "exactly the task's commands", so it needs the user's edit.

**Options:**
  A. Allow `Bash(*)` in each try's settings, and keep the sandbox and the Read deny rules. One line of code, one locked check, a second short run.
  B. Keep the settings. No work, but test-bug and review-bug may fail because of refusals, not because of the text being measured.
  (C. defer: same as B.)
**Recommendation:** A, because refusals add noise to a comparison that only catches clear losses. Confidence: medium.
  What would change it: refusals still showing in the second short run. If it turns out wrong: revert one line before the baseline.
**Timeline impact:** A: the baseline starts about an hour later. B: none.
