### D-?: May you edit the locked tests/test-kit-hooks-health.sh:76 so the hooks may call kit_config_file and kit_test_globs as well as kit_list_repos?   [blocks: T4, T6, T10]  [reversible: yes]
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
