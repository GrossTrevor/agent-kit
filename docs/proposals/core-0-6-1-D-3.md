### D-3: When hawthorne init finds a done task whose branch isn't merged, should it refuse or rerun the task (FB-3)?            [blocks: T5, T6]  [reversible: yes]
**Why it matters now:** today init drops the task as done (`lib/hawthorne/run.sh:389-395`), so a dependent task starts
on a ship branch without its code.
**Context:**
- The case: T1 was done and merged into an older stage's ship branch that isn't in the base. A new run with a new ship
  and no `--from` drops T1, and T2 becomes ready at once (INBOX-2, found along the way).
- Init runs at `/hawthorne prep`, while you're there (`skills/hawthorne/SKILL.md`).
- A done task with no recorded branch, or a deleted one, stays "merged", as today.
**Options:**
  A. Refuse: name the spec, task and branch, and offer "merge it" or `--from <slug>=<branch>`. Nothing runs on a wrong
     base.
  B. Keep it pending: the run redoes T1 on the new ship. It never blocks prep, but costs a task's work and can
     conflict with the old branch.
  C. Defer: the spec takes A.
**Recommendation:** A. Confidence: high.
  What would change it: init running unattended, where a refusal would stall a night.
  If it turns out wrong: prep shows the refusal at once, and switching to B is a few lines.
**Timeline impact:** none.
