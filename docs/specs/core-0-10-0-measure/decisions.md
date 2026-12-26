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
**Status:** decided-by-hawthorne · **Raised:** 2026-12-25 by hawthorne · **Decided:** 2026-12-25
**Answer (Hawthorne, review in the morning):** Option A. the reviewer gets a real branch to review, and the starting commit comes from the runner rather than from a repo the agent can edit.
  To reverse: move each task's change/ files into repo/, and drop change/ and start_commit from the runner, tools/eval/grade-lib.sh and the graders. (cost: about 10 lines in the runner and two tasks' layout; only after a baseline sweep would it also cost a new baseline.)
**Unblocked:** T3, T4, T7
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
