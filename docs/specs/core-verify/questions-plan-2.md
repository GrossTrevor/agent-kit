### D-3: S2a as staged (core-verify T1-T11) needs about 7 hours with its wrap-up. Move T8-T10 out, so S2a is T1-T7 and T11?   [blocks: S2a prep, campaign re-approval]  [reversible: costly]
**Why it matters now:** campaign.md gives S2a T1-T11 in a 6-hour night. A run that goes over stops before its wrap-up (full verify, review, verifier), as S1 did, and S1b had to follow.
**Context:**
- S1 (`.agent/hawthorne/run-20261114T234958Z.json`): M tasks took 18-24 min, L 32-46, with fast at 3-9 min. Fast is ~10 min now and runs twice a task (journal, 08:37). S1b: 23 min startup, 32 min wrap-up.
- Estimate (a guess fitted to those): 18 min + 0.07 min a changed line per task, 20 min startup, 45 min wrap-up. T1-T11 under D-2 A: ~6.8h.
- T8 (js's other verbs), T9 and T10 (py) aren't needed for S2a's stamp-and-gate criterion.
**Options:**
  A. S2a T1-T7, T11 (~5.5h); S2b T8, T12-T19 (~5.5h); S2c T9, T10, T20-T23 (~3.6h). "Python opt-in" and py's formatter move to S2c's criteria.
  B. S2a T1-T6, T11 (~4.9h), and a fourth night for the rest.
  C. Keep T1-T11: the night checkpoints without its review; the check-in splits what's left.
**Recommendation:** A: each night fits with its wrap-up, and S2 stays three nights. Confidence: medium.
  What would change it: tonight's tasks averaging under 25 min.
  If it turns out wrong: S2a ends early or late, and the check-in moves T8 or T9 back.
**Timeline impact:** A none; B +1 night; C likely +1 night (S1b's pattern).
