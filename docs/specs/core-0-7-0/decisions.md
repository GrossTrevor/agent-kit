# Decisions — core-0-7-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-7-0`.

### D-1: Which stages should campaign core-0-7-0 run for v0.7.0?   [blocks: campaign]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by claude · **Decided:** 2026-12-06
**Answer (user):** A, by the user, 2026-12-06, in /moab plan.
**Unblocked:** nothing else
**Why it matters now:** campaign.md's Stages section can't be written until the split is chosen, and two v0.7.0 rows can't run overnight here.
**Context:**
- v0.7.0's other rows: IB-7 M, IB-5 M, IB-12 L, IB-12.1 S, FB-6 S, IA-3 S, REL-0.7.0 S (`docs/specs/roadmap-1-0/plan.md`).
- IB-12 sits in the same kit-status files as core-0-7-0-status (roadmap plan.md, 0.7.0).
- FB-6 reads two project repos' `.agent/`; IA-3 is setup on the user's machine (roadmap rows).
**Options:**
  A. Four stages: S1 core-0-7-0-status, S2 IB-7 and IB-5, S3 IB-12 and IB-12.1, S4 the release; FB-6 and IA-3 by hand.
  B. Three stages, the release folded into S3: one run fewer, a much fuller S3.
  C. Defer: the default is A.
**Recommendation:** A because IB-12 is an L, and a release on top of it would likely spill. Confidence: medium.
  What would change it: a hard date that needs one run fewer.
  If it turns out wrong: a check-in merges S4 into S3, or splits S3.
**Timeline impact:** A: four nights. B: three, if S3 doesn't spill.

### D-2: Should campaign core-0-7-0 run its stages by night only, or by day and night?   [blocks: campaign]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by claude · **Decided:** 2026-12-06
**Answer (user):** A, by the user, 2026-12-06, in /moab plan.
**Unblocked:** nothing else
**Why it matters now:** the cadence sets the dates in campaign.md and when S2's and S3's specs must be approved.
**Context:**
- Today is Sunday 2026-12-06; core-0-7-0-status' M1 targets 2026-12-09, and so does the roadmap's v0.7.0 (`docs/specs/roadmap-1-0/requirements.md`).
- core-0-4-0 ran by day and night (its D-4 A) and spilled into extra runs four times (`docs/specs/core-0-4-0/campaign.md`).
**Options:**
  A. Nights only: 0.7.0 around Thursday 2026-12-10 at the earliest; specs get written while runs build.
  B. Day and night: done around 2026-12-08 if nothing spills; S2's and S3's specs approved Monday morning, with no slack.
  C. Defer: the default is A.
**Recommendation:** A because spills have been the norm, and B leaves no time to write specs. Confidence: medium.
  What would change it: the 2026-12-09 date mattering more than a calm pace.
  If it turns out wrong: a check-in adds a day run.
**Timeline impact:** A: release about a day after 2026-12-09. B: on the date, if nothing spills.

