# core-config-trust: S2d review (T15 fix round)

Review: `.agent/tmp/review-core-config-trust-s2d.md` (findings 1-4, fix fE). The fix round for findings 1-3 is
T15's second commit: the probe reports a kit-written `KA__OK` and `ka_call` returns 99 from the parent shell; the docs
claim only what the code does.

W7a fails open against main and is not fixed: no call-side fix is designed. It is documented as a known limit in
ADAPTER.md and the release notes.

## W7a: accept as a limit, or design a call-side fix

### D-<n>: Should W7a's test-guard verdict be pinned at main's (block src/app.sh), though HEAD and the planned fix fE both pass it?            [blocks: T15 fix round (S2d)]  [reversible: costly]
**Why it matters now:** the new test file locks once it's committed. If W7a is pinned at main's verdict, it fails on HEAD and on fE, so T15's fix round can't go green without a further fix. If it's pinned looser, a later fix can't make it fail, but the file doesn't hold the tightening either.
**Context:**
- W7a (review p8): the kit sets KA__OK=mine only in the call (it tells the call from the probe by /proc/self/fd/1) and has `trap 'exit 0' EXIT`. main gives `src/*.sh`, so its test guard blocks src/app.sh. HEAD and fE give 0 with no output, so their test guards pass it. Bash guard: it refuses on all three. (`.agent/tmp/review-core-config-trust-s2d.md`, "Residual after fE"; measured again for this file.)
- The lead's brief says to assert that the guard is "not looser than main's" for W7a, Wm2 and Wm3, and also that "everything else passes" on the current tree. For W7a's test guard you can't have both.
- The review lists W7a as a known limit after fE, to be documented in ADAPTER.md.
**Options:**
  A. Floor at HEAD's verdict (what the file does now): the bash guard must refuse, and the test guard must give 0 or 2. Passes on HEAD and fE. A later fix that closes W7a still passes.
  B. Floor at main's verdict: the test guard must refuse. Fails on HEAD and fE, so it needs a fix beyond fE (in the call child, not the probe) before S2d can merge.
  C. Defer: keep A, and document W7a as a known limit.
**Recommendation:** A, because the review takes fE with W7a documented as a limit, and B would block S2d on a fix nobody has designed yet. Confidence: medium.
  What would change it: deciding that S2d must close every row where 0.4.0 is looser than main.
  If it turns out wrong: closing W7a then needs its own new test file, because this one is locked.
**Timeline impact:** A/C: none. B: S2d waits for a call-side fix and another review round (about one night, a guess).

## Fix-round review (`.agent/tmp/review-core-config-trust-s2d-r1.md`, findings 1-4)

- Finding 1 fails open against 0.3.2 and against S2c's branch: a kit that writes `KA__OK` at load time and keeps a
  pass-through `builtin()` or `unset()` alive past the source controls the probe's output and can answer 0 with no
  output, so the test guard allows an edit that 0.3.2 refused. It comes from T15 (not from the fE fix), and no
  probe-side fix closes it. It sits with W7a as the user's decision: accept both as 0.4.1 limits, or rethink T15's
  `KA__OK` approach. The docs now say so.
- Findings 2 and 3 were doc claims; ADAPTER.md and the release notes are corrected (no test-internal labels).
- Finding 4 (a clean kit whose EXIT trap prints `KA__LOADED reserved` gets 99, fail-closed) is listed as a limit.
  0.4.1 item: read only the first line starting with `KA__LOADED`. The core prints its line before any kit EXIT trap
  runs, so that loosens nothing.

## Finding 4 (first review): a locked test needs the user's approved edit

`tests/test-config-trusted-review-s2d.sh` (locked) uses `/proc/self/fd` without checking that procfs exists: it passes
292 of 300 assertions where `/proc` is missing. Fixing it needs an edit to a locked test, which only the user can
approve at a check-in. Not changed here.
