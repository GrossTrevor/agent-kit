# core-config-trust: S2c guard review of the T14 fix round: 3 findings, unfixed

Run 20261127T183048Z (campaign core-0-4-0, stage S2c). T14 was built (tests/test-config-trusted-review-s2c.sh, 428),
reviewed with Codex (2 fail-open against main: the call child's core steps ran through a kit's own `builtin`, and it
clobbered a kit variable `KA__N`; 4 known limits), fixed once (tests/test-config-trusted-review-s2c-r1.sh, 208;
commit 8549338: `KA__OK` in the call child's EXIT trap, no `builtin` word on the success path, `declare -F &&` before
the probe's markers; limits 4-6 recorded in ADAPTER.md and release-notes.md), and the fix round was reviewed again, as
AGENTS.md requires for a guard change. That review confirmed the first review's rows now match main (F1-F3 and F10
tightened from 127 to 99, no row worse than main or HEAD^1) and 3 findings. A run sends a review's findings back to an
implementer once, so these are filed here, unfixed, for the check-in. On the ship branch `fast` passes 148/148.

Full findings and repros: `.agent/tmp/review-core-config-trust-s2c-r2.md` (main checkout, untracked), the first review
`.agent/tmp/review-core-config-trust-s2c.md`, and scripts in `.agent/tmp/review-s2c-r2/` (copies of
`/tmp/claude-1000/rs2c-r2/`: run the first review's `.agent/tmp/review-s2c/mk.sh`, then `mk2.sh`, then `p4.sh`,
`p5.sh`, `p6.sh`, `p6b.sh`, `g2.sh`; `mkfixD.sh` and `runfixD.sh` build and test the suggested fix on a scratch core).

1. **low, fails open against main and HEAD^1 (the fix round added it), lib/adapter.sh:204, :208.** The call child's
   EXIT trap trusts any `KA__OK` that already exists: an exported `KA__OK=1` with an adapter.sh that fails only in the
   call gives 3 or 0 where main gives 99 (E1); a kit using the name as its own variable lets the test guard allow an
   edit of src/app.sh that main blocks (K2); `readonly KA__OK=mine` stops the function running and answers 1, so the
   bash guard exits 0 where main exits 2 (K6); a call-only failure after the kit sets it gives 3, 127 or 0 (D2, D4,
   D5). Suggested fix (only tightens, fixD, tested on a scratch core: E1, K2, K4-K6 give 99, every other p1-p5 and g2
   row unchanged, seven config-trust test files pass): `unset KA__OK` first in `KA_CHILD_PRE`, and in `KA_CALL_BODY`
   refuse (99) when `KA__OK` is set after the source, before setting it. Residual after fixD: D2, D4, D5, which main
   has through `builtin() { :; }` (Q3); document them in ADAPTER.md's divergence bullet.
2. **low, known limit (a "Must not change" difference), lib/adapter.sh:208.** The core's EXIT trap stays installed
   while the kit's function runs, so `trap -p EXIT` inside it shows the core's trap: a function that checks for a trap
   answers 8 on HEAD and 7 on main, HEAD^1 and 0.3.2 (CX2). D-7 A still holds (T1-T4 equal main). Clearing the trap
   needs `builtin` words again (the first review's finding 1), so the fix is documentation, and the release note's "the
   kit's own functions see their own shell state" needs narrowing.
3. **low, docs only, ADAPTER.md:365-372, release-notes.md:39.** They claim more than the code does: "none passes a
   failed load as a success" is false (S2: 0 on main and HEAD; S3: 0 on HEAD; CX3, a kit `unset()` run from the
   probe's trap forges `KA__LOADED`: 99 on main, 7 on HEAD^1 and HEAD, while main has the same kind through a forwarding
   `builtin()`, p6b); "no worse than 0.3.2" fails for a kit that uses `KA__OK`; the forging list misses `enable -n
   unset` (N5, N6 give 127), which the release note's "disables builtin, unset, enable or declare gets 99" also
   overclaims; and "re-enables only trap ... and disables it again" is stale since the fix round.

### D-10: Should another fix round close the S2c fix-round review's finding 1 (and correct the docs, 2-3) before core-config-trust ships?            [blocks: release-0-4-0, core-config-trust ready, S3]  [reversible: yes]
**Why it matters now:** finding 1 fails open against main and was added by the fix round, so the verifier can't call core-config-trust ready; S3 cuts release 0.4.0 from this code.
**Context:**
- Findings and repros above; `.agent/tmp/review-core-config-trust-s2c-r2.md`.
- The reviewer's fixD shape is tested on a scratch core (seven config-trust files pass), not yet reviewed.
- Journal (S1, S2, S2b lessons): every lib/adapter.sh round so far has found new shapes.
**Options:**
  A. A task fixes 1 (fixD) with a new test file and corrects the docs for 2-3, then one more guard review with Codex. About 1-1.5 h of a night.
  B. Revert the S2c fix round's `KA__OK` change (back to HEAD^1, which had the first review's findings 1-2 open) and file those as known gaps. About 30 min, but reopens two fail-opens against main.
  C. Defer: ship as is, with 1-3 open.
**Recommendation:** A, because the fix only tightens, is small, and is already tested on a scratch core. Confidence: medium (each round so far found new spellings).
  What would change it: the 0.4.0 date being fixed and no night spare (then C with 1 documented). If it turns out wrong: the next review finds more spellings; cost is one more round.
**Timeline impact:** A: about 1.5 h on a later night (S3 moves or shares a night). B: about 30 min. C: none now; a 0.4.x fix later.
