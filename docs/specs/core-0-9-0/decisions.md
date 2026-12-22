# Decisions — core-0-9-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-9-0`.

### D-1: Do IB-8 (mode entry) and IB-2 (heads-up) stay in v0.9.0, or move to a later minor release?   [blocks: the campaign's stages, REL-0.9.0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-17 by moab-plan · **Decided:** 2026-12-17
**Answer (user):** A: move IB-8 and IB-2 to v0.10.0 (where they go exactly is settled when 0.10.0 is planned). K-11, FB-5 and IB-10 stay in 0.9.0, and REL-0.9.0's deps lose IB-2.
**Unblocked:** REL-0.9.0
**Why it matters now:** IB-8 would be the release's largest spec, and IB-2 waits on it. Whether they stay sets the number of stages and the date (D-4).
**Context:**
- IB-8 is L and depends on IB-7 (done), IB-10, K-11 and FB-5. IB-2 is M and depends on IB-8. REL-0.9.0's deps name IB-2 (roadmap-1-0 plan.md, Task index).
- INBOX-2 §8 estimates IB-8 with IB-4 as phase 1 at 3–5 days, 9–13 sessions and $135–195. All of 0.8.0 cost $168.48 over 7 stages (its archived final report).
- IB-8 hides `spec` and `verify`, rewrites WORKFLOW-RULES and changes skill text, so pinned render sums and locked tests move at check-ins. 120 of the 374 test files mention ship or overstreet (git grep). How many would change is a guess.
- IB-2's quick fix already shipped in 0.6.1 (FB-1). What's left is the `hawthorne headsup` verb.
- K-11, FB-5 and IB-10 are useful on their own: repo D-1 A's `Stack:` bullets, spec approval and estimates.
**Options:**
  A. Move IB-8 and IB-2 to v0.10.0 (where they go exactly is settled when 0.10.0 is planned). K-11, FB-5 and IB-10 stay. 0.9.0 drops 6 of its 23 points, and REL-0.9.0's deps lose IB-2.
  B. Keep both. That is about three more stages (IB-4 phase, IB-8, IB-2) and several check-ins of locked and pinned edits.
  C. Defer: plan without them and re-plan at a check-in if time is left. This is the default if nobody decides.
**Recommendation:** A, because IB-8 alone costs about as much as all of 0.8.0, and its prerequisites still ship in 0.9.0. Confidence: medium.
  What would change it: if you want mode entry in use before 1.0's work starts.
  If it turns out wrong: we'd see it when 0.10.0 is planned. Undoing it costs nothing, because no code moves.
**Timeline impact:** A: none for 0.9.0, and v0.10.0 grows by about three stages. B: 0.9.0 lands about 3–4 days later. C: as A unless re-planned.

### D-2: Which of B-136 to B-139, the guard holes B-112, B-119, B-120, B-121 and the Stop gate entries B-159, B-161, B-162, B-163 join v0.9.0?   [blocks: the campaign's stages, the specs]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-17 by moab-plan · **Decided:** 2026-12-17
**Answer (user):** B: B-136 to B-139 and the Stop gate entries B-159, B-161, B-162 and B-163 join v0.9.0, with B-50, B-51, B-124, B-145 and B-146 as those entries ask. The guard holes B-112, B-119, B-120 and B-121 move to a guard-only 0.9.1 with B-115, and roadmap-1-0 plan.md's "### 0.8.1" line changes to say so.
**Unblocked:** nothing else
**Why it matters now:** Each group is about one stage, and the guard and gate groups each need a +1 review. In 0.8.0, guard stages took 3–5 review rounds.
**Context:**
- B-136 to B-139 already target v0.9.0. B-136 (L, the test guard, +1 review) asks to be specced with B-50 and B-51, B-137 with B-124, and B-139 is the installer (+1 review).
- roadmap-1-0 plan.md "### 0.8.1" says the guard holes stay in 0.9.0, but none has a target. All four predate 0.8.0 and none is a loosening. B-121 is a `limit`. B-112 is the past-depth fallback, which AGENTS.md says took three fix rounds and which B-115's structural alternative covers.
- B-159 and B-161 to B-163 are Stop gate fixes, each S with a fix idea, and none has a target. B-161 asks to take B-145 and B-146 along. All are in 0.8.3's Known limits.
**Options:**
  A. All twelve: three stages (fixes, gate, guard), and four if B-136 needs its own.
  B. B-136 to B-139 and the gate entries, with B-50, B-51, B-124, B-145 and B-146 as those entries ask. The guard holes move to a guard-only 0.9.1 with B-115, and plan.md's line changes.
  C. Only B-136 to B-139; the rest stay untargeted. This is the default.
**Recommendation:** B. The gate fixes are small, ready and in code every verify runs through. The guard holes are old, and fixing them one spelling at a time cost the most rounds last time. Confidence: medium.
  What would change it: a guard hole met in a real run.
  If it turns out wrong: we'd see it as a bypass report before 0.9.1. Undoing it means retargeting the entries and adding a stage.
