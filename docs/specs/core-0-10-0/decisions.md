# Decisions — core-0-10-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-10-0`.

### D-1: Which v0.10.0 rows are in this campaign, and does any move to a later release?            [blocks: campaign.md, the S1 spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-25 by moab-plan · **Decided:** 2026-12-25
**Answer (user):** A: IA-11.2 (Codex host adapter and plugin packages) moves to a new release 0.11.0, before 1.0. In: IA-2, IB-13, IB-8, IB-1, IB-2, IB-11 with B-52, IA-5.2 and REL-0.10.0. By the user.
**Unblocked:** campaign.md, the S1 spec
**Why it matters now:** the stages, budget and date all follow from it. Too much scope means a release that slips for a week with finished work waiting in it.
**Context:**
- The rows come to 25 points, 29 with B-52 (roadmap-1-0 plan.md; roadmap-1-0 D-4).
- IA-11.2 alone was triaged at 3 to 5 nights, $150 to $400 and 4 to 6 hours of the user's time (INBOX.md 11b).
- No other v0.10.0 row needs it. 1.0's O-7 does, for plugin install.
- It would also port text and hooks that other stages here are still changing.

**Options:**
  A. Move IA-11.2 to a new 0.11.0, before 1.0. Ten nights here. One more release to cut.
  B. Keep everything in one campaign: about 13 to 15 nights, with the Codex port last.
  C. As A, and move IB-11 and B-52 to 0.11.0 too. Nine nights, but ideation and `/triage` wait.

**Recommendation:** A, because it cuts the largest separable item and ports settled text once. Confidence: medium.
  What would change it: needing Codex as a main agent before mid-January.
  If it turns out wrong: we'd see spare nights at a check-in, and IA-11.2 comes back as a re-plan.
**Timeline impact:** (estimates) A: 0.10.0 about 2027-01-08. B: about 2027-01-13. C: about 2027-01-07. In all three the Codex work comes before 1.0, so 1.0's 2027-01-21 probably slips by up to a week.

### D-2: In what order do the ten stages run, and is any of them merged?            [blocks: campaign.md, the S1 spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-25 by moab-plan · **Decided:** 2026-12-25
**Answer (user):** A: ten stages, S1 measure, S2 context, S3 owner record, S4 briefs, S5 modes, S6 judge, S7 heads-up, S8 ideas, S9 change specs and B-76, S10 release. By the user.
**Unblocked:** nothing else
**Why it matters now:** S1's spec is written next, and it depends on what S1 is.
**Context:**
- The roadmap has IB-13 depend on IA-2 (plan.md, Task index), but IB-13's eval harness is what measures IA-2 (INBOX-2.md 13, item 6). So the harness is built first.
- 0.9.0's nights took 5 to 9 hours for 3 to 7 tasks each, and one stage of nine split (its final report).
- IB-1 changes the overnight decision floor and IB-2 the run loop, both in `lib/hawthorne/run.sh`. Each needs an extra review.

**Options:**
  A. Ten stages: S1 measure (context meter, eval harness), S2 context (IA-2), S3 owner record (IB-8 phase 1), S4 briefs (IB-13), S5 modes (IB-8 phase 2), S6 judge (IB-1), S7 heads-up (IB-2), S8 ideas (IB-11, B-52), S9 change specs (IA-5.2) with any guard entry, S10 release. S3 leaves a day to measure S2 before S4 changes text again.
  B. Eight: as A, with S6 and S7 together and S8 and S9 together. Two nights shorter, two heavy nights.
  C. Mode entry first, then A's order. You get the new commands sooner, and the measured work later.

**Recommendation:** A, because small stages spilled least in 0.8.0 and 0.9.0. Confidence: medium.
  What would change it: wanting mode entry in daily use first (then C).
  If it turns out wrong: a check-in merges or reorders the later stages.
**Timeline impact:** A: S10 on 2027-01-04 at the earliest. B: 2027-01-02, likelier to spill. C: as A.

