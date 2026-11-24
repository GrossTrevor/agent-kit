# Decisions — core-0.3.1

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0.3.1`.

### D-1: Do you approve the one edit to the locked tests/test-release-files.sh that relaxes its 0.3.0 pins?   [blocks: T1, T16]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-23 by claude · **Decided:** 2026-11-23
**Answer (user):** Option A: edit tests/test-release-files.sh in place, the R54 block and the header only (VERSION is MAJOR.MINOR.PATCH, CHANGELOG's first heading is `## <VERSION> (date)` with a real date, no Unreleased heading). The user touches .agent/allow-test-edits for T1, then deletes it.
**Unblocked:** nothing else
**Why it matters now:** the test requires VERSION to be exactly 0.3.0. So 0.3.1 fails its own tests/run.sh, and every sync-core.sh with it. The file is locked, so only you can allow the edit.
**Context:**
- core-install D-8 (A, 2026-11-22) says to relax the pins in the next release's spec, as an edit you approve.
- tests/test-release-files.sh:35-48 holds the pins; its other checks are unaffected.
- The edit is design.md §1: VERSION is MAJOR.MINOR.PATCH, the first heading is `## <VERSION> (date)` with a real date, and no Unreleased heading is left. The edited test still passes on 0.3.0.
**Options:**
  A. Edit in place, the R54 block and the header only. About 10 lines. You `touch .agent/allow-test-edits` for T1, then delete it.
  B. Retire the file and move all its checks to a new file. About 150 lines copied. No locked edit, but the R55 and R57 checks need a fresh review.
  C. Keep the pins. No 0.3.x release can pass its own tests.
**Recommendation:** A, because it's the smallest change D-8 anticipated, and it keeps every other check as it was reviewed. Confidence: high.
  What would change it: wanting no locked-file edits at all; then B. If it turns out wrong: a bad version string passes the test, though make-release.sh still refuses a VERSION with no CHANGELOG entry.
**Timeline impact:** A none. B adds about an hour. C blocks the release.

### D-2: Should 0.3.1 also fix the two kit-status decision-log bugs (K-1 split Unblocked line, K-2 doubled Decided on confirm)?   [blocks: T14, T15]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-23 by claude · **Decided:** 2026-11-23
**Answer (user):** Option A: include both kit-status decision-log fixes in 0.3.1 (K-1 split Unblocked line, K-2 doubled Decided on confirm), as T14 (tests) and T15 (fix).
**Unblocked:** T14, T15
**Why it matters now:** neither is on the 0.4.0 plan's list for 0.3.1, so adding them grows a fixes-only release by two S tasks. The planner needs to know the scope.
**Context:**
- K-1 (lib/status/decisions.sh:21): `[blocks:]` is split on blanks, so a log says "Unblocked: core, 0.3.1" (repo D-2) or "in, S4;, the, first" (core-install D-8).
- K-2 (decisions.sh:113-129): confirming a decided-by-hawthorne entry appends a second Decided date and a second Unblocked line (core-install D-8).
- Neither fix changes what's blocked: the matching tokens stay as they are (design.md §8). The S4c round-2 review noted both.
**Options:**
  A. Include both, T14 tests and T15 the fix. About 60 lines of code. Every decision log reads right from 0.3.1 on.
  B. K-1 only. Smaller, but confirmed decisions stay doubled.
  C. Defer to 0.4.0 piece e (kit-status). This is the default. Logs keep the garbled lines until then.
**Recommendation:** A, because both fixes are text-only and small, and both bugs show in every log you read with /decide. Confidence: medium.
  What would change it: wanting 0.3.1 to be exactly the plan's list for the work kit's sync. If it turns out wrong: a garbled line in a log, and reverting one commit undoes it.
**Timeline impact:** A adds about 30-45 minutes of agent time. B less. C none.

### D-3: tests/test-clean.sh fails on main because repo D-2's answer names a cloud library. How should it be cleared?   [blocks: T1, T3, T5, T7, T9, T11, T13, T15, T16]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-23 by claude · **Decided:** 2026-11-23
**Answer (user):** Option A: the user rewords their own answer to repo D-2 (docs/specs/decisions.md:24) to say "a construct call" instead of naming the library, and commits it. test-clean.sh stays as strict as it is.
**Unblocked:** T1, T3, T5, T7, T9, T11, T13, T16
**Why it matters now:** tests/run.sh fails on main, so `agent-verify fast` and Hawthorne preflight fail too, and no task can show a passing verify. Agents may not write decisions.md, so the change is yours.
**Context:**
- `bash tests/test-clean.sh`: "not ok - no personal or employer-specific words in the core", at docs/specs/decisions.md:24. That's your answer to repo D-2, committed in 32f12ad.
- AGENTS.md: "The core never names a kit, a person, an employer…". test-clean scans docs/specs/ too, though releases leave it out (.gitattributes).
- The 0.3.1 spec files pass the check.
**Options:**
  A. Edit that one answer line on main to say "a construct call" instead of naming the library, and commit it. A minute's work. The meaning is unchanged.
  B. Make test-clean skip docs/specs/. It's a locked test, and this loosens a check. Not advised.
  C. Leave it. Every verify stays red until someone fixes it.
