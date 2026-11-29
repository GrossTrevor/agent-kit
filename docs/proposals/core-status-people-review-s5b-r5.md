# core-status-people: S5b review, round 5 (T12 fix round 4, guard review), with the Codex second opinion

Branch `ship/core-0-4-0-s5b-core-status-people` at 8eed67b. Scope: the fix round, `git diff 6b7cc36..HEAD` (e1f64e3
test, 7b8bb45 fix: `lib/hawthorne/run.sh` `hw_brief_floor`, `docs/specs/core-status-people/release-notes.md`,
`tests/test-status-people-review-s5b-r4.sh`). I also checked the whole branch against main 38b791d once more for the
floor. Trees from `git archive` under `$TMPDIR/r5/`: `head` (8eed67b), `pre` (6b7cc36, T12 round 1, before this fix) and
`main` (38b791d, whose Recommendation scan is the whole-line `hw_names_other "$rectext"`).

**Verdict: fix-needed.** Round 4's own cases hold: R4-1's 19 forms are refused, R4-2's three are decided and R4-3 is
documented. But the after-loop letter check reads only the **first** capital after the separators, so a non-option
capital in front of a real second option frees the line (R5-1). This is new in round 4: `pre` and main refuse these.
And `jre` reads the `Option` prefix only as `Option` or `option`, so `A or OPTION B` is decided (R5-2, from T12 round 1).
Both fail open against main, so both go to the decision brief at the end. No change breaks R11: 0.4.0 decides all of them.

Repros: untracked, written with the file tools, under `.agent/tmp/review-s5b-r5/`. Each takes an optional core dir.
- `unit-r5.sh [<core> ...]`: each tree's `hw_letter`..`hw_brief_floor`, pulled out with sed and run under
  `set -uo pipefail` (as `bin/hawthorne` runs it), on 58 briefs, one column per tree (0 decided, 1 refused). It covers
  the options sets `std` (A, B, (C. defer)), `wide` (A-D, (E. defer)), `boldB` (`**B.**` at the line start) and
  `norec` (no Recommendation line). Run it as `unit-r5.sh $TMPDIR/r5/main $TMPDIR/r5/pre $TMPDIR/r5/head`.
- `cases-r5.txt` and `cases-r5-tworec.txt`: cases for round 4's `../review-s5b-r4/floor-r4.sh <core> <cases>`, which
  runs `hawthorne decide` end to end on a scratch run of both mocks (exit 0 decided, 2 lint, 3 floor).
- `fix-candidate-r5.sh [<core>]`: the tree's own `jre` and letter check next to a candidate, as a unit test on 91
  Recommendation texts. It changes no product code.
- `nounset-r5.sh [<core>]`: check 3, the empty `rtexts` array under `set -u`.

## Findings

### R5-1. A non-option capital before a joined option hides it: `A, I or B` is decided as A (medium: fails open vs main, new in round 4)
- **Where:** `lib/hawthorne/run.sh:635-637`, with `jre` at `:611`. Group 5 is the first capital that follows the
  separator chain and has a non-alphanumeric after it. When that capital isn't one of the brief's options (`I`, `X`,
  `O`), the check sets nothing and never looks at the rest of the chain.
- **Classification:** **fails open vs main** (38b791d), and **looser than the pre-change branch** (6b7cc36), which
  refused all of these, because its second letter was any `[A-Z]`. It's a side effect of R4-2's fix. 0.4.0 decides them
  too, so R11 holds. The release notes don't cover it: :44-45 say only that a non-option capital "is not a second
  choice", not that it frees an option after it.
- **Repro:** `floor-r4.sh $TMPDIR/r5/head cases-r5.txt` and `cases-r5-tworec.txt`, Option `A`, options A, B and
  `(C. defer …)`, `Confidence: high.`. Each of these exits **0, `D-n decided-by-hawthorne`**, on HEAD on both mocks, and
  **3** ("names no option of the brief, or more than one") on main on both mocks. `unit-r5.sh` gives main 1, pre 1,
  head 0 for each one:
  - `A or X or B`, `A, I or B`, `A, X, B`, `A or Z/B`, `A, O or B`;
  - a second line, `**Recommendation:** A, I or B. Confidence: high.`, under `A because it's smaller.`
  - Codex's `codex exec` found `A or X or B` on its own (main 1, HEAD 0).
