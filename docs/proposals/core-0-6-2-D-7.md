### D-7: With a script-only e2e framework (SCRIPT, no CMD) and no `test:e2e`, should the js module run that package script for `agent-verify e2e`?            [blocks: T19]  [reversible: costly]

**Why it matters now:** T19's items 2, 3 and 5 are fixed, but its committed repro file also asserts item 4 (the script runs), so T19 can't merge until this is settled. Changing direction after it merges needs a locked edit.

**Context:**
- `docs/specs/capability-slots/design.md:149`: SCRIPT is "shown by kit-info slots e2e. The e2e mode doesn't run it itself": the enabled modules do. The js module runs only `test:e2e` (`lib/stacks/js.sh:162-172`).
- `lib/verify/e2e.sh:87-90`: with no CMD it warns "no e2e tests here (looked for a package script X)" and passes "nothing to check", even when package.json has X. Follow-up item 4 names this; core-0-6-2 R20 says one that reproduces is fixed.
- T19's first try ran the script from `lib/verify/e2e.sh`. It passed all 27 repro cases, but the locked `tests/test-verify-js.sh:175` (R18) refuses any `package.json` in `lib/verify/*.sh`, so it was reverted (T19 implementer, 2026-12-01).
**Options:**
  A. The js module runs it: when the root has no `test:e2e` and the chosen framework's SCRIPT exists in the root package.json, `js_e2e_plan` plans `<pm> run <SCRIPT>`. That matches design §4.2 ("the modules do"). T19 gains `lib/stacks/js.sh`; about 15 lines (a guess until the implementer reads how the module learns the chosen framework).
  B. Keep SCRIPT display-only and fix only the message. T19's committed repro asserts the script runs, so its tests are rewritten in a new file without those three cases.
  (C. defer: as B for 0.6.2; item 4 is named "not fixed" in the follow-ups file.)
**Recommendation:** A because it fixes the defect where the design already puts script running, and needs no locked edit. Confidence: medium.
  What would change it: a locked js-module test that pins `js_e2e_plan` to `test:e2e` only. Then B.
  If it turns out wrong: a kit's e2e run starts a script it didn't expect; undoing it is the module change plus a locked edit to the repro.
**Timeline impact:** none for A or B; T19 merges a few hours later than its other items.
