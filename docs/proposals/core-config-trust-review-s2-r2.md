# core-config-trust: S2 guard review (round 2 of T12's fixes): 3 findings, unfixed

Run 20261127T033113Z (campaign core-0-4-0, stage S2). T12 was built, reviewed (9 findings), fixed once (F1-F9, with D-7
A), and the fix round was reviewed again, as AGENTS.md requires for a guard change. That review confirmed 3 findings. A run
sends a review's findings back to an implementer once, so these are filed here, unfixed, for the check-in.

Full findings and repros: `.agent/tmp/review-core-config-trust-s2-r2.md` (main checkout, untracked) and
`/tmp/claude-1000/review-s2b/` (scratch: `r2.sh`, `r2b.sh`, `r2c.sh`, `r2d.sh`; may be gone). On the ship branch, `fast`
passes 138/138, including tests/test-config-trusted-review-s2.sh (270 cases, which fails 168 on the core before the fix).

1. **medium, lib/adapter.sh:202-204.** The probe's own `echo KA__LOADED`, `declare -F` and `trap -p EXIT` go through
   any function of the same name that adapter.sh defines. A clean kit with an `echo` that adds a prefix, or a `trap`
   wrapper, reads as failed to load: every ka_call returns 99, health FAILs "adapter.sh doesn't load", and a kit that
   defines kit_config_file has every command refused. main runs them. This breaks requirements.md:118 (no 0.3.2 change
   when the two functions are undefined). Fix: `builtin` before each of the core's own commands in the trap strings, the
   `trap -p` comparison text and both bodies. Restores 0.3.2; never looser than main. Repro: r2.sh K1, K2; r2b.sh K3;
   r2d.sh X3.
2. **low, lib/adapter.sh:203.** A kit that sets its own EXIT trap and then fails by `return` or a falsy last line loses
   the functions it defined before failing (its trap replaced the core's `declare -F` trap). The bash guard passes where
   main refused: a regression against main. Fix (only tightens): `source "$1" >/dev/null 2>&1 || { builtin declare -F;
   builtin exit 99; }`. Repro: r2.sh B1.
3. **low, bin/kit-info:315.** Health in a workspace repo's linked worktree outside the workspace directory prints
   "WARN root not inside…", while the bash guard refuses there. Not a regression (main has the same gap). Fix (only
   tightens): find the root as the guard does (`kit_scope "$PWD"`), or fall back to the worktree's main checkout.
   Repro: r2b.sh G1. The T12 test-writer flagged the same shape as untested.

Also for the morning: D-7 (decided by hawthorne, A) knowingly lets a kit's own EXIT trap rewrite a refused callback's
exit code, as 0.3.2 did (r2c.sh C1). The review names a shape that keeps both, if D-7 flips.

### D-1: Should a follow-up fix round fix the S2 guard review's findings 1-3 before core-config-trust ships?            [blocks: release-0-4-0, core-config-trust ready]  [reversible: yes]
**Why it matters now:** finding 1 changes 0.3.2 behaviour for some working kits and finding 2 loosens a guard against main, so the verifier can't call core-config-trust ready with them open; core-stamp-trust's T2 also edits lib/adapter.sh, so the order matters.
**Context:**
- Findings and repros above; review file `.agent/tmp/review-core-config-trust-s2-r2.md`.
- Each fix is a few lines and only tightens or restores 0.3.2 (requirements.md:118).
- Journal (S1 lesson): budget a second fix round plus a third guard review for any lib/adapter.sh change.
**Options:**
  A. A follow-up task (T13) fixes all three, with a new test file, then one more guard review — next night, before or alongside core-stamp-trust's lib/adapter.sh work. About 1.5 h of a night.
  B. Fix 1 and 2 only (the regressions); file 3 as a known gap in release notes. About 1 h.
  C. Defer: ship as is; kits with an echo/trap wrapper or a trap plus a late failure behave wrongly.
**Recommendation:** A, because 1 and 2 are regressions and 3 is the same small kit-info change T12 aimed at. Confidence: high.
  What would change it: release-0-4-0's date being fixed and the night full (then B). If it turns out wrong: the extra review finds nothing; cost is one review round.
**Timeline impact:** A: about 1.5 h on a later night. B: about 1 h. C: none now; a 0.4.x fix later.