- **Fix:** walk the chain. After the leading letter, match `^[^A-Za-z0-9]*(sep[^A-Za-z0-9]*)+(option prefix)?([A-Z])`
  plus a boundary again and again. Refuse at the first capital that is another of the brief's options. Step over a
  non-option capital only when another separator chain follows it. That way `A, I think, …` and `A and I agree …` stay
  free, but `A, I or B` doesn't. `cand_joined` in `fix-candidate-r5.sh` does this in about 12 lines. It must run after
  the loop, as now, since `letters` is complete only then.
- **Tests (a new file; the s5b and s5b-r4 files are locked):** the five forms and the second-line form refused on both
  mocks, each next to an allowed twin (`A, I think, because …`, `A, I, and the team agree.`).
- **Source:** claude, with codex (`codex exec`).

### R5-2. The `Option` prefix is read only as `Option` or `option`: `A or OPTION B` is decided (low-medium: fails open vs main, since T12 round 1)
- **Where:** `lib/hawthorne/run.sh:611`, `([Oo]ption[^A-Za-z0-9]+)?`. With `OPTION`, the `[A-Z]` lands on `O` with
  `P` after it, and the anchored match fails. Round 4 made the separators case-free (`OR`, `AND`) but not this prefix.
  The same gap covers `Options B`. The second letter's right boundary is `[^A-Za-z0-9]`, where main's is `[^A-Za-z]`,
  so `A or B2` is decided as well.
- **Classification:** **fails open vs main**. It's the same on `pre` (missed by round 4, not new). 0.4.0 decides them, so
  R11 holds. Not documented.
- **Repro:** `floor-r4.sh`, `cases-r5.txt`. These exit **0** on HEAD and **3** on main, on both mocks:
  `A or OPTION B`, `A, OPTION B`, `A / OPTION-B`, `A or Options B` and `A or B2`. The same holds as a second
  Recommendation line (`cases-r5-tworec.txt`). `unit-r5.sh` gives main 1, pre 0, head 0.
- **Fix:** a case-free prefix `([Oo][Pp][Tt][Ii][Oo][Nn][Ss]?[^A-Za-z0-9]+)?`, and the boundary `([^A-Za-z]|$)` after
  the second letter. Both are in `fix-candidate-r5.sh`. The leading part stays `hw_letter`'s: a leading `OPTION A` already
  gets no letter, so it's refused as "none".
- **Tests:** the five forms refused, each with a twin (`A over OPTION B: it's smaller.`).
- **Source:** codex (`codex review` P2 and `codex exec`), and claude (`Options`, `B2`).

### R5-3. An invisible character inside the joining word: `A o<ZWSP>r B` is decided (low: fails open vs main, adversarial only)
- **Where:** `lib/hawthorne/run.sh:610`. `sep` matches the bytes `or`, so a ZERO WIDTH SPACE between them breaks it.
- **Classification:** fails open vs main (main 1, HEAD 0 and pre 0 in `unit-r5.sh`). No lead writes this by accident. It's
  the same class as the KELVIN SIGN line already in Known limits (:36-37).
- **Fix:** a known-limit line: "A joining word with a non-ASCII character inside it (a zero-width space, say) isn't read
  as a separator." The candidate doesn't change it.
- **Source:** claude.

### R5-4. The leading letter repeated is refused: `A or A`, `A and A alone` (low: false refusal, fails closed)
- **Where:** `lib/hawthorne/run.sh:636`. Group 5 is checked against `letters` but not against the leading letter.
- **Classification:** **false refusal**, new in T12 (pre refuses too). Main decides these, because `hw_names_other` skips
  the chosen letter. It fails closed and isn't documented.
- **Repro:** `floor-r4.sh`, `cases-r5.txt`: exit 3 on HEAD on both mocks, 0 on main.
- **Fix:** with R5-1's fix, skip a joined letter equal to the leading one (`cand_joined` does). Otherwise add a
  known-limit line.
- **Source:** codex (`codex review` P3).