### D-3: What must the context diet and the agent briefs show to be kept?            [blocks: the S1 spec, S2, S4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-25 by moab-plan · **Decided:** 2026-12-25
**Answer (user):** A: three sweeps of 10 synthetic tasks with 3 tries each (baseline, after S2, after S4), started by the user by day, with the drop rules as written. By the user.
**Unblocked:** S2, S4
**Why it matters now:** S1 builds the measuring tool, and the baseline must exist before S2 changes any text.
**Context:**
- The kit's always-loaded rules are about 3.1k tokens (12.4 KB at 4 characters a token). Sessions start at 35k to 60k (INBOX.md 2), so the diet can't move that total much.
- A night can't start Claude (`lib/hawthorne/policy.sh:120`), so you start each sweep by day.
- A sweep of 10 tasks, 3 tries each, costs roughly $35 to $60 (my guess, from INBOX-2.md 13's figures).

**Options:**
  A. Three sweeps of 10 synthetic tasks, 3 tries each: baseline, after S2, after S4. A change is dropped if passes fall by more than 2 of 30, or a task goes from 3 passes to 1 or none. The diet must also cut the kit's own loaded text by 30%. The briefs must also cut median cost per task by 10% or add 3 passes.
  B. Token counts only, no sweeps. Free, but blind to worse work.
  C. As A with 20 tasks: steadier, about twice the cost.

**Recommendation:** A, because it catches a clear loss at a bounded price. Thirty tries can't show a small one. Confidence: medium.
  What would change it: a baseline whose own repeat runs differ by more than 2 passes (then C).
  If it turns out wrong: the text is reverted, one commit a change.
**Timeline impact:** A: none if sweeps run by day. B: none. C: none, more daytime.

### D-4: Which other backlog entries join the campaign, and in which stage?            [blocks: campaign.md]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-25 by moab-plan · **Decided:** 2026-12-25
**Answer (user):** A: in are B-230 (S5), B-76 (S9, extra review), B-126 and B-179 (S3), B-202 and B-273 (S4), B-91 and B-269 (S5). B-272 to v0.11.0. B-55, B-56, B-105 and B-124 lose their target. By the user.
**Unblocked:** nothing else
**Why it matters now:** the campaign's scope limits and each stage's locked edits depend on it. B-52 is already in, with IB-11 (roadmap-1-0 D-4).
**Context:**
- B-230 edits the planner and the prep and campaign skills, which S5 changes anyway.
- B-76 is a shell-guard change no stage touches. 0.9.1's guard took eight reviews.
- B-124: a redirect in the default broke the sandbox exclusion (core-0-9-0-fixes D-1). S6's judge can close stdin itself.
- B-272 changes the Stop hook and the test guard, which 0.11.0's Codex work also changes.
- B-105 needs locked edits in two test files. B-55 and B-56 touch no planned stage.
- Untargeted entries in code a stage already changes: B-126 and B-179 (S3), B-202 and B-273 (S4), B-91 and B-269 (S5).

**Options:**
  A. In: B-230 (S5), B-76 (S9, extra review) and those six. B-272 to v0.11.0. B-55, B-56, B-105 and B-124 lose their target.
  B. As A without the six untargeted ones: smaller nights, but the same pinned files get edited again later.
  C. As A without B-76: S9 has no guard work.

**Recommendation:** A, because the six are small and share files and render sums with their stage. Confidence: medium.
  What would change it: a stage's plan running past about 7 hours; its small entries go first.
  If it turns out wrong: a check-in retargets an entry.
**Timeline impact:** A: none planned; B-76 is the likeliest spill, up to a night. B: none. C: removes that risk.

### D-5: What are the campaign's days, hours, spending caps, check-ins and target date?            [blocks: campaign.md, the roadmap's v0.10.0 target]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-25 by moab-plan · **Decided:** 2026-12-25
**Answer (user):** A: 14 days, 10 hours a night, no dollar caps, a check-in every morning, target 2027-01-08. By the user.
**Unblocked:** campaign.md, the roadmap's v0.10.0 target
**Why it matters now:** campaign.md can't pass its lint without a budget, and the roadmap still says 2027-01-06.
**Context:**
- 0.9.0 ran ten stages in 8 days for $309.93, about $31 a stage, with nights of 5 to 9 hours (its final report, `kit-metrics report`). It had a 12-day budget and no dollar caps.
- Ten one-night stages from 2026-12-26 put S10 on 2027-01-04 and the release on 2027-01-05 at the earliest.
- 0.9.0 needed one extra night. S5, S6, S7 and S9 look likeliest to spill here (a guess).
- Expected spend: about $310 for the nights, plus the eval sweeps if D-3 is A or C.
- New Year's Day falls inside the campaign.

**Options:**
  A. 14 days, 10 hours a night, no dollar caps, a check-in every morning. Target 2027-01-08, with three spare days.
  B. 12 days and the roadmap's 2027-01-06: one spare day.
  C. As A with caps of $60 a night and $600 in total. A costly review round can then stop a night early.

**Recommendation:** A, because it matches 0.9.0's pace with room for a spill and a missed holiday morning. Confidence: medium.
  What would change it: more than one morning you can't check in.
  If it turns out wrong: the forecast at each check-in shows the slip, and a re-plan adds days or cuts a stage.
**Timeline impact:** A: 0.10.0 two days after the roadmap's target. B: none, likely missed. C: as A.
