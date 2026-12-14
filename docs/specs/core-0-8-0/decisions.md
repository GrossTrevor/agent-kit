# Decisions — core-0-8-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-8-0`.

### D-1: What budget should campaign core-0-8-0 have?            [blocks: moab approve core-0-8-0, S1's preflight]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A: 8 days, 10 hours a night, no dollar caps. By the user.
**Unblocked:** S1's preflight
**Why it matters now:** preflight refuses a stage once the days or the money run out, so the budget decides how many spilled nights the campaign can absorb before it stops itself.
**Context:**
- campaign.md "## Stages": six one-night stages, S1 on 2026-12-10 to S6 on 2026-12-15 (roadmap-1-0 D-5 A).
- core-0-7-0's final report (`.agent/moab/archive/core-0-7-0/final-report.md`): 4 planned stages became 8 runs, finished on day 3 of 7 with 10 hours a night and no dollar caps.
- core-0-8-0-install D-1 A puts two extra review rounds by day; S3 to S6's specs are still to be written by day.
**Options:**
  A. 8 days, 10 hours a night, no dollar caps: six nights plus two spare, as 0.7.0 ran.
  B. 10 days, 10 hours a night, no dollar caps: four spare nights; a slip shows later.
  C. 7 days, 10 hours a night: one spare night; the campaign stops after a second spill.
**Recommendation:** A because 0.7.0 needed its spare nights only for stages split at the check-in, and two spare nights cover one split each for the two riskiest stages (S4, S5). Confidence: medium.
  What would change it: a stage needing two extra runs, or a spec for S3 to S6 slipping a day.
  If it turns out wrong: preflight FAILs on days left; a re-plan adds days and the user approves campaign.md again.
**Timeline impact:** none for A or B (0.8.0 earliest 2026-12-16 either way); C risks stopping before S6.

### D-2: Should campaign core-0-8-0 have a check-in every morning, or allow one unattended night after a clean one?            [blocks: moab approve core-0-8-0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A: a check-in every morning (UNATTENDED_NIGHTS: 1). By the user.
**Unblocked:** moab approve core-0-8-0
**Why it matters now:** campaign.md's Options line is read at approval; `UNATTENDED_NIGHTS: 2` lets moab start a night without a check-in after a clean night.
**Context:**
- campaign.md "## Scope limits": the user applies S4's and S5's pinned text, with its render sums, at the check-in before those nights (roadmap-1-0 D-5 A), and each stage's locked fixture lines go in at the check-in before it.
- S3 to S6's specs are written and approved by day, before their nights; a stage without an approved, planned spec doesn't start.
- core-0-7-0 ran `UNATTENDED_NIGHTS: 1` and every night had a check-in (its final report).
**Options:**
  A. 1: a check-in every morning (the locked default).
  B. 2: one night in two may skip the check-in after a clean night; in practice only S2 to S3 could, since S3 needs its spec and S4 and S5 need attended edits.
**Recommendation:** A because almost every night needs the user at a check-in anyway (a spec approval, a locked edit or pinned text), so B saves little and drops a review of the night before. Confidence: high.
  What would change it: S3 to S6's specs all approved early, with no locked edits.
  If it turns out wrong: a night waits on a check-in that could have been skipped; a re-plan sets 2.
**Timeline impact:** none for either option.

