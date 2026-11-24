### D-?: May T1 also add `--disallowedTools` to the locked tests/stub-claude.sh's `--help` line, so preflight's new check doesn't fail four locked tests?   [blocks: T11]  [reversible: yes]
**Why it matters now:** design §5 makes preflight FAIL when `claude --help` lacks `--disallowedTools` (T10's last bullet, T11). The shared stub's `--help` prints only `--settings --permission-prompts --permission-mode` (tests/stub-claude.sh:5). Four locked tests copy that stub in as `claude` and expect preflight to pass, so T11 would turn tests/run.sh red.
**Context:**
- tests/stub-claude.sh is locked: `.kit/verify.env:38` (PROTECTED_TESTS) names it.
- The stub's users: tests/test-contract.sh:15 (preflight must exit 0 at :102, :177 and :234), test-steps-report.sh:23 and :55, test-steps-report-edges.sh:50 and :81, test-moab.sh:18.
- R2 says T1's edit is the release's only edit to an existing test file, so option A amends R2.
- R11 (the launcher) doesn't need the check. Only design §5's last paragraph adds it.
**Options:**
  A. A one-word edit to stub-claude.sh:5, made in T1 under the same allow-test-edits window. The check stays, and R2 names two files.
  B. Drop the preflight check from 0.3.1 and move it to 0.4.0. Guess: an old CLI then rejects the flag when a segment launches, at night, not at prep.
  C. Make the check a `note`, not a FAIL. The locked tests pass, but an old CLI only gets a warning.
  (Default if nobody decides: B, so nothing locked is edited.)
**Recommendation:** A, because the check moves a 3am failure to prep time, and the edit only adds a word. Confidence: medium.
  What would change it: wanting R2's one-edit rule kept strictly; then B. If it turns out wrong: the stub claims a flag the tests never use; reverting one line undoes it.
**Timeline impact:** none for A, B or C now. B adds a 0.4.0 item.
