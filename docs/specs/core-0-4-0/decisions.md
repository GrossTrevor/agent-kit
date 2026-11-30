# Decisions — core-0-4-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-4-0`.

### D-1: Which of the 0.4.0 plan's remaining items does this campaign ship, and as one release or three?   [blocks: every stage, the specs]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by claude · **Decided:** 2026-11-26
**Answer (user):** Option A: tier 1 of the 0.4.0 plan (C-1 to C-13, C-15, C-18, C-19) plus C-20 and C-22, in three releases cut at the audit's switch points: 0.4.0 (pieces a, b, c), 0.5.0 (d, e) and 0.6.0 (f, g). Tier 2 and 3 stay out unless a check-in re-plans them.
**Unblocked:** the specs
**Why it matters now:** it sets the stages, which specs get written and the budget. 0.3.1 took the plan's six fixes, and 34 items are left.
**Context:**
- Left: tier 1 (C-1 to C-13, C-15, C-18, C-19), about 28 points (S=1, M=2, L=4), and 18 tier-2 items, about 22 (`~/kits/core-0.4.0-plan.md`, Releases).
- The audit ("Cut the features") cuts tier 1 at the work kit's switch points: a+b+c, d+e, f+g, each released on its own. Tier 2 waits: each item has an interim.
- Last campaign: about 10 tasks a night, and every guard review needed one more round (core-workflow journal).
**Options:**
  A. Tier 1 plus C-20 and C-22 (in C-1's files), as 0.4.0 (a, b, c), 0.5.0 (d, e) and 0.6.0 (f, g). 10 nights, 3 of them releases.
  B. The same items as one 0.4.0 at the end. About 8 nights, but every switch waits for the last.
  C. The plan's whole 0.4.0, tier 2 included, in seven pieces. About 16 nights.
**Recommendation:** A. Each cut unblocks its switch early, and a release night also absorbs spill. Confidence: medium.
  What would change it: the work kit can't switch any area until all of tier 1 lands. Then B saves two nights.
  If it turns out wrong: two releases merge into one at a check-in for free.
**Timeline impact:** A about 10 nights, B about 8, C about 16.

### D-2: Write all seven feature specs before S1, or each cut's specs at the check-in before it?   [blocks: S1 prep, S5 prep, S8 prep]  [reversible: yes]
**Status:** superseded · **Raised:** 2026-11-26 by claude · **Decided:** 2026-11-26 · **Superseded:** 2026-11-26 by D-4
**Answer (user):** Option A: cut 1's three specs (core-config-trust, core-stamp-trust, core-verify-kit) are written before S1; cut 2's at the S4 check-in and cut 3's at the S7 check-in.
**Unblocked:** S1 prep, S5 prep, S8 prep
**Why it matters now:** a stage needs an approved spec and a plan at prep. Seven specs make one long sitting today, and three make a shorter one.
**Context:**
- core-workflow wrote all six specs before S1 (its D-2), then re-cut S2 to S4 five times as nights showed what fit (its campaign.md, "Decisions up front").
- The plan dates from 2026-11-23. The work kit's switch after cut 1 may change what cut 2 needs (audit, step 6).
- `moab lint` needs no spec to exist. `moab prep` needs the stage's plan.
**Options:**
  A. Cut 1's three specs now (core-config-trust, core-stamp-trust, core-verify-kit). Cut 2's are written at the S4 check-in and cut 3's at S7's.
  B. All seven now. Later check-ins only plan.
  C. Only S1's spec now, and each later one a check-in ahead.
**Recommendation:** A. Cut 1 is next, and the later cuts benefit from what its switch teaches. Confidence: medium.
  What would change it: you can't spend a long check-in on spec writing during the campaign. Then B.
  If it turns out wrong: a check-in runs long, and the next stage starts a night later.
**Timeline impact:** A none. B delays S1 by four more specs (a guess: a few hours). C none, but every check-in runs longer.

### D-3: What budget should the campaign have: days, hours a night and dollars?   [blocks: moab approve, every preflight]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by claude · **Decided:** 2026-11-26
**Answer (user):** Option C: days and hours only, with no dollar caps a night or in total. Days 16 and 8 h a night, as in option A.
**Unblocked:** moab approve, every preflight
**Why it matters now:** lint needs days and hours, and preflight refuses a stage without a night's money and days left.
**Context:**
- core-workflow planned 6 nights and ran 15 stages in 9 days. It spent $366 of $420, about $24 a stage, with 8 h nights and a $60 cap a night (its final-report.md).
- Under D-1 A this campaign is 10 stages. Most areas there took 1.5 to 2.5 times their planned nights (a guess, from its stage table).
- Today is 2026-11-26. S1 can start once its spec is approved and planned.
**Options:**
  A. 16 days, 8 h a night, $60 a night, $400 in all. Room for about 5 extra stages.
  B. 12 days, 8 h, $60 and $300. Little slack: the first spill means a re-plan with more budget.
  C. Days and hours only, with no dollar caps.
**Recommendation:** A, sized from the last campaign's actual numbers. UNATTENDED_NIGHTS stays 1, because most nights touch a guard. Confidence: medium.
  What would change it: days when you can't check in, such as a holiday, go on top of Days.
  If it turns out wrong: raising it is an edit to campaign.md and `moab approve` again.
**Timeline impact:** none between the options until a stage spills. Then B costs a re-plan.

### D-4: Re-cut the campaign into seven runs, day and night, to finish by Sunday 29 November, night, Pacific time?   [blocks: S1 prep, campaign.md, moab approve]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by claude · **Supersedes:** D-2 · **Decided:** 2026-11-26
**Answer (user):** Option A: seven runs, day and night, releases folded into each cut's last stage: Thu afternoon a; Thu night b; Fri day c + 0.4.0; Fri night d; Sat day e + 0.5.0; Sat night f; Sun day g + 0.6.0; Sunday night spare. Cut 2's specs written Friday morning, cut 3's Saturday morning, in a worktree while a run builds. Deadline: every area switched on the work machine by Sunday 29 November, night, Pacific time. The user can check in twice a day.
**Unblocked:** campaign.md, moab approve
**Why it matters now:** the user needs every area switched on the work machine by Sunday night PT (their answer, 2026-11-26). The approved campaign is 10 one-a-night stages, which ends about 6 December at the earliest.
**Context:**
- Moab needs a check-in and a merge between stages, not a night (lib/moab/stage.sh:126, 287). The user can check in twice a day (their answer).
- With the parallel runner (D-5), fast measured 202-237 s for the tests, against ~1,795 s (journal, S4c). A task then costs ~20-30 min, not ~50 (a guess from the journal's agent times).
- Cut 2's and 3's specs don't exist yet (core-pipeline-places, core-status-people, core-hawthorne-fold, core-enable-personal). Campaign D-2 A wrote them at the S4 and S7 check-ins.
- Last campaign: stages took 1.5-2.5 times their plan, and every guard review needed one more round (journal).
**Options:**
  A. Seven runs, releases folded into each cut's last stage: Thu afternoon a; Thu night b; Fri day c + 0.4.0; Fri night d; Sat day e + 0.5.0; Sat night f; Sun day g + 0.6.0. Sunday night is the one spare. Cut 2's specs are written Friday morning, cut 3's Saturday morning, in a worktree while a run builds. Supersedes D-2.
  B. Keep the 10 stages, twice a day: ends about Monday evening, after the deadline.
  C. A, with one release (0.6.0) at the end: saves two release checks (~30 min each), but the work machine can't start switching cut 1 on Friday.
**Recommendation:** A, because it fits with one spare run and lets the work machine switch cut 1 from Friday. Confidence: low-medium: one spill beyond the spare misses Sunday.
  What would change it: S1 taking over 8 h even with D-5. Then C, and cut 3 moves to Sunday night. If it turns out wrong: a check-in merges two releases into one at no cost.
**Timeline impact:** A: done Sunday day, one spare. B: Monday evening. C: same as A, minus about an hour.

### D-5: May the locked tests/run.sh run the test files in parallel, so agent-verify fast takes about 5 minutes instead of 30?   [blocks: S1 prep, every stage's length]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by claude · **Decided:** 2026-11-26
**Answer (user):** Option A: tests/run.sh runs the test files in parallel (TEST_JOBS, default the core count, 1 for today's serial run); test-kit-rules.sh and test-tools-check.sh run alone after the batch; output in file order, totals unchanged. Written in a worktree today and committed on main before S1, as the user's approved locked-test edit.
**Unblocked:** nothing else
**Why it matters now:** fast runs after every task, one task at a time (AGENTS.md, Hawthorne), so it paces every night. D-4's seven-run schedule only fits with a short fast.
**Context:**
- tests/run.sh runs 127 files one after another, then shellcheck (tests/run.sh:7-17). Each file has its own mktemp WORK and HOME (tests/lib.sh:5-8).
- Measured on this 8-core machine, three passes at 8 jobs: 202, 237 and 207 s wall, 1,522 s of work. Every file passed every pass except test-kit-rules.sh R40, which counts processes by the shared PID counter (tests/test-kit-rules.sh:329-378) and passes alone. test-tools-check.sh times a probe (lines 243, 251), so it runs alone too.
- Shellcheck alone takes 87 s; split across jobs, a few seconds (a guess).
- tests/run.sh is in PROTECTED_TESTS (.kit/verify.env), so the edit is the user's, under .agent/allow-test-edits. A kit runs it after every sync (tools/sync-core.sh:37-39), so the work machine gains too.
**Options:**
  A. Edit run.sh: TEST_JOBS (default: the core count; 1 gives today's serial run), the two machine-sensitive files run alone after the batch, output in file order, totals unchanged. Written in a worktree today, committed on main before S1.
  B. Keep it serial: fast stays ~30 min, and D-4 A doesn't fit.
  C. A new parallel runner for this repo only, through EXTRA_FAST_CMD: no locked edit, but two runners to keep in step, and kits stay serial.
**Recommendation:** A, because it is the one change that halves every night, on both machines. Confidence: high.
  What would change it: a parallel failure that won't reproduce alone, beyond R40. If it turns out wrong: TEST_JOBS=1 restores today's run.
**Timeline impact:** A: about 45 min today, before S1. B: the campaign runs past Sunday. C: about the same as A.

### D-6: shellcheck 0.11.0 on this machine finds 25 issues the old machine's didn't, so tests/run.sh fails on main. How do we get it green?   [blocks: S1 preflight, every stage's exit 1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by claude · **Decided:** 2026-11-26
**Answer (user):** Option A: targeted directives: one file-level shellcheck disable=SC2329 in each of tests/test-redaction-scrub-order.sh, tests/test-redaction-edges.sh and tests/test-slots.sh (the user's approved locked-test edit), and shellcheck disable=SC2154 on lib/hawthorne/policy.sh:82. Every other check stays on.
**Unblocked:** S1 preflight, every stage's exit 1
**Why it matters now:** S1 exit 1 needs tests/run.sh to pass with shellcheck run, and preflight runs fast on main. Today it fails before any task starts.
**Context:**
- shellcheck 0.11.0 here; the old machine ran shellcheck clean (journal, S2e and S4b lessons).
- 23 x SC2329 "function never invoked": tests/test-redaction-scrub-order.sh (11), tests/test-redaction-edges.sh (11), tests/test-slots.sh:283 (1). All three are locked test files. These are helpers the tests call indirectly.
- 2 x SC2154 at lib/hawthorne/policy.sh:82: `unset ... hw_seg hw_segp`, variables that hw_mkseg assigns by name. Both are false positives.
- The work machine runs tests/run.sh after every sync. With shellcheck 0.11 there, it fails too (a guess: its version is unknown).
- CORE-RULES: a shellcheck directive needs the user.
**Options:**
  A. Targeted directives: one file-level `# shellcheck disable=SC2329` in each of the three locked tests (the user's edit), and `# shellcheck disable=SC2154` on policy.sh:82. Every other check stays on.
  B. Exclude SC2329 suite-wide in run.sh (`-e SC2329`), in the same edit as D-5, plus the policy.sh directive. A one-line edit, but dead functions elsewhere go unflagged.
  C. Install the old machine's shellcheck version here instead. Nothing in the repo changes, but the work machine keeps the problem if it has 0.11.
**Recommendation:** A, because it is the narrowest change that passes on both machines. Confidence: medium.
  What would change it: a newer shellcheck flagging more locked files. Then B. If it turns out wrong: remove four comment lines.
**Timeline impact:** none for any option; about 10 minutes today, in the same worktree as D-5.

### D-7: agent-verify 0.3.2 exports this repo's PROTECTED_TESTS into tests/run.sh, and 17 core test files fail under it. How do we stop the leak?   [blocks: S1 preflight, every stage's verify]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by claude · **Decided:** 2026-11-26
**Answer (user):** Option C: the user's local edit now, EXTRA_FAST_CMD="env -u PROTECTED_TESTS tests/run.sh" in .kit/verify.env; and a release-0-4-0 task that adds PROTECTED_TESTS to tests/lib.sh's unset list (a locked edit, at that check-in) and fixes agent-verify so config keys don't leak into the suite.
**Unblocked:** S1 preflight, every stage's verify
**Why it matters now:** Hawthorne's preflight runs `agent-verify fast` on main, and it fails there today, so S1 can't start.
**Context:**
- The vendored 0.3.2 loader exports every `.kit/verify.env` key to the commands it runs (`lib/verify/config.sh`), and `run_in` runs EXTRA_FAST_CMD through `bash -c` (`lib/verify/run.sh:75`).
- The tests' scratch kits then inherit `PROTECTED_TESTS="tests/test-*.sh …"`, so `tests/a.test.js` is no longer protected and the test-guard health probe FAILs (46 FAIL lines, all that probe).
- Measured 2026-11-26: the suite with agent-verify's other exports and no PROTECTED_TESTS passes 128 of 128 in 241 s; `tests/test-kit-info.sh` alone fails with the key exported, on main's copy too.
- `tests/lib.sh` already unsets BASE_BRANCH and SPECS_DIR for this reason, not PROTECTED_TESTS, and it is locked. `.kit/verify.env` is local and untracked (`.git/info/exclude`).
**Options:**
  A. The user's local edit: `EXTRA_FAST_CMD="env -u PROTECTED_TESTS tests/run.sh"`. The guard still reads PROTECTED_TESTS from the file.
  B. Add PROTECTED_TESTS to `tests/lib.sh`'s unset list: a locked edit, fixes it for any kit.
  C. A now, and B plus an agent-verify fix (config keys don't leak into the suite) as a release-0-4-0 task.
**Recommendation:** C: unblocks S1 now and fixes the cause in 0.4.0. Confidence: high.
  What would change it: another exported key breaking tests. If it turns out wrong: revert one line.
**Timeline impact:** A, C: none today. B: about 15 min before S1.

### D-8: S1's preflight refuses to start while main has commits origin doesn't. Push main as it is, or put today's commits through a PR first?   [blocks: S1 start]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-26 by claude · **Decided:** 2026-11-26
**Answer (user):** Option A: the user pushes main to origin now, as it is, so S1 can start; the two code commits (fd8a132, 2e49571) go without a PR review.
**Unblocked:** S1 start
**Why it matters now:** `moab start` failed at 2026-11-26T23:46Z: "main has commits origin doesn't: push or drop them first". It is about 15:50 PT and S1 needs about 6-7 h.
**Context:**
- main is 16 commits ahead of origin/main and 0 behind (as of the last fetch): 14 docs-only (specs, plans, decision logs, the campaign re-cut) and 2 with code, `fd8a132` (parallel tests/run.sh, SC2329 directives, R41's line: D-5 A, D-6 A, core-config-trust D-2 A) and `2e49571` (one SC2154 comment in policy.sh, D-6 A).
- Measured on that tree: `agent-verify fast` PASS, tests/run.sh 128 of 128 in 241 s.
- Pushing is the user's (WORKFLOW-RULES); the sandbox can't reach the remote.
**Options:**
  A. The user pushes main now. S1 starts within minutes; the two code commits get no PR review.
  B. A PR of the 16 commits, merged on GitHub, then local main reset to origin: about 15-30 min more.
**Recommendation:** A, because each commit is docs or an edit the user approved as a decision today, and the deadline is tight. Confidence: medium.
  What would change it: wanting a PR record for the tests/run.sh change. If it turns out wrong: a revert commit on main, then a PR.
**Timeline impact:** A: none. B: S1 starts 15-30 min later and ends later in the evening.

### D-9: S1's review round 2 left four low gaps unfixed (exit 2 failed). Where do their fixes go, and does S1 merge before them?   [blocks: S1 merge, S2 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by claude · **Decided:** 2026-11-27
**Answer (user):** Option A: the user merges S1 now; the two round-2 briefs are filed on core-config-trust after the merge, and a core-config-trust T12 (items 1-4) runs as S2's first task, under a campaign.md re-plan the user re-approves. core-config-trust D-3 A and D-4 A confirmed by the user at the 2026-11-27 check-in.
**Unblocked:** S1 merge, S2 prep
**Why it matters now:** S2 runs tonight and depends on S1. The verifier calls core-config-trust NOT READY until the gaps are decided. Item 1 lets the kit's bash guard pass `git commit` when a kit's adapter.sh exits while it loads, which is a fail-open in the new feature only.
**Context:**
- Briefs: `docs/proposals/core-config-trust-review-r2.md` on the S1 branch (items 1-3 lib/adapter.sh:200 and bin/kit-info:315,341; item 4 `ka_has`, lib/adapter.sh:188-195). Each has its own recommendation (B, then A).
- Nothing loosens against main: no kit defines `kit_config_file` yet, and kits stay on 0.3.2 until the campaign closes (campaign Scope limits).
- S2's plan: 6-6.6 h of 8 (core-stamp-trust plan.md:384). S1 was measured at 2.7 h.
- The journal (S1 lesson): a lib/adapter.sh change needs a second fix round and a third guard review.
**Options:**
  A. Merge S1 now. File the two briefs on main, and add a core-config-trust T12 (items 1-4) as tonight's first S2 task. About +1.5-2 h, within S2's review. This needs a campaign.md re-plan and the user's re-approval.
  B. Fix this evening, before S2, in a worktree, and get a guard review. Then merge S1. S2 starts about 2-3 h later.
  C. Stack S2 on unmerged S1 (`--stack`) and fix later, in S3 or a check-in. S3 is already the fullest run.
  D. Defer to release-0-4-0's notes as known gaps. 0.4.0 then ships a fail-open.
**Recommendation:** A, because merging is safe while nothing uses the functions, and S2 has measured slack. Confidence: medium.
  What would change it: S2's measured length near 8 h, which would make it B. If it turns out wrong: T12 parks at the night's end and goes to tomorrow's check-in.
**Timeline impact:** A: none planned, and S2 may run long. B: S2 ends about 2-3 h later. C: S3 is at risk. D: none.

### D-10: S2 ended with both specs NOT READY. Where do their fixes run before 0.4.0: a new day run S2b, or inside S3?   [blocks: S3 prep, release-0-4-0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by moab-checkin · **Decided:** 2026-11-27
**Answer (user):** A: new stage S2b now, by day, for core-config-trust T13 (its D-1 A, all three findings) and core-stamp-trust T10 (its D-1 A plus G1-G4), each with a guard review; S3 tonight as planned, S4-S7 one run later on Sunday night's spare. Decided at the 2026-11-27 check-in.
**Unblocked:** S3 prep, release-0-4-0
**Why it matters now:** S3 is today's run and cuts 0.4.0, which can't ship with core-stamp-trust's high finding 1 (R12 broken) or core-config-trust's two 0.3.2 regressions open. S3 was already "the fullest run of cut 1" (campaign.md, S3 note).
**Context:**
- Open: core-config-trust guard-review findings 1-3, about 1.5 h with a guard review (docs/proposals/core-config-trust-review-s2-r2.md, D-1 A); core-stamp-trust finding 1 (its D-1 A, about 45 min) and G1-G4, plus a guard review (docs/proposals/core-stamp-trust-review-s2.md). Guess: about 3 h together.
- S2 measured 5.7 h for 6 tasks and two reviews (report-20261127T033113Z). S3 holds 6 core-verify-kit tasks, a review plus C-2's round, and the release; core-verify-kit has no plan.md yet and release-0-4-0 no spec.
- Risks table: "The first spill takes Sunday night"; "the check-in splits what's left into a new stage, never a longer run."
- The stamp fix edits bin/agent-verify, as core-verify-kit T4 does, so one night runs them in sequence.
**Options:**
  A. New stage S2b now, by day: core-config-trust T13 and core-stamp-trust T10, each with a guard review. S3 tonight as planned; S4-S7 move one run later, using Sunday night's spare. One more check-in this afternoon.
  B. Fixes first inside S3, and C-18 (core-verify-kit T11-T12) moves to S4 now. Keeps the spare; guess: S3 still runs about 9.5 h.
  C. Defer: 0.4.0 ships the findings as known gaps; fix in 0.4.1.
**Recommendation:** A, because it is the campaign's own spill rule and keeps each run under 8 h. Confidence: medium.
  What would change it: the work kit not needing 0.4.0 before Saturday. If it turns out wrong: a second spill has no spare run, and D-4's option C (fold 0.5.0 into 0.6.0) is the re-plan.
**Timeline impact:** A: S7 moves to Sunday night, no spare left. B: none on paper; S3 likely spills. C: none now.

### D-11: S2b parked core-stamp-trust T10 and left core-config-trust NOT READY. Where do the fixes run: a day run S2c now, or tonight with S3 one run later?   [blocks: S3 prep, release-0-4-0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by moab-checkin · **Decided:** 2026-11-27
**Answer (user):** A: new stage S2c now, by day: core-stamp-trust T10 (its D-5 A, after the user's locked-test edit) and core-config-trust T14 (its D-9 A), each with a guard review. S3 tonight as planned; no spare. Decided at the 2026-11-27 check-in.
**Unblocked:** release-0-4-0
**Why it matters now:** S3 cuts 0.4.0, which can't ship with the stamp race (R12) or config-trust's fail-open, and S3's plan already fills 7.3 h of 8 (docs/proposals/core-verify-kit-plan-2.md on worktree-s3-prep), so the fixes don't fit inside it.
**Context:**
- Left: core-stamp-trust T10 (tests written, 956 cases, branch worktree-agent-a2ab34bd12b84138b, a reference passes them; needs its D-5) and core-config-trust T14 if its D-9 is A (about 2 h with a guard review).
- D-10 A spent Sunday night's spare: S3 tonight, S7 Sunday night, no spare (decisions.md D-10, D-4).
- S2b was planned at about 3 h and stopped at 1.8 h, when everything left had parked.
- Journal: each lib/adapter.sh round has found new spellings.
**Options:**
  A. S2c now, by day: T10 and T14, each with a guard review (a guess: 3 h). S3 tonight as planned. Needs D-5's locked edit and S3's briefs settled today.
  B. S2c tonight, and S3 to Saturday day: S7 lands Monday day, after the deadline.
  C. Defer both to 0.4.1: 0.4.0 ships the race and the fail-open as known gaps.
**Recommendation:** A, because it is D-10 A's rule again and keeps Sunday. Confidence: medium.
  What would change it: no time today for the locked edit and S3's prep (then B). If it turns out wrong: S2c runs into S3's night, so S3 starts late or C-18 moves to S4.
**Timeline impact:** A: none, no spare. B: one run, past Sunday night. C: none now; a 0.4.1 later.

### D-12: Merge S2b's core-config-trust branch into main now, though it's NOT READY, or stack S2c on S2b's unmerged branches?   [blocks: S2c prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by moab-checkin · **Decided:** 2026-11-27
**Answer (user):** A: the user merges both S2b ship branches into main now, NOT READY, as S2 did; S2c starts from main. Decided at the 2026-11-27 check-in.
**Unblocked:** S2c prep
**Why it matters now:** `moab prep` won't start S2c from main until S2b is merged, unless it stacks.
**Context:**
- ship/core-0-4-0-s2b-core-config-trust: full verify PASS, tests/run.sh 146/146. But open finding 1 fails open where main refuses, and findings 2-3 are new regressions (.agent/evidence/ship/core-0-4-0-s2b-core-config-trust.md).
- ship/core-0-4-0-s2b-core-stamp-trust holds only D-5's brief (commit d926828).
- Nothing ships from main until S3's release; installed kits run a release, not main (a guess for this machine; not checked).
- S2 merged NOT READY the same way (D-10).
**Options:**
  A. Merge both now (PR, then merge); S2c starts from main. Main carries the fail-open for a few hours.
  B. Stack: `moab prep core-0-4-0 --stack`; S2c's review includes S2b's diff, and main stays as it is.
**Recommendation:** A, because it's the path S2 already took and keeps each review small. Confidence: medium.
  What would change it: anything synced from main before S2c merges (then B). If it turns out wrong: revert the merge, about 5 min.
**Timeline impact:** none for either; A needs about 10 min of your time now.

### D-13: S2c left both specs NOT READY (core-stamp-trust D-6, core-config-trust D-10). Where do their fixes run before 0.4.0: a day run S2d now, or after the release?   [blocks: S3 prep, release-0-4-0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by moab-checkin · **Decided:** 2026-11-28
**Answer (user):** A: S2c merges into main NOT READY, as S2b's did, and S2c's fix-round review leftovers run as S2d, a third Friday day run, before S3: core-stamp-trust T11 (its D-6 B) and core-config-trust T15 (its D-10 A), each with one guard review with Codex. A finding that fails open against main gets one tightening fix; anything else is a known limit for 0.4.1. S3 then starts from main tonight. Decided at S2c's check-in, 2026-11-27.
**Unblocked:** S3 prep, release-0-4-0
**Why it matters now:** S3 cuts 0.4.0 tonight from whatever main holds, and the work kit's hook switch takes 0.4.0. S3's plan is 7.3 h of 8 (docs/specs/core-verify-kit/plan.md:499), so the fixes don't fit inside it.
**Context:**
- D-6 B is about 1 h (the `)` regression, 2-3 documented), D-10 A about 1.5 h (the reviewer's fixD, tested on a scratch core, plus docs): docs/proposals/core-*-review-s2c-r2.md on the S2c branches.
- D-10's finding 1 fails open against main (lib/adapter.sh:204, :208); D-6's finding 1 breaks AGENTS.md's commit-message rule.
- campaign.md Goal: S3 Friday night, S4-S7 through Sunday night, no spare run. S2c ended about 15:45 PT.
- Journal S1-S2c: every adapter.sh and guard round has found new shapes.
**Options:**
  A. S2d now, by day: core-stamp-trust T11 (D-6) and core-config-trust T15 (D-10), each with one guard review, then S2d's check-in and merge, and S3 from main tonight. About 2.5-3 h plus a check-in.
  B. Merge S2c as is and run S3 tonight; 0.4.0 ships with D-6 and D-10 as documented known limits, fixed in a 0.4.1 after the campaign.
  C. The fixes run first in S3, and release-0-4-0 (2.4 h) moves to S4.
**Recommendation:** A, because both fixes are narrow and it keeps a known fail-open out of the release the work kit switches to. Confidence: medium.
  What would change it: no one free for S2d's check-in and merge this evening (then B). If it turns out wrong: S2d's reviews find more; those are filed as known limits for 0.4.1, not another round.
**Timeline impact:** A: S3 starts about 3 h later tonight and still ends before Saturday's check-in; nothing after it moves. B: none. C: S4 onward moves about one run, and Sunday slips.

### D-14: S5 spilled. Where do core-status-people D-4's fixes and cutting 0.5.0 run?            [blocks: S5b prep, S6 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by claude · **Decided:** 2026-11-29
**Answer (user):** A: S5b now, S6 later Sunday day, S7 Sunday night.
**Unblocked:** nothing else
**Why it matters now:** only Sunday day and Sunday night are left before the deadline (D-4 A), and S6 and S7 each fill a run. S5 left the decide floor failing open against main (R3-1) and 0.5.0 uncut.
**Context:**
- S5: 6/8 tasks, release-0-5-0 T2 parked on its D-1, T3 behind it (report-20261129T035619Z).
- core-status-people D-4 A is about 1.5 h; release T2 and T3 about 1.5 h (D-4 and release D-1 briefs).
- Friday held three extra day runs, S2b, S2c and S2d (D-10 A, D-11 A, D-13 A).
- campaign.md Risks: the next spill merges 0.5.0 into 0.6.0 (D-4 option C).
- cut 3's stages are full runs: core-hawthorne-fold has 8 tasks plus two review rounds; core-enable-personal 8 and release-0-6-0 3.
**Options:**
  A. A short S5b now (D-4 A, then 0.5.0), S6 later Sunday day, S7 Sunday night. Three check-ins today, no slack.
  B. Fold 0.5.0 into 0.6.0: D-4's fixes join S6, the release joins S7. Both runs overfull; the 0.5.0 tarball leaves the Definition of done.
  C. Move the deadline one run: S5b today, S6 tonight, S7 Monday.
**Recommendation:** A because it keeps 0.5.0 a real release and S6 and S7 their size. Confidence: medium.
  What would change it: the user not at the keyboard for midday check-ins (then C).
  If it turns out wrong: S5b or S6 spills, and the next check-in falls back to C.
**Timeline impact:** A: none if every run fits. B: none, but S6 and S7 likely spill. C: S7 moves to Monday.

### D-15: Merge S5's three branches into main before S5b, or stack S5b on them?            [blocks: S5b prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by claude · **Decided:** 2026-11-29
**Answer (user):** A: merge S5's three branches into main before S5b, as D-12 A did.
**Unblocked:** S5b prep
**Why it matters now:** S5b's prep needs a base, and the D-4 and release D-1 answers live in the S5 branches' decisions.md.
**Context:**
- core-pipeline-places is READY (needs attention); core-status-people is NOT READY on R3-1; release-0-5-0 is partial (T1 only). Evidence files under .agent/evidence/ship/.
- D-12 A merged S2b's NOT READY branch into main before S2c, for the same reason.
- No release is cut from main until S5b's release-0-5-0 T3.
**Options:**
  A. Merge now. S5b runs from main; the answers, plans and campaign.md land on main. Main briefly holds a floor that fails open for some spellings.
  B. Stack S5b on the unmerged branches (moab prep --stack). Main stays clean; the answers are written on the ship branches, and a stacked review follows.
**Recommendation:** A because it is D-12 A's precedent and keeps one base for S5b, S6 and S7. Confidence: medium.
  What would change it: a kit syncing from main before S5b merges.
  If it turns out wrong: revert the merges (campaign.md Rollback).
**Timeline impact:** none for A. B: a stacked review and branch switches, about 20 min.

### D-16: If core-hawthorne-fold D-3 is A, where does fix round 3 (H1, H3) run before 0.6.0: a day run S6b now, or inside S7 tonight?            [blocks: S6's merge, S7 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by claude · **Decided:** 2026-11-29
**Answer (user):** A, at S6's check-in, 2026-11-29: S6 merges NOT READY now; a day run S6b from main holds core-hawthorne-fold D-3's fix round 3 and its own review; S7 runs tonight after S6b's check-in.
**Unblocked:** S6's merge, S7 prep
**Why it matters now:** S7 depends on S6 and cuts 0.6.0, which ships the fold. Tonight's prep can't start until this is placed.
**Context:**
- S6 ended 4/4, exit criteria 1-5 pass, verifier NOT READY on H1/H3 only (moab checkin, review-s6-r2b.md).
- S2b, S2c, S2d and S5b each ran a fix round as its own stage, from main after the stage merged NOT READY (D-12 A, D-15 A).
- S5 spilled when it held feature work plus a release (D-14); S7 already holds both.
- release-0-6-0 D-1 A: a fail-open finding still open parks T2 and T3, the release.
- Budget: day 4 of 16, 10/11 stages done, about $38 and 0.3 days a stage (moab checkin).
**Options:**
  A. S6b: merge S6 NOT READY now, add S6b (core-hawthorne-fold fix task, its own review) to campaign.md, run it from
     main as a day run today, then S7 tonight. Costs one stage, about $38; a check-in between.
  B. Inside S7: add the fix task to S7's Covers ahead of release T2 and T3; S7 stacks on S6 or runs after it merges.
     No extra stage, but S7 grows, and if the fix parks, the release parks too.
  C. Defer: S6 and S7 wait.
**Recommendation:** A, because it matches four earlier fix stages and keeps S7 from spilling as S5 did. Confidence: medium.
  What would change it: no time for a day run today, then B.
  If it turns out wrong: S7 runs a night later; nothing to undo.
**Timeline impact:** A: finish moves to about 2026-12-01. B: none unless S7 spills (then one night). C: open-ended.

### D-17: core-hawthorne-fold D-5 is A. Where does its fix stage (T11, T12: R6-1, R6-2) run before 0.6.0: a day run S6c now, or inside S7?            [blocks: S6b's merge, S7 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-30 by lead · **Decided:** 2026-11-30
**Answer (user):** A, at S6b's check-in, 2026-11-30: S6b merges NOT READY after the user's locked r4 edit (core-hawthorne-fold D-5 A); a day run S6c from main holds core-hawthorne-fold T11 and T12 and round 7, a narrow review; S7 runs after S6c's check-in.
**Unblocked:** S6b's merge, S7 prep
**Why it matters now:** S7 cuts 0.6.0, which ships the fold, and depends on S6b. S6b ended NOT READY on R6-1, a
fail-open its own fix round introduced. Tonight's prep can't start until the fix is placed.
**Context:**
- S6b: 1/1 tasks, exit 1 and 2 pass, exit 3 fails: verifier NOT READY on R6-1 (moab checkin).
- core-hawthorne-fold D-5 A: T11 and T12 (plan.md "S6c", about 2 h with round 7), plus your locked r4 edit first.
- S2b, S2c, S2d, S5b and S6b each ran a fix round as its own stage, from main after the last one merged NOT READY
  (D-12 A, D-15 A, D-16 A).
- S5 spilled holding feature work plus a release (D-14). S7 holds both already.
- Budget: day 5 of 16, 11/12 stages, $404, about $37 and 0.3 days a stage; forecast 2026-12-01 (moab checkin).
**Options:**
  A. S6c: merge S6b NOT READY after your locked edit, add S6c (T11, T12, round 7) to campaign.md, run it from main
     as a day run, then S7 tonight after its check-in. One stage more, about $37.
  B. Inside S7: T11 and T12 go ahead of core-enable-personal in S7's Covers. No extra stage, but S7 grows, and a
     fold finding parked there lands in the release night.
  C. Defer: S6b and S7 wait.
**Recommendation:** A, because it matches five earlier fix stages and keeps S7 from spilling as S5 did. Confidence: medium.
  What would change it: no time for a day run today, then B.
  If it turns out wrong: S7 runs a night later; nothing to undo.
**Timeline impact:** A: finish moves from about 2026-12-01 to about 2026-12-02 (an estimate: a day a stage). B: none
unless S7 spills (then a night). C: open-ended.

### D-18: S7 parked core-enable-personal T8 and release-0-6-0 T2, T3. Where does the rest of S7 run, and from which base?            [blocks: S7's merge, S7b prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-30 by lead · **Decided:** 2026-11-30
**Answer (user):** A, at S7's check-in, 2026-11-30: S7's two branches merge into main NOT READY, the user applies core-enable-personal D-3 A's locked edit on main, and S7b runs from main: core-enable-personal T8 and its full wrap-up (review, Codex, the extra C-13 round, verifier), then release-0-6-0 T2 and T3 (release-0-6-0 D-2 A).
**Unblocked:** S7's merge, S7b prep
**Why it matters now:** moab counts S7 as the last stage, so nothing more runs until campaign.md has another one. 0.6.0 is uncut, and core-enable-personal hasn't been reviewed.
**Context:**
- S7: 4/7 tasks, 2.2 h of 10 h; exits 2 and 3 pass, the rest fail (moab checkin).
- core-enable-personal D-3 and release-0-6-0 D-2 are open, only on S7's ship branches.
- Six fix stages ran from main after the last merged NOT READY (D-12 A, D-15 A, D-16 A, D-17 A).
- A kit gets enable only from a release tarball, which only release-check builds (release-0-6-0 R9).
**Options:**
  A. Merge S7's two branches NOT READY, apply D-3's edit on main, add S7b from main: T8, core-enable-personal's full wrap-up (review, Codex, extra round, verifier), then release T2 and T3.
  B. Stack S7b on S7's unmerged branches (`moab prep --stack`). Main stays reviewed, but the answers and the edit go on a ship branch, and release's branch may start without T8 (a guess, lib/moab/stage.sh:136-143).
  C. Defer: close with 0.6.0 uncut.
**Recommendation:** A, because it matches six earlier stages and nothing ships from main without S7b's release-check. Confidence: medium.
  What would change it: not wanting unreviewed installer code on main for a day; then B.
  If it turns out wrong: revert the S7 merges.
**Timeline impact:** A, B: 0.6.0 moves one run, to about 2026-12-01 (estimate: 0.3 days a stage). C: open-ended.