### D-3: How should main get green again after D-4 A's backlog retargets broke tests/test-backlog-seed.sh?            [blocks: S2 prep, S1 prep, every stage's preflight]  [reversible: yes]
**Status:** superseded · **Raised:** 2026-12-10 by lead · **Decided:** 2026-12-10 · **Superseded:** 2026-12-10 by D-4
**Answer (user):** A: set the four targets in seed.tsv to match the backlog, one docs commit on main, and file a kit-issue. By the user.
**Unblocked:** S2 prep, S1 prep, every stage's preflight
**Why it matters now:** Hawthorne's preflight runs `agent-verify fast` on main, which fails 304 of 305, so no stage can be prepared until main passes.
**Context:**
- `.agent/logs/fast-01-extra-tests-run-sh.log`: only `tests/test-backlog-seed.sh` fails. B-51, B-57 and B-58 have target v0.9.0 and B-52 has v0.10.0 in `docs/specs/backlog.md`, but all four are v0.8.0 in `docs/specs/core-0-7-0-backlog/seed.tsv`.
- The test's header, check 2: seed line k must match backlog entry B-k on kind, size, target, source and title. The retargets landed in 8158b81 (roadmap-1-0 D-4 A), so main has been red since then.
- seed.tsv is under `docs/specs/`, not `tests/`, so the test guard doesn't lock it. The test is locked.
**Options:**
  A. Set those four targets in seed.tsv to match the backlog (one docs commit on main), and file a kit-issue: the test pins a field the backlog is meant to change.
  B. Put the four entries back to v0.8.0 in backlog.md, with D-4 A as the only record of their real targets; `kit-status` then counts them in v0.8.0.
  C. You edit the locked test to stop comparing targets, at this check-in.
**Recommendation:** A because the backlog stays true, nothing locked changes, and the seed's other fields still guard the import. Confidence: medium.
  What would change it: if seed.tsv has to stay a frozen record of the 0.7.0 import.
  If it turns out wrong: revert the one commit and take B; the kit-issue stays either way.
**Timeline impact:** A or B: none (S2 tonight). C: none if it's done tonight.

### D-4: How do B-51 and B-52 get main green, now that the locked seed test pins their seed target to v0.8.0?            [blocks: S2 prep, S1 prep, every stage's preflight]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-10 by lead · **Supersedes:** D-3 · **Decided:** 2026-12-10
**Answer (user):** A: B-51 and B-52 back to v0.8.0 in the seed and the backlog, their text noting D-4 A; a kit-issue; the locked edit at S6's check-in. By the user.
**Unblocked:** S2 prep, S1 prep, every stage's preflight
**Why it matters now:** D-3 A fixed B-57 and B-58, but `tests/test-backlog-seed.sh` still fails 2 of 50, so preflight still fails on main.
**Context:**
- Check 2 needs seed line k equal to backlog entry B-k, target included. Check 4 (`tests/test-backlog-seed.sh:247-256`) also needs the seed's D-7 A entry (B-51) and /triage entry (B-52) to have target v0.8.0. Both can hold only with B-51 and B-52 at v0.8.0 in `docs/specs/backlog.md`.
- roadmap-1-0 D-4 A moved B-51 to v0.9.0 and B-52 to v0.10.0. The test is locked; only the user edits it, at a check-in.
**Options:**
  A. B-51 and B-52 go back to v0.8.0 in the seed and the backlog, each entry's text saying D-4 A moved it and why the field can't follow. Plus a kit-issue, and a locked edit to the two checks at S6's check-in, before the release counts v0.8.0's entries.
  B. Now, you edit the locked test: drop the two target checks (lines 249-251 and 254-256), keeping the line counts and the triage name. The seed then matches the backlog fully.
**Recommendation:** A because it needs no locked edit tonight and gets S2 prepped now; the edit waits for S6, where the release needs it. Confidence: medium.
  What would change it: if you'd rather make the edit now and carry nothing forward.
  If it turns out wrong: kit-status counts B-51 and B-52 under v0.8.0 until S6; harmless before the release.
**Timeline impact:** none for either option.

### D-5: How do S1's guard round and tonight's stage fit together, now that S1 can't merge yet?            [blocks: S1 merge, S3 prep]  [reversible: costly]
**Status:** decided · **Raised:** 2026-12-11 by lead · **Decided:** 2026-12-11
**Answer (user):** A: the guard round (B-89, B-88) runs by day on the S1 branch with its own review and the Codex second opinion; S3's spec is written and approved today; S3 runs tonight from main, or stacked on S1 if it isn't merged by then. By the user at the 2026-12-11 check-in.
**Unblocked:** S1 merge, S3 prep
**Why it matters now:** S3 depends on S1, and S1 can't merge until the B-89 guard bypasses are fixed and that fix round has its own review (exit criteria 2 and 6 failed). Tonight's prep needs a choice this morning.
**Context:** review r2 (`docs/specs/core-0-8-0-verify/review-r2.md` on the S1 branch) found one HIGH and three MEDIUM bypasses (B-89), and a cost and docs finding (B-88). The plan moves T2's extra review to the day (`core-0-8-0-verify/plan.md:55-58`). S3's spec (core-0-8-0-ratchet) doesn't exist yet, and it holds a guard task (+1 review, roadmap-1-0 D-5). Journal: budget 3+ rounds for a guard.
**Options:**
  A. Guard round by day: an implementer on the S1 branch now, then its own review with Codex. Write and approve S3's spec today. Tonight S3 starts from main, or stacks on S1 if it isn't merged yet. Costs your time today on the spec.
  B. Make the guard round tonight's stage (S1b) and slip S3 to tomorrow. Uses one of the two spare days.
  C. defer: B, by default, because S3 has no spec.
