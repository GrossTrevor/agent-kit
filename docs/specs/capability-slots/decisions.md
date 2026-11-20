# Decisions — capability-slots

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide capability-slots`.

### D-1: Should an invalid e2e config fail `agent-verify full` and `kit-info health`, or only `agent-verify e2e`?   [blocks: capability-slots T1, T3, T5]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: take the recommendation. An invalid e2e config fails `agent-verify e2e` and `full`, and `kit-info health` FAILs on it too, so no night starts on a broken config.
**Unblocked:** capability-slots, T1, T3, T5
**Why it matters now:** the campaign calls `none` without a reason, or `custom` without a command, "an error", but not where. If health misses it, a night can start on a broken config and park every task.
**Context:**
- S3 exit criteria (campaign.md). D-20 keeps an unset slot a report, not a fail.
- `full` gates a finished spec. Health runs `fast`, not `full`, on the base (ADAPTER.md, Health).
- Moab's preflight and Hawthorne's start read health. Campaign "Must park" includes Moab/Hawthorne behaviour changes. The new FAIL fires only on a new, invalid config, so existing tests stay green (guess; T1 confirms).
**Options:**
  A. `e2e` and `full` fail, and health FAILs too: no night starts on it. One more health check.
  B. Only `e2e` fails; `full` and `diff` list it under Needs attention. A broken config rides along until `e2e` runs.
  C. `e2e` and `full` fail; health unchanged. A night started on it parks every task.
  (D. defer: the night builds A.)
**Recommendation:** A because the fix is one config line, and catching it before a night is cheapest. Confidence: medium.
  What would change it: wanting health to know nothing about repo config. If it turns out wrong: drop the health line; `full` still fails.
**Timeline impact:** none; A adds about 15 lines to T3.

### D-2: tasks.md's test-only ids (T1, T4, T6) stay red until the next id, so Hawthorne would park them. Make each id its own tests, then its code, as core-verify D-2: A did?   [blocks: S3a prep, capability-slots T1-T7]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-18 by web-planner · **Decided:** 2026-11-18
**Answer (user):** A: keep T1-T8, the stages and the order; each id is its own tests (one new test file per id), then its code, split by scope as plan.md lists. tasks.md's lines are updated to match. Chosen by the user at the 2026-11-18 check-in, as core-verify D-2: A.
**Unblocked:** S3a, T1-T7
**Why it matters now:** after each merge, Hawthorne needs the task's verify and `agent-verify fast` to pass, and fast runs every `tests/test-*.sh`. A test that is red by design parks T1, and everything tonight waits behind it.
**Context:**
- tasks.md:29, 81, 110: "Expected to fail until T3 / T5 / T7".
- skills/hawthorne/SKILL.md, loop steps 5-7; lib/hawthorne/run.sh:408.
- core-verify D-2: A (2026-11-15) settled the same shape: ids kept, each id tests then code, split by scope.
- Journal, 2026-11-18: a test file on HEAD can't be extended later in the stage, so each id gets its own test file.
**Options:**
  A. Keep T1-T8, the stages and the order; split each pair's work by scope as plan.md lists it, one new test file per id. tasks.md's lines change to match.
  B. Keep tasks.md as written: T1, T4 and T6 park.
  (C. defer: S3a runs plan.md as written, which is A.)
**Recommendation:** A, as in core-verify D-2: ids, stages and status records stay. Confidence: high.
  What would change it: Hawthorne gaining a task kind that may stay red.
  If it turns out wrong: the task times show it at the check-in; nothing to undo.
**Timeline impact:** A none. B stalls S3a at T1.

### D-3: R16 and R19 as written break nine locked core-verify e2e cases. Should the framework's own command, and its tool probe, apply only when nothing else runs?   [blocks: capability-slots T4, S3b prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-18 by web-planner · **Decided:** 2026-11-18
**Answer (user):** A: unfilled warns, then runs E2E_CMD, else the modules' planned e2e steps, as today; the framework's TOOL is probed only before the framework's own CMD. No locked test changes; R16 and R19 are read this way. Chosen by the user at the 2026-11-18 check-in.
**Unblocked:** capability-slots, T4, S3b, prep
**Why it matters now:** T4 replaces `mode_e2e`. D-1 locks the core-verify tests, and the test guard refuses agents any edit to them, so a literal T4 parks.
**Context:**
- R19: unfilled runs `E2E_CMD`, "and otherwise run nothing". `tests/test-verify-modes.sh:416-470` runs a web-mock kit, which leaves `E2E_FRAMEWORK` unset, and expects the modules' `plan e2e` steps to run (six cases).
- R16 probes the framework's `TOOL` before it runs `E2E_CMD`. T2 sets `E2E_FRAMEWORK=bats` in the workspace mock (tasks.md T2). `tests/test-verify-workspace-modes.sh:345-357` runs `E2E_CMD=synthetic-e2e` there (three runs), and bats isn't on PATH on this box.
- R36 (never silent) holds either way: unfilled still warns, and diff lists it.
**Options:**
  A. Unfilled: warn, then run `E2E_CMD`, else the modules' planned e2e steps, as today. Probe `TOOL` only before the framework's own `CMD`. No locked test changes.
  B. Keep the literal reading. The user amends both locked files before S3b's prep.
  (C. defer: S3b builds A.)
**Recommendation:** A. It keeps today's behaviour for a repo that hasn't chosen a framework, and an `E2E_CMD` that doesn't use the framework's tool still runs. Confidence: medium.
  What would change it: wanting an unfilled slot to run strictly less than today.
  If it turns out wrong: about two conditions in `lib/verify/e2e.sh`, and a new test file.
**Timeline impact:** none for A or C. B adds an edit at the S3b check-in.

### D-4: Should an unknown key in an e2e framework file fail E6?            [blocks: S3b review fix]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-19 by moab-checkin · **Decided:** 2026-11-19
**Answer (user):** A, chosen by the user at the 2026-11-19 check-in. An unknown key in an e2e framework file fails E6 with "e2e: framework file <path>: line <n>: unknown key <KEY>"; design.md 4.5's E6 row says so (bb5579a). S3b's review pass makes the fix: one check in ks__fw_parse (lib/slots/e2e.sh), so the file is rejected whole like any other E6, and its cases go in a new test file (existing test files stay locked, D-1). This decision is the user's permission for that one edit to lib/slots/e2e.sh outside T4 and T5's files (plan.md "Frozen here").
**Unblocked:** S3b, review, fix
**Why it matters now:** S3b runs capability-slots' full review tonight. Decided now, the fix lands in that review pass; otherwise it waits for a later stage.
**Context:**
- design.md:201 (E6) listed a non-KEY=value line, missing LABEL/EVIDENCE/TESTS, neither SCRIPT nor CMD, a bad EVIDENCE and a bad name, but not an unknown key (journal 2026-11-18T19:16: "design silent").
- lib/slots/e2e.sh:30-37 (ks__fw_parse) stores every KEY=value and keeps only the nine fields of design 4.2. Checked at the 2026-11-19 check-in: a scratch copy of the web mock with SURFACE=web and INSTAL=npm i x in a framework file gives kit-info health exit 0, no e2e line, and SURFACES and INSTALL empty.
- A typo in a required key already fails (the key is then missing). Only the optional TOOL, INSTALL, FILES and SURFACES slip, and SURFACES picks the brief's options (design.md:298, :310).
- design.md:399: a malformed framework file fails closed, so it never silently drops a framework.
**Options:**
  A. Fail E6 with "line <n>: unknown key <KEY>". One check in ks__fw_parse and a new test file. A kit file that uses a key a later core adds fails on an older core.
  B. WARN in kit-info health, without failing. Typos are visible and the format stays open, but weaker than every other malformed-file case.
  C. Leave it as designed; file it for after the campaign.
**Recommendation:** A, because it matches design.md:399's fail-closed rule, and no kit ships framework files yet, so nothing breaks. Confidence: medium.
  What would change it: wanting kits to add their own keys to framework files. If it turns out wrong: a kit's health FAILs naming the key; undo is one check.
**Timeline impact:** A: none (rides on S3b's review fix). B: none. C: none.

### D-5: Should slot resolution read the environment and repo config only for keys a repo can set, and stop at an empty override, which means editing S3a's lib/slots.sh?   [blocks: capability-slots review fixes F1, F2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-19 by web-reviewer · **Decided:** 2026-11-19
**Answer (user):** A (the user's, at the S3b check-in 2026-11-19): allow the edit to lib/slots.sh. Repo keys and E2E_FRAMEWORK read every layer; adapter-only keys (VERIFY_STACKS, GUARD_*) read the kit, then the core; an empty KEY= in the highest file that has the line wins, as cfg_get does. Reword ADAPTER.md's Layers sentence and R2's note. Cases go in new test files (tests/test-slots-adapter-layers.sh, tests/test-slots-empty-override.sh). Fix runs in stage S3c (core-workflow D-30: A), with one capped re-review of F1-F5.
**Unblocked:** capability-slots, review, fixes, F1, F2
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

### D-6: D-5's fix breaks 9 locked assertions. Which adapter-only keys stop reading the environment and repo config?   [blocks: capability-slots T9 (a)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-19 by hawthorne · **Decided:** 2026-11-19 · **Decided:** 2026-11-20
**Answer (user):** B, confirmed by the user at the 2026-11-20 check-in (Hawthorne decided it overnight in S3c). Only VERIFY_STACKS, GUARD_* and PROTECTED_TEST_GLOBS read kit then core. Moving VERIFY_GRAPHS, FORMATTERS, SCAN_RULE_PACKS and CLIENT_EXPOSED_PREFIXES too (option A) needs the user's OK for 9 locked cases and is filed as a follow-up for after the campaign: docs/proposals/capability-slots-followups.md item 1.
**Unblocked:** capability-slots, T9, (a)
**Answer (Hawthorne, review in the morning):** Option B. matches the user's D-5 answer (VERIFY_STACKS, GUARD_*) and keeps every locked test unchanged, as D-1 and T9 require.
  To reverse: add VERIFY_GRAPHS, FORMATTERS, SCAN_RULE_PACKS and CLIENT_EXPOSED_PREFIXES to the adapter-only list in lib/slots.sh and amend the 9 locked cases (needs the user's OK for the locked files). (cost: about 30 minutes plus a fast verify run.)
**Unblocked:** capability-slots, T9, (a)
**Why it matters now:** plan T9 says both "every other registry key reads the kit, then the core" and "every existing test passes unchanged". Both can't hold, so the implementer can't satisfy T9 as written.
**Context:**
- tests/test-slots.sh:155-175 pins `VERIFY_GRAPHS` reading environment > local > repo > kit > core; :244-247 an environment `CLIENT_EXPOSED_PREFIXES` adding to the merged list; :256-268 `graph` from the environment, local or repo. tests/test-slots-kit-info.sh:250 pins repo and environment `SCAN_RULE_PACKS` (test-writer, T9).
- Consumers read those keys only through `ka_val` (lib/verify/graph.sh:16, lib/verify/scan.sh:66, :217), so the locked cases pin the F1 misreport.
- With every adapter-only key at kit-then-core: test-slots.sh 74/82, test-slots-kit-info.sh 153/154. With only `VERIFY_STACKS` and the guard keys: every locked slot suite passes. The new T9 tests pass either way.
- D-1 locks both files. D-5's answer (the user's) names "adapter-only keys (VERIFY_STACKS, GUARD_*)"; R2's note says "and the other adapter-only keys".
**Options:**
  A. All adapter-only keys read kit-then-core. Needs the user to allow edits to 9 locked cases. F1 fixed for every slot.
  B. Only `VERIFY_STACKS`, the `GUARD_*` keys and `PROTECTED_TEST_GLOBS` now. Every existing test passes; graph, formatter, scanner-rules and client-prefixes keep F1's misreport until a follow-up.
  (C. defer: the default is B.)
**Recommendation:** B tonight, as D-5's answer names it; A as a follow-up once the user allows the locked edit. Confidence: medium.
  What would change it: the user grants the locked-test edit. If it turns out wrong: `kit-info slots graph` keeps reporting a repo `VERIFY_GRAPHS` that verify ignores; undo is a one-list change in lib/slots.sh plus the 9 test cases.
**Timeline impact:** B: none. A: about 30 min more, and it needs the user.

### D-7: Does an empty `E2E_FRAMEWORK=` in a repo-config file also beat the kit's value?   [blocks: capability-slots T9 (b), unpinned]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-19 by hawthorne · **Decided:** 2026-11-19 · **Decided:** 2026-11-20
**Answer (user):** A, confirmed by the user at the 2026-11-20 check-in (Hawthorne decided it overnight in S3c). An empty E2E_FRAMEWORK= in a repo-config file is a repo choice and beats the kit's value, so the slot is unfilled (R37).
**Unblocked:** capability-slots, T9, (b), unpinned
**Answer (Hawthorne, review in the morning):** Option A. an explicit KEY= line is a repo choice and a kit default never overrides one (R37); matches cfg_get's highest-file rule.
  To reverse: in lib/slots.sh ks_value, let an empty file value for E2E_FRAMEWORK fall through to ka_val. (cost: one condition and a new test case, about 20 minutes with verify.)
**Unblocked:** capability-slots, T9, (b), unpinned
**Why it matters now:** F2's rule (D-5: A) is "the highest file with the line wins". For the one key that is also an adapter key, it doesn't say whether that file wins over the kit too.
**Context:** cfg_get (lib/common.sh) has no kit layer. R37: "a kit default never overrides a repo choice". The T9 tests don't pin this case (test-writer, T9).
**Options:**
  A. The empty file value wins, so the slot is unfilled (the test-writer's reference fix does this).
  B. An empty value falls through to the kit's E2E_FRAMEWORK.
  (C. defer: the default is A.)
**Recommendation:** A, because an explicit line is a repo choice (R37). Confidence: medium.
  What would change it: the user reads a blank line as "use the kit default". If it turns out wrong: a repo that blanks it sees "e2e: unfilled"; undo is one condition in ks_value.
**Timeline impact:** none.
