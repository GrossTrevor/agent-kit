### D-5: Which assertion of the locked `tests/test-kit-info-tidy.sh` gives way: the one-row count for the stack branch, or the holder on `worktree-heldpfx`?   [blocks: T2 merge, stage S2's `agent-verify fast`]  [reversible: yes]
**Why it matters now:** the locked test asks for two things no output can both give, so it fails 2 assertions (one per mock) however `lib/tidy.sh` prints. Only the user edits a locked test, at a check-in.
**Context:**
- `chk br worktree-heldpfx "+$(tok "${p}stackhigh")"` (test line 242) needs the heldpfx row to name `<prefix>stackhigh` as its holder (R2, D-4 A: prefix branches still hold `worktree-*` branches).
- `chk br "${p}stackhigh" ...` (line 247) calls `row_of br`, which fails unless exactly one line without `wtdir-` holds that name (lines 183-191). The heldpfx row is such a line, so stackhigh's own row makes two.
- Result on both mocks: `not ok - one row for br ship/stackhigh (found 2)` (web) and `... feature/stackhigh (found 2)` (workspace). The other 317 of 319 assertions pass.
- The implementation shows the holder, as R1 asks (`held by ship/stackhigh`).
- Also worth knowing: the test's own `sane_full` runs a plain `git status` in `wtdir-stale` and `wtdir-dirty` after `wtage`, which rewrites their index mtime to the real clock (git 2.53 does here). I made `lib/tidy.sh` leave out an mtime later than `KIT_TIDY_NOW` when that hook is set, so the ages read as the test intends. With the real clock a later mtime counts as now.
**Options:**
  A. Edit the test: have `row_of br` skip lines that hold "held by" for the stack case, or have `chk br ... stackhigh` count rows by the line's first field. Effort: a few lines. Rules out nothing; keeps R1's holder in every row.
  B. Edit the test to drop the heldpfx holder token check. Effort: one line. Rules out pinning R2's "first by name" order for `worktree-*` branches.
  C. defer: the stage's `fast` run fails on this test, and T4, T6 and T8 stack on it.
**Recommendation:** A because it pins both R1 and R2 and costs the least. Confidence: high.
  What would change it: a wish to print holders in a different shape (for example on a separate line). If it turns out wrong: the test fails again at the next check-in; cost is one more edit.
**Timeline impact:** A or B: none once edited at the check-in. C: the stage cannot merge.
