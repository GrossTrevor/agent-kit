# Decisions — core-stamp-trust

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-stamp-trust`.

### D-1: Should the record hook's registry entry need VERIFY_STAMP instead of R2's VERIFY_STAMP_TRUSTED, so no locked test changes?   [blocks: S2 prep, T2 and every later task]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by planner · **Decided:** 2026-11-26
**Answer (user):** Option A: the record-verify registry entry needs VERIFY_STAMP, not VERIFY_STAMP_TRUSTED; R2 and design.md amended to match. No locked test changes.
**Unblocked:** S2 prep
**Why it matters now:** With R2's `needs: ["VERIFY_STAMP_TRUSTED"]`, the web mock (no such line) skips the new hook, and three locked install checks fail at T2. The web mock can't take the line either: after T6, its Stop gate trusts only the trusted stamp, and the locked `tests/test-kit-stop-gate.sh:91-92` and `:286-293` (and others) pass the gate with an in-checkout stamp.
**Context:**
- `tests/test-install-hooks.sh:140` wants `.skipped == []` on the web mock; `:163-164` want one group per registry entry; `tests/test-install-review-s4c.sh:59-64` (`want`) lists every core entry as registered on the web mock.
- `tests/test-install.sh:366` wants no PostToolUse hook on the workspace mock, so `needs: []` fails too.
- R15 already makes `VERIFY_STAMP` a precondition; R13 already has the hook exit at once with the key empty.
**Options:**
  A. `needs: ["VERIFY_STAMP"]` (amend R2). No locked edit. Every gate-on kit runs the hook on each Bash call; it exits after loading `lib/adapter.sh` (about 16 ms, measured on the web mock).
  B. Keep R2. You edit the three locked places to leave `record-verify` out, before S2.
  (C. defer: T2 parks at its first fast; nothing in S2 lands.)
**Recommendation:** A: no locked edit, and the cost is small. Confidence: medium.
  What would change it: wanting zero cost per Bash call for kits that don't opt in; then B. If it turns out wrong: one registry line.
**Timeline impact:** A: none. B: about 10 min at prep. C: S2 moves to the spare run.

### D-2: Should the bash guard also refuse running the record hook, or its write function, by hand?   [blocks: T6, and the review]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by planner · **Decided:** 2026-11-26
**Answer (user):** Option A: R10's built-in rule also refuses kit-record-verify.sh in command position and kit_trusted_stamp_write anywhere; ADAPTER.md says a renamed copy still forges, so the sandbox is the boundary. R10 amended to match.
**Unblocked:** T6, and the review
**Why it matters now:** R5 says no command but a bare verify records. With the sandbox off, or the directory in its write list, an agent can write the in-checkout stamp itself and pipe a made-up payload into `hooks/kit-record-verify.sh`, or source `lib/kit-common.sh` and call `kit_trusted_stamp_write`. R10's rule doesn't see either: the command never names the directory.
**Context:**
- Claude Code runs hook commands unsandboxed, while the agent's Bash is sandboxed (Claude Code hooks reference, read 2026-11-26). So with the sandbox on, the write list stops this; the spec's "Out of scope" names the sandbox as part of the protection.
- The spec's own reason for R10 is a kit with the sandbox off (requirements.md, "Assumptions").
**Options:**
  A. T6 adds both names to R10's built-in rule: refuse `kit-record-verify.sh` in command position and `kit_trusted_stamp_write` anywhere; ADAPTER.md says a copied hook still forges, so the sandbox is the boundary. About 10 lines and 8 cases. Tightening only.
  B. Document only: ADAPTER.md says the trusted stamp holds only with the sandbox on.
  (C. defer: B, and the review raises it as a finding.)
**Recommendation:** A: it closes the plain spellings now, so the review doesn't need an extra round for them. Confidence: medium.
  What would change it: no kit runs with the sandbox off; then B. If it turns out wrong: drop one rule.
**Timeline impact:** A: about 10 min on T6. B, C: none.

### D-3: Should `kit_trusted_stamp_write <dir>` with no fingerprint stay allowed, now that the hook passes the one it checked?   [blocks: S2 review fix round, finding 2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by hawthorne · **Decided:** 2026-11-27
**Answer (user):** A, confirmed by the user at the 2026-11-27 check-in (decided overnight by hawthorne).
**Unblocked:** S2 review fix round, finding 2
**Answer (Hawthorne, review in the morning):** Option A. the hook passing its checked fingerprint is what closes the review's finding 2, and refusing the one-argument call would break three locked tests only the user may edit
  To reverse: make kit_trusted_stamp_write refuse a call with no fingerprint, after the user edits tests/test-stamp-record.sh:160-161, tests/test-kit-stamp-trusted.sh:179,224 and tests/test-hawthorne-preflight-stamp.sh:103 at a check-in, plus one new test pinning the refusal (cost: about 10 minutes at a check-in and one new test file)
**Why it matters now:** finding 2's fix gives the writer the hook's checked fingerprint. Refusing the old one-argument call would break three locked tests, which only the user may edit (AGENTS.md, "Tests (D-1, R45)").
**Context:**
- Locked callers with one argument: `tests/test-stamp-record.sh:160-161`, `tests/test-kit-stamp-trusted.sh:179,224`, `tests/test-hawthorne-preflight-stamp.sh:103`.
- The review suggests `kit_trusted_stamp_write <dir> [<fp>]`. The hook is the only product caller (`hooks/kit-record-verify.sh:75`), and `tests/test-stamp-trust-review-s2.sh` checks it end to end with a sha256sum shim.
**Options:**
  A. Keep the one-argument form (it writes the tree's fingerprint); pin the two-argument form and the hook. No locked edit.
  B. Refuse the one-argument form; the user edits the three locked tests at a check-in, then a new test pins it.
  C. Defer: A stands.
**Recommendation:** A, because the hook's argument is what closes finding 2 and the shim case catches a regression. Confidence: medium.
  What would change it: a second product caller. If it turns out wrong: that caller records an unchecked tree; the shim case covers only the hook.
**Timeline impact:** A, C: none. B: about 10 minutes at a check-in, plus one test.

### D-4: How should a trusted record be tied to the run that passed, given that agents can write the in-checkout stamp?            [blocks: core-stamp-trust ready, S2 exit (R12), release-0-4-0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by hawthorne-reviewer · **Decided:** 2026-11-27
**Answer (user):** A, plus G1-G4: agent-verify prints the fingerprint it stamped (only with VERIFY_STAMP_TRUSTED set) and the record hook checks against it (R4 amended); G1-G3 tighten; G4 matches the hook only in command position, with a guard review. B's check during verify is a later stage. Runs as core-stamp-trust T10 in S2b (campaign D-10 A). Decided at the 2026-11-27 check-in.
**Unblocked:** core-stamp-trust ready, S2 exit (R12), release-0-4-0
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

### D-5: Two locked tests expect a record from pass output with no fingerprint line. Should the user add the line to them at a check-in, or should R4 accept output without it?   [blocks: T10, core-stamp-trust ready, S2b exit 2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-27 by hawthorne · **Decided:** 2026-11-27
**Answer (user):** A: the user's approved locked edit puts the fingerprint line before the pass summary in the stubs of tests/test-stamp-record.sh (web_pass, ws_pass, the ANSI case; hook() fills @FP@ from the in-checkout stamp) and tests/test-stamp-trust-review-s2.sh (pass_out), from docs/proposals/core-stamp-trust-d5-locked-edit.patch. Checked at the check-in: both files pass on main and on S2b's T10 reference. T10 runs as specced in S2c (campaign D-11 A). Decided at the 2026-11-27 check-in.
**Unblocked:** T10, core-stamp-trust ready, S2b exit 2
**Why it matters now:** if the hook implements tasks.md T10 ("a missing fingerprint line ... records nothing", D-4 A), two locked suites in T10's own verify command fail. No implementation passes both, so T10 can't finish tonight. D-4's "what would change it" named exactly this: a locked test pinning the output with the key set.
**Context:**
- T10's tests are written: branch `worktree-agent-a2ab34bd12b84138b`, commit 5c18cb7, `tests/test-stamp-trust-review-s2b.sh` (956 cases, 358 fail on main as expected; not merged into the ship branch). A throwaway reference implementation (`/tmp/claude-1000/t10x/ref`) passes all of them.
- That reference fails `tests/test-stamp-record.sh` (33 cases) and `tests/test-stamp-trust-review-s2.sh` (8). Both feed the hook pass output with no line and expect a record: test-stamp-record.sh:140-142 (`web_pass`, `ws_pass`) and test-stamp-trust-review-s2.sh:176-179 (`pass_out`). Read and confirmed by the lead. Every other locked suite T10 names passes against it.
- AGENTS.md "Tests (D-1, R45)": only the user edits a locked test, at a check-in.
**Options:**
  A. At the check-in, the user puts `fingerprint: <tree fp>` before the pass line in those three helpers (about 20 min). T10 runs the next night as specced.
  B. Amend R4: no line means S2's check, and a line that is present must match. agent-verify always prints the line, so the race closes for it; it stays open for a kit whose own verify doesn't print it. No locked edit; the new test's three "no line" cases flip.
  C. Defer: T10 stays parked.
**Recommendation:** A, because B leaves the race open for every kit with its own verify command. Confidence: medium.
  What would change it: no kit sets VERIFY_STAMP_TRUSTED with a verify other than agent-verify (a guess; not checked); then B. If it turns out wrong: under A, a kit's own verify stops recording until it prints the line, and the gate fails closed.
**Timeline impact:** A: T10 moves one night. B: none, plus a spec change. C: T10 and the 0.4.0 exit (R12) move one night.

### D-6: Should another fix round close the S2c fix-round review's findings 1-2 (and 3 as its own task) before core-stamp-trust ships?            [blocks: release-0-4-0, core-stamp-trust ready, S3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by moab-checkin · **Decided:** 2026-11-28
**Answer (user):** B: fix finding 1 only (the record-hook rule's bare `)` starts a command only after `case ... in` or `;;`), with a new test file and one guard review with Codex, as core-stamp-trust T11 in S2d (campaign D-13 A). Findings 2 and 3, and the first S2c review's finding 5, are documented as known gaps in ADAPTER.md, and the release notes' "again refuses" line is narrowed. Decided at S2c's check-in, 2026-11-27.
**Unblocked:** release-0-4-0, core-stamp-trust ready, S3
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

### D-7: Before core-stamp-trust merges, should S2d's F1-F2 fix round get its own guard review, with a probe of what a timed-out shell guard does?            [blocks: core-stamp-trust ready, S2d merge, S3 (0.4.0)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by hawthorne · **Decided:** 2026-11-28
**Answer (user):** A, confirmed by the user at S2d's check-in, 2026-11-28: the S2d fix round got its own guard review and a timeout probe.
**Unblocked:** core-stamp-trust ready, S2d merge, S3 (0.4.0)
**Answer (Hawthorne, review in the morning):** Option A. AGENTS.md wants a guard fix round reviewed before merge, and only a probe tells whether F4 fails open against main; 7 h of budget is left.
  To reverse: drop the fix-round review file and treat its findings as unread; any tightening it leads to is one revertable commit on the ship branch. (cost: about 45 minutes of run time, and a revert of one commit if a tightening is unwanted.)
**Why it matters now:** AGENTS.md says a guard fix round gets its own review before the merge; a3105e4 hasn't had one. Separately, F4 is only "not fail-open" if a timed-out PreToolUse guard blocks the command, and nobody has tested that. S3 cuts 0.4.0 from this code.
**Context:**
- Review: `.agent/tmp/review-core-stamp-trust-s2d.md` F1-F5. F1 and F2 are fixed in a3105e4 and covered by tests/test-stamp-trust-review-s2d-r1.sh (485/485). The verifier's reruns of r4 and r1 show no F1 or F2 row left.
- The fix only adds alternatives to the start group in lib/kit-rules.sh:177, so it adds refusals and can't drop any (the verifier reasoned this from the regex).
- F4, as the verifier re-measured it: the HEAD guard takes 0.9 s / 3.3 s / 12.7 s at 26 / 52 / 104 KB, against about 0.1 s on main. hooks/kit-hooks.json:4 sets no timeout for the shell guard.
- Guess, not checked: Claude Code's default hook timeout is about 60 s, which this growth rate reaches at roughly 225 KB.
- Campaign D-13 A: findings that don't fail open against main become known limits, not another round.
**Options:**
  A. A short guard review with Codex of a3105e4, plus a probe of a timed-out guard. If the probe shows the command runs, bound kc or set a timeout. About 45 min, before S3.
  B. Count D-13 A as the cap and merge: F4 stays in Known gaps (0.4.1), and the timeout probe becomes a 0.4.1 task.
  C. Defer: the branch stays unmerged, and S3 waits.
**Recommendation:** A, because the timeout probe decides whether F4 fails open against main, and D-13 A requires a fix if it does. Confidence: medium.
  What would change it: evidence that a timed-out PreToolUse hook blocks the call (then B). If it turns out wrong: a later review finds it; unsetting VERIFY_STAMP_TRUSTED drops the rule.
**Timeline impact:** A: S3 starts about 45 min later. B: none. C: S3 slips until someone decides.

### D-8: How should S2d close the fix-round review's R1-F1 to R1-F3 (a paren inside an empty `$(...)`, a guard that times out on long lines, docs that over-claim)?            [blocks: core-stamp-trust ready, S2d merge]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by hawthorne · **Decided:** 2026-11-28
**Answer (user):** A, confirmed by the user at S2d's check-in, 2026-11-28: keep the length cap while VERIFY_STAMP_TRUSTED is set. The user also accepts the leftover of R1-F1, a `$(` whose `)` is on a later line before the record hook, as a documented 0.4.1 known gap (ADAPTER.md Known gaps), next to the 16 wrapper spellings and multi-line case arms.
**Unblocked:** core-stamp-trust ready, S2d merge
**Answer (Hawthorne, review in the morning):** Option A. D-7 A said to bound the rule if a timed-out guard lets the command through; the cap only refuses more, needs no new key, and was tested byte-identical on tests/run.sh.
  To reverse: git revert the fix commit on the ship branch; the guard goes back to S2d's first fix round, and the gaps go back into ADAPTER.md's Known gaps. (cost: one revert and a docs edit, about 15 minutes; until then, with the key set, commands over 128 KB or with a line over 16 KB are refused.)
**Why it matters now:** D-7 A said to bound the record-hook rule if a timed-out guard lets the command through, and it does. S3 cuts 0.4.0 from this code tonight.
**Context:**
- Review: `.agent/tmp/review-core-stamp-trust-s2d-r1.md`, repros in `.agent/tmp/review-st-s2d-r1/`.
- R1-F1 (low, fails open against main, already open on S2c): `$( (:) ) <hook>`, `$(: ')') <hook>` and 3 more run the hook. The fix is `\$\(.*\)` in kc (s7: refuses all 5, 9 suites pass).
- R1-F2 (medium, main has the same problem at the same size): a line of about 260 KB holds the guard past the 600 s hook timeout, and then the command runs. Source: the Claude Code hooks docs ("Timeouts"); `lib/install/hooks.sh:101-103` writes no timeout and no onFailure.
- The reviewer's cap, tested on a scratch core (s6-fix-check.sh): while KR_TRUST is non-empty, refuse a command over 131072 characters or a line over 16384. The worst capped line takes 2.7 s and an over-cap line 0.08 s; with the key empty the guard is unchanged; tests/run.sh gives 152/152 with output byte-identical to HEAD's. No new adapter key.
- R1-F3: ADAPTER.md:307-312 and release-notes.md:38 claim more than the code does.
**Options:**
  A. One commit: the cap, `\$\(.*\)`, and docs that claim only what the code does, with a new test file. The installer's `onFailure: "block"` is a 0.4.1 item. About 45 min.
  B. Docs only (R1-F3). R1-F1 and R1-F2 become known limits for 0.4.1.
  C. Defer to the check-in, so S3 waits.
**Recommendation:** A, because it closes a guard that fails open on input an agent controls, with no new key, and it only refuses more. Confidence: medium.
  What would change it: a kit whose agents send single commands over 128 KB, or lines over 16 KB, with the key set (then B).
  If it turns out wrong: long commands get refused with the cap's message; reverting the one commit undoes it.
**Timeline impact:** A: about 45 min of tonight's run, and S3 unchanged. B: none. C: S3 waits for the check-in.