**Recommendation:** A, because the plan already put this round in the day, and B uses a spare day the 3+ round guard stages may need. Confidence: medium.
  What would change it: no time today to write and approve S3's spec. Then use B.
  If it turns out wrong: r3 finds more bypasses tonight. S3 runs stacked, and S1 waits a day. That costs about one spare day.
**Timeline impact:** A: none, finish still 2026-12-16. B: S3 to S6 each move a night, so the finish is 2026-12-17, with one spare day left.

### D-6: After review r3 found more guard bypasses, does S1 merge now with them filed, or after another fix round?            [blocks: S1 merge, tonight's S3 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-11 by lead · **Decided:** 2026-12-11
**Answer (user):** A: merge the r2 fix round into S1 and S1 into main now, with r3's findings in the backlog and the release notes' Known limits; a small new guard spec (refuse any key followed directly by an expansion, a 1 KiB cap, a depth limit) gets its own review before S6; S3 runs tonight from main. By the user, 2026-12-11.
**Unblocked:** S1 merge, tonight's S3 prep
**Why it matters now:** S3 preps this afternoon, from main if S1 is merged and stacked on S1 if not. Each guard round has found new spellings (r1 6, r2 4, r3 4).
**Context:** r3 (`docs/specs/core-0-8-0-verify/review-r3.md`, fix branch) found every r2 finding fixed and no loosening over 297,149 lines. It also found 1 HIGH and 3 MEDIUM bypasses, all of which get through main's guard too (checked: 24/24 lines exit 0). Codex: NOT RUN. Its fix: refuse any key followed directly by an expansion.
**Options:**
  A. Merge the fix round into S1 and merge S1 now, with r3's findings in the backlog and Known limits. A new small guard spec (the structural rule, a 1 KiB cap, a depth limit) runs today or tomorrow with its own review, before S6. S3 runs tonight from main.
  B. Fix round r3 on S1 now, then review r4, then merge. S3 stacks on S1 tonight.
  C. Merge as in A, and move the bypasses to v0.9.0.
**Recommendation:** A, because S1 is strictly tighter than main, and the structural rule ends the chase over spellings. Confidence: medium.
  What would change it: wanting exit criterion 2 met as written before any merge.
  If it turns out wrong: the new spec's review finds the structural rule refuses too much. It's still fail-closed, and it costs one more round.
**Timeline impact:** A: none, plus a day round before S6. B: S1 moves to 2026-12-12 at the earliest. C: none; 0.8.0 ships known bypasses.

