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
**Status:** decided · **Raised:** 2026-11-26 by claude · **Decided:** 2026-11-26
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
