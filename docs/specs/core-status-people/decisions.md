# Decisions — core-status-people

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-status-people`.

### D-1: Is C-19's decide floor (high or medium confidence, the brief's own recommendation, never the deferral, never a question for someone else) on for every kit, or opt-in?   [blocks: core-status-people T7, T8; release-0-5-0's CHANGELOG]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by lead · **Decided:** 2026-11-29
**Answer (user):** A: on for every kit, named in CHANGELOG as a tightening. Chosen by the user at S4's check-in, 2026-11-29.
**Unblocked:** core-status-people T7, T8, release-0-5-0's CHANGELOG
**Why it matters now:** campaign.md says this is asked in this spec, before S5. T8's code and the 0.5.0 CHANGELOG line
depend on it.
**Context:**
- Today `hawthorne decide` enforces only reversibility and risk (`lib/hawthorne/run.sh:538-556`). The other four rules
  are skill text the model may skip (plan C-19, "the ledger lists it as a guard the core is weaker on").
- The plan's default is "on for all kits and called out", because it only narrows.
- The campaign's Definition of done names C-19's floor as the one stated exception to "behaves as 0.3.2".
- The locked test stub's in-rules decide passes the floor as written (`tests/stub-claude.sh:31-43`, 94-96).
**Options:**
  A. On for every kit, named in CHANGELOG as a tightening. Runs park a little more; nothing gets looser.
  B. On by default, with a kit opt-out key (`HAWTHORNE_DECIDE_FLOOR=off`). Adds a key that loosens a run rule, which
     the Delegation would have parked.
  C. Defer: opt-in (off by default). That is 0.4.0's behaviour, and the guard stays weaker.
**Recommendation:** A, because a run rule that only narrows shouldn't have an off switch. Confidence: high.
  What would change it: a kit whose briefs never carry a Confidence line.
  If it turns out wrong: B's key, one line and one case.
**Timeline impact:** none for any option.

### D-2: May the legacy answer form's name hold a space (`**Answer (Pat Q, via chat):**`), as R3 and the plan's T4 case say, though design §1's pattern doesn't allow it?            [blocks: T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** Kept at S5's check-in, 2026-11-29: A, as the run decided.
**Unblocked:** T4
**Answer (Hawthorne, review in the morning):** Option A. R3 lets the legacy form's name be anything before the first ", ", the plan's T4 case asks for `Pat Q, via chat`, and only parsing widens (no guard reads these lines).
  To reverse: narrow the shared answer ERE in lib/status/decisions.sh back to design §1's and drop the case (a locked-test edit the user makes at a check-in). (cost: one line of code plus a test edit at a check-in; entries with spaced legacy names would read as unanswered again.)
**Why it matters now:** T4's committed test, which is locked, reads `**Answer (Pat Q, via chat):**` as decided, following the plan's case list. Design §1's pattern would leave it "decided, but has no recorded answer", so the task can't pass on the design as written.
**Context:**
- R3 (requirements.md:39-43) accepts `**Answer (<name>, <anything without ")">):**` as the legacy form and doesn't limit `<name>` to R1's pattern. It also says accepting more widens only parsing: no guard reads these lines.
- Design §1 (design.md:11) uses `^\*\*Answer \(([A-Za-z][A-Za-z0-9._-]{0,31})(, [^)]*)?\):\*\*`: no space in a name.
- plan.md T4's R3 case names `**Answer (Pat Q, via chat):**`. The test's reference ERE is `^\*\*Answer \(([A-Za-z][A-Za-z0-9._-]{0,31}|[A-Za-z][A-Za-z0-9 ._-]*, [^)]*)\):\*\*`, and the name is the text before the first `, `.
- The R3 "other side" cases (`()`, `(9x)`, an unclosed parenthesis) still read as not answered under it.
**Options:**
  A. Follow R3 and the plan: the legacy form's name may hold spaces; a bare label still follows R1. Design §1's line is amended to match in the morning. No other effect.
  B. Follow design §1: drop the case. That needs an edit to the locked test, which the user would make at a check-in, and the task parks until then.
**Recommendation:** A, because R3 is the requirement, the plan's case is explicit, and the change only widens parsing that no guard reads. Confidence: high.
  What would change it: a reason to keep legacy names to R1's characters (none is in the spec). If it turns out wrong: an old entry with an odd name reads as decided; narrowing the ERE later is one line plus the test case.
**Timeline impact:** A: none. B: T4, T6 and T8 wait for a check-in, about one night.

### D-3: Does the committed workspace mock get `CHECK_WORKSPACE_REPOS=on` (plan.md T6), though it would fail the locked T4 test?            [blocks: T6]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** Kept at S5's check-in, 2026-11-29: A, as the run decided.
**Unblocked:** T6
**Answer (Hawthorne, review in the morning):** Option A. R16's own clause says a mock value that would change a locked test's result goes in a scratch copy, and the `on` line would fail three cases of the locked T4 test; every `on` case runs on scratch copies.
  To reverse: append `CHECK_WORKSPACE_REPOS=on` to tests/mocks/workspace/kit/adapter.conf after the user edits tests/test-status-answer-label.sh's workspace expectations at a check-in, and add the mock case in a new test file. (cost: one mock line, one locked-test edit by the user and a small new test file, on a later night.)
**Why it matters now:** T6's implementer is told to append the line. With T6's code in, that fails 3 cases of the locked `tests/test-status-answer-label.sh`, so T6 can't pass its before-commit suites.
**Context:**
- That test compares `--check answer-demo` on the committed workspace mock, and copies of it, byte for byte with `tests/fixtures/status-decisions-0.4.0.txt:844-846`, which holds the "git checks not run" note (`:239-240`, `:258`, `:266`). Under `on`, R7 drops the note.
- Reproduced on a throwaway core with a reference patch plus the mock line: 197/200, the 3 failures being the dropped note. Without the line: 200/200. `test-kit-common.sh`, `test-verify-workspace.sh` and `test-status-decision-unblocked.sh` pass either way.
- R16: "A mock value that would change a locked test's result goes in a scratch copy." T2 did the same for `USER_LABEL`. The plan's Settled list missed this, because T4's test came after it.
- `tests/test-status-check-workspace.sh` runs every `on` case on scratch copies, and leaves out the mock case.
**Options:**
  A. Leave the mock unchanged (R16's scratch-copy clause). No locked edit. The mock doesn't show `on`.
  B. Append the line, with the user's approved edit to the T4 test at a check-in. Costs a night, and that edit can't be made tonight.
  (C. defer: the default is A.)
**Recommendation:** A, because R16 settles it and nothing tonight is blocked. Confidence: high.
  What would change it: the user wanting the mock to show `on`. If it turns out wrong: it's a one-line mock change plus a new test file later.
**Timeline impact:** none for A. B moves the line to a later night.

### D-4: How does C-19's floor get finished before 0.5.0: merge fix round 3 as built, redo it, or ship with its open findings?            [blocks: core-status-people merge, release-0-5-0's tarball]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** A. Checked at the check-in: the implementer's reset dropped only the allowed case [Confidence: medium], which 131cc39 refuses on its value (fails closed, not open). Fix round 3 lands as T10 and round 2's finding 2 as T12 in S5b, with one guard review (round 4); findings 3-8 and R3-3 are known limits.
**Unblocked:** core-status-people merge, release-0-5-0's tarball
**Why it matters now:** the floor (`hw_brief_floor`) is on for every kit (D-1 A). On the ship branch it still fails open against main for `Over-confidence: high` and similar spellings (round 3's R3-1), and it falsely refuses ordinary briefs such as `A because B needs a migration` (round 2's finding 2).
**Context:**
- Rounds 1-3: docs/proposals/core-status-people-review-s5-r1.md and -r2.md (round 3 is at the end of -r2.md).
- Fix round 3, a whitelisted key boundary with every value checked, closes R3-1 and R3-2, with 223 new cases, and `tests/run.sh` passes. It is on `worktree-agent-a46d801a7ab87a812` (131cc39), NOT merged. Its implementer hit the test guard on its own just-committed test, then used `git reset --soft HEAD~1` to change it, which works around the HEAD lock. The run doesn't take work done that way.
- Round 2's findings 2-8 are untouched: 2 is a false refusal, and 3-8 are low.
- `**Confidence:** high` (bold key) is refused by the lint on the ship branch, as on main. Fix round 3 allows it.
**Options:**
  A. Review fix round 3's two commits, then merge it. Fix finding 2 in one more round, then one guard review (round 4). 3-8 become known limits.
  B. Throw fix round 3 away and redo it cleanly, then the same as A.
  C. Defer: ship 0.5.0 with R3-1 and finding 2 open. A run can then decide some briefs main refuses.
**Recommendation:** A, because the branch's code and tests pass; only how a test case was dropped is wrong, and that's quick to review. Confidence: medium.
  What would change it: a look at c55e0b9 showing the dropped case mattered. Then B. If it turns out wrong: a round 4 review finds it; undoing is a revert of two commits.
**Timeline impact:** A: about 1.5 h before 0.5.0 is cut. B: about 2 h. C: none now, a 0.5.1 later.

### D-5: Do R5-1 and R5-2 (two-choice Recommendations that round 4's floor decides and main refuses) get one more tightening fix before S5b merges, or become 0.5.0 known limits?   [blocks: core-status-people S5b merge, release-0-5-0 T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** Kept at S5b's check-in, 2026-11-29: A, as the run decided.
**Unblocked:** core-status-people S5b merge, release-0-5-0 T2
**Answer (Hawthorne, review in the morning):** Option A. R5-1 is a regression round 4 made and the fix only tightens the floor; leaving it would loosen a guard vs main, which must park.
  To reverse: revert the round-5 fix's feat(T12) commit on ship/core-0-4-0-s5b-core-status-people and add the two forms to the release notes' Known limits. (cost: one revert and a release-notes edit, about 15 minutes; the new test file stays (it would then fail, so it would need the user's OK to retire).)
**Why it matters now:** D-13 A gives a fail-open vs main one tightening fix, and round 4 was that fix. Its letter check opened R5-1 (`A, I or B`), and R5-2 (`A or OPTION B`) is still open, so a run can record "A" when the brief never chose.
**Context:**
- Main 38b791d refuses both (whole-line scan, `main:lib/hawthorne/run.sh:644`); 6b7cc36 refused R5-1; 0.4.0 decides both, so R11 holds (`docs/proposals/core-status-people-review-s5b-r5.md`, R5-1 and R5-2).
- `.agent/tmp/review-s5b-r5/fix-candidate-r5.sh` (about 12 lines) refuses all 10 forms, keeps every T12, R4-2 and R4-3 case and every allowed twin in the s5b-r4 test, and refuses nothing main decides that HEAD doesn't already refuse.
- Delegation rules: "how a review finding that only tightens is fixed" may be decided; anything that loosens a guard must park, and B leaves the guard looser than main.
- AGENTS.md: every guard fix round so far has found new spellings; budget one more round per review.
**Options:**
  A. A fix round: the candidate, a new test file on both mocks, release notes for R5-3 to R5-5, then a round-6 review. About 1-1.5 h.
  B. Known limits: name both forms in the notes and add a skill line, "one letter, then `because`". About 15 min. The gap stays open against main.
  (C. defer: the same as B for 0.5.0.)
**Recommendation:** A, because R5-1 is a regression that round 4 made, and the fix only narrows. Confidence: medium.
  What would change it: no time before release-0-5-0 T2, then B. If it turns out wrong: round 6 finds another spelling; undoing it is one revert.
**Timeline impact:** A: S5b's merge moves about 1.5 h, and S6 moves with it. B: about 15 min.

### D-6: Does R6-1 (a digit inside a joined Recommendation run, `A or X2 or B`, which main refuses and S5b decides) get a one-line tightening fix in this run before S5b merges, or become a 0.5.0 known limit?   [blocks: core-status-people S5b merge, release-0-5-0 T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** Kept at S5b's check-in, 2026-11-29: A, as the run decided.
**Unblocked:** core-status-people S5b merge, release-0-5-0 T2
**Answer (Hawthorne, review in the morning):** Option A. one line that only tightens the floor, and leaving it would keep a guard looser than main, which must park.
  To reverse: revert the round-6 fix's feat(T12) commit on ship/core-0-4-0-s5b-core-status-people and add the digit forms to the release notes' Known limits. (cost: one revert and a notes edit, about 10 minutes; the new test file would then fail and need the user's OK to retire.)
**Why it matters now:** R6-1 fails open against main, and the release notes already say these forms are refused (`release-notes.md:45-47`); D-13 A gives a fail-open vs main a tightening fix.
**Context:**
- Main 38b791d refuses all 11 forms; HEAD, 8eed67b and 6b7cc36 decide them, so round 5 didn't cause it; 0.4.0 decides them, so R11 holds (`docs/proposals/core-status-people-review-s5b-r6.md`, R6-1).
- The candidate (`.agent/tmp/review-s5b-r6/fix-candidate-r6.sh`) changes one line (`[^A-Za-z0-9]` to `[^A-Za-z]` in `re2`); all 1,803 existing floor cases pass unchanged, and it refuses nothing main decides.
- Delegation rules: how a finding that only tightens is fixed may be decided; leaving a guard looser than main must park.
- Round 6 guesses a seventh round finds more at 10-20%: with the fix the walk stops only at words, which documented limits cover.
**Options:**
  A. A fix round now: the candidate, a new test file on both mocks, R6-2's notes, a short round-7 review of the one line. About 1 h.
  B. Known limit: one notes line, fixed in 0.5.1. About 10 min. The gap stays open against main.
  (C. defer: the same as B.)
**Recommendation:** A, because it's one line, it only narrows, and it makes the notes true. Confidence: medium.
  What would change it: no hour left before release-0-5-0 T2, then B. If it turns out wrong: round 7 finds another spelling; undoing it is one revert.
**Timeline impact:** A: S5b's merge moves about 1 h. B: about 10 min.
