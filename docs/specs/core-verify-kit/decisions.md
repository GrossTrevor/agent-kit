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

### D-3: Should a kit mode never be named like the kit's VERIFY_FAST_MODE, VERIFY_FULL_MODE or `help`?            [blocks: core-verify-kit fix round (F1, F7)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by hawthorne · **Decided:** 2026-11-28
**Answer (user):** A, confirmed by the user at S3's check-in, 2026-11-28: the kit's VERIFY_FAST_MODE and VERIFY_FULL_MODE values and help are reserved like the core names.
**Unblocked:** core-verify-kit fix round (F1, F7)
**Answer (Hawthorne, review in the morning):** Option A. closes F1 (a trusted stamp for an unverified tree, looser than main) and F7 at the driver, and only refuses more; R5 already reserves the core names the same way.
  To reverse: git revert the fix-round commit's reserved-name lines in bin/agent-verify and bin/kit-info, and drop its test file's cases for these names. (cost: one revert, about 10 minutes; until then a kit can't name a kit mode like its VERIFY_FAST_MODE, VERIFY_FULL_MODE or help.)
**Why it matters now:** a kit mode with its fast-mode name lets an agent get a trusted stamp for an unverified tree. On main that command was "unknown mode".
**Context:**
- Review: `docs/proposals/core-verify-kit-review-s3.md` F1 and F7; repros `.agent/tmp/review-s3/r2-fast-mode-name-forges-trusted-stamp.sh` and `r7-health-empty-name-and-help.sh`.
- R5 reserves only the seven core names (requirements.md:48-50). plan.md "Needs attention" 4 leaves this question to the review.
- The workspace mock names its fast mode `quick` (`tests/mocks/workspace/kit/adapter.conf:17`).
**Options:**
  A. Reserve them as the core names are: no dispatch, and health FAILs. A tightening, about 6 lines and one new test file. A kit can't give an agent-facing fast mode its own script.
  B. Health FAILs only, and dispatch still runs the script. That stays open until someone reads health.
  (C. defer: the stamp can be forged on such a kit.)
**Recommendation:** A, because it closes F1 at the driver, and a kit's fast mode must be the core's verify anyway. Confidence: high.
  What would change it: a kit that needs its fast-mode name to be a wrapper script. If it turns out wrong: the kit renames its mode, which is cheap.
**Timeline impact:** none. It fits the one fix round.

### D-4: Should a TEST_EVIDENCE_EXTRA entry that matches the empty string be refused?            [blocks: core-verify-kit fix round (F4)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by hawthorne · **Decided:** 2026-11-28
**Answer (user):** A, confirmed by the user at S3's check-in, 2026-11-28: an extra that matches the empty string is warned, left out and FAILs health.
**Unblocked:** core-verify-kit fix round (F4)
**Answer (Hawthorne, review in the morning):** Option A. an extra that matches the empty string makes any non-empty log count as tests ran; refusing it only tightens and reuses the existing bad-entry path (warn, leave out, health FAIL).
  To reverse: git revert the fix-round commit's empty-match lines in lib/verify/evidence.sh and bin/kit-info, and drop its test file's cases for them. (cost: one revert, about 10 minutes; until then such an entry is warned, left out and FAILs health.)
**Why it matters now:** `.*`, `x*` or a trailing-bar typo (`Tests run: [1-9]|`) makes every non-empty log count as "tests ran", with no warning.
**Context:**
- Review: `docs/proposals/core-verify-kit-review-s3.md` F4; repro `.agent/tmp/review-s3/r3-evidence-extra-matches-empty.sh`.
- R15-R17 (requirements.md:75-79) refuse only invalid EREs. plan.md "Needs attention" 4 asks this question.
- The check already runs `[[ "" =~ $e ]]` (`lib/verify/evidence.sh:40`, and in `bin/kit-info` health).
**Options:**
  A. Refuse it: warn, leave it out, and FAIL health. About 2 lines in each place. A pattern like `.` still gets through.
  B. Health WARNs only.
  (C. defer: as today.)
**Recommendation:** A, because it catches the realistic typo for free and only tightens. Confidence: high.
  What would change it: a real runner whose summary needs an empty-matching ERE (none is known). If it turns out wrong: that kit's entry shows as a health FAIL, and it's easy to rewrite.
**Timeline impact:** none.

### D-5: The `user` kit-mode refusal can be bypassed by an agent (script(1) plus dropping CLAUDECODE, or the kit's script by path). What should guard it?            [blocks: none in S3; 0.4.0 release notes]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by hawthorne · **Decided:** 2026-11-28
**Answer (user):** B, decided by the user at S3's check-in, 2026-11-28: 0.4.0 ships the bypass as a known limit (the refusal stops mistakes; it is not a boundary), and 0.4.1 adds each user mode to a run's forbidden list and to the shell guard, with cases on both sides.
**Unblocked:** none in S3, 0.4.0 release notes
**Why it matters now:** ADAPTER.md and the release notes say a `user` mode "refuses agents". A kit may rely on that for its config approval, and S3 cuts 0.4.0 from this code.
**Context:**
- Review: `docs/proposals/core-verify-kit-review-s3.md` F5; repro `.agent/tmp/review-s3/r1-user-mode-pty.sh`, run from this run's own shell.
- R3 is met as written. It isn't looser than main: main's moab and hawthorne refusals test only `CLAUDECODE` (`lib/moab/campaign.sh:31`), and a run's forbidden list backs them up (`lib/hawthorne/policy.sh:71`). Nothing backs up a kit's `user` modes.
- `hooks/`, `lib/kit-rules.sh` and `lib/hawthorne/` are frozen in this plan, and a change to what a run may never do must park (Delegation).
- Tonight's fix round corrects the docs so they claim only what the code does (the refusal stops mistakes; it isn't a boundary against an agent). That is common to A and B, and doesn't pick between them.
**Options:**
  A. Docs only: the refusal stops mistakes, and the script's effect must be unwritable from an agent's sandbox. Accept the bypass as a 0.4.0 known limit.
  B. A, plus in 0.4.1 the core adds each `user` mode to a run's forbidden list and to the shell guard, with cases on both sides.
  (C. defer: the docs as corrected tonight; no guard work planned.)
