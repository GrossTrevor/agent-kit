# Decisions — core-0-10-0-context

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-10-0-context`.

### D-1: Does the decision-brief format move out of the always-loaded rules, behind a command?            [blocks: the S2 spec, S2 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-26 by spec · **Decided:** 2026-12-26
**Answer (user):** A: the format moves behind kit-status decision template; the rules keep a short rule that points at it. By the user.
**Unblocked:** nothing else
**Why it matters now:** S2 must cut the kit's always-loaded text by 30% (campaign D-3 A), from 15,330 bytes to 10,731. This section is the largest cut there is.
**Context:**
- "Decision briefs" is 2,621 of CORE-RULES.md's 8,902 bytes. It loads in every session and is needed only when a question is asked.
- In a prototype, a short rule that points at the command saves 2,287 bytes. None of the nine rules tests run on it failed.
- The other sections are mostly pinned word by word, so 30% isn't reachable without this one.
- `decision add` refuses a brief in the wrong format, but can't judge weak reasoning (INBOX.md 2). The eval task brief-ask covers the format.

**Options:**
  A. Add `kit-status decision template`, which prints the format and how to file it. The rules keep the duty to write a brief, to check the log first, and the pointer to the command. An agent makes one more call per question.
  B. Keep the format in the rules. S2 then ends near 12%, fails its exit criterion, and D-3's limit needs a re-plan.

**Recommendation:** A, because the format is needed in few sessions and paid for in all. Confidence: medium.
  What would change it: brief-ask failing in the sweep after S2. If it turns out wrong: revert one commit.
**Timeline impact:** A: none. B: a re-plan today.

### D-2: Where do the last 500 or so bytes of the 30% come from?            [blocks: the S2 spec, S2 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-26 by spec · **Decided:** 2026-12-26
**Answer (user):** A: the five longest skill descriptions are shortened, keeping their trigger words; the user applies one patch with the ten sums before the stage. By the user.
**Unblocked:** the S2 spec, S2 prep
**Why it matters now:** the answer decides whether you make locked edits before tonight's stage.
**Context:**
- With the brief format moved (D-1 A), Hawthorne and Moab cut to pointers, and every section that isn't pinned tightened, a prototype reaches 11,120 bytes, 27.5%. Two pinned phrases have to go back, about 100 bytes. The ceiling is 10,731.
- The five longest skill descriptions (moab 430, hawthorne 360, status 307, decide 281, onboard 281) are 1,659 bytes. They load in every session too.
- Those files are pinned: ten sums in `tests/fixtures/render-0.4.0.sha256`, so the edit is yours, as in the campaign's scope limits.
- A description is how the model decides to use a skill, so a cut must keep the trigger words. No eval task tests that.

**Options:**
  A. Shorten those five descriptions, about 550 bytes, keeping each "Use for" trigger. You apply one patch with the ten sums before the stage. The spec quotes the text.
  B. Edit the locked checks that pin rules wording, and cut there. More locked edits, in several files, and it drops wording earlier specs asked for.
  C. Lower the target to 25%. No locked edit, but it changes campaign D-3 and S2's exit criterion, so you approve the campaign again.

**Recommendation:** A, because it is one patch and the text is mostly explanation, not triggers. Confidence: medium.
  What would change it: another test that pins a description. If it turns out wrong: a skill stops being picked up, and its one commit is reverted.
**Timeline impact:** A: a few minutes today. B: an hour or more. C: a re-approval.
