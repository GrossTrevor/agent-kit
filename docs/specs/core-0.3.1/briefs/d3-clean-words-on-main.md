### D-3: tests/test-clean.sh fails on main because repo D-2's answer names a cloud library. How should it be cleared?   [blocks: T1, T3, T5, T7, T9, T11, T13, T15, T16]  [reversible: yes]
**Why it matters now:** tests/run.sh fails on main, so `agent-verify fast` and Hawthorne preflight fail too, and no task can show a passing verify. Agents may not write decisions.md, so the change is yours.
**Context:**
- `bash tests/test-clean.sh`: "not ok - no personal or employer-specific words in the core", at docs/specs/decisions.md:24. That's your answer to repo D-2, committed in 32f12ad.
- AGENTS.md: "The core never names a kit, a person, an employer…". test-clean scans docs/specs/ too, though releases leave it out (.gitattributes).
- The 0.3.1 spec files pass the check.
**Options:**
  A. Edit that one answer line on main to say "a construct call" instead of naming the library, and commit it. A minute's work. The meaning is unchanged.
  B. Make test-clean skip docs/specs/. It's a locked test, and this loosens a check. Not advised.
  C. Leave it. Every verify stays red until someone fixes it.
**Recommendation:** A, because it keeps the check as strict as it is and changes only wording you wrote. Confidence: high.
  What would change it: wanting decision logs to be immutable history; then supersede D-2 with a reworded entry instead. If it turns out wrong: nothing breaks; `git revert` restores the line.
**Timeline impact:** A none. B adds a locked-test edit. C blocks every task.
