### D-7: With a script-only e2e framework (SCRIPT, no CMD) and no stack module running it, should `agent-verify e2e` run that package script itself?            [blocks: T19]  [reversible: costly]

**Why it matters now:** T19's item-4 repro asserts the script runs, which goes against capability-slots design §4.2. Once the repro file is committed it's locked, so changing direction later needs a locked edit.

**Context:**
- `docs/specs/capability-slots/design.md:149`: SCRIPT is "shown by kit-info slots e2e. The e2e mode doesn't run it itself"; the enabled modules do. The js module runs only `test:e2e` (`lib/stacks/js.sh:166-170`).
- `lib/verify/e2e.sh:87-90`: with no CMD it warns "no e2e tests here (looked for a package script X)" and passes "nothing to check", even when package.json has X.
- Follow-up item 4 (Codex P2, "run script-only frameworks"); core-0-6-2 R20: one that reproduces SHALL be fixed.
- `tests/test-slots-followups.sh` item 4 reproduces today.

**Options:**
A. Run it: when no module ran an e2e step and the root package.json has SCRIPT, run it with the repo's package manager in the root, with the generic evidence (design §4.1's rule for SCRIPT). About 20 lines in `lib/verify/e2e.sh`, plus §4.2's sentence. The repro asserts this.
B. Keep SCRIPT display-only and fix only the message. Item 4's "the script ran" assertions then need a locked edit.
C. defer: T19 implements A, as the test asserts.

**Recommendation:** A because the follow-up names "doesn't run" as the defect, and a chosen framework passing "nothing to check" with its suite present is the worse failure. Confidence: medium.
What would change it: a kit that relies on only its own module running SCRIPT (per-package runs, say). If it turns out wrong: an e2e run starts a script the kit didn't want run; undoing it is a locked edit to the repro plus about 20 lines.

**Timeline impact:** none for A; B adds a locked edit at the next check-in.
