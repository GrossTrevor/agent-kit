# core-stamp-trust: S2 review, open items for the check-in

Run 20261127T033113Z (campaign core-0-4-0, stage S2). T2, T4, T6, T8 and T9 were built. The review (Codex ran) confirmed
6 findings. The one fix round fixed findings 2-5 (tests/test-stamp-trust-review-s2.sh, 662 cases; D-3 decided by
hawthorne, A). The fix round's guard review passed, with 4 low findings. A run sends review findings back to an
implementer once, so everything below is filed unfixed.

Findings files (main checkout, untracked): `.agent/tmp/review-core-stamp-trust-s2.md` (review) and
`.agent/tmp/review-core-stamp-trust-s2-r2.md` (guard review). Repros (scratch, may be gone): `/tmp/claude-1000/review-st/`
and `/tmp/claude-1000/review-st2/`.

## Open from the review

1. **high, hooks/kit-record-verify.sh:70-75. A trusted pass can be forged from inside the sandbox.** The hook proves the
   tree with the in-checkout stamp, which agents can write. A background shell waits for verify to write
   `.agent/verify-stamp`, swaps in an untested tree, and rewrites the stamp to match. The hook records that tree, and Stop
   and stamp-mode preflight both pass (R12; design.md "Failure modes"). Repro: `r1-race-swap.sh`, 5 of 5. The fix touches
   `lib/verify/` and `bin/agent-verify`, which plan.md freezes: brief D-1 below.
6. **low, informational, lib/kit-rules.sh. Some reads are refused as writes:** `awk '$1 > 0' <dir>/f`, `grep -c '>' <dir>/f`,
   `cat /tmp/term <dir>/f`. A fix would loosen the rule, so it needs its own guard review. Left as is.

## Open from the guard review (all low; none loosens; the runtime still refuses)

- G1, lib/install/settings.sh:72-73: the installer accepts a relative value the runtime refuses, and writes a meaningless
  `Edit(/<rel>/**)` deny. Fix (tightens): after `ki_expand`, `ki_die` unless the value is absolute. Repro `r4-codex-items.sh` (b).
- G2, lib/kit-rules.sh:150 and `hw_protected_globs`, matters only with the sandbox off: a doubled slash inside the value
  (`~/.local//state/x/stamps`, or one ending in `//`) makes the bash rule miss the directory's normal spelling. Already
  true before the round. Fix (tightens): refuse `//` the way `.` and `..` are refused, or collapse runs of slashes. Repro
  `r1-guard-gaps.sh` D.
- G3, lib/kit-rules.sh:165, matters only with the sandbox off: the ancestor `rm` rule misses quoted and `$HOME` spellings
  of the parent. Fix (tightens). Repro `r1-guard-gaps.sh` A.
- G4, lib/kit-rules.sh:165,168, refuses where it shouldn't: the wider command-start patterns refuse commands that passed
  before the round, including commit messages that only mention the hook
  (`git commit -m 'Investigate if hooks/kit-record-verify.sh is executable'`), `cat /usr/bin/env <hook>`, and
  `ls hooks/{kit-record-verify.sh,…}`. AGENTS.md wants such commit messages to keep passing. The fix, matching only at a
  real command start (like `HW_C`), loosens this round's rules, so it needs a guard review. Until then, reword the
  message. Repros `r5-overreach.sh`, `r6-old-rules.sh`.

Also known, not this spec's: on the workspace mock with `VERIFY_STAMP` set, `kit-info health` already FAILs the Stop gate's
own probe (its scratch repo isn't a workspace layout), so a workspace kit using the trusted stamp isn't health-clean yet
(journal, S2).

### D-1: How should a trusted record be tied to the run that passed, given that agents can write the in-checkout stamp?            [blocks: core-stamp-trust ready, S2 exit (R12), release-0-4-0]  [reversible: yes]
**Why it matters now:** a background shell can swap the tree and rewrite `.agent/verify-stamp` after verify, and the hook records the untested tree (r1, 5 of 5). Every fix in the hook alone still trusts that file.
**Context:**
- R4's third bullet and design.md "Failure modes" assume the in-checkout stamp proves the tree verify tested.
- plan.md freezes `lib/verify/` and `bin/agent-verify`, the stamp's writer and its format. requirements.md "Assumptions": verify's summary line is pinned by locked tests.
**Options:**
  A. agent-verify prints the fingerprint it stamped on its own line before the summary; the hook compares the tree with that value from `tool_response.stdout`. Lifts the freeze for one line. Closes the post-verify window. About 45 min.
  B. A, plus verify fingerprints at its start and end and refuses to stamp if they differ; closes a swap during verify too. About 1.5 h.
  C. Defer: document in ADAPTER.md that a concurrent background process can still forge; fix in 0.4.x.
**Recommendation:** A, then B in the next stage. Confidence: medium.
  What would change it: a locked test pinning verify's output line by line (then C for 0.4.0). If it turns out wrong: the hook silently stops recording (fail-safe), and a hook test shows it.
**Timeline impact:** A: about 45 min on a later night. B: about 1.5 h. C: none now.
