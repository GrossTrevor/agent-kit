# core-stamp-trust: S2c guard review of the T10 fix round: 3 findings, unfixed

Run 20261127T183048Z (campaign core-0-4-0, stage S2c). T10 was built (tests/test-stamp-trust-review-s2b.sh, 936),
reviewed with Codex (5 confirmed: the fingerprint re-read race, an injectable STAMPED_FP, G4 dropping 11 of main's
refusals, the run guard's `//` glob, and the pre-existing ancestor-verb gap), fixed once for findings 1-4
(tests/test-stamp-trust-review-s2c.sh, 383; commit 21a17ca), and the fix round was reviewed again, as AGENTS.md
requires for a guard change. That review confirmed the race and the injected variable closed (r1-r4 no longer
reproduce, 0/40 on the race), and 3 findings. A run sends a review's findings back to an implementer once, so these
are filed here, unfixed, for the check-in. On the ship branch `fast` passes 148/148.

Full findings and repros: `.agent/tmp/review-core-stamp-trust-s2c-r2.md` (main checkout, untracked), the first review
`.agent/tmp/review-core-stamp-trust-s2c.md`, and scripts in `/tmp/claude-1000/review-st3-r2/` (g4-corpus.sh,
hwc-wrappers.sh, f12-new-names.sh, hw-globs.sh, g4-timing.sh) and `/tmp/claude-1000/review-st3/` (scratch: may be gone).

1. **low, introduced by the fix round, lib/kit-rules.sh:175.** The new bare `)` command start makes the bash guard
   refuse text that only mentions the record hook after a `)`: `git commit -m 'Step 2) hooks/kit-record-verify.sh
   records the result'`, a commit message with `(G4) hooks/kit-record-verify.sh`, `echo 'case arms (a)
   kit-record-verify.sh'`. Main and be009cd allow all three; HEAD refuses (2). AGENTS.md: commit messages that merely
   mention a command must keep passing. Suggested fix (opens nothing main refused): take `)` only after `case ... in`
   or `;;` on the line; the three as pass cases in a new test file.
2. **low (sandbox off only), lib/kit-rules.sh:173-175.** Finding 3 (G4) is closed for its 11 examples, not for the
   class: 16 more command-position spellings main refused are still allowed (main 2, be009cd 0, HEAD 0): wrapper
   options with an argument (`timeout -s KILL 5 env <hook>`, `sudo -u root env`, `exec -a x env`, `flock -w 5`,
   `ionice -c 2`, `stdbuf -o L`, `xargs -n 1`), wrappers by path (`/usr/bin/nice`, `/usr/bin/time -p`), `builtin eval`,
   `coproc env`, `unshare -r env`, redirections first (`</tmp/p env`, `2>/dev/null eval`) and `env -u X env`. None was
   opened by the fix round. Suggested fix: change the grammar, not the names (an optional path before a wrapper, one
   argument after any wrapper option, `builtin`/`coproc`, redirection words in the repeated group), and for unlisted
   wrappers either restore main's blank-preceded `env|eval|xargs|exec` form for this rule or document the limit in
   ADAPTER.md. Needs its own review round.
3. **medium, already on main, out of T10's scope, lib/hawthorne/policy.sh:10 (HW_C).** The run guard's command-position
   prefix misses wrappers: hw_forbidden allows a push to the remote behind `nice`, `setsid`, `stdbuf -oL`,
   `flock /tmp/l`, `ionice -c 3`, `chrt -i 0`, `taskset 1`, or in a `case` arm, on main and HEAD alike
   (hwc-wrappers.sh). kit-rules.sh:171 calls the two prefixes twins. Not a regression; a separate task with cases on
   both sides in tests/test-contract.sh (AGENTS.md). The reviewer guessed, unchecked, that the run's sandbox blocks the
   push itself.

Also deferred from the first review (finding 5, pre-existing, outside G1-G4): the ancestor rule (lib/kit-rules.sh:169-170)
covers only `rm`; `mv`, `cp`, `ln`, `rsync` over a parent, and `.`/`..`/mixed-quote spellings, pass on main and HEAD.

The fix round's `# shellcheck disable=SC2034` on `AV_STAMP_FP` in lib/verify/modes.sh follows the core's convention for
a variable one sourced file sets and another reads (run.sh's own header carries the same disable).

### D-6: Should another fix round close the S2c fix-round review's findings 1-2 (and 3 as its own task) before core-stamp-trust ships?            [blocks: release-0-4-0, core-stamp-trust ready, S3]  [reversible: yes]
**Why it matters now:** finding 1 is a regression the fix round added against an AGENTS.md rule, so the verifier can't call core-stamp-trust ready as is; S3 cuts release 0.4.0 from this code.
**Context:**
- Findings and repros above; `.agent/tmp/review-core-stamp-trust-s2c-r2.md`.
- The race (D-4 A) and the injected variable are closed and pinned (s2c test, 383/383).
- Findings 2 and 3 are sandbox-off spellings; 3 is on main too, outside the record-hook rule.
**Options:**
  A. A task fixes 1 and 2 with a new test file (the `case`/`;;` context for `)`, the grammar change), then one more guard review with Codex; 3 becomes its own small task in the same night. About 2 h.
  B. Fix 1 only (the regression: `)` after `case ... in` or `;;`), with one guard review; file 2 and 3 as known gaps in ADAPTER.md. About 1 h.
  C. Defer: ship as is, with 1-3 open.
**Recommendation:** B, because 1 is the only regression and is narrow; 2 is the same class main had fewer of but never closed, and 3 is a separate guard. Confidence: medium.
  What would change it: wanting 0.4.0's record-hook rule to refuse everything main refused (then A). If it turns out wrong: a later review finds more spellings; cost is one more round.
**Timeline impact:** A: about 2 h on a later night (S3 moves or shares a night). B: about 1 h. C: none now; a 0.4.x fix later.
