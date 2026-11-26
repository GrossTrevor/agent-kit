### D-?: Should the record hook's registry entry need VERIFY_STAMP instead of R2's VERIFY_STAMP_TRUSTED, so no locked test changes?   [blocks: S2 prep, T2 and every later task]  [reversible: yes]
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
  What would change it: wanting zero cost per Bash call for kits that don't opt in; then B. If wrong: one registry line.
**Timeline impact:** A: none. B: about 10 min at prep. C: S2 moves to the spare run.