### R5-5. The release notes, against the code (low: docs)
- **:43** lists `a OR b` among the refused second choices. It's refused only because a lowercase letter isn't an option
  ("option none isn't the brief's recommendation (none)", both mocks), and `A or b` is decided. Write `A OR B`.
- **:42-45** don't say that only the first capital after the separators is read (R5-1), or that the prefix must be
  `Option` or `option` (R5-2). If R5-1 and R5-2 are fixed, the wording holds as written.
- **:25-26**: "A Recommendation is refused only for the second-choice forms listed below". It is also refused when it
  doesn't open with a capital letter (`either A or B works`) and when two Recommendation lines disagree.
- **:41** says `C-19` leaves the recommendation as A. That holds after `because`, but `A, C-19 says so` is refused (the
  comma joins C). It fails closed.
- Checked and right, end to end on both mocks (`cases-r5.txt`). The bold key (:18) is accepted and decided. The EM SPACE
  value (:29-30) reads "confidence is <EM SPACE>high". `[Confidence: medium]` reads `medium]` and is refused, and
  `[Confidence: medium.]` is decided (:32-33). `smaller.Confidence: high` is refused (:34).
  `Confidence: high — the tests pin it.` is refused (:40). `Over-confidence: low.` on the next line is refused (:28-29).
  `A vs B`, `A then B` and `A, or perhaps B` are decided (:46-47).
- **Classification:** documentation. Nothing fails open.
- **Source:** claude.

## Checked and dropped
1. **Round 4's repros on HEAD (check 1):** `floor-r4.sh $TMPDIR/r5/head` with `cases-rec.txt`, on both mocks. All 19 of
   R4-1's forms exit 3. R4-2's `A, I think, …` and `A and I agree …` exit 0, and Codex's `A, I can reverse it in ten
   minutes.` exits 0 (`cases-r5.txt`). R4-3's six (`A vs B`, `A then B`, `A, or perhaps B`, `A or else B`,
   `A, else B`, `A <em dash> B`) exit 0 and are documented at :46-47. `fix-candidate-r5.sh $TMPDIR/r5/head` agrees for
   every T12 and R4 case.
2. **Repeated separators give the right letter (check 2):** under POSIX leftmost-longest matching, group 5 is decided
   one way. A capital can be eaten by `sep` only as the `O` of `Or` or the `A` of `And`, which have a letter after them.
   Group 5 needs a non-alphanumeric after it, so the two readings never overlap. `A or B or C`, `A, B or C`,
   `A or Or B` and `A, AND B` all read B and are refused on every tree. The only wrong-letter case is R5-1's non-option
   capital.
3. **Letters past C (check 2):** with A-D and `(E. defer)`, `A or D`, `A, D`, `A or E` and `D or B` are refused on
   every tree, and `D because …` is decided. `A or F` (F isn't an option) is decided on main and HEAD alike.
4. **An unusual Options list (check 2):** an option written `**B.**` at the line start isn't in `letters`, because the
   `**` line resets `inopts`. So `A or B` is decided on main and HEAD alike. That's not a change. (Reading the code, `- **B.** …` is read: `ore` takes the bullet first.)
5. **Two Recommendation lines:** each line goes through `jre` separately, and `recs` must agree. `A or B` on the second
   line is refused. Only R5-1's and R5-2's spellings get through, as on one line.
6. **The empty `rtexts` array (check 3):** `bin/hawthorne:31` is `set -uo pipefail`, so the floor runs under `set -u`. On
   bash 5.3 the empty loop runs zero times, and a brief with no Recommendation line is refused ("confidence is missing").
   Confidence is read only on a Recommendation line and the line after it, so with none it is always "missing". On bash older than
   4.4, `"${rtexts[@]}"` is "unbound" when empty. That aborts only the `$(...)` subshell, and both call sites are
   `if ! floor=$(hw_brief_floor …)` (`run.sh:707`, `:718`), so `cmd_decide` takes the refusal branch and exits 3, with an
   empty reason. `nounset-r5.sh` shows it by making the loop's array an unset name: "refused (exit 3 in cmd_decide),
   reason=[]". The array is empty only when `nrec` is 0, which is refused anyway. So it fails closed either way, and
   main's core already loops over arrays the same way (`lib/common.sh`, `bin/kit-info`).
7. **Words between the letters (R4-3's documented limit):** `A or I guess B`, `A or, I'd say, B` and `A or Opt. B` are
   decided on HEAD and pre, and refused on main. They fall under :46 ("joined by any other word"), which D-4 A and plan
   T12 approved. The candidate leaves them as they are.
