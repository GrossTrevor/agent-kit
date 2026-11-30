### D-1: May you edit two lines of the locked tests/test-kit-info.sh so template conditions can stack (K-2)?            [blocks: T11, T12]  [reversible: yes]
**Why it matters now:** K-2 changes what a stacked `{{?A}}{{!B}}` line renders, and a locked test pins the old reading.
Without your edit, T12 can't pass `tests/run.sh`.
**Context:**
- `tests/test-kit-info.sh:202-210` renders `{{?NOTIFY_CMD}}{{!NOTIFY_CMD}}…` and expects the line printed with its
  second marker as text. After K-2, that line is dropped.
- Patch: `docs/proposals/core-0-6-1-K-2-locked-edit.patch`. It rewords the template line and the label, and drops one
  expected line. It applies to main and is shellcheck clean.
- The follow-up was filed for 0.6.1 at core-0-4-0's close (`docs/proposals/core-0-4-0-followups.md` item 2). Three
  ship lines are wrong in in-place workspaces until it lands.
**Options:**
  A. Apply the patch before the run: K-2 ships, the ship lines are gated, and the AGENTS.md lesson goes.
  B. Drop K-2 from 0.6.1: the lesson stays, and the three ship lines stay wrong for in-place workspaces.
  C. Defer: the run parks T11 and T12, and the rest ships.
**Recommendation:** A. Confidence: high.
  What would change it: another locked test pinning the one-prefix reading (none found).
  If it turns out wrong: `tests/run.sh` fails on T12's branch, and you'd revert the patch.
**Timeline impact:** A: none. B and C: K-2 moves to 0.6.2.
