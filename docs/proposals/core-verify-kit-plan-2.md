### D-2: S3's estimate is about 7.3 h of 8 h, but S2's slowest figures put it at 8.5 h. Should C-18 (T12) stay in S3?            [blocks: S3 prep (hawthorne init --only)]  [reversible: yes]
**Why it matters now:** release-0-4-0's tasks run last in S3. If the night runs long, the budget cuts the release, and C-18 lands anyway.
**Context:**
- plan.md "Night": tasks 2.9 h, core-verify-kit's review rounds 2.0 h, release-0-4-0 2.4 h. Each figure is from S1 and S2's measured runs (`.agent/hawthorne/run-20261126T233413Z.json`, `run-20261127T033113Z.json`).
- Measured: S1 took 2.7 h against 7.3 h planned. S2 took 5.7 h for six tasks and two wrap-ups. Tasks took 15-43 min. S2's stamp-trust wrap-up took 2.3 h.
- The campaign rule (campaign.md S3, first comment): a night over 8 h moves C-18 to S4. T12 is C-18 alone. It runs last of the six tasks, so moving it is a one-line `--only` change.
- requirements.md "Why now": the work kit's agent-verify switch waits on all five items, C-18 included.
**Options:**
  A. Keep C-18 in S3. If the night overruns, release-0-4-0's T4 (release-check and the tarball) moves to the morning or into S4. That costs about 30 min.
  B. Move C-18 to S4 now. S3 drops to about 6.6 h. 0.4.0 ships without C-18, so the switch waits for 0.5.0.
  (C. defer: A.)
**Recommendation:** A, because the point estimate fits and the measured nights have run under their plans. Confidence: medium.
  What would change it: if S2b runs over 6 h, the S2 figures are low. Then choose B.
  If it turns out wrong: the morning report shows release-0-4-0 T4 unstarted.
**Timeline impact:** A: none, or release T4 moves about half a day. B: S4 gains about 1 h, and C-18 ships in 0.5.0.
