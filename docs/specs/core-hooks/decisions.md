# Decisions — core-hooks

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-hooks`.

### D-1: shellcheck now runs, and fails on main in two files S1 may not change. Who fixes them, and when?   [blocks: S1 preflight; every core-hooks and user-steps task's verify; S1 exit criterion 1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by web-planner · **Decided:** 2026-11-14
**Answer (user):** A: the lead fixes the three findings on main now, interactively, the user reviews the diff; committed separately from docs/.
**Unblocked:** S1, preflight;, every, core-hooks, and, user-steps, task's, verify;, S1, exit, criterion, 1
**Why it matters now:** `tests/run.sh` fails on main today, so Hawthorne's preflight (verify on the base, `lib/hawthorne/run.sh:193`) refuses S1, and no task's `agent-verify fast` can pass. The night can't fix it: the spec forbids changing `lib/hawthorne/` (except R31b) and `lib/moab/`.
**Context:**
- shellcheck was installed at 22:51 on 2026-11-14 (dpkg). The last `agent-verify fast` (04:40) printed "shellcheck isn't on PATH: NOT RUN".
- Planner run of `tests/run.sh` on main: 5 pass, 1 fail, the shellcheck step. Three findings: `lib/hawthorne/session.sh:114` SC2002 (useless cat); `lib/moab/campaign.sh:37` SC2120 and `:216` SC2119 (`mb_ts` takes an argument nobody passes).
- core-hooks requirements "Must not change"; campaign.md Must park: changes to Hawthorne or Moab.
**Options:**
  A. Before prep, you fix the three on main yourself, or approve an interactive edit: about 3 lines, no behaviour change, with `tests/run.sh` green afterwards. Mind the missing-file case at session.sh:114: the line must still give 0 when `gate.log` doesn't exist.
  B. Approve a T0 task tonight for exactly those lines. That widens "the only change to lib/hawthorne/".
  C. Defer: S1 doesn't start.
**Recommendation:** A, because it's tiny, it touches files outside the night's scope, and preflight needs main green. Confidence: high.
  What would change it: if you'd rather not touch main before the run, then B. If it turns out wrong: the existing tests catch a behaviour change; revert the commit.
**Timeline impact:** A: about 10 minutes before prep. B: one more task in S1. C: S1 slips a night.

### D-2: kit_changed_source swallows two git failures that a line-52 fix can't see. Does T10 stay as planned tonight, with the gap left for a follow-up task?            [blocks: none for T10; a later stage]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-15 by hawthorne · **Decided:** 2026-11-15 · **Decided:** 2026-11-15
**Answer (user):** A, confirmed by the user at the 2026-11-15 afternoon check-in: T10 stayed as planned, and the gap is core-hooks T11 (core-workflow D-19: A), run in the daytime with /web-ship (D-20: C).
**Unblocked:** for, T10;, a, later, stage
**Answer (Hawthorne, review in the morning):** Option A. T10 stays inside its approved ownership; the gap needs its own task and tests, which the user schedules.
  To reverse: At the check-in, choose B instead: add the kit-common.sh lines to a task's owns (T10 retry or a new task) and its tests. (cost: None to undo; the follow-up task is the same work either way.)
**Unblocked:** for, T10;, a, later, stage
**Why it matters now:** T10's test-writer found that two paths inside `kit_changed_source` drop git errors themselves, so even with the line-52 fix in `hooks/kit-require-verify.sh` the Stop gate returns an empty list and exits 0 on them. R33 doesn't fully hold until those are fixed, and T10 doesn't own that file (plan.md T10 `owns`).
**Context:** (read from code by the test-writer, not run: the worktree isolation check refused the probe)
- `lib/kit-common.sh:76`: the workspace-root branch ends with `return 0`, and its loops read process substitutions, so a failing repo is never reported. That's a Stop at a workspace root.
- `lib/kit-common.sh:59-63`: a failing `git status` is dropped; it only surfaces when the later `git diff` fails too, and that call is skipped on the base branch.
- The new test covers only a `git diff` failure on a branch.
**Options:**
  A. Keep T10 as planned (line 52 only). A follow-up task, scheduled by the user at the check-in, owns `kc_repo_changed`/`kit_changed_source` status propagation plus tests for the workspace root and a status-only failure. Cost: one small task (S) on a later night; the gap stays until then.
  B. Widen T10 tonight to own those lines. T10 grows to M and crosses its approved ownership.
**Recommendation:** A, because T10 stays inside what was approved and the gap gets its own tests. Confidence: medium.
  What would change it: the user wanting S1b to close R33 completely before core-hooks ships. If it turns out wrong: a later night does it, small cost.
**Timeline impact:** A: one S task in a later stage. B: S1b runs longer tonight.

### D-3: Should the run guard keep refusing tools whose `-c` runs a script (`script -c`, `su -c`, `flock -c`, `strace -c`) on an action script?            [blocks: none; can take the default]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-15 by web-reviewer · **Decided:** 2026-11-15
**Answer (user):** A: accept, as R31b says. Only a shell's own -c counts in the run guard's action-script entry. Chosen by the user on 2026-11-15.
**Unblocked:** none;, can, take, the, default
**Why it matters now:** T11 (c) made the run guard's action-script entry count only a shell's `-c`, as D-19 chose. Besides the reads (`ls -lc`, `wc -c`), that lets through four commands that do run the script (exit 2 at c7e05cf, 0 now).
**Context:**
- R31b and core-workflow D-19 say "only a shell's own -c counts". Repro: `.agent/review/ship/core-hooks/repro-f3-beyond-reads.sh`; decision diff: `decision-diff.out` (108 rows, 9 commands, all from T11 (c)).
- The kit's shell guard never refused these (0 at c7e05cf and HEAD), and it runs inside a run too. `su` needs a password, so it fails unattended anyway.
**Options:**
  A. Accept, as R31b says. No work.
  B. Add `(script|su|flock[[:space:]]+[^[:space:]]+|strace)[[:space:]]+-[a-z]*c[[:space:]]+` to the entry's command positions and to the shell guard: about 2 lines and 8 test cases.
  C. Defer: A in effect.
**Recommendation:** A, because these are unlikely by accident, and the guards are a tripwire for accidents, not a boundary. Confidence: medium.
  What would change it: a run's log showing an agent reaching for `script -c`. If it turns out wrong: the morning report shows the script ran; B is cheap.
**Timeline impact:** A, C none; B a small part of the current fix round.

### D-4: Hawthorne's forbidden list misses an indented command (` git push`). Fix `HW_C` in this fix round, though it changes what every run may never do?            [blocks: core-hooks hand-off]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-15 by web-reviewer · **Decided:** 2026-11-15
**Answer (user):** A: fix it now, in the T12 review-fix round. `HW_C` in lib/hawthorne/policy.sh allows whitespace after `^` (one line, only tightening), with cases on both sides in tests/test-kit-guard-forms.sh, and tests/test-contract.sh and tests/test-moab.sh passing unchanged. This widens campaign.md's one approved change to what a run may never do. Chosen by the user on 2026-11-15.
**Unblocked:** core-hooks, hand-off
**Why it matters now:** the S1b re-review found that `HW_C` (`lib/hawthorne/policy.sh:9`) allows no whitespace after `^`. So in a run, ` git push` or an indented `git push` line inside an `if` body exits 0, while `git push` exits 2. Every core forbidden entry has the same gap. It predates this campaign.
**Context:**
- Repro: `.agent/review/ship/core-hooks/repro-hwc-indent.sh <core>`, 3 FAILs at c7e05cf and at HEAD.
- campaign.md's scope limits: "No behaviour change to Hawthorne"; must-park: "any change to … what a run may never do, apart from D-3's one entry". So only you can widen it.
- The fix only tightens: `(^|…)` becomes `(^[[:space:]]*|…)`. AGENTS.md wants a case on both sides in `tests/test-contract.sh`, which D-1 locks. T9 put its cases in a new file under D-1, and this would too.
- The end-of-run ref checks and the sandbox's network rules still catch a push the guard misses (policy.sh:4-5).
**Options:**
  A. Fix it now, in the same fix round as the T12 findings: one line in `HW_C`, cases on both sides in `tests/test-kit-guard-forms.sh`, and `test-contract.sh` and `test-moab.sh` passing unchanged.
  B. A separate small spec after the campaign, with the `test-contract.sh` cases added by you.
  C. Defer: the gap stays, with the ref checks behind it.
**Recommendation:** A, because it only tightens, the fix is one line, and each night this campaign runs is a run it protects. Confidence: medium.
  What would change it: wanting Hawthorne untouched until the campaign closes. If it turns out wrong: a false block in a run parks a task and shows in the morning report; reverting is one line.
**Timeline impact:** A about 10 minutes in the current round; B and C none now.

### D-5: The run guard can't see `cd <dir>` and the action script on separate lines. Change `hw_forbidden` for that one entry, or accept the gap?            [blocks: core-hooks T12 fix round, hand-off]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-15 by lead · **Decided:** 2026-11-15
**Answer (user):** A: narrow. `hw_forbidden` also tests the action-script entry, and only that entry, against the command with newlines folded to `;`. Every other entry keeps line-by-line matching; test-contract.sh and test-moab.sh pass unchanged. Chosen by the user on 2026-11-15.
**Unblocked:** core-hooks, T12, fix, round, hand-off
**Why it matters now:** the fix round's `tests/test-kit-guard-forms.sh` is 416/426. The 10 failures are the run guard and `kit-info forbidden` on `cd .agent/actions`⏎`bash 01-x.sh`; the shell guard blocks it. `agent-verify fast` is red until this is settled.
**Context:**
- `hw_forbidden` (`lib/hawthorne/policy.sh:101-112`) tests each entry against each line alone, so no entry sees both lines. It is outside T12's owned lines and is Hawthorne's matching for every entry (D-4 approved only `HW_C`'s `^`).
- Matching every entry against the whole command, the implementer's first idea, adds false positives: bash's `=~` lets `[^;&|]*` cross newlines, so `echo hi > out.txt`⏎`cat .kit/verify.env` would hit the protected-files entry (inferred from the ERE, not run).
- The kit's shell guard also runs inside a run once kits register the core hooks (core-install), and blocks the two-line form.
**Options:**
  A. Narrow: `hw_forbidden` also tests the action-script entry alone against the command with newlines folded to `;`. About 4 lines; one extra match per call; test-contract and test-moab must pass unchanged.
  B. Accept the gap in the run guard, say so in R31b, and change the 10 checks to pin it as a known limit (a test change, yours to allow).
**Recommendation:** A, because the two guards then agree and the change can't touch the other entries. Confidence: medium.
  What would change it: wanting `hw_forbidden` itself unchanged this campaign. If it turns out wrong: a false block parks a task and shows in the morning report; one revert.
**Timeline impact:** A about 30 minutes (fix, fast, re-review); B about 15.

### D-6: The fix round's cd-form cut lets a few spellings through (N1-N3) and over-blocks one (N4). Another round now, or ship and fix them in a later night?            [blocks: core-hooks hand-off, S2a tonight]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-15 by lead · **Decided:** 2026-11-15
**Answer (user):** A: ship core-hooks now with N1-N4 recorded as known in the evidence (none loosens against main); a core-hooks T13 fixes them in S2c, the lightest night. Chosen by the user on 2026-11-15.
**Unblocked:** core-hooks, hand-off, S2a, tonight
**Why it matters now:** S2a starts from main after you merge core-hooks (D-20: C). Another fix round is about an hour more, plus its re-review. Web-ship's one re-review is spent.
**Context:**
- `.agent/review/ship/core-hooks.md` (round 2): every round-1 finding is closed, there's no shell-guard loosening against c7e05cf, and hook cost is unchanged. `repro-round2.sh`: 26 FAILs at 1fbf054.
- N1/N2: `cd <dir> && echo $(date) && bash 01-x.sh` and `cd <dir> && cd sub && bash 01-x.sh` pass. They were refused at 2040097 but allowed on main (c7e05cf), so against main nothing loosens.
- N3: `cd <dir> && (bash 01-x.sh)` passes the run guard, and `{ …; }` passes both. N4: `bash -c ls` from inside ACTIONS_DIR refuses (was 0).
- Two rounds have each surfaced new spellings; the guards are a tripwire (R31a), and no kit runs the shell guard before S4.
- S2c is the lightest night (about 3.6h, core-verify D-3).
**Options:**
  A. Ship now with N1-N4 recorded in the evidence; core-hooks T13 fixes them in S2c.
  B. One more round now (about 15 lines plus tests), re-checked with `repro-round2.sh` and the decision diff only.
  C. Revert only the cut and ship: N1/N2 close, and G3's over-blocks return.
**Recommendation:** A, because main gains strictly, tonight stays on plan, and T13 has room. Confidence: medium.
  What would change it: wanting core-hooks fully closed before S2a builds on it. If it turns out wrong: S2a doesn't read these rules, so nothing reworks.
**Timeline impact:** A none (S2c +about 40 min); B about 1h today, S2a possibly later tonight; C about 20 min.

### D-7: T13 is on main and lets about 20 `bash -c` spellings and 4 conditional bare-cd forms run an action script that main refused before T13. A small follow-up task now, revert N4, or record them?            [blocks: core-hooks hand-off (review verdict)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-17 by web-reviewer · **Decided:** 2026-11-17
**Answer (user):** A: follow-up task T14 in the shape of fix-sketch.pl (refuse -c code unless it is a plain word, after skipping options; narrower bare-cd cut without \)), with a new test file and a re-review. Decided by the user at the 2026-11-17 check-in.
**Unblocked:** core-hooks, hand-off, (review, verdict)
**Why it matters now:** the review can't say `approve`: T13's risk line ("nothing passes that main ... refused") no longer holds on main (19165ec).
**Context:**
- `.agent/review/ship/core-workflow-s2c-core-hooks/repro-rereview.sh`: 50 FAILs on HEAD; pre-T13 core (fdf621c) refused every one. Each runs the script in real bash, e.g. `cd .agent/actions && bash -c exec\ ./01-x.sh`, `bash -c -- ./01-x.sh`, `true || cd; bash 01-x.sh`.
- 9ac1151 fixed L1-L3/D1 as asked; it lists code that runs a script, and round 3 has shown that lists miss spellings.
- `fix-sketch.pl` (only refuse `-c` code that isn't a plain word; narrower bare-cd cut): 0 FAILs, every guard suite passes, so no locked test changes.
- D-6: the guards are a tripwire (R31a).
**Options:**
  A. Follow-up task T14 using fix-sketch.pl's shape, with a new test file: about 3 lines of code and 100 of test, plus a re-review.
  B. Revert N4 (`kx`/`hw_kx` back to main's): breaks locked N4 controls in test-kit-guard-round2/3.sh; cut fix still needed.
  C. Record as known limits and fix later. Main stays looser than before T13.
**Recommendation:** A. It's small, keeps N4, and follows the plan's rule. Confidence: medium. What would change it: a fifth round finding new spellings, which would point to B. If it turns out wrong: the next probe shows it, and undoing it costs about an hour.
**Timeline impact:** A: about 1h in the next night. B: about 30 min, plus a decision to change a locked test. C: none now.

### D-8: Stack core-hooks' S2e stage branch on core-verify's S2e branch, so T14's verify can pass?            [blocks: core-hooks T14]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-17 by hawthorne · **Decided:** 2026-11-17 · **Decided:** 2026-11-17
**Answer (user):** Kept (user, 2026-11-17 check-in): option A stands; both S2e branches are merged into main together.
**Unblocked:** core-hooks, T14
**Answer (Hawthorne, review in the morning):** Option A. the stage branch lacks py.sh, so its own test suite fails whatever T14 does; stacking on core-verify S2e makes it whole, as S1 did.
  To reverse: recreate ship/core-workflow-s2e-core-hooks from ship/core-workflow-s2d-core-verify and cherry-pick T14's test and fix commits. (cost: about ten minutes of git, plus one agent-verify fast run (about 16 minutes).)
**Unblocked:** core-hooks, T14
**Why it matters now:** `ship/core-workflow-s2e-core-hooks` was cut from `ship/core-workflow-s2d-core-verify`, which has T9's test (`tests/test-verify-py.sh`) but not `lib/stacks/py.sh`. On it, that test fails 113 of 163, so `agent-verify fast` (T14's verify) fails whatever T14 does, and T14 would park on retries for a reason that isn't its own.
**Context:** run file 20261117T063141Z gives both S2e specs `from: ship/core-workflow-s2d-core-verify`. `ship/core-workflow-s2e-core-verify` now has T9, T10, T22, T23 and the review fixes, with `VERIFY full: PASS (6 steps)`. In S1 the lead stacked core-hooks on user-steps for the same kind of reason (user-steps D-4, campaign journal 2026-11-15T00:39). core-hooks T14 owns only `hooks/kit-guard-bash.sh` and `lib/hawthorne/policy.sh` (hw_kx), plus a new test, and core-verify S2e touches neither.
**Options:**
  A. Merge `ship/core-workflow-s2e-core-verify` into `ship/core-workflow-s2e-core-hooks` (`git merge --no-ff`), then run T14 there. Morning merge order: core-verify's stage branch first, then core-hooks'. Local only.
  B. Merge only the py.sh commits into the core-hooks stage branch. Smaller, but it carries half of core-verify's work without its tests and review fixes.
  C. Park T14: nothing about core-hooks moves tonight.
**Recommendation:** A, because it makes the branch's test suite whole and matches the S1 precedent. Confidence: high.
  What would change it: the user wanting core-hooks to merge to main before core-verify. If it turns out wrong: the morning merge of core-hooks would bring core-verify's S2e commits with it; the cost to undo is recreating the core-hooks stage branch from the S2d base and cherry-picking T14's two commits.
**Timeline impact:** A: none. B: none. C: core-hooks T14 and S2e exits 5 and 6 slip a night.

### D-9: N4 lets `cd <dir> && bash -c ls` run an action script once the same command sets BASH_ENV. Keep N4 (fix-sketch5, record the residual) or revert N4?            [blocks: core-hooks T15, hand-off]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-17 by web-reviewer · **Decided:** 2026-11-17
**Answer (user):** A: keep N4. fix-sketch5 is already on main (08189b7), so T15 is: record the 4 BASH_ENV spellings (declare -x, read, escaped name, quoted name) as a known limit, reword T14's risk line, add a new test file pinning the residual, and get a Codex re-review of T13+T14+the round-4 fix. Chosen by the user at the 2026-11-17 check-in, after a Codex second opinion that also picked A.
**Unblocked:** core-hooks, T15, hand-off
**Why it matters now:** T14's risk line ("only the 44 N4 rows loosen") fails, and while N4 stands no text rule can make it hold. T15's shape depends on the answer.
**Context:**
- Round 4 found 37 new spellings in 6 families. repro-round4.sh: 58 FAILs on HEAD and on 19165ec; fdf621c refuses every one.
- D-7's brief: "a fifth round finding new spellings… would point to B".
- fix-sketch5.pl makes `-c` code an allowlist (one bare word that ends the command). It closes F1-F6 and needs no locked-test change.
- Tonight (S2e) the run applied fix-sketch5 once as a review fix (tightens only, all guard suites unchanged); B would still revert its `-c` part.
- probe-resid-fix.out: 4 BASH_ENV spellings (`declare -x`, `read`, escaped name) still pass on the fix copy. fdf621c let `export BASH_ENV=…; bash -c ls` through without a cd. D-6: the guards are a tripwire.
**Options:**
  A. T15 = fix-sketch5 plus a new test file. Record the BASH_ENV residual as a known limit and reword T14's risk line. About 1h.
  B. Revert N4's `-c` handling to fdf621c's and keep fix-sketch5's cut part. Needs the user to unlock N4 controls in round2/3/4 (D-1). `cd <dir> && bash -c ls` refuses again. About 1h.
  C. Defer: HEAD keeps F1-F6 open.
**Recommendation:** A. The rounds kept finding spellings because the rule listed bad code. A makes the rule an allowlist, and the only gap left is the environment, which fdf621c left open too. Confidence: medium. What would change it: the user wanting "tightens only" to hold literally (then B). If it turns out wrong: a probe shows it; about 1h to undo.
**Timeline impact:** A or B: about 1h next night plus a re-review. C: none now.


### D-10: N4's bare `-c` word also runs an action script through PATH, an exported function or a file it reads, which fdf621c refused. Widen the known limit to that class, or revert N4?            [blocks: core-hooks T15 (c), hand-off]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-18 by hawthorne · **Decided:** 2026-11-18
**Answer (user):** A. Widen R31a's known limit to what N4's bare word reaches through the environment or files (BASH_ENV/ENV, PATH with `.` or an empty entry, exported functions, build files such as a Makefile); pin the R5-4 rows in tests/test-kit-guard-round8.sh; reword T14's risk line. Runs in S2g as core-hooks T15 (d) (core-workflow D-26: A).
**Unblocked:** core-hooks, T15, (c), hand-off
**Why it matters now:** T15's risk line ("N4 plus the recorded BASH_ENV residual, and nothing else") fails on repro-round5.sh's R5-4 rows. No text rule closes them while a bare word passes, since `ls() {…}; export -f ls; cd <dir> && bash -c ls` is N4's own row.
**Context:**
- R5-4 rows (PATH with `.` or an empty entry, `export -f` or `set -a` functions, a Makefile) give fdf621c 2/2 and HEAD 0/0, and each one runs (probe6*.out).
- fdf621c passes the same commands without the `-c` (`f() {…}; cd <dir> && f`, `…; make`). R31a already puts "deeper indirection" past a tripwire.
- D-9 (user): keep N4, because "the only gap left is the environment". R31a's note names only BASH_ENV/ENV.
- R5-1 to R5-3 are separate, and fix-sketch6.pl closes them tighten-only.
**Options:**
  A. Widen R31a's known limit to "what N4's bare word reaches through the environment or files (BASH_ENV/ENV, PATH, exported functions, build files)". Pin the R5-4 and K rows in a new test, and reword T14's risk line. About 30 min.
  B. Revert N4 (D-9 B). Every bare `-c` word refuses, and the N4 controls in round2 to round6 have to be unlocked (D-1). About 1h.
  C. Defer. The docs go on saying "nothing else".
**Recommendation:** A, because it's the class D-9 already accepted, and fdf621c passed the same commands without the `-c`. Confidence: medium.
  What would change it: wanting "tightens only" to hold literally (then B). If it turns out wrong: a later probe shows it, and reverting N4 costs about 1h.
**Timeline impact:** A: about 30 min inside T15. B: about 1h plus a re-review. C: none now.

**Note (lead, 2026-11-18):** R5-1 to R5-3 are already fixed tighten-only on ship/core-workflow-s2f-core-hooks (4bafc2d, tests/test-kit-guard-round7.sh 198/198; repro-round5.sh # fails 0, # open 23). Only R5-4 and the extra BASH_ENV spellings (the open rows) wait on this.