**Recommendation:** A, because it keeps the check as strict as it is and changes only wording you wrote. Confidence: high.
  What would change it: wanting decision logs to be immutable history; then supersede D-2 with a reworded entry instead. If it turns out wrong: nothing breaks; `git revert` restores the line.
**Timeline impact:** A none. B adds a locked-test edit. C blocks every task.

### D-4: tasks.md's seven test-only tasks leave a red test on ship/core-0.3.1 until their pair lands. Should each pair merge together, from one branch?   [blocks: T2 to T15 merges]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-24 by web-planner · **Decided:** 2026-11-24
**Answer (user):** Option A: pair branches. Each test task and its implementation (T2+T3, T4+T5, T6+T7, T8+T9, T10+T11, T12+T13, T14+T15) land on one branch, test(Tn) then feat(Tn+1), merged into ship/core-0.3.1 once, after the implementation's verify passes. Answered by the user through the question tool on 2026-11-24.
**Unblocked:** T2, to, T15, merges
**Why it matters now:** T2, T4, T6, T8, T10, T12 and T14 each commit a test that "fails until" the next id (tasks.md). `agent-verify fast` runs every tests/test-*.sh (tests/run.sh:7). So one red test merged on its own makes every other task's fast fail on the integration branch. Under Hawthorne the task parks, because `hawthorne task done` refuses a verify that didn't pass (lib/hawthorne/run.sh:408; skills/hawthorne/SKILL.md:116-118).
**Context:**
- core-verify D-2 (A) and core-pipeline's plan solved the same problem by making each id tests-then-code.
- Here the ids are already paired, so they can stay as they are.
- kit-status --check matches `test(Tn)` and `feat(Tn)` subjects (AGENTS.md), and both shapes keep them.
**Options:**
  A. Pair branches. The test-writer commits `test(T2)` on a pair branch, the implementer adds `feat(T3)` on the same branch, and the lead merges once, after T3's verify. Ids, order and the agent split stay the same. This needs an interactive lead.
  B. Fold each pair into one id, as core-verify D-2 did. It works under /hawthorne, but tasks.md and the index shrink to nine ids.
  C. Merge the red tests and accept a red fast until the implementations land. Every implementation's verify then fails on the other pairs' tests.
  (Default if nobody decides: A, the plan as written.)
**Recommendation:** A, because it keeps tasks.md's ids and subjects, and this spec is being run by an interactive lead in parallel worktrees. Confidence: medium.
  What would change it: running it under /hawthorne; then B. If it turns out wrong: a pair merged red shows in fast at once, and reverting that merge undoes it.
**Timeline impact:** none for A or B. C adds a re-verify of every implementation task.

