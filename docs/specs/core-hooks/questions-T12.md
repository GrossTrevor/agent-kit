### D-5: The run guard can't see "cd <dir>" and the script on separate lines; may hw_forbidden match whole commands?   [blocks: T12 G4, run guard]  [reversible: yes]
**Why it matters now:** tests/test-kit-guard-forms.sh pins that `cd .agent/actions<newline>bash 01-x.sh` is refused by the run guard and listed by `kit-info forbidden`. 10 checks fail for this reason alone; the shell guard (hooks/kit-guard-bash.sh) passes them.
**Context:** `hw_forbidden` (lib/hawthorne/policy.sh:101-112) splits the command into lines and tests every entry against each line alone, so no entry's ERE ever sees a newline; `ftry` in the test does the same. Line 1 (`cd <dir>`) and line 2 (`bash 01-x.sh`) are each harmless alone, and `cd <dir>` then `cat 01-x.sh` must stay allowed, so no entry can decide. My owned lines are `HW_C` and the one entry, not the matching function.
**Options:**
  A. Let `hw_forbidden` also try each entry against the whole command (one extra match per entry per call) and let this entry's cd form use `[;&|<newline>]` — fixes G4; touches a function outside T12's `owns`; run guard runs on every call, cost is small.
  B. Accept the gap: the run guard misses the two-line spelling; the shell guard still blocks it on the dev box, and a run's sandbox covers the rest — no code, 10 test checks stay red (test would need relaxing: not mine to change).
  C. defer — B is the default.
**Recommendation:** A because the action-script rule is only worth having if spellings agree between the two guards. Confidence: medium. What would change it: a per-call cost measurement. If wrong: a run could use a multi-line cd form; the end-of-run checks and sandbox remain.
**Timeline impact:** A: one small follow-up task on policy.sh; B: none.