### D-7: Does S4 (core-0-8-0-review) run tonight, with its spec written, approved and its pinned text applied today?            [blocks: S4 prep, tonight's stage]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-11 by lead · **Decided:** 2026-12-11
**Answer (user):** A: S4 runs tonight. Its spec (core-0-8-0-review) is written with /spec and approved today, the user applies its pinned agents/skills text and render sums at today's check-in, then it is planned and prepared with moab prep. By the user at the 2026-12-11 check-in.
**Unblocked:** S4 prep, tonight's stage
**Why it matters now:** S4 is the only stage that can run tonight: S5 depends on S4, and S6 depends on every stage. S4's spec `docs/specs/core-0-8-0-review/` doesn't exist yet, and a stage without an approved, planned spec doesn't start.
**Context:** S4 covers C-27, IA-6.1 and IA-11.1 (`docs/specs/roadmap-1-0/plan.md:162-164`). Its exit criterion 3 says no night commit may change an `agents/*.md` or `skills/*/SKILL.md` source or its render sums, so the spec must quote that text and you apply it, with its sums, at a check-in before the night (campaign.md Scope limits; roadmap-1-0 D-5 A). Two known spec questions: `tests/test-pipeline-agents.sh:280` pins the `codex review` text, and Claude as the reviewer inside a run hits the run guard's nested-session refusal (campaign.md Risks). S3's spec went from nothing to approved in one day (D-5 A). Moab forecasts 2026-12-14 (an estimate, from 3 stages at 0.5 days each).
**Options:**
  A. Today: write S4's spec with /spec, you approve it, you apply its pinned text and sums, it's planned, then moab prep. S4 runs tonight. This takes more of your time than S3's spec did.
  B. Write and approve the spec today, apply the pinned text tomorrow morning, and run S4 tomorrow night. No stage tonight. Uses one of the two spare days.
  C. defer: B, by default, because no spec exists.
**Recommendation:** A, because the spare days are better kept for guard rounds and spill-over, and S3 showed a spec can be done in a day. Confidence: medium.
  What would change it: you don't have time today for the spec plus the pinned-text edit. Then take B.
  If it turns out wrong: prep isn't ready by evening and S4 moves a night anyway, the same as B.
**Timeline impact:** A: none. B and C: S4 to S6 each move a night, so the forecast moves a day and one spare day is left.

### D-8: How does the guard spec D-6 A promised before S6 fit in, now that neither it nor release-0-8-0's spec exists?            [blocks: tonight's prep, S6]  [reversible: costly]
**Status:** decided · **Raised:** 2026-12-12 by check-in · **Decided:** 2026-12-12
**Answer (user):** A: a guard stage tonight from main (depends on S1) with its +1 review; release-0-8-0 moves to S7 tomorrow night with its spec and B-78's locked edit at that check-in. By the user, 2026-12-12.
**Unblocked:** tonight's prep, S6
**Why it matters now:** S6 can't start without an approved, planned spec, and D-6 A puts a guard spec with its own review before it. Releasing tonight would ship 0.8.0 without either.
**Context:** D-6 A (decisions.md, core-0-8-0): "a small new guard spec (refuse any key followed directly by an expansion, a 1 KiB cap, a depth limit) gets its own review before S6". B-90 and B-96 (target v0.8.0) are still open, and main's guard lets B-96's lines through too. `docs/specs/release-0-8-0` doesn't exist. The campaign is on day 3 of 8, with 5 of 6 stages done. B-78's locked seed-test edit is due at S6's check-in.
**Options:**
  A. Add a stage for the guard spec tonight (from main, depending on S1), with its +1 review. The release moves to S7 tomorrow night. Today: write and approve the guard spec. Tomorrow: the release spec and B-78's edit.
  B. Do the guard spec attended today, then release tonight. That's two specs, a guard round and its review all in one day.
  C. Supersede D-6 A: move B-90 and B-96 to v0.9.0 as Known limits, and write the release spec today for tonight.
**Recommendation:** A, because a guard round deserves a night and its own review, and the budget holds two more nights. Confidence: high.
  What would change it: needing 0.8.0 out by 2026-12-13.
  If it turns out wrong: the guard stage spills over, which we'd see at tomorrow's check-in. The release still has three spare days.
**Timeline impact:** A: the finish moves from 2026-12-13 to 2026-12-14. B: none, if the day holds. C: none, but 0.8.0 ships the known bypasses.