8. **The rest of the branch against main:** T10's `hw_conf_present`, `hw_confs` and lint
   (`lib/status/decisions.sh:56`) are unchanged since round 4, which checked them. `git diff 6b7cc36..HEAD` touches only
   the two lines and the loop above, the comment and the notes. The Option field's scan (`hw_names_other "$2"`) is
   unchanged.
9. **Tests:** `tests/test-status-people-review-s5b-r4.sh` is new, mode 100755, with 536 cases end to end on both mocks,
   each refused form next to an allowed twin (R15). `git diff --name-status main...HEAD -- tests` shows three added
   files and nothing modified or deleted. It pins R4-3 as allowed, a known limit rather than an implementation detail.
10. **Verify logs:** I didn't run `agent-verify` (a full run was in progress). `full` at 12:29, after HEAD's commit at
    12:21, passes 184/184. That includes `test-status-people-review-s5b-r4.sh` (536), `-s5b.sh` (258) and
    `test-hawthorne-decide-floor.sh` (420), plus shellcheck (265 files). gitleaks: no leaks in 6 commits. "Nothing risky
    in added lines."
11. **Change report:** `.agent/change-report.md` is stale (merge-base 0fc8911, the S5 branch). I didn't regenerate it.
    From git, `main...HEAD` touches 6 files: no dependency changes, no adapter files, no deleted tests. The risk path is
    the decide floor (`lib/hawthorne/run.sh`), which plan T10 and T12 explain.
12. **Codex touched nothing:** `git status --short` after both runs shows only the untracked round-4 report.

## Codex second opinion
- `codex review --base main`:
  - P2: `A or OPTION B` is decided, though `A or Option B` is refused (R5-2);
  - P3: `A and A alone` with `Option: A` is refused (R5-4).
- `codex exec` (REVIEW.md, fail-opens vs main): `A or X or B` (R5-1) and `A or OPTION B` (R5-2). In each, 38b791d
  returned 1 and HEAD returned 0, from each tree's `hw_brief_floor`, matching `unit-r5.sh` and `floor-r4.sh`.

## Decision

### D-?: Do R5-1 and R5-2 (two-choice Recommendations that round 4's floor decides and main refuses) get one more tightening fix before S5b merges, or become 0.5.0 known limits?   [blocks: core-status-people S5b merge, release-0-5-0 T2]  [reversible: yes]
**Why it matters now:** D-13 A gives a fail-open vs main one tightening fix, and round 4 was that fix. Its letter check
opened R5-1 (`A, I or B`), and R5-2 (`A or OPTION B`) is still open, so a run can record "A" when the brief never chose.
**Context:**
- Main 38b791d refuses both (whole-line scan, `main:lib/hawthorne/run.sh:644`). 6b7cc36 refused R5-1. 0.4.0 decides
  both, so R11 holds (this report, R5-1 and R5-2).
- `fix-candidate-r5.sh` (about 12 lines) refuses all 10 forms. It keeps every T12, R4-2 and R4-3 case and every allowed twin in the s5b-r4 test as it is, and it
  refuses nothing main decides that HEAD does not already refuse (a run-together `A orB`, R4-1).
- AGENTS.md: every guard round so far has found new spellings.
**Options:**
  A. A fix round: the candidate, a new test file on both mocks, notes R5-5, then a round-6 review. About 1-1.5 h.
  B. Known limits: name both forms in the notes and add a skill line, "one letter, then `because`". About 15 min. The
     gap stays open.
  (C. defer: the same as B for 0.5.0. The lead would take B.)
**Recommendation:** A, because R5-1 is a regression that round 4 made, and the fix only narrows. Confidence: medium.
  What would change it: no time before release-0-5-0 T2, then B. If it turns out wrong: round 6 finds another
  spelling. Undoing it is one revert.
**Timeline impact:** A: S5b's merge moves about 1.5 h, and S6 moves with it. B: about 15 min.
