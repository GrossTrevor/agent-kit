### D-2: tasks.md's ten test-only tasks can't pass Hawthorne's per-task check. Make each id tests-then-code, keeping the 23 ids?   [blocks: S2a prep]  [reversible: yes]
**Why it matters now:** Hawthorne merges each task, then its verify and `agent-verify fast` must pass on the stage branch (skills/hawthorne/SKILL.md:109-113; `hawthorne task done` refuses a non-passing line, lib/hawthorne/run.sh:408). T1, T3, T5 … T20 leave a red test there by design ("red until T2"), and fast runs every `tests/test-*.sh`. T1 would fail three times and park, blocking the rest.
**Context:**
- tasks.md:22-113: ten pairs, tests in one id and code in the next. No other spec does this.
- Each Hawthorne task already runs the test-writer, then the implementer (SKILL.md:106), as core-hooks' plan does.
- campaign.md's stages name ids, not their contents.
**Options:**
  A. Keep the 23 ids. Split each pair's work by scope, so each id is its own tests and then its code. plan.md lists the split.
  B. Renumber into 13 test-and-code tasks: about 3h less over S2 (ten fewer verify cycles), but five tasks of 400-700 lines, bigger than any in S1, and campaign.md needs re-approval.
  C. Defer: S2a runs plan.md as written (A), while tasks.md still describes the old split.
**Recommendation:** A: ids, stages and status records stay, and tasks stay S1-sized, cheaper to retry and review. Confidence: medium.
  What would change it: S1-sized tasks proving slow tonight.
  If it turns out wrong: tonight's task times show it, and the check-in re-cuts S2b and S2c.
**Timeline impact:** A none (D-3 covers the fit); B about 3h less over S2; C none.