### D-3: What budget should campaign core-0-7-0 have: days, hours a night, and dollar caps?   [blocks: campaign]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by claude · **Decided:** 2026-12-06
**Answer (user):** A, by the user, 2026-12-06, in /moab plan.
**Unblocked:** nothing else
**Why it matters now:** preflight checks days and money left before every stage, so campaign.md's Budget must be set before S1.
**Context:**
- core-0-4-0 used 16 days and 8 h a night (later 10), with no dollar caps (its D-3 C).
- Four one-night stages from 2026-12-06 (campaign D-1 A, D-2 A), with spills likely (core-0-4-0's Risks).
**Options:**
  A. 7 days, 8 h a night, no dollar caps.
  B. 7 days, 8 h a night, with dollar caps the user names.
  C. Defer: the default is A.
**Recommendation:** A because it matches the user's last choice and leaves two spare nights. Confidence: high.
  What would change it: a spend limit for this month.
  If it turns out wrong: a check-in edits Budget and the user re-approves.
**Timeline impact:** none.

### D-4: Should campaign core-0-7-0 check in every morning, or allow one unattended night after a clean one?   [blocks: campaign]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by claude · **Decided:** 2026-12-06
**Answer (user):** A, by the user, 2026-12-06, in /moab plan.
**Unblocked:** campaign
**Why it matters now:** `UNATTENDED_NIGHTS` goes in campaign.md's Options, which the user approves before S1.
**Context:**
- Moab is experimental; `UNATTENDED_NIGHTS: 2` skips at most one check-in, and only after a clean night (`skills/moab/SKILL.md`).
- Every stage here starts from main after the user merges the stage before (campaign D-2 A).
**Options:**
  A. A check-in every morning (`UNATTENDED_NIGHTS: 1`).
  B. `UNATTENDED_NIGHTS: 2`.
  C. Defer: the default is A.
**Recommendation:** A because each stage waits on a merge anyway. Confidence: high.
  What would change it: stacking stages on unmerged branches.
  If it turns out wrong: a check-in changes the option and the user re-approves.
**Timeline impact:** none.

### D-5: S1 is estimated at 9 to 10 h against an 8 h budget: split it into S1 and S1b, or run it whole on more hours?   [blocks: S1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by claude · **Decided:** 2026-12-06
**Answer (user):** B, by the user, 2026-12-06, at S1's prep: S1 runs whole on 10 h a night.
**Unblocked:** S1
**Why it matters now:** S1's prep reads the campaign's hours a night; a run that ends on its budget leaves tasks unstarted.
**Context:**
- The planner's estimate, a guess from the run files in `.agent/hawthorne/`: 13 tasks, 40 points, about 7.4 h of tasks plus 1 to 3 h to finish (`docs/specs/core-0-7-0-status/plan.md`, Needs attention 1).
- core-0-4-0 raised its hours to 10 for its largest stage (its Budget comment).
**Options:**
  A. S1 = T2-T16 tonight, S1b = T18-T24 the next night; S2 to S4 move a night, 0.7.0 about 2026-12-11.
  B. S1 whole, with 10 h a night.
  C. Defer: S1 runs whole at 8 h and stops at the budget, leaving T18-T24 unstarted.
**Recommendation:** A because it fits the budget with room for a fix round. Confidence: high.
  What would change it: wanting one long night over a moved release.
  If it turns out wrong: a check-in splits or merges stages and the user re-approves.
**Timeline impact:** A: release about a day later. B: none, if the night holds.

### D-6: S1 halted after one task: add stage S1b tonight for the rest of core-0-7-0-status, and move S2-S4 a night?            [blocks: S2, tonight's stage]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by moab-checkin · **Decided:** 2026-12-07
**Answer (user):** A: add stage S1b, stacked on S1's branch, for the rest of core-0-7-0-status; S2 depends on S1b. By the user at the 2026-12-07 check-in.
**Unblocked:** S2, tonight's stage
**Why it matters now:** Moab counts S1 as finished (0/13 tasks), so `moab prep` refuses S1 again (lib/moab/stage.sh:122) and S2 depends on S1's unfinished work. Nothing can run tonight without a re-plan.
**Context:** S1 parked T2 on a denied commit after 1h of 10h, and T4-T24 never started (report-20261207T001504Z). T2's code is done and verified in worktree-agent-a03a0f92146086a7f. campaign.md's Risks row already names this mitigation: "The check-in splits what's left into its own stage (S1b) and moves the rest a night". Budget: day 1 of 7, 3 stages left (campaign.md Budget).
**Options:**
  A. Add `### S1b` covering core-0-7-0-status with S1's exit criteria, depending on S1, stacked on S1's branch (`moab prep --stack`); S2 depends on S1b. Cost: one night; finish moves from 2026-12-10 to 2026-12-11, one spare night left.
  B. Merge S1's red stage branch to main and let S2 absorb the rest. Cost: main goes red; S2 doubles in size and spills.
  C. defer — nothing runs tonight; the finish moves two days, with no spare nights left.
**Recommendation:** A because it is the mitigation campaign.md already planned, and main stays green. Confidence: high.
  What would change it: the T2 fix not landing in S1's branch before tonight. If it turns out wrong: S1b's preflight or first task fails, and the next check-in sees it; undo by deleting the stage from campaign.md.
**Timeline impact:** A: one night (finish 2026-12-11). B: none on paper, likely a spill. C: two days.

### D-7: Three runs stopped on locked-test edits: run only tasks that need none tonight (S1c), with T23, T24 and the review attended?            [blocks: tonight's stage, S2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by moab-checkin · **Decided:** 2026-12-07
**Answer (user):** A: land T6 with D-5 A's sums now and merge S1b into main; S1c runs T8-T22 tonight from main; T23, T24 and the spec's review are done attended at the 2026-12-08 check-in. Also: pre-scan each stage for locked or pinned edits at its check-in, and two backlog items (planner check; bound locked edit). By the user.
**Unblocked:** tonight's stage, S2
**Why it matters now:** T6 parked on locked sums (D-5), and T23 edits three skills the same fixture pins (plan.md T23), so tonight would park again. A third stacked stage is refused (lib/moab/stage.sh:79).
**Context:** The 2026-11-30, S1 and S1b runs each stopped on a locked-file edit only the user may make (hooks/kit-guard-tests.sh; AGENTS.md "Tests"). T8-T22 touch no pinned source (tests/fixtures/render-0.4.0.sha256). T6 merges cleanly into S1b's branch.
**Options:**
  A. Now: land T6 with D-5 A's sums; merge S1b into main. Tonight S1c: T8-T22 from main. At tomorrow's check-in: T23 with its sums, T24, and the review against 9c2686f. Finish stays 2026-12-11.
  B. As A, but T23's skill text is written today from the spec and its sums land with T6's; S1c also runs T24 and the review. Any skill line changed tonight parks again.
  C. defer: nothing runs tonight; the finish moves a day.
**Recommendation:** A because nothing in its night needs a locked edit, and the edit that does is made attended. Confidence: medium.
  What would change it: a T8-T22 task turning out to change a pinned source. If it turns out wrong: it parks, the check-in sees it, and S1c's other tasks still land.
**Timeline impact:** A: none (2026-12-11), plus about an hour of the check-in. B: none if clean. C: a day.

### D-8: S2's two specs aren't written, and IB-7's rename touches about 23 locked test files: how should S2 go?            [blocks: S2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by moab-checkin · **Decided:** 2026-12-07
**Answer (user):** B, by the user at the 2026-12-07 evening check-in: S2 is tidy (IB-5) alone on Tuesday night; the IB-7 rename is its own stage, S2b, on Wednesday night, after an attended pass over its locked edits; S3 and S4 each move a night (0.7.0 on 2026-12-12 at the earliest). campaign.md re-planned to match.
**Unblocked:** S2
**Why it matters now:** a stage without an approved, planned spec doesn't start (campaign.md Risks), and S2 is Tuesday night (D-6 A). Its specs were due Monday.
**Context:** `docs/specs/core-0-7-0-overstreet` and `core-0-7-0-tidy` exist on no branch (checked 2026-12-07). campaign.md's Risks row: IB-7's `SKILL_SHIP` default touches 23 test files that mention `SKILL_SHIP` or `/ship`, and skills/ship's render sums; each edit is the user's at a check-in. S1, S1b and S1c each stopped on a locked edit. IB-5 (`kit-info tidy`) is a new read-only command (guess: no locked edit; its spec isn't written). Budget: 7 days; plan 2026-12-11.
**Options:**
  A. Both specs tomorrow, every IB-7 locked edit at Tuesday's check-in, S2 whole on Tuesday night — keeps 2026-12-11, but a long check-in, and one missed edit parks the night.
  B. Split: S2 is tidy on Tuesday night; S2b is the rename on Wednesday night, after an attended pass over its locked edits — finish 2026-12-12, the budget's last day.
  C. Defer: S2 waits until both specs exist; each missed day moves the finish a night.
**Recommendation:** B because Tuesday still lands work that needs no locked edit, and the risky rename gets an unhurried attended pass. Confidence: medium.
  What would change it: IB-7's spec needing only a few locked edits; then A.
  If it turns out wrong: a night is spent that wasn't needed, seen at Wednesday's check-in; undo by folding S2b back into S2.
**Timeline impact:** A: none (2026-12-11). B: one night (2026-12-12, no spare). C: a night per day missed.

### D-9: S2 stopped on a locked-test contradiction after one task: add stage S2c for the rest of tidy, stacked on S2's branch?            [blocks: tonight's stage, S2b]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by moab-checkin · **Decided:** 2026-12-07
**Answer (user):** A, by the user at the 2026-12-07 late check-in: add S2c, the rest of core-0-7-0-tidy (T4, T6, T8, T11) and its review, on Tuesday night, stacked on S2's unmerged branch (moab prep --stack), with S2's exit criteria. S2b, S3 and S4 also depend on S2c and keep their nights (0.7.0 on 2026-12-12). campaign.md re-planned to match.
**Unblocked:** tonight's stage, S2b
**Why it matters now:** S2 ended with 1 of 6 tidy tasks done (T2 parked on core-0-7-0-tidy D-5, now decided A), so `moab prep` offers S2b next, which can't run: its spec doesn't exist and D-8 B gives it an attended locked-edit pass first.
**Context:**
- Check-in output: S2 1/6 tasks, T2 parked; T4, T6, T8 and T11 never started; exit criteria 1, 2 and 4 fail.
- D-5 A's edit makes T2's own test pass 321/321 on T2's branch (bb39fbb); the user lands T2 and the edit on S2's branch at this check-in (action script 02).
- core-0-7-0-tidy plan.md "Locked-file pre-scan": T4, T6, T8 and T11 own no locked or pinned file.
- `docs/specs/core-0-7-0-overstreet` doesn't exist on any branch (checked 2026-12-07).
- D-8 B put S2 on Tuesday night and S2b on Wednesday; S2 ran on Monday night, so Tuesday is free. Budget: 7 days, 0.7.0 on 2026-12-12.
- Precedent: D-6 A added S1b, stacked on S1's unmerged branch, for the same shape.
**Options:**
  A. Add S2c: core-0-7-0-tidy's remaining tasks and its review, stacked on S2's branch (`moab prep --stack`) on Tuesday night, with S2's exit criteria; S2b, S3 and S4 also depend on S2c. Effort: one campaign.md section. Risk: T4 or T6 hit another locked-test contradiction in tidy's test and park again.
  B. Finish tidy attended today, then merge S2 and run S2b on Tuesday. Effort: several hours of attended work; S2b's spec and its locked-edit pass still have to be ready by Tuesday, which is unlikely.
  C. Defer: nothing runs tonight; S2b still needs its spec, and every later stage moves a night past the budget.
**Recommendation:** A because Tuesday night was already S2's, so nothing after it moves, and the remaining tasks need no locked edit. Confidence: high.
  What would change it: S2b's spec and locked edits being ready today; then S2c and S2b could still not share a night, so A stands.
  If it turns out wrong: S2c parks again, seen at Wednesday's check-in; cost one night, and S2b moves to Thursday.
**Timeline impact:** A: none (0.7.0 on 2026-12-12). B: none if the attended work and S2b's spec land today, otherwise a night. C: a night (2026-12-13, past the budget).

### D-10: Where does the tidy fix round (core-0-7-0-tidy D-6 A, D-7 and D-8 notes) happen before S2c merges?   [blocks: S2c merge, S2b]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-08 by lead · **Decided:** 2026-12-08
**Answer (user):** A. Attended now: the user approves the locked edits, the lead implements the fix and notes on the S2c branch, runs agent-verify full and a short re-review; the user merges S2 then S2c today. Tonight stays free.
**Unblocked:** S2c merge, S2b
**Why it matters now:** S2c is NOT READY until D-6 A's `rm_worktree` check and the release-notes lines land, and S2b can't start until S2 and S2c are merged.
**Context:**
- D-6 A needs two locked edits in `tests/test-kit-info-tidy-script.sh` (:168, :196-202), the user's, at a check-in (campaign.md, Scope limits), plus about 20 lines in `lib/tidy.sh` and a new test file (D-6 brief: "about 20 minutes ... plus one fix task").
- S2c ran a night early (report 20261208T001347Z), so tonight has no stage; S2b keeps Wednesday night.
- A stage stacks on one unmerged stage only (`lib/moab/stage.sh:78`): a night fix stage needs S2 merged into main first.
- S2b's, S3's and S4's specs don't exist yet (`kit-status`); S2b also needs an attended pass over about 23 locked files (D-8 B).
**Options:**
  A. Attended now: the user approves the locked edits, the lead implements the fix and notes on the S2c branch, runs `agent-verify full` (about 25 min) and a short re-review; the user merges S2 then S2c today. Tonight stays free.
  B. Add a stage S2d tonight for the fix: the user makes the locked edits and merges S2 now; S2d stacks on S2c; S2c and S2d merge Wednesday morning. Costs a full night's run for about an hour's work.
  (C. defer — leave S2c unmerged; S2b can't prep until someone picks A or B.)
**Recommendation:** A because it is under an hour, the locked edits must be made attended anyway, and it frees the day for S2b's spec. Confidence: high.
  What would change it: the user can't stay for about 45 minutes this morning.
  If it turns out wrong: the fix needs more than one pass; it becomes S2d tonight (B), with no date lost.
**Timeline impact:** A: none, and tonight stays spare; B: none; C: S2b slips a night, so 0.7.0 moves past 2026-12-12, the budget's last day.

### D-11: Run S2b (/overstreet by default) tonight, Tuesday 2026-12-08, a night ahead of plan, or keep it on Wednesday night?            [blocks: S2b, tonight's stage]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-08 by moab-checkin · **Decided:** 2026-12-08
**Answer (user):** A, by the user at the 2026-12-08 check-in: S2b runs tonight; plan, T1 and prep at this check-in.
**Unblocked:** S2b, tonight's stage
**Why it matters now:** Tonight is open because S2c ran a night early. Running S2b tonight needs its plan, T1 (the user's locked fixture edit and the default flip) and the overlay approval during this check-in; if that doesn't happen now, tonight runs nothing.
**Context:**
- Campaign D-8 B put S2b on Wednesday night after an attended pass over its locked edits (docs/specs/core-0-7-0/decisions.md:121).
- The last check-in's verdict (moab status): "tonight is spare since S2c ran a night early".
- core-0-7-0-overstreet is approved; D-1 and D-2 are decided; it has no plan.md yet, which Hawthorne's preflight requires (lib/hawthorne/run.sh:241-242).
- The spec's M1 (2026-12-09) is the spec approved plus T1 landed; M2 (2026-12-10) is S2b merged (core-0-7-0-overstreet decisions.md D-2).
- Forecast finish 2026-12-11; the budget's last day is 2026-12-12 (7 days).
**Options:**
  A. Tonight: plan it, land T1 and prep S2b now; about 30 to 45 minutes attended. M1 and M2 each land a day early, and the spare night moves to after S3.
  B. Wednesday as planned: nothing runs tonight; plan, T1 and prep happen at Wednesday's check-in.
  C. defer: same as B.
**Recommendation:** A because the work is ready and a spare night is worth more at the end, where S4's release check can spill. Confidence: medium.
  What would change it: the user not having the time now. If it turns out wrong: the planner raises a question or T1 fails; S2b falls back to Wednesday at no cost.
**Timeline impact:** A: finish forecast moves to about 2026-12-10, with two spare nights before the budget's last day. B: finish stays about 2026-12-11.

### D-12: S3's spec (core-0-7-0-backlog) isn't written: write it with /spec now, so S3 can run Wednesday night, or at Wednesday's check-in?            [blocks: S3, Wednesday night's stage]  [reversible: yes]
**Status:** superseded · **Raised:** 2026-12-08 by moab-checkin · **Decided:** 2026-12-08 · **Superseded:** 2026-12-08 by D-13
**Answer (user):** A, by the user at the 2026-12-08 evening check-in: write core-0-7-0-backlog's spec with /spec tonight, after the check-in; plan and prep at Wednesday's check-in, S3 runs Wednesday night.
**Unblocked:** S3, Wednesday night's stage
**Why it matters now:** S3 can't be prepared without an approved spec and a plan (Hawthorne's preflight needs plan.md). If neither happens before Wednesday evening, Wednesday night runs nothing and the spare night D-11 bought is spent.
**Context:**
- `docs/specs/core-0-7-0-backlog/` doesn't exist (checked 2026-12-08 21:23 UTC). A campaign never approves its own specs (moab skill, plan step 3).
- IB-12 is an L, IB-12.1 an S (`docs/specs/roadmap-1-0/plan.md:141-142`); D-7 A added two entries the backlog must hold (campaign.md S3 comment).
- S3 depends on S2b, which is unmerged: merge it first, or stack S3 on it (`moab checkin` Tonight section). The campaign's risk row says S3 starts from main after S1 merges (campaign.md:163).
- Forecast finish 2026-12-10; the budget's last day is 2026-12-12 (`moab checkin`, Course check).
**Options:**
  A. Now: run /spec core-0-7-0-backlog in this session after this check-in records, about 45 to 90 minutes attended (a guess); plan and prep at Wednesday's check-in. S3 runs Wednesday night.
  B. At Wednesday's check-in: spec, plan and prep in one sitting, about 1.5 to 2 hours (a guess). S3 still runs Wednesday night if it finishes in time.
  C. defer: same as B.
**Recommendation:** A because an L spec has open questions that are easier to settle with a night to think, and it keeps Wednesday's check-in to the usual ten minutes. Confidence: medium.
  What would change it: the user not having the time tonight. If it turns out wrong: the spec spills into Wednesday's check-in, as in B, at no extra cost.
**Timeline impact:** A: none, S3 Wednesday night, forecast 2026-12-10 holds. B: none if the sitting finishes Wednesday; otherwise S3 moves to Thursday and the finish to about 2026-12-11.

### D-13: Run S3 (the backlog) tonight, Tuesday 2026-12-08, as a second stage after S2b, instead of Wednesday night?            [blocks: S3, tonight's stage]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-08 by moab-checkin · **Supersedes:** D-12 · **Decided:** 2026-12-08
**Answer (user):** A, by the user, 2026-12-08 22:15 UTC: "let's go ahead with the full run. why wait". S3 is planned, prepped and run tonight, a second stage after S2b; every purpose of one-stage-a-night is met (S2b merged and closed, two check-ins since).
**Unblocked:** S3, tonight's stage
**Why it matters now:** Moab's locked defaults say one stage a night, and S2b ran this evening (18:40 to 21:09 UTC); D-12 A put S3 on Wednesday night. Running it tonight needs the plan, prep and your overlay approval now.
**Context:**
- The default's purpose is one branch, one review and one check-in per stage (moab skill, locked defaults). S2b is merged (PR #33) and closed, and two check-ins ran after it (`moab status core-0-7-0`, 2026-12-08 22:14 UTC).
- The script enforces one stage at a time, not the calendar (`lib/moab/stage.sh:79`, `:287`).
- S3's spec is approved and needs no locked edit (`docs/specs/core-0-7-0-backlog/requirements.md`, pre-scan); S3 starts from main at 49249fb.
- Budget: 10 hours a night; S2b used 2.3 h; day 2 of 7, $73.91 spent.
**Options:**
  A. Tonight: plan, prep and approve now; S3 runs overnight, and Wednesday's check-in reviews it.
  B. Wednesday night, as D-12 A: plan now or at Wednesday's check-in.
  C. defer: B.
**Recommendation:** A, the user's call: every purpose of the default is met, and only the calendar wording isn't. Confidence: medium.
  What would change it: a usage limit too low for a second run today. If it turns out wrong: the run stops or parks, and Wednesday's check-in sees it, at the cost of a night's spend.
**Timeline impact:** A: S3 lands a day early; S4 could run Wednesday night, so the finish is about 2026-12-10 with spare days. B: forecast 2026-12-10.

### D-14: S4's spec (release-0-7-0) isn't written: write, plan and prep it today so S4 runs tonight, Wednesday 2026-12-09?            [blocks: S4, tonight's stage]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by moab-checkin · **Decided:** 2026-12-09
**Answer (user):** A, by the user at the 2026-12-09 check-in: write release-0-7-0's spec with /spec today, then plan, prep and approve the overlay; S4 runs tonight, Wednesday 2026-12-09.
**Unblocked:** S4, tonight's stage
**Why it matters now:** S4 can't be prepared without an approved spec and plan.md (Hawthorne's preflight needs it). S3 ran a night early (D-13 A), so tonight is free; without a spec by this evening it runs nothing.
**Context:**
- `docs/specs/release-0-7-0/` doesn't exist (checked 2026-12-09). A campaign never approves its own specs (moab skill, plan step 3).
- release-0-6-2's spec was about 230 lines and a 3-task plan (`docs/specs/release-0-6-2/`); S4's exit criteria are in campaign.md's S4 section.
- S4 depends on S3, which is unmerged: merge it first, or stack S4 on it (`moab checkin`, Tonight). core-0-7-0-backlog D-7 decides whether S3 merges as it is, or after an R2-1/R2-2 fix; under its B, S4's spec gains a task for B-64 and B-65.
- Progress 7/8 stages, day 3 of 7, $99.91 spent; forecast 2026-12-10 (`moab checkin`, Course check).
**Options:**
  A. Today: /spec release-0-7-0 right after this check-in records (about 45 to 60 minutes attended, a guess), then plan, prep and your overlay approval; S4 runs tonight.
  B. Spec today, run S4 Thursday night: a calmer day, one spare night spent.
  C. defer: B.
**Recommendation:** A because a release spec is small and mostly fixed by the exit criteria, and it lands 0.7.0 on 2026-12-10 with three budget days to spare. Confidence: medium.
  What would change it: no time today for the spec sitting. If it turns out wrong: the sitting spills past the evening and S4 moves to Thursday, as in B, at no extra cost.
**Timeline impact:** A: 0.7.0 on 2026-12-10. B: 0.7.0 on 2026-12-11. Both inside the budget (2026-12-12).

### D-15: Close core-0-7-0 now, or after you merge S4's review (Release 0.7.0)?            [blocks: campaign close]  [reversible: costly]
**Status:** decided · **Raised:** 2026-12-09 by moab-checkin · **Decided:** 2026-12-09
**Answer (user):** A, by the user at the 2026-12-09 check-in: close after S4's review merges, so the final report shows every stage merged.
**Unblocked:** campaign close
**Why it matters now:** every stage has finished, so the check-in ends with `moab close`. Close writes final-report.md and archives the state once, and its stages table records whether each stage was merged at that moment.
**Context:** S4 finished 4/4 with nothing parked and every exit criterion passing (`moab checkin core-0-7-0`). Its branch `ship/core-0-7-0-s4-release-0-7-0` is not pushed or merged yet (no remote branch holds 0082910). `cmd_close` (lib/moab/checkin.sh:147) needs no merge, but freezes the "merged" column; a second close is refused once the archive exists (:152).
**Options:**
  A. Close after S4 is merged — record today's check-in now, you open and merge the review, then `/moab close core-0-7-0`. The report shows every stage merged. Cost: one more short session.
  B. Close now — the report is final today, with S4 shown as not merged. Cost: the archived report is slightly wrong for good.
  C. defer — same as A: nothing closes until you say so.
**Recommendation:** A because the final report should match what landed, and S4 is ready for review today. Confidence: high.
  What would change it: if S4 won't be merged soon (a long review), close now and note the merge in the PR instead.
  If it turns out wrong: the report shows S4 unmerged; fixing it means moving the archive away and closing again.
**Timeline impact:** none for either option: the work is done on day 3 of 7; only the close moves.

### D-16: Which of core-0-7-0's lessons go into AGENTS.md and CLAUDE.local.md?            [blocks: campaign wrap-up]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by moab-close · **Decided:** 2026-12-09
**Answer (user):** A, by the user at the 2026-12-09 close: both AGENTS.md groups (8 bullets) and the three CLAUDE.local.md quirks; the five history items dropped.
**Unblocked:** campaign wrap-up
**Why it matters now:** the campaign is closed, and `moab close` proposed 21 lessons (`.agent/moab/archive/core-0-7-0/lessons-proposal.md`). Only the ones the user approves go into the docs every later agent reads.
**Context:** none of them is in AGENTS.md or CLAUDE.local.md yet (grep, 2026-12-09). Several overlap (three on locked fixtures, two on test-clean, two on release-note test lists, two on the guard's word rules). Five are history rather than rules: the 2026-12-08 decision record (already in decisions.md), S1c's daytime run, one test's row matching (S2), the spec-level park gap (a missing feature), and S2b's reviewer repro.
**Options:**
  A. The condensed set — 8 AGENTS.md bullets and 3 CLAUDE.local.md bullets, merged from 16 lessons, with the five history items dropped. Short enough that agents read it.
  B. All 21 as proposed — nothing lost, but AGENTS.md grows by about a sixth with dated, stage-specific notes.
  C. defer — nothing is added; the lessons stay only in the archive, where no agent reads them.
**Recommendation:** A because merged, general rules are what later agents act on; the dropped items are recorded elsewhere. Confidence: medium.
  What would change it: if one of the dropped items is a trap you expect to hit again (the spec-level park gap could be a backlog item instead).
  If it turns out wrong: a repeat of the same mistake in a later run shows it; adding the line then costs one edit.
**Timeline impact:** none for any option.
