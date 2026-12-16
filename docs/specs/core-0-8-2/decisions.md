# Decisions — core-0-8-2

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-8-2`.

### D-1: What should `hawthorne spec <slug> done` do when the review's verdict isn't approve?   [blocks: T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-15 by lead · **Decided:** 2026-12-15
**Answer (user):** A. Refuse once, then record: the first call with an unapproved verdict exits 2 and asks for a re-review; after that the spec finishes as not ready. `spec-question` skips the refusal. By the user.
**Unblocked:** nothing else
**Why it matters now:** today it finishes the spec as ready. A rule that only refuses could hold up a run all night.
**Context:**
- `cmd_spec` (lib/hawthorne/run.sh:835) reads the evidence file's first line and never the review's (B-134).
- The ship skill's step 8 already asks for one re-review after the fix round (skills/ship/SKILL.md:93). No script holds it.
- `kit-status --check` reports the mismatch, but nothing stops the hand-off (lib/status/check.sh:173).
- Locked tests finish specs with no review file, so a missing review can't refuse under any option.
**Options:**
  A. Refuse once, then record. The first call exits 2 and says to run the reviewer again. If the verdict still isn't approve on the next call, the spec finishes as not ready: phase `review`, named in the morning report. `spec-question` skips the refusal, since only you can answer it. Costs at most one more review per spec.
  B. Record only. It finishes as not ready at once. Simplest, but a spec whose findings were all fixed still reaches you unapproved, as in B-134.
  C. Refuse until it approves. Strictest, but a review that keeps finding bugs uses up the night's budget.
**Recommendation:** A because it gets the re-review the skill already asks for, and the run file bounds it to one. Confidence: high.
  What would change it: re-reviews that cost more than they catch (then B).
  If it turns out wrong: dropping the refusal is a few lines in one function.
**Timeline impact:** none for any option.

### D-2: Should 0.8.2 also correct the hawthorne and moab skills, which needs your edit of 4 locked sums?   [blocks: T3, T5]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-15 by lead · **Decided:** 2026-12-15
**Answer (user):** A. Correct both the hawthorne and moab skills; the user edits the 4 locked sums from the lead's script. By the user.
**Unblocked:** T3, T5
**Why it matters now:** T3 writes the skill text, and the release can't pass `full` until the sums match.
**Context:**
- skills/hawthorne/SKILL.md:157 says to send findings back once, then `hawthorne spec … done`. It doesn't mention the re-review, which is probably why B-134's lead skipped it (a guess).
- skills/moab/SKILL.md:66 says a squash or rebase merge needs `--merged`. With B-133 fixed that is usually untrue, though following it does no harm.
- Any edit to a skill source moves its sums in tests/fixtures/render-0.4.0.sha256, which only you may edit (AGENTS.md, "Locked fixtures"). In 0.8.1 you did the same for 8 sums with one action script.
**Options:**
  A. Correct both skills: 4 sums and a header line, from a script the lead writes. You run one command partway through.
  B. Leave the skills. The refusal message carries the instruction, so a lead that follows the skill hits the refusal first. The moab line stays out of date. No step for you.
  C. Correct only the hawthorne skill: 2 sums, and still one step for you.
**Recommendation:** A because the skill's missing step is the likely cause and the script only catches it, for one command of yours. Confidence: medium.
  What would change it: you won't be around to run the script midway (then B).
  If it turns out wrong: the text is edited again in v0.9.0, with the same kind of edit.
**Timeline impact:** A and C: the branch waits for you once. B: none.

### D-3: When a done task's branch differs from the base only in white space, should init count it as merged?   [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-15 by planner · **Decided:** 2026-12-16
**Answer (user):** A. Keep `git cherry` and also require each commit's exact patch to be in the start (`git patch-id --verbatim`). An older git without it refuses, as 0.8.1 does. By the user.
**Unblocked:** T2
**Why it matters now:** R4(c) and R8 disagree, and T2's property test is written from R8. Guessed wrong, init can say unmerged work is merged.
**Context:**
- R4(c) counts a branch as held when `git cherry` marks no commit `+`. `git cherry` ignores white space.
- R8 says init must refuse when the branch changes a file in a way the start doesn't hold.
- The planner's probe (git 2.53): the branch adds `if a:` then an indented `go()`, and the base has the same file without the indent. `git cherry` prints `-`, so R4(c) says held. In Python or YAML that is different code.
- A normal squash, rebase or cherry-pick isn't affected: the text is identical.
**Options:**
  A. Keep R4(c) and also require each commit's exact patch to be in the start (`git patch-id --verbatim`). About 5 more lines. It needs git 2.39; an older git skips test (c) and refuses, as 0.8.1 does. The prototype passes every probe.
  B. Keep R4(c) as written. R8 then excludes white space, and the release notes list it as a known limit.
**Recommendation:** A because calling unmerged work merged is the error the design names as dangerous. Confidence: medium.
  What would change it: you reformat code while rebasing; A would refuse those branches, and B would not.
  If it turns out wrong: init refuses a merged branch and names it; dropping the check is a one-function edit.
**Timeline impact:** none for either option.

### D-4: If a run stops after the review refusal but before the spec's second `done` call, should the morning report still warn?   [blocks: T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-15 by planner · **Decided:** 2026-12-16
**Answer (user):** A. The report prints the not-ready line for a refused, unfinished spec too, and the refusal sets the phase to `review`, except for a spec the run covers only in part. By the user.
**Unblocked:** T3
**Why it matters now:** T3's test pins the report's text. As the spec stands, this case still hands unapproved work over as ready, which is what B-134 is about.
**Context:**
- D-1 A: the first `hawthorne spec <slug> done` with an unapproved review is refused, and the second finishes the spec as not ready. R15's report line covers only the second.
- The re-review runs between the two calls. The time budget or the spend cap can end the run there.
- The planner's prototype, stopped at that point: the report prints the read and merge steps with no warning. The phase stays `verified` if the verifier had set it.
**Options:**
  A. The report prints the not-ready line for a refused, unfinished spec too, and the refusal sets the phase to `review`, except for a spec the run covers only in part. A later approval moves the phase on as usual. About 3 more lines.
  B. Leave it as specified, and list it as a known limit. You'd have to read the review's verdict yourself after a run that stopped early.
**Recommendation:** A because the refusal is already in the run file, and the report is what you read before pushing. Confidence: high.
  What would change it: nothing likely; B only saves the 3 lines.
  If it turns out wrong: you'd see a warning on work whose re-review was about to approve; removing it is one line.
**Timeline impact:** none for either option.

### D-5: When the base has the same patch at another place in the file, should init count the branch as merged?   [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-16 by lead · **Decided:** 2026-12-16
**Answer (user):** A. Also check the position: R4(c) also requires a commit the start has and the branch doesn't into which merging the branch changes nothing. By the user.
**Unblocked:** T2
**Why it matters now:** R4(c) says merged and R8 says refuse, so T2 can't meet both. Guessed wrong, a stage starts without a done task's code.
**Context:**
- `git cherry` and D-3's exact comparison (`git patch-id --verbatim`) both ignore line numbers, so they can't tell two identical blocks apart.
- The lead reproduced it: a CI file has two jobs with the same steps. The branch adds `- test` to job one, the base adds it to job two. R4(c) says merged, though job one never got the step.
- It needs the same three lines around both changes, so repeated blocks in YAML, config or tests. Found by T2's test-writer.
- T2's committed tests leave the case out, so they pass under either option.
**Options:**
  A. Also require, in (c), that merging the branch changes nothing at some commit the start has and the branch doesn't. In the lead's probe this refused the case above and still accepted a true rebase. About 5 more lines and one new test file; a little slower when a branch was rebased.
  B. Keep R4(c) as approved, and list the case under Known limits.
**Recommendation:** A because it closes the same dangerous error as D-3, and any mistake it makes is a refusal that names the branch. Confidence: high.
  What would change it: a base with so many new commits that the extra merges are slow.
  If it turns out wrong: init refuses a branch that was really rebased, and you'd see its name; removing the check is an edit to one function.
**Timeline impact:** A: a little more work on T2. B: none.