### D-9: How does S6 get merged, now that review r2 of its fix round left N1-N3 open, and when does S7 (the release) run?            [blocks: S6 merge, S7 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-13 by check-in · **Decided:** 2026-12-13
**Answer (user):** A: fix N1 and N2 by day with tests in a new file, the user makes N3's locked edit, review r3 with Codex, then the user merges S6; release-0-8-0's spec written and approved today; S7 runs the next night (finish 2026-12-15). By the user, 2026-12-13.
**Unblocked:** S6 merge, S7 prep
**Why it matters now:** S7 depends on S6, and S6 fails exit criterion 5: review r2 (the fix round's own review) is fix-needed. S7 also has no spec yet (`docs/specs/release-0-8-0` doesn't exist), so it can't start before both are settled.
**Context:**
- review-r2.md (ship/core-0-8-0-s6-core-0-8-0-guard): N2 medium (new false refusals of lines main runs, undocumented, against R2, R5 and R9), N1 low (past depth 32, `$${a,b}` and `{1.\.3}` run where main refuses: R7 broken, a loosening against 0.7.0), N3 low (a locked test passes with its end-to-end half skipped; the user's edit).
- r2 prototyped one fix for N1 and N2 (`.agent/review/s6-r2/proto2-r2.sh`): all 12 guard test files pass on it, but it isn't fuzzed. It changes the guard again, so it needs its own review, r3 (AGENTS.md, D-6 A). S6's journal: budget a third guard round by day.
- AGENTS.md: build the tarball once, after the last review round, so S7 can't stack on an S6 that will still change.
- Day 4 of 8, 6 of 7 stages done, B-78's locked seed-test edit is due at S7's check-in (D-8 A).
**Options:**
  A. By day: fix N1 and N2 from r2's prototype with tests in a new file, the user makes N3's locked edit, review r3 (Codex), then the user merges S6. Write and approve release-0-8-0's spec. S7 runs the next night.
  B. Merge S6 now with N1-N3 filed as known limits; S7 tonight once its spec is approved. Ships a guard looser than 0.7.0's (N1) and undocumented false refusals (N2).
  C. defer: S6 stays unmerged, and nothing runs tonight.
**Recommendation:** A, because N1 is a loosening and the release must not ship it; the budget has four days left. Confidence: high.
  What would change it: needing 0.8.0 out by 2026-12-14.
  If it turns out wrong: r3 finds more, seen at its review; one more round by day costs about an hour, and the release slips a night (still inside 8 days).
**Timeline impact:** A: the finish moves from 2026-12-14 to 2026-12-15. B: none, if the release spec is approved today. C: a night lost with nothing gained.

### D-10: How does S6 finish, now that review r4 of the guard's r3 fix round found Q1 and Q2?            [blocks: S6 merge, S7 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-14 by check-in · **Decided:** 2026-12-14
**Answer (user):** A: fix Q1 and Q2 from review r4's prototype with a new test file, then review r5; a finding that is only a past-depth difference from main and sets no guard key is filed as a known limit, and S6 merges. By the user, 2026-12-14.
**Unblocked:** S6 merge, S7 prep
**Why it matters now:** S6 can't merge until its fix round's review is clean (AGENTS.md, D-6 A), and every guard round so far has found another past-depth spelling. S7 waits on S6.
**Context:**
- review r4 (.agent/review/core-0-8-0-guard-r4.md): Q1 low, past 32 levels a quote-split `++` or `--` (`+"+"`, `+\+`) runs where main refuses it, open since the depth limit; sets no key. Q2 low, a stale r2 sentence in the guard comment. r4 prototyped the Q1 fix: 14 guard files pass, fuzz finds nothing loosened, cost unchanged.
- Reviews r2, r3 and r4 each found a past-depth R7 difference from main; none sets a guard key. B-115 records the structural alternative.
- Refusing every past-depth line after a key breaks 84 or more locked checks that pin R5's "runs otherwise" (measured 2026-12-14).
**Options:**
  A. Fix Q1 and Q2 from r4's prototype with a new test file, then review r5 with a stopping rule: a finding that is only a past-depth difference from main and sets no key is filed as a known limit, and S6 merges.
  B. The structural fix: refuse past the depth limit after a key. A spec change to R5 and the user's locked edits to four test files.
  C. Merge now: Q1 a documented R7 exception and backlog limit; Q2 a docs-only fix.
**Recommendation:** A, because the fix is proven and the stopping rule ends the loop. Confidence: medium.
  What would change it: r5 finding a line that sets a guard key.
  If it turns out wrong: r5 finds a key-setting line, seen at its review; that is a real bypass, fixed before the merge, and S7 slips a night.
**Timeline impact:** A: about an hour; S7 tonight. B: S7 slips a night. C: none.
