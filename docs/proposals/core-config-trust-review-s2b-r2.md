# core-config-trust: S2b guard review of the T13 fix round: 3 findings, unfixed

Run 20261127T155618Z (campaign core-0-4-0, stage S2b). T13 was built (tests/test-config-trusted-review-s2b.sh, 432),
reviewed with Codex (3 confirmed: a kit `builtin()` reaching the probe, `enable -n echo`, health below a nested marker),
fixed once (tests/test-config-trusted-review-s2b-r1.sh, 410; commit 7050ceb), and the fix round was reviewed again, as
AGENTS.md requires for a guard change. That review confirmed 3 findings. A run sends a review's findings back to an
implementer once, so these are filed here, unfixed, for the check-in. On the ship branch `fast` passes 146/146.

Full findings and repros: `.agent/tmp/review-core-config-trust-s2b-r2.md` (main checkout, untracked), the first review
`.agent/tmp/review-core-config-trust-s2b.md`, and scripts in `.agent/tmp/review-s2b-r2/` (copies of
`/tmp/claude-1000/rs2b2/`: run `mk.sh` first, then `a1.sh`, `g1.sh`, `a2.sh`, `h1.sh`, `h2.sh`; `mkfix4.sh`, `mkfix5.sh`
build the suggested fix shapes on scratch cores).

1. **medium, fails open, lib/adapter.sh:204-205.** A kit's `builtin` still reaches the probe when the guard callback is
   defined in a helper adapter.sh sources. (a) A failed load that leaves through the EXIT trap: the trap text never
   unsets `builtin` and is parsed late, so `builtin() { :; }` or `alias builtin=:` or `enable -n builtin`, then `exit 1`
   or a `set -u` trip. (b) A clean load where `unset -f builtin` can't work: `readonly -f builtin`, a kit `unset()`,
   `enable -n unset`, `enable -n builtin`. Main refuses (99) or answers 5 in every row; HEAD gives 127 and the bash guard,
   the test guard and the `src/*.sh` protection all pass where main refuses. HEAD~1 (T13 before the fix round) fails open
   the same way. Main has the class under other names (a kit `declare()`). The release-notes line claiming a kit
   "can no longer reach the core's probe" is not true yet. Suggested fix (only tightens): both failure paths print a
   `KA__LISTED` sentinel after the listing; a failed load without it sets `KA_UNREAD=1`, so `ka_call` returns 99.
2. **medium, introduced by the fix round, lib/adapter.sh:206.** `KA_CALL_BODY` now runs `unset -f builtin; builtin
   enable ...` before the kit's function, changing the kit's own shell state. A kit whose `kit_test_globs` uses its own
   `builtin` function answers nothing (the test guard allows `src/app.sh`; main and HEAD~1 block it); a `kit_health`
   reporting through its own `builtin` loses its FAIL line (a 0.3.2 change with neither new function defined, against
   requirements.md "Must not change"). Suggested fix: keep those state changes in the probe child only (mkfix4.sh); to
   keep s2b-r1's 8 `enable -n trap` cases, re-enable trap only for the core's check and disable it again (mkfix5.sh).
   With fix5 every config-trust test file passes on a scratch core.
3. **low, introduced by the fix round, bin/kit-info:347-348.** In a workspace repo's linked worktree with a nested
   ENABLE_MARKER and `$PWD` below it, health now takes kit_scope's root and no longer checks the nested kit.conf, which
   the Hawthorne guard and gate read (`hooks/hawthorne-guard.sh:22`): with only that file refused, main and HEAD~1 FAIL,
   HEAD prints nothing. Suggested fix (only tightens): also run the config-trust check on `kc_find_root "$PWD"` when it
   differs. The underlying gap (the bash guard never primes that nested root) is on main too.

### D-1: Should another fix round close the S2b fix-round review's findings 1-3 before core-config-trust ships?            [blocks: release-0-4-0, core-config-trust ready, S3]  [reversible: yes]
**Why it matters now:** finding 1 fails open against main and findings 2-3 are regressions the fix round added, so the verifier can't call core-config-trust ready; S3 cuts release 0.4.0 from this code.
**Context:**
- Findings and repros above; `.agent/tmp/review-core-config-trust-s2b-r2.md`.
- The reviewer's fix5 shape passes every config-trust test file on a scratch core (not yet reviewed).
- Journal (S1, S2 lessons): each lib/adapter.sh round has found new shapes; budget a fix round plus a guard review.
**Options:**
  A. Another task (T14) fixes 1-3 with a new test file (fix5 plus the KA__LISTED sentinel and the extra health check), then one more guard review with Codex. About 1.5-2 h of a night.
  B. Fix 2 and 3 only (the fix round's own regressions, by moving the state changes back into the probe), and file 1 as a known gap like main's `declare()` class. About 1 h.
  C. Defer: ship as is, with 1-3 open.
**Recommendation:** A, because 1 fails open on the guard path and the fix shapes already exist. Confidence: medium (each round so far found new spellings).
  What would change it: the 0.4.0 date being fixed and no night spare (then B). If it turns out wrong: the next review finds more spellings; cost is one more round.
**Timeline impact:** A: about 2 h on a later night (S3 moves or shares a night). B: about 1 h. C: none now; a 0.4.x fix later.
