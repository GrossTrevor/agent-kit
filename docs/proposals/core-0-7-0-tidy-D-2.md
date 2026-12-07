### D-2: Where should the rule "stop what you started; don't poll what notifies you" go?   [blocks: T9, T10]  [reversible: yes]
**Why it matters now:** the agent prompts and skills are pinned sources, so putting the rule there needs a locked edit you'd make at Tuesday's check-in.
**Context:**
- `tests/fixtures/render-0.4.0.sha256` pins every `agents/*.md` and `skills/*/SKILL.md` on both mocks; `rules/CORE-RULES.md` isn't pinned.
- Campaign D-7 A: a stage's tasks that need a pinned or locked edit are either edited by you at the check-in or kept out of the night.
- Every agent loads CORE-RULES through the installed rules. Whether each subagent gets them is a guess, unchecked.
- Polling has mostly stopped since 2026-11-17 (INBOX-2, item 6), so this rule mainly keeps it that way.
**Options:**
  A. CORE-RULES.md only, a `## Background work` section. No locked edit, and it runs unattended.
  B. Also one line in the five agent prompts and in the ship and hawthorne skills. Covers subagents for sure, but needs 14 recomputed sums at the check-in, next to S2b's own sum edits.
  C. Defer: no rule in 0.7.0, only `kit-info tidy`.
**Recommendation:** A because it adds no locked edit to a stage on the budget's last spare night. Confidence: medium.
  What would change it: finding that subagents don't receive the installed rules.
  If it turns out wrong: polling returns in subagent transcripts; B becomes a backlog entry for v0.8.0's bounded sum edit.
**Timeline impact:** none for A or C; B adds about 20 minutes to Tuesday's check-in.
