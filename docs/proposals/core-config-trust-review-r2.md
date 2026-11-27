# core-config-trust: review round 2 findings left open (Hawthorne run 20261126T233413Z, S1)

Round 1 (5 confirmed findings) was fixed with a test (`tests/test-config-trusted-review-r1.sh`) and reviewed again,
as S1 exit 6 asks. Round 2 found four low-severity gaps the fixes don't reach yet, and nothing that loosens or fails
open. A run sends findings back to an implementer only once, and items 1 and 4 touch `lib/adapter.sh`, which would
need a third guard review round (AGENTS.md). So these are filed here, unfixed, for the lead to file at the check-in
with `kit-status decision add core-config-trust --file <brief> --by reviewer`. Full findings:
`.agent/tmp/review-core-config-trust-r2.md` (main checkout, untracked). Repros: `/tmp/claude-1000/review-r2/`
(scratch, may be gone after a reboot).

---

### D-<n>: Should a follow-up night fix review round 2's items 1-3 (an exit while adapter.sh loads, and two kit-info health gaps), each with a new test and its own review?   [blocks: S1 exit 6, release-0-4-0]  [reversible: yes]
**Why it matters now:** S1 exit 6 asks that every confirmed finding be fixed with a test or filed as a brief. These three were confirmed by repro after the run's one fix round, so they're filed here, not fixed. All three are gaps in reporting or loading, not loosenings: a guard still refuses in the main checkout, and health FAILs there.
**Context:**
- Item 1, `lib/adapter.sh:200`. An `exit` at the top level of adapter.sh, while `ka_call` is loading it, is read as the function's answer: `exit 1` reads as "read nothing". The fix round's 99 covers only a source that returns nonzero. Repro: `bash /tmp/claude-1000/review-r2/c2.sh` (C1 lines). The reviewer's fix, `trap "exit 99" EXIT` around the source, is shown by `trapfix.sh`.
- Item 2, `bin/kit-info:341`. In a workspace, the linked-worktree probe tests the workspace root, not the repo, so health shows no FAIL while the test guard refuses there. Repro: `r2.sh` (W4).
- Item 3, `bin/kit-info:315`. Since D-3 A, the bash guard in a worktree refuses on the main checkout's config, but health run from that worktree doesn't check main's file (R6). Repro: `c2.sh` (C3 lines).
**Options:**
  A. Fix all three in one task on a later night (or S2's first hour), with a new test file and a guard review round. About 1.5 h.
  B. Fix items 2 and 3 only (`bin/kit-info`, not on the hook path), and fold item 1 into the D-<n+1> work below, since both change how `ka_call` and `ka_has` load adapter.sh.
  C. Defer to release-0-4-0 and list them in release-notes.md as known gaps.
**Recommendation:** B, because items 1 and 4 change the same load path and are cheaper reviewed together. Confidence: medium.
  What would change it: S2's night being full; then C for item 1. If wrong: c2.sh and r2.sh stay red, which is how we'd notice.
**Timeline impact:** A: about 1.5 h on some night. B: about 45 min, plus item 1 inside D-<n+1>'s hour. C: none now, and 0.4.0 ships with three known gaps.

---

### D-<n+1>: When a kit's adapter.sh fails to load before it defines kit_config_file or kit_test_globs, should the core refuse rather than treat them as undefined?   [blocks: S1 exit (F5 class), release-0-4-0 notes]  [reversible: yes]
**Why it matters now:** `ka_has` (lib/adapter.sh:188-195) probes with `source …; declare -F` and ignores the source's status. If adapter.sh stops loading above the two functions (a syntax error, a top-level `return`), they read as undefined. The guards then read every live config file and add no kit test globs, with no error shown.
**Context:**
- Repro: `bash /tmp/claude-1000/review-r2/c1.sh`. With `fi` or `return 1` above the two functions, the bash guard and the test guard both exit 0. When the file loads cleanly (the control), both refuse.
- R7 (requirements.md:52) says "WHEN adapter.sh doesn't define kit_config_file" the core reads every file as 0.3.2 does. It doesn't say whether a file that never finishes loading "defines" the function.
- Round 1's F5 and the fix round only cover failures after the functions are defined.
**Options:**
  A. In `ka_has`, record a failed source. A name that appears as a function definition in adapter.sh's text then counts as defined, so `ka_call` returns 99 and the caller refuses. Health FAILs "adapter.sh doesn't load". This tightens only kits whose file names the function.
  B. Treat every function as defined when the source fails. This is stricter, but it changes R7 for kits with no kit_config_file whose last line is falsy.
  C. Defer: document it in ADAPTER.md as the kit author's responsibility.
**Recommendation:** A, because it tightens only kits that meant to define the function and keeps R7 for the rest. Confidence: medium.
  What would change it: if kits must never be grepped, then B. If wrong: c1.sh stays red.
**Timeline impact:** A: about 1 h plus a guard review round (AGENTS.md). B: the same, plus a MIGRATION line. C: none.

---

Also out of scope, for the release-0-4-0 check-in (round 1): `lib/stacks/py.sh:103` `py_base_ref` and
`tools/kit-enable.sh` still try only `main` and `master`, ignoring `BASE_BRANCH_FALLBACKS`.
Coverage note (round 2): D-4 A's F1 slots fix is tested on the web mock only; the reviewer checked the workspace
mock by repro (`r2.sh` W1, W2), and it holds.
