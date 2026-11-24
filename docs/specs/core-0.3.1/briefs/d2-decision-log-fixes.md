### D-2: Should 0.3.1 also fix the two kit-status decision-log bugs (K-1 split Unblocked line, K-2 doubled Decided on confirm)?   [blocks: T14, T15]  [reversible: yes]
**Why it matters now:** neither is on the 0.4.0 plan's list for 0.3.1, so adding them grows a fixes-only release by two S tasks. The planner needs to know the scope.
**Context:**
- K-1 (lib/status/decisions.sh:21): `[blocks:]` is split on blanks, so a log says "Unblocked: core, 0.3.1" (repo D-2) or "in, S4;, the, first" (core-install D-8).
- K-2 (decisions.sh:113-129): confirming a decided-by-hawthorne entry appends a second Decided date and a second Unblocked line (core-install D-8).
- Neither fix changes what's blocked: the matching tokens stay as they are (design.md §8). The S4c round-2 review noted both.
**Options:**
  A. Include both, T14 tests and T15 the fix. About 60 lines of code. Every decision log reads right from 0.3.1 on.
  B. K-1 only. Smaller, but confirmed decisions stay doubled.
  C. Defer to 0.4.0 piece e (kit-status). This is the default. Logs keep the garbled lines until then.
**Recommendation:** A, because both fixes are text-only and small, and both bugs show in every log you read with /decide. Confidence: medium.
  What would change it: wanting 0.3.1 to be exactly the plan's list for the work kit's sync. If it turns out wrong: a garbled line in a log, and reverting one commit undoes it.
**Timeline impact:** A adds about 30-45 minutes of agent time. B less. C none.
