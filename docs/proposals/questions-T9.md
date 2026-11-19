# capability-slots T9: questions from the test-writer

For the lead to file: `kit-status decision add capability-slots --file <this brief> --by web-test-writer`.
D-a blocks part of T9's goal (a); D-b can safely take the default.

### D-a: D-5's fix breaks 9 locked assertions. Which adapter-only keys stop reading the environment and repo config?   [blocks: capability-slots T9 (a)]  [reversible: yes]
**Why it matters now:** plan T9 says both "every other registry key reads the kit, then the core" and "every existing test passes unchanged". Both can't hold. The implementer can't satisfy T9 as written.
**Context:**
- tests/test-slots.sh:155-175 pins `VERIFY_GRAPHS` reading environment > local > repo > kit > core. Lines 244-247 pin an environment `CLIENT_EXPOSED_PREFIXES` adding to the merged list. Lines 256-268 pin `graph` from the environment, local or repo. tests/test-slots-kit-info.sh:250 pins repo and environment `SCAN_RULE_PACKS` in `scanner-rules`.
- The consumers read all three only through `ka_val` (lib/verify/graph.sh:16, lib/verify/scan.sh:66, :217). So the locked cases pin the F1 misreport.
- A reference fix with every adapter-only key at kit-then-core: test-slots.sh 74/82, test-slots-kit-info.sh 153/154. A fix with only `VERIFY_STACKS` and the prod-guards keys at kit-then-core: both pass. The new T9 tests pass either way.
- D-1 locks both files. D-5's answer names "VERIFY_STACKS, GUARD_*". R2's note says "and the other adapter-only keys".
**Options:**
  A. All adapter-only keys read kit-then-core (R2's note). The user lets T9 rewrite those 9 cases. F1 is fixed for every slot, but two locked files get edited.
  B. Only `VERIFY_STACKS` and the prod-guards keys for now. Every existing test passes. graph, formatter, scanner-rules and client-prefixes keep F1's misreport until a follow-up.
  (C. defer: the default is B, because it's within T9's rules.)
**Recommendation:** B tonight, then A as a follow-up with the user's permission. Confidence: medium.
  What would change it: the user grants the edit to the locked file up front. If wrong: `kit-info slots graph` keeps reporting a repo `VERIFY_GRAPHS` that diff ignores.
**Timeline impact:** B: none. A: about 30 min more, and it needs the user.

### D-b: Does an empty `E2E_FRAMEWORK=` in a repo-config file also beat the kit's value?   [blocks: nothing (unpinned)]  [reversible: yes]
**Why it matters now:** F2's rule is "the highest file with the line wins". For the one key that is also an adapter key, it doesn't say whether that file wins over the kit too.
**Context:** cfg_get (lib/common.sh) has no kit layer. R37: "a kit default never overrides a repo choice". The T9 tests don't pin this case.
**Options:** A. The empty file value wins, so the slot is unfilled (the reference fix does this). B. An empty value falls through to the kit.
**Recommendation:** A, because an explicit line is a repo choice (R37). Confidence: medium. If wrong: a repo that blanks it sees "e2e: unfilled".
**Timeline impact:** none.
