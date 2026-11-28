# Decisions — core-config-trust

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-config-trust`.

### D-1: tasks.md's five test-only tasks (T1, T3, T5, T7, T9) can't pass Hawthorne's per-task verify. Should each fold into the implementation id after it?   [blocks: S1 prep, T2, T4, T6, T8, T10]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by planner · **Decided:** 2026-11-26
**Answer (user):** Option A: fold each test-only id into the implementation id after it: five ids, T2, T8, T4, T6 and T10, each a test(Tn) commit then a feat(Tn) commit; tasks.md's folded lines are marked to match.
**Unblocked:** S1 prep, T2, T8
**Why it matters now:** Each test-only id commits a test that "fails until" the next id (tasks.md). Hawthorne runs a test-writer and then an implementer for every id, and records it done only after `agent-verify fast` passes on the ship branch (skills/hawthorne/SKILL.md, "The loop", steps 3-7). fast runs every `tests/test-*.sh` (tests/run.sh:7), so T1 parks and every later id parks behind it.
**Context:**
- core-install D-2, core-verify D-2 and capability-slots D-2: you chose "each id carries its own tests, then its code" each time. core-0.3.1 D-4 (pair branches) is still open, and works only with an interactive lead.
- fast takes about 30 min (journal, S4c: 1795 s), and a run does one task at a time.
**Options:**
  A. Fold: five ids, T2, T8, T4, T6 and T10. Each is a test-writer commit (`test(Tn)`) and then an implementer commit (`feat(Tn)`), with the odd id's test file and cases unchanged. That's five fast runs, and T4 and T6 become L.
  B. Keep ten ids, re-scoped so each carries its own tests and code. That's ten fast runs: about 10 h with the review, over the 8 h night.
  C. Keep tasks.md as written. T1 parks at its first verify.
  (Default if nobody decides: A, the plan as written.)
**Recommendation:** A, because it fits the night (about 7.3 h, plan.md "Night") and keeps tasks.md's ids for the code. Confidence: high.
  What would change it: a run that could verify a test id and its implementation together. If it turns out wrong: an L task retries. Splitting it then costs one more fast run.
**Timeline impact:** A: none. B: the check-in splits S1 into two nights, inside the 16 days. C: S1 fails, and is re-planned at the next check-in.

### D-2: May you edit the locked tests/test-kit-hooks-health.sh:76 so the hooks may call kit_config_file and kit_test_globs as well as kit_list_repos?   [blocks: T4, T6, T10]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by planner · **Decided:** 2026-11-26
**Answer (user):** Option A: tests/test-kit-hooks-health.sh:76 becomes grep -vxE 'ka_call (kit_list_repos|kit_config_file|kit_test_globs)' with its label updated, made in the same approved locked-test edit as campaign D-5 and D-6 and committed on main before S1. S1 exit 5's note names it as the one changed 0.3.2 test.
**Unblocked:** T4, T6, T10
**Why it matters now:** R1 and R16 have the hooks call both functions through `ka_call` (design §1, §3). The locked R41 check (tests/test-kit-hooks-health.sh:73-76) greps `hooks/kit-*.sh`, `lib/kit-common.sh`, `lib/kit-rules.sh` and the `lib/common.sh` functions they reach for `ka_call <name>`, and allows only `kit_list_repos`. T4's `ka_call kit_config_file` in `kc_trust` fails it, so tests/run.sh is red from T4 on.
**Context:**
- Campaign "Scope limits": a locked-test edit is yours, made at the check-in before the stage that needs it. `.agent/allow-test-edits` opens the lock (lib/kit-common.sh, `kit_test_edits_allowed`).
- S1 exit 5 and R25 say every 0.3.2 test passes "unchanged". This edit would be the one stated exception.
**Options:**
  A. Change line 76 to `grep -vxE 'ka_call (kit_list_repos|kit_config_file|kit_test_globs)'`, update its label, and commit it on main before S1. R41 still holds for every other function.
  B. Amend R1 and R16 so the hooks never call either function, and only the CLIs do. That drops exit criteria 2 and 4 for the hooks, and kits keep their own hook copies, which C-1 exists to end.
  (C. defer: T4, T6 and T10 park at their first fast, and T2 and T8 land.)
**Recommendation:** A, because it keeps R41's intent and only names the spec's two functions. Confidence: high.
  What would change it: wanting R41 kept word for word; then B. If it turns out wrong: revert one line.
**Timeline impact:** A: none, about 5 min at prep. B: none tonight, but 0.4.0 no longer unblocks the hooks deletions. C: C-1 and C-22 move to another night.

### D-3: From a linked worktree, should the kit's bash guard also ask about the main checkout's config files, which the frozen Hawthorne hooks read?   [blocks: S1 fix round]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by hawthorne · **Decided:** 2026-11-27
**Answer (user):** Option A, as Hawthorne decided it: confirmed by the user at the 2026-11-27 check-in.
**Unblocked:** S1 fix round
**Answer (Hawthorne, review in the morning):** Option A. Closes the per-path refusal gap the review reproduced (F2) inside the spec's own file list, and only tightens: the bash guard also primes the main checkout's config when it differs from the worktree's.
  To reverse: Revert the fix-round commit's lines in hooks/kit-guard-bash.sh that prime kc_main "$KS_ROOT", and delete the fix round's new test file for it. (cost: One small revert and a fast run; the F2 gap reopens in runs until the Hawthorne hooks prime themselves (option B).)
**Why it matters now:** plan.md "Needs attention 2" assumed `kit-guard-bash.sh` refuses first whenever `kit_config_file` refuses. That doesn't hold when only the main checkout's file is refused. Then the Hawthorne guard silently uses a fallback base, and a commit on the real base gets through.
**Context:**
- `hooks/kit-guard-bash.sh:38-41` primes `KS_CFG`/`KS_ROOT`, which is the worktree's `.kit/<conf>` in repo mode. `hooks/hawthorne-guard.sh:24` calls `base_branch "$main"`, which reads main's file. `lib/common.sh:161` treats `cfg_get`'s refusal (2) as "unset".
- Repro: `bash /tmp/claude-1000/review-r1/repro.sh`, section F2. Main's file gets exit 0 with a missing copy, the worktree's gets exit 1, and `BASE_BRANCH=develop`. Both hooks exit 0 on `git commit` on develop. With a crash for every path, the bash guard does refuse.
- Plan "Frozen here" covers `hooks/hawthorne-*.sh`.
**Options:**
  A. In `kit-guard-bash.sh`, also prime `kc_main "$KS_ROOT"` when it differs (as `kc_trust_prime_here` does). This only tightens, touches no frozen file, and costs one fork per main config file.
  B. Unfreeze both Hawthorne hooks so they prime and refuse themselves. This needs your approval and another guard review round (AGENTS.md).
  C. Defer: record it as a known gap for S2. Per-path refusals stay open in runs.
**Recommendation:** A, because it closes the gap inside the spec's file list. Confidence: medium.
  What would change it: wanting the Hawthorne hooks to be self-sufficient outside the kit's settings; then B. If it turns out wrong: the repro's F2 stays red.
**Timeline impact:** A: none (fix round). B: +1 guard review (about 1 h). C: none tonight.

### D-4: Should S1's fix round make lib/slots.sh read config through kit_config_file, even though design.md's file list leaves it out?   [blocks: S1 fix round, S1 exit 2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by hawthorne · **Decided:** 2026-11-27
**Answer (user):** Option A, as Hawthorne decided it: confirmed by the user at the 2026-11-27 check-in.
**Unblocked:** S1 fix round, S1 exit 2
**Answer (Hawthorne, review in the morning):** Option A. R1 already requires every repo config read to go through kit_config_file; ks__files in lib/slots.sh is about ten lines that only tighten, and lib/slots.sh isn't frozen.
  To reverse: Revert the fix-round commit's change to ks__files in lib/slots.sh and delete its new test file; note the gap in release-notes.md for S2. (cost: One small revert and a fast run; agent-verify e2e would again read live slot values on kits that approve config.)
**Why it matters now:** R1 covers every repo config read, but `ks__files` (`lib/slots.sh:29-47`) opens the live REPO_CONFIG files directly. `agent-verify e2e` takes its run/skip decision from them (`lib/verify/e2e.sh:42-45,64-67`). So an agent's live `E2E_FRAMEWORK=none` skips the e2e suite the approved copy configures, which is exactly the C-1 threat.
**Context:**
- Repro: `bash /tmp/claude-1000/review-r1/repro.sh`, section F1. With exit 0 and an approved copy holding `E2E_CMD`, the output is `e2e: none ()` and `VERIFY e2e: PASS (nothing to check)`. Exit 1 gives the same. `kit-info slots` shows the live value.
- requirements.md "What changes" doesn't list `lib/slots.sh`. Plan "Frozen here" doesn't freeze it, but does freeze `lib/verify/e2e.sh`.
**Options:**
  A. Fix now in `lib/slots.sh` only. `ks__files` asks `kc_trust <file> config` for each file: a refusal returns 2, and `KC_READ` replaces the path (empty: skip), keeping the label. A new test file covers it on both mocks.
  B. Defer to S2 and note it in release-notes. Kits that approve config can't rely on `agent-verify e2e` until then.
**Recommendation:** A, because R1 already requires it and the change is about 10 lines, which only tighten. Confidence: high.
  What would change it: a Delegation rule that forbids files outside the spec's list; then B.
  If it turns out wrong: the F1 repro stays red.
**Timeline impact:** A: about 45 min (test, fix, fast). B: none tonight, and S2 grows by one task.

### D-5: Should a follow-up night fix review round 2's items 1-3 (an exit while adapter.sh loads, and two kit-info health gaps), each with a new test and its own review?   [blocks: S2 T12 (campaign D-9 A), release-0-4-0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by reviewer · **Decided:** 2026-11-27
**Answer (user):** Option B: items 2 and 3 are fixed in bin/kit-info, and item 1 is fixed together with D-6's ka_has load-failure change, all in T12, tonight's first S2 task (campaign D-9 A).
**Unblocked:** nothing else
**Why it matters now:** S1 exit 6 asks that every confirmed finding be fixed with a test or filed as a brief. These three were confirmed by repro after the run's one fix round, so they're filed here, not fixed. All three are gaps in reporting or loading, not loosenings: a guard still refuses in the main checkout, and health FAILs there.
**Context:**
- Item 1, `lib/adapter.sh:200`. An `exit` at the top level of adapter.sh, while `ka_call` is loading it, is read as the function's answer: `exit 1` reads as "read nothing". The fix round's 99 covers only a source that returns nonzero. Repro: `bash /tmp/claude-1000/review-r2/c2.sh` (C1 lines). The reviewer's fix, `trap "exit 99" EXIT` around the source, is shown by `trapfix.sh`.
- Item 2, `bin/kit-info:341`. In a workspace, the linked-worktree probe tests the workspace root, not the repo, so health shows no FAIL while the test guard refuses there. Repro: `r2.sh` (W4).
- Item 3, `bin/kit-info:315`. Since D-3 A, the bash guard in a worktree refuses on the main checkout's config, but health run from that worktree doesn't check main's file (R6). Repro: `c2.sh` (C3 lines).
**Options:**
  A. Fix all three in one task on a later night (or S2's first hour), with a new test file and a guard review round. About 1.5 h.
  B. Fix items 2 and 3 only (`bin/kit-info`, not on the hook path), and fold item 1 into the D-6 work below, since both change how `ka_call` and `ka_has` load adapter.sh.
  C. Defer to release-0-4-0 and list them in release-notes.md as known gaps.
**Recommendation:** B, because items 1 and 4 change the same load path and are cheaper reviewed together. Confidence: medium.
  What would change it: S2's night being full; then C for item 1. If it turns out wrong: c2.sh and r2.sh stay red, which is how we'd notice.
**Timeline impact:** A: about 1.5 h on some night. B: about 45 min, plus item 1 inside D-6's hour. C: none now, and 0.4.0 ships with three known gaps.



### D-6: When a kit's adapter.sh fails to load before it defines kit_config_file or kit_test_globs, should the core refuse rather than treat them as undefined?   [blocks: S2 T12 (campaign D-9 A), release-0-4-0 notes]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by reviewer · **Decided:** 2026-11-27
**Answer (user):** Option A: ka_has records a failed source of adapter.sh, and a name the file's text defines as a function counts as defined, so ka_call returns 99, the caller refuses and kit-info health FAILs 'adapter.sh doesn't load'. Kits whose file doesn't name the function keep R7. In T12 (campaign D-9 A).
**Unblocked:** S2 T12 (campaign D-9 A), release-0-4-0 notes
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
  What would change it: if kits must never be grepped, then B. If it turns out wrong: c1.sh stays red.
**Timeline impact:** A: about 1 h plus a guard review round (AGENTS.md). B: the same, plus a MIGRATION line. C: none.


### D-7: Should ka_call keep an adapter.sh's own top-level EXIT trap after a clean load, as 0.3.2 did?            [blocks: T12 fix round]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by hawthorne · **Decided:** 2026-11-27
**Answer (user):** A, confirmed by the user at the 2026-11-27 check-in (decided overnight by hawthorne).
**Unblocked:** T12 fix round
**Answer (Hawthorne, review in the morning):** Option A. restores 0.3.2's behaviour for a kit that loads cleanly (R7) at the cost of one line, with failed loads still caught by the completion line and ka_call's 99
  To reverse: in lib/adapter.sh, put back the unconditional `trap - EXIT` after the source in ka_call's body, and drop the new test case for the kit's EXIT trap in a new test file (cost: one line plus a new test file; kits with a top-level EXIT trap would lose their cleanup again)
**Why it matters now:** T12's `trap - EXIT` (lib/adapter.sh:201) clears the kit's cleanup trap, so a kit that loads fine behaves differently from 0.3.2. The plan fixes only tightening findings without asking, and this one restores behaviour instead.
**Context:**
- Repro: `bash /tmp/claude-1000/review-s2/s2.sh` T1. The base (ef65021) runs the kit's trap after the function; the branch drops it. Source: .agent/tmp/review-core-config-trust-s2.md, sixth confirmed finding.
- The trap exists for round 2's C1 (D-5 B). The completion-line fix in the review's fourth finding catches a failed load without relying on owning the trap.
- No mock kit sets an EXIT trap (read, not run).
- R7: every 0.3.2 behaviour holds for a kit that loads fine.
**Options:**
  A. Clear the trap only while it is still the core's (`trap -p EXIT` check). Restores 0.3.2 for a clean load; a failed load is still caught by the completion line and ka_call's 99. Cost: one line.
  B. Keep clearing it, and add a MIGRATION.md line that a top-level EXIT trap no longer runs.
  C. Defer: ship as is. Kits with a top-level EXIT trap lose their cleanup silently.
**Recommendation:** A, because it costs nothing and keeps a clean load identical to 0.3.2 (R7). Confidence: medium.
  What would change it: a kit's EXIT trap that rewrites the function's exit code being judged a risk (then B). If it turns out wrong: the s2 review's T1 repro stays red; undo is one line.
**Timeline impact:** A: minutes, inside the fix round. B: the same plus a doc line. C: none.

### D-8: Should a follow-up fix round fix the S2 guard review's findings 1-3 before core-config-trust ships?            [blocks: release-0-4-0, core-config-trust ready]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by hawthorne-reviewer · **Decided:** 2026-11-27
**Answer (user):** A: core-config-trust T13 fixes the S2 guard review's findings 1-3 with a new test file, then one more guard review; it runs in S2b (campaign D-10 A). Decided at the 2026-11-27 check-in.
**Unblocked:** release-0-4-0, core-config-trust ready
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

### D-9: Should another fix round close the S2b fix-round review's findings 1-3 before core-config-trust ships?            [blocks: release-0-4-0, core-config-trust ready, S3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by moab-checkin · **Decided:** 2026-11-27
**Answer (user):** A: T14 fixes S2b r2 findings 1-3 with a new test file (detect a lost race with a KA__LISTED sentinel, KA_UNREAD=1 so ka_call returns 99; state changes kept in the probe child, fix5's trap handling; the nested kc_find_root health check), then one more guard review with Codex. Runs in S2c (campaign D-11 A). Decided at the 2026-11-27 check-in.
**Unblocked:** release-0-4-0, core-config-trust ready, S3
**Why it matters now:** finding 1 fails open against main and findings 2-3 are regressions the fix round added, so the verifier can't call core-config-trust ready; S3 cuts release 0.4.0 from this code.
**Context:**
- Findings and repros: docs/proposals/core-config-trust-review-s2b-r2.md (on ship/core-0-4-0-s2b-core-config-trust); `.agent/tmp/review-core-config-trust-s2b-r2.md`.
- The reviewer's fix5 shape passes every config-trust test file on a scratch core (not yet reviewed).
- Journal (S1, S2 lessons): each lib/adapter.sh round has found new shapes; budget a fix round plus a guard review.
**Options:**
  A. Another task (T14) fixes 1-3 with a new test file (fix5 plus the KA__LISTED sentinel and the extra health check), then one more guard review with Codex. About 1.5-2 h of a night.
  B. Fix 2 and 3 only (the fix round's own regressions, by moving the state changes back into the probe), and file 1 as a known gap like main's `declare()` class. About 1 h.
  C. Defer: ship as is, with 1-3 open.
**Recommendation:** A, because 1 fails open on the guard path and the fix shapes already exist. Confidence: medium (each round so far found new spellings).
  What would change it: the 0.4.0 date being fixed and no night spare (then B). If it turns out wrong: the next review finds more spellings; cost is one more round.
**Timeline impact:** A: about 2 h on a later night (S3 moves or shares a night). B: about 1 h. C: none now; a 0.4.x fix later.

### D-10: Should another fix round close the S2c fix-round review's finding 1 (and correct the docs, 2-3) before core-config-trust ships?            [blocks: release-0-4-0, core-config-trust ready, S3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by moab-checkin · **Decided:** 2026-11-28
**Answer (user):** A: core-config-trust T15 in S2d (campaign D-13 A) applies the reviewer's fixD (`unset KA__OK` first in KA_CHILD_PRE; 99 when it is set after the source) with a new test file, corrects ADAPTER.md and the release notes for findings 2 and 3, and names the residual D2, D4 and D5; then one guard review with Codex. Decided at S2c's check-in, 2026-11-27.
**Unblocked:** release-0-4-0, core-config-trust ready, S3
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

### D-11: Ship T15 + fE in 0.4.0 with the two shapes that are looser than main (S1-S4, W7a) as 0.4.1 limits, or rethink T15's KA__OK approach first?            [blocks: core-config-trust ready, S2d exits 3 and 6, release-0-4-0]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-28 by moab-checkin · **Decided:** 2026-11-28
**Answer (user):** A: S2d's core-config-trust merges into 0.4.0 with S1-S4 and W7a as documented 0.4.1 known limits (ADAPTER.md Known limits; release-notes round 7). Before the PR, the check-in corrected the verifier's two docs over-claims on the ship branch: W7a answers 0 with no output (not its function's answer), and a `declare -r KA__OK` with no value plus an exit-0 EXIT trap answers 0 with no output, as on main, where 0.3.2 runs the function (both rerun from p8 and p10 at the check-in). The W7a test-floor brief is settled as its option A (the locked test floors at HEAD's verdict). The procfs check in the locked tests/test-config-trusted-review-s2d.sh waits for 0.4.1. Decided at S2d's check-in, 2026-11-28.
**Unblocked:** core-config-trust ready, S2d exits 3 and 6, release-0-4-0
**Why it matters now:** S3 cuts 0.4.0 from main. Under campaign D-13 A the run can't accept something looser than main. Guessed wrong, either 0.4.0 ships a test-guard gap main doesn't have, or main's KA__OK fail-opens stay open.
**Context:**
- Verifier rerun of HEAD 4a2dd3b against main 977ec83 (p4, p6-p10, g2, g4; `.agent/evidence/ship/core-0-4-0-s2d-core-config-trust.md`, "Tighter and looser"): about 20 rows go from answering to 99, an exported KA__OK (E1, CX1, W6, CE1) and a kit's own KA__OK (K1-K6, W1-W5d, CE2, F1, F3).
- Looser than main: S1-S4 and W7a, where the test guard allows src/app.sh that main blocks (g4: main 2, HEAD 0). S5 and S6 only in ka_call. The bash guard refuses every one.
- Each needs a kit that writes the reserved KA__OK and also keeps a pass-through `builtin()`/`unset()` alive, or tells the probe from the call. Main is open in kind: Wm3 gives 0 with no output on main too.
- `kit_test_globs` only adds globs, so the loss is a kit's extra test globs (inferred, not tested).
- The W7a test-floor brief (docs/proposals/core-config-trust-review-s2d.md) follows: its locked test already floors at HEAD's verdict.
**Options:**
  A. Accept: merge as it is, both shapes in ADAPTER.md Known limits; 0.4.1 tries the r1 review's tightening and a call-side fix.
  B. Revert T15 + fE: main's 20 fail-open rows come back. About 1 h plus a review.
  C. Hold config-trust out of 0.4.0 for a call-side design nobody has made yet: at least a night.
**Recommendation:** A. The rows it closes include ones an honest kit or environment hits; the rows it opens need a kit written to defeat the core. Confidence: medium.
  What would change it: treating the test-file guard as a boundary against hostile kits.
  If it turns out wrong: a later review or kit report shows it; closing it needs a new test file.
**Timeline impact:** A: none. B: about 1 h before S3. C: config-trust misses 0.4.0, or S3 slips a night.
