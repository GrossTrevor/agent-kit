### D-?: May 0.3.1 update the locked tests/test-verify-js-verbs.sh's pinned sha256 of lib/stacks/js/rules.yml, so C-25's narrowed ts-eval rule can land?   [blocks: T5, T16]  [reversible: yes]
**Why it matters now:** T5 (b24d6ca) adds one `pattern-not` to ts-eval and passes its own test 19/19 with semgrep really running, but any byte change to rules.yml fails the locked tests/test-verify-js-verbs.sh:198 (136/137), so tests/run.sh is red and T5 can't merge. The file is locked, so only you can allow the edit.
**Context:**
- tests/test-verify-js-verbs.sh:59 pins `RULES_SHA=0e5052fc…`; :198 checks "rules.yml is the web kit's typescript.yml, byte for byte" (core-verify T8, b90aef7). Its header line 38 says the same.
- repo D-2 (A) approved narrowing ts-eval; neither D-2 nor the core-0.3.1 spec noticed the pin (spec R2 and D-5 name only test-release-files.sh and stub-claude.sh as locked edits).
- After the change the web kit's own typescript.yml differs from the core's rules.yml until the kit makes the same edit.
**Options:**
  A. Edit the locked test: RULES_SHA becomes `b38f56ad5e015d54a4efff1d61fc7d801ce8959bc4aad1e26b01b2be572cc134`, and the comments (lines 38, 198 label) say "the web kit's typescript.yml as of core 0.3.1 (C-25)". One task (T5b), under .agent/allow-test-edits. The web kit's typescript.yml gets the same one-line change when you next work there.
  B. Drop C-25 (T4 and T5) from 0.3.1 and move it to 0.4.0. No locked edit; the false positive stays.
  (C. defer: B is the default.)
**Recommendation:** A, because D-2 already approved the rule change and the pin only records the copy; the edit is one constant. Confidence: medium.
  What would change it: wanting the core's rules.yml to stay identical to the kit's until both move together; then B. If it turns out wrong: revert one commit.
**Timeline impact:** A: one small task, minutes. B: none now; C-25 moves to 0.4.0.
