### D-?: Write all seven feature specs before S1, or each cut's specs at the check-in before it?   [blocks: S1 prep, S5 prep, S8 prep]  [reversible: yes]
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
