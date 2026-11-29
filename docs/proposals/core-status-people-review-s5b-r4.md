# core-status-people: S5b review, round 4 (T10 and T12, one guard review), with the Codex second opinion

Branch `ship/core-0-4-0-s5b-core-status-people` at 6b7cc36. Scope: `git diff main...HEAD` (merge-base = main = 38b791d):
T10 (d3b7109 test, ae5842d fix) and T12 (b4af344 test, c82b9e0 fix). It was checked on four trees, each from `git
archive` under `$TMPDIR/r4/`: HEAD; ae5842d (T10 alone, T12's pre-change state); main 38b791d (T10's pre-change state);
and 0fc8911 (main before S5 merged, i.e. 0.4.0's floor-less `hawthorne decide`, what R11 compares against).

**Verdict: fix-needed.** T10 is sound: on the floor it only narrows against main, and the one thing it lets through
that main refuses is the bold key `**Confidence:** high` (R3-2's intended fix, D-4 A). T12 fails open against main.

**The brief's premise needs a correction.** Main is no longer the floor-less 0.4.0 that round 2 called "main" (0fc8911).
S5 merged (PR #15), so main 38b791d has S5's whole-line Recommendation scan: `hw_names_other "$rectext" …` at
`main:lib/hawthorne/run.sh:617` and `:644`. Main refuses every Recommendation that names a second option letter
anywhere on the line. T12 swapped that scan for the narrower `jre` pattern. So every spelling of a two-option
recommendation that `jre` misses fails open against main, and against T12's pre-change state too. They are not looser
than 0.4.0, which decides all of them, so R11 holds.

Repros: untracked, written with the file tools, under `.agent/tmp/review-s5b-r4/`. Each takes an optional core dir.
- `floor-r4.sh [<core>] [<cases>] [<mocks>]` runs `hawthorne decide` end to end on a scratch run of both mocks (the web
  mock on branch `trunk`, and the workspace mock), set up the way `tests/test-hawthorne-decide-floor.sh` and
  `tests/test-status-people-review-s5b.sh` do it. It prints the exit code for each case: 0 decided, 2 lint, 3 floor.
- `cases-rec.txt` (focus 1, 49 cases), `cases-conf.txt` (focus 2, 41 cases) and `cases-conf-next.txt` (focus 2, the
  next line, 13 cases).
- `fix-candidate-r4.sh [<core>]`: HEAD's `jre` next to a candidate pattern, as a unit test on 51 Recommendation texts.
  It changes no product code.

## Findings

### R4-1. Two-choice Recommendations that `jre` misses are decided as the first letter (medium: fails open vs main)
- **Where:** `lib/hawthorne/run.sh:609` (`jre`), used at `:627`. There are four gaps:
  - the word separators are lowercase only (`or|and`);
  - one separator is allowed, and `;` and `|` aren't in the set;
  - only `[[:space:]]*` may sit between the separator and the second letter (no `*`, `_`, backtick, quote, `-` or NBSP);
  - there's no `(` before the first letter after `Option`.
- **Classification:** **fails open vs main** (38b791d), and **looser than the pre-change branch** (ae5842d), which
  refuses all of them. It isn't looser than 0.4.0 (0fc8911), which decides all of them, so R11 holds. One form,
  `**A** or **B**`, is in T12's own Known limits, but under D-13 A a fail-open against main gets a fix, whoever wrote it
  down.
- **Repro:** `floor-r4.sh` with `cases-rec.txt`. Every case has options A, B and `(C. defer …)`, `[reversible: yes]`,
  `Confidence: high.` and `Option: A`. Each of these 19 lines exits **0, `D-n decided-by-hawthorne`**, on HEAD on both
  mocks. Main and ae5842d exit 3 ("names no option of the brief, or more than one"):
  - `A OR B`, `A Or B`, `A. Or B`, `A AND B, one file each`;
  - `A and/or B`, `A; B`, `A|B`, `A or, B`, `A-or-B`;
  - `**A** or **B**` (documented), `A or **B**`, `` A or `B` ``, `A or "B"`, `A or _B_`;
  - `Option (A) or Option (B)`, `Option (A) or (B)`, `**Option A** or **Option B**`;
  - `A or<NBSP>B`, `A<NBSP>or<NBSP>B`.
- **Fix:** widen `jre`, as `fix-candidate-r4.sh` does. Allow any case of the word separators, add `;` and `|`, allow one
  or more separators, allow any non-alphanumeric bytes on both sides of them, and allow `[(]?` before the first letter:
  ```bash
  sep='([Oo][Rr]|[Aa][Nn][Dd]|/|\+|&|,|;|\|)'
  jre="^[[:space:]*(]*([Oo]ption[[:space:]]+)?[(]?[A-Z][^A-Za-z0-9]*(${sep}[^A-Za-z0-9]*)+([Oo]ption[^A-Za-z0-9]+)?([A-Z])([^A-Za-z0-9]|\$)"
  ```
  - The candidate refuses all 19 lines above and T12's 7 refused cases, and `A+B`.
  - It keeps every allowed case in `tests/test-status-people-review-s5b.sh` free (finding 2's forms: `A because B …`,
    `A over B`, `B over A`, `A, not C`, `C-19`, `plan B`, `the A/B test`, `B-tree`, `Option A, not Option B`).
  - With the letter check (R4-2), everything it refuses, main refuses too: a joined option letter is a standalone letter to `hw_names_other`. The exception is a run-together spelling such as `A orB`, which HEAD refuses too. It frees only a non-option capital (`A, I think`), which main decides too.
  - Then drop the "`**A** or **B**` … is decided as A" sentence from the release notes.
- **Tests (a new file, since the s5b file is locked):** refuse each of the 19 forms on both mocks, each next to its
  allowed twin, which keeps the letter and states a reason. Re-run T12's allowed list.
- **Source:** claude, with codex. `codex review` P1 gave `**A** or **B**`, and `codex exec` gave `A OR B` and
  `A and/or B`. Its stubbed `cmd_decide` showed main 3 and HEAD 0, matching `floor-r4.sh`.

### R4-2. A capital letter that isn't an option, after a separator, is taken as a second choice (low: false refusal)
- **Where:** `lib/hawthorne/run.sh:609`. `jre`'s second letter is any `[A-Z]`, not one of the brief's options.
- **Classification:** **false refusal**, new in T12. Main and ae5842d decide these, because `hw_names_other` only
  checks the brief's letters. It fails closed, and it isn't documented.
- **Repro:** `floor-r4.sh`, `cases-rec.txt`. Each line exits 3 on HEAD (both mocks) and 0 on main and ae5842d:
  - `A, I think, because it's smaller.`
  - `A and I agree it's smaller.`
  - Codex's `A, I can reverse it in ten minutes.`
- **Fix:** capture the second letter (group 5 in R4-1's candidate) and refuse only when it's one of the brief's
  options. `letters` is only complete after the loop, so keep each Recommendation's text and test it after the loop.
  `fix-candidate-r4.sh` does this, and all three cases come out free. Or, under D-13 A, add a known-limit line: "don't
  start the reason with `I` after a comma".
- **Tests:** the three lines allowed. `A or B` and `A, C` (with C an option) still refused.
- **Source:** claude, and codex (`codex review` P2 "Check that a joined letter names another listed option").

### R4-3. A second option joined by a word other than or/and is decided (low: looser than main, by T12's design)
- **Where:** `lib/hawthorne/run.sh:609`.
- **Classification:** looser than main and ae5842d (exit 3 there, 0 on HEAD, both mocks). This is the narrowing that
  D-4 A and plan T12's goal approved: a letter outside the joined form is read as a reason, as in `B over A because …`.
  It isn't a gap in the pattern, and it isn't in the release notes. So it's a **known limit, not yet documented**. R4-1's
  candidate leaves it as it is.
- **Repro:** `floor-r4.sh`, `cases-rec.txt`: `A vs B`, `A then B`, `A, or perhaps B`, `A or else B`, `A, else B` and
  `A <em dash> B`.
- **Fix:** a known-limit line. "Only `or`, `and`, `/`, `+`, `&`, `,`, `;` or `|` joining a second letter is refused
  (after R4-1). `A vs B`, `A then B` and `A, or perhaps B` are decided as A. Write one letter, then `because`."
- **Source:** claude.

### R4-4. The release notes don't match the code in four places (low: docs)
- **Where:** `docs/specs/core-status-people/release-notes.md`.
  - **:39-42**: "Only a second choice joined to the leading letter is refused". It names markdown as the only gap. It
    leaves out R4-1's other 18 forms, R4-2's false refusal and R4-3's limit.
  - **:24-25**: "Anything else it can't read, it refuses". This is not so for a Recommendation of `A OR B` (R4-1).
  - **:31-32**: `[Confidence: medium]` "the floor can't tell them from the field". In fact `[` is a boundary, so
    `[Confidence: medium]` is the field. It's refused because its value reads `medium]` (the floor says "confidence is
    medium]"). `(Confidence: high)` and `_Confidence: medium_` with nothing before the closing mark are refused the same
    way, on main and HEAD alike. `[Confidence: medium.]` and `(Confidence: high.)` are decided (`floor-r4.sh`,
    `cases-conf.txt` and `cases-conf-next.txt`). That's the period rule at :38.
  - **:28-29**: EM SPACE "the value is missing". The floor actually reads the value as `<EM SPACE>high` and refuses it
    with that value, not with "missing". The refusal is right, but the wording isn't.
  - Also :17: T10's lint now accepts the bold key (`**Confidence:** high`, and `Confidence**:`), and the change lines
    don't say so.
- **Classification:** documentation. Nothing fails open.
- **Fix:** reword those lines in the same fix round. Text only.
- **Source:** claude.

## Checked and dropped
1. **T10, the floor (focus 2):** `hw_conf_present`'s boundary set (start, whitespace, `*`, `(`, `>`, `[`, then `_?`)
   is a subset of main's `[^A-Za-z]`. So the field is present on HEAD only where it was on main. `hw_confs` now reads a
   value after every key, a superset, and every value must be high or medium and agree. A key without a boundary whose
   value runs on into a real key reads as one long value, and that's refused. So the floor can only narrow against main.
   `cases-conf.txt` and `cases-conf-next.txt` confirm this on HEAD (both mocks) and main:
   - `Over-confidence:`, `over_confidence:`, `Self-confidence:`, `2confidence:`, `x_Confidence:`, `__Confidence:`,
     `~`, `|`, `/`, `Suré`, `-Confidence:` and `ISO9000Confidence:` before the key: 0 on main, 3
     (missing) on HEAD. That's R3-1, closed. `"Confidence: high"` and the backtick form are 3 on both (main on the value `high"`, HEAD as missing).
   - `Confidence: high. Self-confidence: low.` and the next line `Over-confidence: low.` or `_Confidence: low._`: 3 on
     both trees.
2. **T10, the lint:** `Confidence[*]*:[*]*` lets in `**Confidence:** high`, `Confidence**: high` and
   `Confidence*:*high`, which main's lint refused (exit 2). HEAD decides them (0). In each one the floor reads exactly
   `high`. This is R3-2's fix, which D-4 A names ("Fix round 3 allows it"). It's looser than main in letter only:
   dropped as intended. Codex's `A. **Confidence:** high.` is the same case. The lint's set otherwise narrows, so
   `smaller.Confidence: high` and `-Confidence:` refuse, which is documented and fails closed.
3. **T10 = the reviewed commits:** `git diff c55e0b9 d3b7109` and `git diff 131cc39 ae5842d` touch only docs that main
   gained since. The test and the three code and doc files are byte-identical to fix round 3, as plan T10 requires.
4. **Focus 1, forms main also refuses on HEAD:**
   - `A  or  B`, `A <em dash> or B`, `A (or B)`, `A+B`, `A/ B`, `A<TAB>or<TAB>B`, `A, and B later` and
     `Option A, Option B` exit 3.
   - `either A or B` exits 3, because no leading letter means no recommendation.
   - `a or b` exits 3, because a lowercase option isn't read.
   - A second `**Recommendation:**` line exits 3, whether it says `B …`, `or B` or `A or B`.
5. **`A or b`:** decided on HEAD, main and ae5842d alike, because `hw_names_other` and `jre` are both case-sensitive on
   the letter. That's not a change.
6. **The Option field:** unchanged code. `A or B`, `A OR B`, `A; B`, `**A** or **B**` and `A-or-B` exit 3 on HEAD
   (both mocks), main and ae5842d.
7. **A second choice on the line after the Recommendation** (`**Recommendation:** A` then `or B …`): main's `rectext`
   only ever held Recommendation lines, so this isn't new.
8. **Tests:** both new files are mode 100755 and end to end on both mocks (R15: each refused case next to an allowed
   twin). `git diff --diff-filter=DM main...HEAD -- tests` is empty, so no test was deleted or edited.
9. **Verify logs:** I didn't run `agent-verify` (a full run was in progress). `full` at 11:58:10, after HEAD's commit
   at 11:43, passes 183/183. That includes `test-status-people-review-s5b.sh` (258), `-s5-r3.sh` (223) and
   `test-hawthorne-decide-floor.sh` (420). gitleaks: no leaks in 4 commits. "Nothing risky in added lines." The
   stack-module warning is expected (shell, covered by `tests/run.sh`).
10. **Change report:** `.agent/change-report.md` is stale. It's from 09:49, with merge-base 0fc8911, the S5 branch. I
    didn't regenerate it. From git: no dependency changes, no adapter files and no deleted tests. The risk path is the
    decide floor (`lib/hawthorne/run.sh`), which plan T10 and T12 explain.
11. **Codex's run touched nothing:** `codex review` ran `agent-verify paths` inside its read-only sandbox. It failed to
    write ("Read-only file system"), and every `.agent/logs` mtime and the verify stamp are unchanged (11:58).

## Codex second opinion
- `codex review --base main`:
  - P1: `**A** or **B**` is decided (R4-1);
  - P2: a joined letter that isn't a listed option, `A, I can reverse it in ten minutes.` (R4-2).
- `codex exec` (REVIEW.md, decided on the branch but refused on main):
  - `A OR B. Confidence: high.` and `A and/or B. Confidence: high.`: main 3, HEAD 0 (R4-1);
  - `A. **Confidence:** high.`: main 2, HEAD 0 (dropped 2, as intended).

## Decision

### D-?: Does R4-1 (two-choice Recommendations that T12's pattern misses) get a fix round before S5b merges, or become a 0.5.0 known limit?   [blocks: core-status-people S5b merge, release-0-5-0 T2]  [reversible: yes]
**Why it matters now:** D-13 A says a fail-open against main gets a fix. HEAD decides 19 two-choice spellings that
main refuses (`A OR B`, `A and/or B`, `A; B`, `**A** or **B**`), so a run can record "A" for a brief that never chose.
**Context:**
- Main 38b791d has S5's whole-line scan (`main:lib/hawthorne/run.sh:644`). T12 replaced it (plan T12, D-4 A).
- 0.4.0 decides all 19 forms, so R11 holds.
- `fix-candidate-r4.sh` refuses all 19 and keeps T12's allowed cases free. Its option-letter check also ends R4-2.
**Options:**
  A. One fix round: the candidate pattern and letter check, a new test file on both mocks, and the release-notes
     wording (R4-4), then a round-5 guard review. About 1-1.5 h.
  B. Known limits: list the 19 forms in the release notes, plus a hawthorne skill line, "write one letter, then
     because". About 15 min. The gap stays open.
  (C. defer: the same as B for 0.5.0. The lead would take B.)
**Recommendation:** A, because D-13 A covers exactly this case, and the fix refuses nothing that main decides. Confidence: medium.
  What would change it: no time before release-0-5-0 T2, then B. If it turns out wrong: round 5 finds a new false
  refusal, which fails closed; undoing it is one revert.
**Timeline impact:** A: S5b's merge moves about 1.5 h, and S6 moves with it. B: about 15 min.