**Recommendation:** B, because a kit's config approval is the reason C-2 exists, and the frozen files keep the guard work out of S3. Confidence: medium.
  What would change it: if the kit's approval store is already outside every sandbox, A alone is enough. If it turns out wrong: an agent approves config once; that's visible in the approval record and can be revoked.
**Timeline impact:** A: none. B: about 1 h in 0.4.1. C: none.

### D-6: How should 0.4.0 ship the S3 fix-round guard review's findings Q1-Q4?            [blocks: S3 merge, the 0.4.0 tarball]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by lead · **Decided:** 2026-11-28
**Answer (user):** A, decided by the user at S3's check-in, 2026-11-28: Q1-Q3 ship as 0.4.1 known limits; Q4's clauses and D-5's wording are fixed on the release branch before the tarball is rebuilt.
**Unblocked:** S3 merge, the 0.4.0 tarball
**Why it matters now:** the 0.4.0 tarball in dist/ is stale and must be rebuilt anyway; any change has to land before that, and the campaign has no spare run before Sunday night.
**Context:**
- Review: `docs/proposals/core-verify-kit-review-s3-r2.md` (verdict: merge with known limits). Q1 is the only finding looser than main, and it needs a tab inside the kit's own VERIFY_FAST_MODE or VERIFY_FULL_MODE value, which agents can't edit.
- CHANGELOG.md's 0.4.0 Known limits already list Q1, Q2a, Q2b and Q3; Q4 (two release-note clauses about failures no release had) is still in the CHANGELOG's line on a workspace `fast` with VERIFY_STACKS set.
- Precedent: core-config-trust D-11 A shipped W7a, also looser than main, as a 0.4.1 known limit.
**Options:**
  A. Q1-Q3 stay 0.4.1 known limits; fix only Q4's CHANGELOG and release-notes clauses and D-5's "still open" wording, rerun release-check, rebuild the tarball.
  B. A, plus fix Q1 and Q2a now (about 2 lines each); a guard change, so it needs its own review round, about 1-2 h.
  (C. defer: ship as is, with Q4's clauses and the stale D-5 wording.)
**Recommendation:** A, because every finding is low and documented, B costs the run S4 needs, and D-11 A set the same bar. Confidence: high.
  What would change it: a kit known to write a tab into its fast or full mode value. If it turns out wrong: 0.4.1 fixes Q1 in two places with a new test file.
**Timeline impact:** A: none. B: S4 starts 1-2 h later and the deadline slips. C: none.
