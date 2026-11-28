# Decisions — core-verify-kit

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-verify-kit`.

### D-1: R6 has `agent-verify --help` list the kit's modes, which fails two locked help tests in every kit that sets `VERIFY_KIT_MODES`. How should --help show them?            [blocks: core-verify-kit T4 (its --help part)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by moab-checkin · **Decided:** 2026-11-28
**Answer (user):** A: agent-verify --help lists a kit's modes only when stdout is a terminal (-t 1); captured --help stays the header, so no locked test changes; agents read the modes with kit-info get VERIFY_KIT_MODES. Decided at S2b's check-in, 2026-11-27.
**Unblocked:** core-verify-kit T4 (its --help part)
**Why it matters now:** T4 writes the listing. Built as R6 says, it passes here but fails the work kit's own run of the core's tests once that kit sets the key, and that kit is the reason C-2 exists.
**Context:**
- `tests/lib.sh:10` unsets `KIT_ADAPTER`, so in a kit's vendored `core/` the adapter is `core/../kit/adapter.conf` (`lib/adapter.sh:7-8`): the kit's own.
- `tests/test-verify-docs.sh:24-28` and `tests/test-release-files.sh:117-121` (locked) want `--help` to be exactly `sed -n 3,20p`, stderr included (`tests/lib.sh:16`).
- `tests/test-verify-core.sh:151-154` (locked) does the same on a copy of the web mock, so the web mock can't carry the key under R6 either. The plan puts it in the workspace mock.
**Options:**
  A. List kit modes only when stdout is a terminal (`-t 1`). Captured output stays the header. No locked edit. An agent doesn't see kit modes in `--help`, but `kit-info get VERIFY_KIT_MODES` shows them. About 3 lines.
  B. Drop the listing. `--help` stays the header, and `kit-info health` prints a PASS line for each mode, with its flags. This amends R6.
  C. Keep R6 as written. At the check-in, the user points `KIT_ADAPTER` at an empty adapter in those two tests' help cases.
  (D. defer: the plan is written to A.)
**Recommendation:** A, because the user still sees the modes in their own shell and no locked test changes. Confidence: medium.
  What would change it: if agents need kit modes in `--help`, choose C. If it turns out wrong: a kit's core run fails only those two tests. Undoing it is a one-line revert.
**Timeline impact:** A, B: none. C: about 15 min at the check-in, before S3.

### D-2: S3's estimate is about 7.3 h of 8 h, but S2's slowest figures put it at 8.5 h. Should C-18 (T12) stay in S3?            [blocks: S3 prep (hawthorne init --only)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by moab-checkin · **Decided:** 2026-11-28
**Answer (user):** A: C-18 (T12) stays in S3. If the night runs over, release-0-4-0's T4 (release-check and the tarball) moves to the morning or S4. Decided at S2b's check-in, 2026-11-27.
**Unblocked:** S3 prep (hawthorne init --only)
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
