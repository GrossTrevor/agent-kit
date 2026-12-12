# Decisions — core-0-8-0-review

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-8-0-review`.

### D-1: What happens to S4 review finding 2 (a workspace's per-repo second opinion has no `<repo>` at the defaults)?            [blocks: S4's merge, S4 exit criterion 4, S5's spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-12 by lead · **Decided:** 2026-12-12
**Answer (user):** B: a known limit in core-0-8-0-review's release notes and a backlog follow-up now; S5's spec (core-0-8-0-lean) takes the fix with no locked edit: ADAPTER.md and MIGRATION.md tell a workspace kit to set `codex -C <repo> review --base <base>`, and `kit-info health` WARNs a workspace whose `SECOND_OPINION_CMD` has no `<repo>`. By the user at the 2026-12-12 check-in.
**Unblocked:** S4 exit criterion 4, S5's spec
**Why it matters now:** S4's exit criterion 4 failed only because finding 2 is neither fixed nor in the backlog, and S5's spec is written today, so this is the cheap moment to give it the fix.
**Context:**
- Review r1, finding 2 (medium, source Codex): the workspace reviewer render says "run it once per changed repo, with that repo's path as `<repo>`", but the default `codex review --base <base>` has no `<repo>`, and step 5 forbids `cd … &&` (agents/reviewer.md:19-27, lib/adapter.sh:122).
- `codex --help` (checked today) has a top-level `-C, --cd <DIR>`, so `codex -C <repo> review --base <base>` does the per-repo run with no `cd`. A workspace kit can set that today; nothing tells it to.
- The default and the reviewer text are pinned (R1/R2, `tests/fixtures/render-0.4.0.sha256`); ADAPTER.md, MIGRATION.md and kit-info health are not.
- Guess, to check in S5's spec: the kit's `excludedCommands` entry for the second opinion still matches with `-C` before `review`.
**Options:**
  A. Known limit in S4's release notes and a v0.9.0 backlog follow-up; nothing else in 0.8.0.
  B. As A, and S5's spec takes the fix with no locked edit: ADAPTER.md and MIGRATION.md tell a workspace kit to set `codex -C <repo> review --base <base>`, and `kit-info health` WARNs a workspace whose `SECOND_OPINION_CMD` has no `<repo>`. About 1 point on S5.
  C. Change the default to `codex -C <repo> review --base <base>` for every kit in S5: every reviewer render changes, the locked sums and R1/R2 move, and S4's exit criterion 2 no longer describes 0.8.0.
  (D. defer: S4 merges with the finding unrecorded and exit criterion 4 stays failed.)
**Recommendation:** B because it fixes the purpose of R5 in 0.8.0 without a locked edit, and S5 is being specced today anyway. Confidence: medium.
  What would change it: the sandbox exclusion not matching `codex -C … review`, which would push it to C or to v0.9.0.
  If it turns out wrong: S5's review or a workspace kit's health run shows it; undoing is a doc and WARN revert.
**Timeline impact:** A none; B about 1 point on S5, same night; C adds locked edits to today's check-in and risks S5's night.

### D-2: Re-review S4's fix round (review r1, commits 36c0d40 and 6e4bfdc) before the merge?            [blocks: S4's merge]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-12 by lead · **Decided:** 2026-12-12
**Answer (user):** B: re-review only the fix round's diff (36c0d40, 6e4bfdc, with c55bf65's notes) with the reviewer agent and the Codex second opinion, in the background while S5's spec is written; S4's merge waits for its verdict. By the user at the 2026-12-12 check-in.
**Unblocked:** S4's merge
**Why it matters now:** The fix round changed `lib/verify/run.sh`, which every `agent-verify` mode in every kit sources, and review.md's line 1 still reads `fix-needed`.
**Context:**
- AGENTS.md asks for a separate fix-round review only when it touches a guard, a hook or the installer; this one doesn't (evidence.md, Needs attention 1).
- The fix round moved step records from TSV to JSON lines and added a write-failure path in `av_rec`/`av_result` (F3, F4); evidence.md calls run.sh "the real risk" after merge.
- Each fix has a case group in `tests/test-review-fixes-0-8-0.sh` (88/88), and `full` passed after the round.
- Line 1 `fix-needed` makes `kit-status --check` report a mismatch after the merge, as it already does for core-0-8-0-verify.
**Options:**
  A. No re-review: merge as is.
  B. Re-review only the fix round's diff (reviewer agent with Codex) in the background today, while S5's spec is written; about 30-40 minutes (a guess from S4's finish timings).
  (C. defer: same as A.)
**Recommendation:** B because the fix round reshaped the one file every kit's verify runs through, and it costs no evening time if it runs during the spec work. Confidence: medium.
  What would change it: the user wanting today's attention on S5 only; then A is safe enough, since every fix has tests.
  If it turns out wrong: a run.sh regression would show as an extra stderr line or a changed VERIFY line after kits sync 0.8.0; revert the T8 and r1 commits in run.sh.
**Timeline impact:** none for either; B needs S4's merge to wait for its verdict.

### D-3: What happens to review r2's four low findings on S4's fix round?            [blocks: S4's merge, S5's night tasks]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-12 by lead · **Decided:** 2026-12-12
**Answer (user):** C: known limits in release-notes.md now and S4 merges today; core-0-8-0-lean adds two night tasks (tests, then the four fixes) and lifts its "must not change" for `lib/verify/run.sh`, `lib/result/check.jq` and `bin/kit-info`'s result-check for them. By the user at the 2026-12-12 check-in.
**Unblocked:** S4's merge, S5's night tasks
**Why it matters now:** S4 can't merge cleanly with review line 1 at `fix-needed` and nothing recorded, and S5's plan is made today.
**Context:**
- Review r2 (`.claude/worktrees/agent-aa4845ea68a0f3c1e/.agent/review/ship/core-0-8-0-s4-core-0-8-0-review-r2.md`, with Codex): R14 and R15 hold; four low findings, each with a repro:
  1. `lib/verify/run.sh:28-31` `av_json`: a step label with a form feed, ESC or ^A gets no result file (a regression from the fix round).
  2. `lib/verify/run.sh:42`: a failing step's label with a newline puts the newline in `.summary`; result-check refuses it.
  3. `lib/result/check.jq:17-18`: a `$ref` to a non-definition object checks nothing; `~1` isn't decoded.
  4. `bin/kit-info:1084-1088`: number forms `01`, `+1`, `1.` pass result-check.
- Labels come from the repo's own `EXTRA_*_CMD` text; nothing reads the result files in 0.8.0 (S4 release notes).
- S5's spec says it must not change `lib/verify/` or `lib/result/check.jq` (requirements.md).
**Options:**
  A. A second fix round now, by day, on S4's branch, before the merge: about an hour, and S4's merge waits.
  B. Known limits and backlog follow-ups; merge S4 now; fixed in a later release.
  C. Known limits now and merge S4; S5's spec adds two night tasks (tests, then the four fixes), lifting its "must not change" for those files.
  (D. defer: same as B.)
**Recommendation:** C because S4 merges today, the regression is fixed before 0.8.0 ships, and it costs night time, not day time. Confidence: medium.
  What would change it: S5's night looking too full (9 tasks against S4's 5), which would make it B.
  If it turns out wrong: S5's night runs long or parks the fix; the findings stay as known limits.
**Timeline impact:** A delays tonight's start by about an hour; B none; C about 1 h on S5's night.
