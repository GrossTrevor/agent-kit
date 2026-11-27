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
**Status:** decided-by-hawthorne · **Raised:** 2026-11-27 by hawthorne · **Decided:** 2026-11-27
**Answer (Hawthorne, review in the morning):** Option A. the hook passing its checked fingerprint is what closes the review's finding 2, and refusing the one-argument call would break three locked tests only the user may edit
  To reverse: make kit_trusted_stamp_write refuse a call with no fingerprint, after the user edits tests/test-stamp-record.sh:160-161, tests/test-kit-stamp-trusted.sh:179,224 and tests/test-hawthorne-preflight-stamp.sh:103 at a check-in, plus one new test pinning the refusal (cost: about 10 minutes at a check-in and one new test file)
**Unblocked:** S2 review fix round, finding 2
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
