### D-<n>: Should slot resolution read the environment and repo config only for keys a repo can set, and stop at an empty override, which means editing S3a's lib/slots.sh?   [blocks: capability-slots review fixes F1, F2]  [reversible: yes]
**Why it matters now:** `kit-info slots` and `agent-verify diff` report a stack and guard rules that agent-verify and the guard never use (F1), and an empty `KEY=` in the local file switches e2e off with nothing in diff (F2). The fix is in `lib/slots.sh`, which plan.md freezes after T1 ("a later task sources them and doesn't edit them"), and F1's fix reads R2 more narrowly than it is written, so the overnight run parked it instead of deciding.
**Context:**
- Review report: `.agent/review/ship/core-workflow-s3b-capability-slots.md` (F1 medium, F2 low; repros `repro-adapter-key-layers.sh`, `repro-additive-repo-layer.sh`, `repro-empty-override.sh` in the directory next to it; each exits 1 on the branch tip).
- R2 and ADAPTER.md's "Layers" sentence give every slot key the environment and repo layers. But `VERIFY_STACKS` and the `GUARD_*` keys are read only through `ka_val` (lib/verify/stacks.sh, lib/kit-rules.sh), and hooks can't change (R10, R38). F1: `VERIFY_STACKS=py` in the repo config shows `filled py (repo: …)` while fast runs no stack module; a repo-config `GUARD_PROD_RULES` rule shows in `prod-guards` but the guard lets the command through. That's a wrong report, not a weaker guard: the guard behaves as on main.
- F2: `av_load_config` and `cfg_get` let an empty `KEY=` in a later file win; `ks__file_get` (lib/slots.sh:52-68) skips it.
- Design §4.1: `E2E_FRAMEWORK` is both an adapter key and a repo key.
- D-4 (decided by the user) granted one edit outside the stage's files, in lib/slots/e2e.sh. This would be a second, in lib/slots.sh.
**Options:**
  A. Allow the edit. Repo keys and `E2E_FRAMEWORK` read every layer; adapter-only keys read the kit, then the core; an empty `KEY=` in the highest file that has the line wins, as `cfg_get` does. Reword ADAPTER.md's Layers sentence and R2's note. About 40 lines, plus new test files `tests/test-slots-adapter-layers.sh` and `tests/test-slots-empty-override.sh`.
  B. Keep R2 literal and have the consumers read the layers too. That changes the guards and the stack resolution that hooks run, which R10 and R38 forbid. It would need its own spec.
  (C. defer: the reports stay wrong until a later stage fixes them. The default if nobody decides.)
**Recommendation:** A, because it makes the report match what runs, and the guards stay as they are. Confidence: high.
  What would change it: wanting repos to be able to set adapter-only keys. If it turns out wrong: revert one function in lib/slots.sh; the new tests show what moved.
**Timeline impact:** A: one short fix task (about 45 min with fast) in the next stage or a check-in. B: a new spec. C: none now.