### D-5: May T1 also add `--disallowedTools` to the locked tests/stub-claude.sh's `--help` line, so preflight's new check doesn't fail four locked tests?   [blocks: T11]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-24 by web-planner · **Decided:** 2026-11-24
**Answer (user):** Option A: T1 also adds --disallowedTools to the --help line of the locked tests/stub-claude.sh, under the same .agent/allow-test-edits window. R2 now names two locked files: tests/test-release-files.sh and tests/stub-claude.sh. Answered by the user through the question tool on 2026-11-24.
**Unblocked:** T11
**Why it matters now:** design §5 makes preflight FAIL when `claude --help` lacks `--disallowedTools` (T10's last bullet, T11). The shared stub's `--help` prints only `--settings --permission-prompts --permission-mode` (tests/stub-claude.sh:5). Four locked tests copy that stub in as `claude` and expect preflight to pass, so T11 would turn tests/run.sh red.
**Context:**
- tests/stub-claude.sh is locked: `.kit/verify.env:38` (PROTECTED_TESTS) names it.
- The stub's users: tests/test-contract.sh:15 (preflight must exit 0 at :102, :177 and :234), test-steps-report.sh:23 and :55, test-steps-report-edges.sh:50 and :81, test-moab.sh:18.
- R2 says T1's edit is the release's only edit to an existing test file, so option A amends R2.
- R11 (the launcher) doesn't need the check. Only design §5's last paragraph adds it.
**Options:**
  A. A one-word edit to stub-claude.sh:5, made in T1 under the same allow-test-edits window. The check stays, and R2 names two files.
  B. Drop the preflight check from 0.3.1 and move it to 0.4.0. Guess: an old CLI then rejects the flag when a segment launches, at night, not at prep.
  C. Make the check a `note`, not a FAIL. The locked tests pass, but an old CLI only gets a warning.
  (Default if nobody decides: B, so nothing locked is edited.)
**Recommendation:** A, because the check moves a 3am failure to prep time, and the edit only adds a word. Confidence: medium.
  What would change it: wanting R2's one-edit rule kept strictly; then B. If it turns out wrong: the stub claims a flag the tests never use; reverting one line undoes it.
**Timeline impact:** none for A, B or C now. B adds a 0.4.0 item.

### D-6: May 0.3.1 update the locked tests/test-verify-js-verbs.sh's pinned sha256 of lib/stacks/js/rules.yml, so C-25's narrowed ts-eval rule can land?   [blocks: T5, T16]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-24 by web-ship · **Decided:** 2026-11-24
**Answer (user):** Option A: update the locked tests/test-verify-js-verbs.sh's pinned RULES_SHA (and its comments) to the new sha256 of lib/stacks/js/rules.yml after C-25's ts-eval pattern-not, under .agent/allow-test-edits, as a third locked-test edit in 0.3.1. The web kit's typescript.yml needs the same one-line rule change later. Answered by the user through the question tool on 2026-11-24.
**Unblocked:** T5, T16
**Why it matters now:** T5 (b24d6ca) adds one `pattern-not` to ts-eval and passes its own test 19/19 with semgrep really running, but any byte change to rules.yml fails the locked tests/test-verify-js-verbs.sh:198 (136/137), so tests/run.sh is red and T5 can't merge. The file is locked, so only you can allow the edit.
**Context:**
- tests/test-verify-js-verbs.sh:59 pins `RULES_SHA=0e5052fc…`; :198 checks "rules.yml is the web kit's typescript.yml, byte for byte" (core-verify T8, b90aef7). Its header line 38 says the same.
- repo D-2 (A) approved narrowing ts-eval; neither D-2 nor the core-0.3.1 spec noticed the pin (spec R2 and D-5 name only test-release-files.sh and stub-claude.sh as locked edits).
- After the change the web kit's own typescript.yml differs from the core's rules.yml until the kit makes the same edit.
**Options:**
  A. Edit the locked test: RULES_SHA becomes `b38f56ad5e015d54a4efff1d61fc7d801ce8959bc4aad1e26b01b2be572cc134`, and the comments (lines 38, 198 label) say "the web kit's typescript.yml as of core 0.3.1 (C-25)". One task (T5b), under .agent/allow-test-edits. The web kit's typescript.yml gets the same one-line change when you next work there.
  B. Drop C-25 (T4 and T5) from 0.3.1 and move it to 0.4.0. No locked edit; the false positive stays.
  (C. defer: B is the default.)
**Recommendation:** A, because D-2 already approved the rule change and the pin only records the copy; the edit is one constant. Confidence: medium.
  What would change it: wanting the core's rules.yml to stay identical to the kit's until both move together; then B. If it turns out wrong: revert one commit.
**Timeline impact:** A: one small task, minutes. B: none now; C-25 moves to 0.4.0.

### D-7: When the user changes a Hawthorne answer to deferred or superseded, should K-2's one-Decided, one-Unblocked rule apply too?   [blocks: T15 follow-up, T16]  [reversible: yes]
**Status:** open · **Raised:** 2026-11-24 by web-reviewer
**Why it matters now:** R23 says "confirms or changes", but design §8 limits K-2 to the decided edge, and T15 built that. A deferred change still leaves K-2's damage.
**Context:**
- R23: "WHEN the user confirms or changes a decided-by-hawthorne entry, THE entry SHALL keep one **Decided:** date (the user's) and one **Unblocked:** line."
- design.md §8: "K-2 changes only what the decided-by-hawthorne → decided edge writes."
- lib/status/decisions.sh:125 fixes the line only when the new meta is `**Decided:**`.
- `.agent/review/repro-k2-change-to-deferred.sh`: after deferred-with-default, Hawthorne's **Decided:** and the user's **Deferred:** share the status line, two **Unblocked:** lines remain, and `decision list` reports Hawthorne's date. After superseded, Hawthorne's **Unblocked:** stays.
**Options:**
  A. Widen K-2 to every user answer on a decided-by-hawthorne entry: drop Hawthorne's date and Unblocked line, keep its answer as history. About 5 awk lines and a new test file.
  B. Keep the narrow fix and reword R23 to "confirms (decided)". No code; the other two edges wait for 0.4.0 piece e.
  C. defer: B ships.
**Recommendation:** B, because 0.3.1 is fixes-only and the decided edge is the common one. Confidence: medium.
  What would change it: you often defer or supersede Hawthorne's answers. If it turns out wrong: a deferred entry shows two dates; a 0.4.0 fix tidies new entries.
**Timeline impact:** A about 30 minutes plus a review round. B none.