**Timeline impact:** A: about two days more than B (a guard stage with rounds by day). B: the baseline in D-4. C: one stage less than B.

### D-3: Which of the twelve other backlog entries already targeted at v0.9.0 stay in it?   [blocks: the campaign's stages]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-17 by moab-plan · **Decided:** 2026-12-17
**Answer (user):** A: B-71, B-74, B-58 and the small fixes B-57, B-67 and B-73 stay in v0.9.0, each in the stage whose code it touches (B-58 widens a run's overlay, so it gets the +1 review). B-51 and B-124 are already in through D-2 B. B-55, B-56, B-76 and B-105 are retargeted to v0.10.0.
**Unblocked:** nothing else
**Why it matters now:** `kit-status backlog list` targets B-51, B-55, B-56, B-57, B-58, B-67, B-71, B-73, B-74, B-76, B-105 and B-124 at v0.9.0, but the campaign request didn't name them. The definition of done has to say whether they are in.
**Context:**
- Tied to 0.9.0's work: B-51 (M, goes with B-136), B-124 (S, the same default as B-137), B-71 (S, `onFailure` on the run guard, +1 review, next to C-31 and C-44), B-74 (S, the lead's `--json-schema`, roadmap D-7 A) and B-58 (S, an overlay allow rule for `backlog add`: night leads can't file today, per CLAUDE.local.md).
- Small fixes: B-57, B-67 and B-73 (S each). B-73 is the stale `/overstreet roadmap-1-0` suggestion that kit-status shows today.
- Separate work: B-55 and B-56 (M each, the kit-issue ledger), B-76 (S, a guard outside runs, +1 review) and B-105 (S, a health WARN).
**Options:**
  A. Keep the tied entries and the small fixes, each in the stage whose code it touches. Retarget B-55, B-56, B-76 and B-105 to v0.10.0.
  B. Keep all twelve: about one more stage and one more guard review (B-76).
  C. Defer: leave all twelve targeted and decide at each check-in. The definition of done can't name them. This is the default.
**Recommendation:** A, because those eight share files with 0.9.0's specs, and the other four are new features or another guard. Confidence: medium.
  What would change it: if the kit-issue ledger (B-55, B-56) matters to you before 0.10.0.
  If it turns out wrong: we'd see it at a check-in. Undoing it means retargeting the entries and adding one small stage.
**Timeline impact:** A: no extra stage, with perhaps an hour more on some nights (a guess). B: one more stage, about a day. C: unknown.

### D-4: Which stages, budget and release date does the v0.9.0 campaign plan for?   [blocks: campaign.md, the S1 spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-17 by moab-plan · **Decided:** 2026-12-17
**Answer (user):** B: the nine stages as listed, S1 the night of 2026-12-18, Days 12, 10 hours a night, no dollar caps, a check-in every morning; target 2026-12-29. At one stage a night 2026-12-27 is the earliest finish (the brief's A counted on stages run by day), so B leaves two spare days. S6's FB-5 moves pinned render sums: the user's locked edit at the check-in before S6.
**Unblocked:** campaign.md, the S1 spec
**Why it matters now:** The roadmap's 2026-12-19 is two nights away and no spec exists. Each stage's spec is written and approved the day before its night.
**Context:**
- kit-status says "estimate 2026-12-19: on track". That figure is 16.9 points a day on tasks only, "not review or deploy". plan.md says "about two Moab stages".
- 0.8.0 had 21 points and three entries. It ran 7 one-spec stages in about 5 days (about 1.4 a day, some by day) for $168.48, and its guard stages needed rounds by day (archived final report).
- With D-1 A, D-2 B and D-3 A, it comes to 9 stages:
  - S1: overlay guards (C-31, C-33, C-44, B-71, B-58)
  - S2: approval and sessions (C-32 per D-9 A, C-39)
  - S3: pinned locked edits (B-136, B-50, B-51)
  - S4: morning report (C-34, B-138, B-74)
  - S5: metrics (IA-7, IB-10)
  - S6: notify, `Stack:` and spec approval (IA-14, K-11, FB-5)
  - S7: Stop gate (B-159, B-161 to B-163, B-145, B-146)
  - S8: fixes (B-137, B-124, B-139, B-57, B-67, B-73)
  - S9: release

  S1, S2, S3, S7 and S8 are +1 review.
**Options:**
  A. 9 stages from 2026-12-18, Days 10, 10 hours a night, no dollar caps and a check-in every morning, as 0.8.0's D-1 and D-2. Earliest 2026-12-24; target 2026-12-27.
  B. As A with Days 12 and a target of 2026-12-29, for holiday mornings.
  C. Defer: no campaign, so no stage starts.
**Recommendation:** A. 0.8.0's pace gives 12-24, and 10 days leaves three spare. Spend is about $215 (a guess: $24 a stage). Confidence: medium, low on the date.
  What would change it: mornings you can't check in, which makes it B.
  If it turns out wrong: we'd see it as a slip at a check-in, which re-plans within the spare days.
**Timeline impact:** A: 0.9.0 about 8 days after 2026-12-19, and later releases move with it. B: 10 days. C: open-ended.

### D-5: S1 finished partial (T2 parked on core-0-9-0-overlay D-6, T3 to T5 unstarted): what runs on the night of 2026-12-18?            [blocks: moab prep, S2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-17 by lead · **Decided:** 2026-12-17
**Answer (user):** A: S1b stacks on S1's branch (moab prep --stack) and runs core-0-9-0-overlay T3 to T5 and its review on the night of 2026-12-18, taking over S1's exit criteria. The user lands core-0-9-0-overlay D-6 A's locked edit and T2 on S1's branch at the check-in. S2 depends on S1 and S1b; every later stage moves one day.
**Unblocked:** moab prep, S2
**Why it matters now:** Moab won't prepare a finished stage again (lib/moab/stage.sh:123), so without a re-plan the next stage is S2, which would stack on an S1 missing T2 to T5 and its review.
**Context:**
- S1's report (.agent/hawthorne/report-20261218T030604Z.md): 1/5 tasks, stopped all-parked; exit criteria 1, 2 and 6 failed, 3 to 5 passed.
- core-0-9-0-overlay D-6 A (decided this check-in): the user lands the locked edit and T2 on S1's branch this morning.
- Precedent: core-0-7-0 S2c (campaign.md there) stacked on an unmerged stage with `moab prep --stack` and took over its exit criteria.
- Budget (D-4 B): 12 days from 2026-12-18; nine stages planned to 2026-12-26.
**Options:**
  A. Add S1b: core-0-9-0-overlay's T3 to T5 and its review, stacked on S1's branch, taking over S1's exit criteria; S2 depends on S1 and S1b. Every later stage moves one day: S9 on 2026-12-27, 0.9.0 on 2026-12-28.
  B. Run an independent stage (S5, S7 or S8) tonight and S1b tomorrow. Same number of nights, but the critical path S1, S2, S4, S6, S9 doesn't advance tonight.
  (C. defer: nothing runs tonight, and the campaign loses a day.)
**Recommendation:** A because it keeps the critical path moving while S1's context is fresh. Confidence: high.
  What would change it: another locked-test conflict found in T3 to T5's owned files before tonight.
  If it turns out wrong: S1b parks again; the next check-in re-plans, at the cost of one night.
**Timeline impact:** A: one day, release 2026-12-28 inside the 12 days. B: the same one day. C: two days.

### D-6: No spec exists for S6, S7 or S8: which stage gets its spec written and runs on the night of 2026-12-22?            [blocks: moab prep, tonight's stage]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-21 by moab-checkin · **Decided:** 2026-12-21
**Answer (user):** B: write S6's spec (core-0-9-0-notify) this morning, apply FB-5's pinned text and its sums attended, and run S6 tonight. The campaign keeps its order.
**Unblocked:** moab prep, tonight's stage
**Why it matters now:** `moab prep` picks S6 next, but `docs/specs/core-0-9-0-notify/` doesn't exist, and a stage without an approved, planned spec doesn't start (campaign.md, Risks). Whichever spec is written this morning decides what runs tonight.
**Context:**
- S6 (IA-14, K-11, FB-5) depends on S4, which is merged (PR #49). FB-5 changes a skill source that is pinned in the render sums, so you'd apply its quoted text and sums by hand before the stage (campaign.md:37, :131). That's more work for you this morning.
- S7 (B-159, B-161 to B-163, B-145, B-146) depends on nothing (campaign.md:136) and touches only the Stop gate, so it should have no pinned edit (a guess: the spec's recount would confirm it). `moab prep --stage S7` can pick it.
- Day 5 of 12, 6 of 10 stages done, forecast 2026-12-26 against a 2026-12-29 target. Two holiday mornings (12-24, 12-25) may get no check-in.
**Options:**
  A. Write S7's spec now and run S7 tonight. S6 gets its spec and its FB-5 edit tomorrow. This is the quickest morning, and the order doesn't affect S8 or S9.
  B. Write S6's spec now, apply FB-5's pinned text and its sums, and run S6 tonight. The campaign keeps its order, but this morning takes longer.
  C. Defer: no stage tonight, and the campaign moves a night (one of the two spare days).
**Recommendation:** A, because S7 needs no pinned edit and no other stage waits on it. Confidence: medium.
  What would change it: if you have the time this morning for FB-5's attended edit, then B keeps the order.
  If it turns out wrong: S7's spec recount finds a locked edit. We'd notice it this morning, and you'd make that edit before the stage.
**Timeline impact:** A: none. B: none, if the edit is done this morning. C: the forecast moves to 2026-12-27.
