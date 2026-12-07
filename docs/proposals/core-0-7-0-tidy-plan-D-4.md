### D-4: Should `kit-info tidy --script` delete a stale `BRANCH_PREFIX` branch that only another `BRANCH_PREFIX` branch holds?   [blocks: T2, T6, T8]  [reversible: yes]
**Why it matters now:** the spec says both yes and never, and T1's and T5's tests must pin one. A wrong guess deletes the local ref of a stacked ship branch.
**Context:**
- R2: a local `BRANCH_PREFIX` branch other than itself holds a branch. R8 step 3 deletes each stale, held branch (requirements.md).
- R11: no script line names "a `BRANCH_PREFIX` branch the base doesn't hold" (requirements.md).
- Moab stacks ship branches (`moab prep --stack`, campaign.md S1b), so ship/a inside an unmerged ship/b happens. Its commits survive; its ref goes.
- Elsewhere the spec chooses to keep when unsure (R2's squash merges).
**Options:**
  A. R11 wins. Only the base or its remote-tracking branch holds a `BRANCH_PREFIX` branch; otherwise it's `unmerged`. Prefix branches still hold `worktree-*` ones. Safest.
  B. R2 wins. R11 narrows to "a `BRANCH_PREFIX` branch nothing holds". It cleans more, but can drop a ref still to be pushed.
  C. Defer. A run takes A, the stricter reading.
**Recommendation:** A, because it keeps R11's guarantee and leans towards keeping, as R2 does. Confidence: high.
  What would change it: wanting merged stacked ship branches swept routinely.
  If it turns out wrong: stale ship branches stay listed as `kept: unmerged`. Moving to B is a few lines in lib/tidy.sh and one new test file.
**Timeline impact:** none for A or C. With B, T5's generator changes, which adds about 15 minutes.
