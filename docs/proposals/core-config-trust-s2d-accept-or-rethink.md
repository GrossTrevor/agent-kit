### D-<n>: Ship T15 + fE in 0.4.0 with the two shapes that are looser than main (S1-S4, W7a) as 0.4.1 limits, or rethink T15's KA__OK approach first?            [blocks: core-config-trust ready, S2d exits 3 and 6, release-0-4-0]  [reversible: costly]
**Why it matters now:** S3 cuts 0.4.0 from main. Under campaign D-13 A the run can't accept something looser than main. If we guess wrong, either 0.4.0 ships a test-guard gap that main doesn't have, or main's KA__OK fail-opens stay open.
**Context:**
- HEAD 4a2dd3b against main 977ec83, rerun by the verifier (p4, p6, p7, p9, p10, g2, g4). About 20 rows go from answering to 99: an exported KA__OK (E1, CX1, W6, CE1) and a kit's own KA__OK (K1-K6, W1-W5d, CE2, F1, F3).
- The rows that loosen against main are S1-S4 and W7a. Here the test guard allows src/app.sh where main blocks it (g4: main exits 2, HEAD exits 0). S5 and S6 loosen only in ka_call. The bash guard still refuses every one of them.
- Each loosened row needs a kit that writes the reserved KA__OK and then also either keeps a pass-through `builtin()` or `unset()` alive, or tells the probe from the call. Main is open in kind: Wm3 gives 0 with no output on main too (p8).
- `kit_test_globs` only adds globs (S1 exit 4). So the loss is the kit's extra test globs. This is inferred, not tested.
- The proposal's W7a test-floor brief (docs/proposals/core-config-trust-review-s2d.md) follows from this choice.
**Options:**
  A. Accept: merge as it is, with both shapes documented (ADAPTER.md Known limits). 0.4.1 tries the untested tightening from the r1 review and a call-side fix.
  B. Revert T15 + fE: main's 20 fail-open rows come back. About 1 h, plus a review.
  C. Hold config-trust out of 0.4.0 for a call-side design. Nobody has designed one yet. It costs at least a night.
**Recommendation:** A. The rows it closes include ones that an honest kit or environment hits, and the rows it opens need a kit written to defeat the core. Confidence: medium.
  What would change it: treating the test-file guard as a boundary against hostile kits.
  If it turns out wrong: a later review or a kit report shows it, and closing it needs a new test file.
**Timeline impact:** A: none. B: about 1 h before S3. C: config-trust misses 0.4.0, or S3 slips a night.
