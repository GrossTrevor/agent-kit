### D-?: When the user changes a Hawthorne answer to deferred or superseded, should K-2's one-Decided, one-Unblocked rule apply too?   [blocks: T15 follow-up, T16]  [reversible: yes]
**Why it matters now:** R23 says "confirms or changes", but design §8 limits K-2 to the decided edge, and T15 built that. A deferred change still leaves K-2's damage.
**Context:**
- R23: "WHEN the user confirms or changes a decided-by-hawthorne entry, THE entry SHALL keep one **Decided:** date (the user's) and one **Unblocked:** line."
- design.md §8: "K-2 changes only what the decided-by-hawthorne → decided edge writes."
- lib/status/decisions.sh:125 fixes the line only when the new meta is `**Decided:**`.
- `.agent/review/repro-k2-change-to-deferred.sh`: after deferred-with-default, Hawthorne's **Decided:** and the user's **Deferred:** share the status line, two **Unblocked:** lines remain, and `decision list` reports Hawthorne's date. After superseded, Hawthorne's **Unblocked:** stays.
**Options:**
  A. Widen K-2 to every user answer on a decided-by-hawthorne entry: drop Hawthorne's date and Unblocked line, keep its answer as history. About 5 awk lines and a new test file.
  B. Keep the narrow fix and reword R23 to "confirms (decided)". No code; the other two edges wait for 0.4.0 piece e.
  C. defer: B ships.
**Recommendation:** B, because 0.3.1 is fixes-only and the decided edge is the common one. Confidence: medium.
  What would change it: you often defer or supersede Hawthorne's answers. If it turns out wrong: a deferred entry shows two dates; a 0.4.0 fix tidies new entries.
**Timeline impact:** A about 30 minutes plus a review round. B none.
