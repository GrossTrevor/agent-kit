# core-status-people: S5b review, round 6 (T12 fix round 5, guard review), with the Codex second opinion

Branch `ship/core-0-4-0-s5b-core-status-people` at 8ba1450. Scope: round 5's fix round, `git diff 8eed67b..HEAD`
(94290f6 test `tests/test-status-people-review-s5b-r5.sh`, 6eff6f8 fix: `lib/hawthorne/run.sh` `hw_brief_floor`,
`docs/specs/core-status-people/release-notes.md`), plus the whole branch's floor against main 38b791d once more. Scratch
trees from `git archive`: `$TMPDIR/r6/head` (8ba1450) and `$TMPDIR/r6/main` (38b791d); round 5's `$TMPDIR/r5/head`
(8eed67b, round 4's fix) and `$TMPDIR/r5/pre` (6b7cc36, T12 round 1). `$TMPDIR/r6/cand2` is HEAD plus the R6-1 candidate.

**Verdict: fix-needed.** Round 5's own cases hold: R5-1's and R5-2's forms are refused on both mocks, R5-4's are
decided, and round 4's and T12's cases are unchanged. The walk ends on every input I tried. But a **digit** in a joined
run still ends the walk early: `A or X2 or B`, `A, V2, or B`, `A, 2, B` and `A / [1] / B` are decided as A, and main
refuses them (R6-1). That fails open against main. It dates from T12 round 1, so round 5 didn't cause it, and the
release notes say these forms are refused. Codex found the same class on its own. The fix is one regex line, which
narrows only. Under D-13 A and D-5 this is the last guard round tonight, so the choice between that fix and a known
limit is in the decision brief at the end. Nothing else fails open. 0.4.0 decides all of these, so R11 holds.

Repros: untracked, written with the file tools, under `.agent/tmp/review-s5b-r6/`. Each takes an optional core dir.
- `unit-r6.sh [<core> ...]`: each tree's `hw_letter`..`hw_brief_floor`, pulled out with sed and run under
  `set -uo pipefail`, on 72 briefs, one column per tree (0 decided, 1 refused). `UNIT_LOCALE=en_US.utf8` runs it with
  `LC_ALL` unset.
- `perf-r6.sh [<core> ...]`: 10 long Recommendation shapes, timed, with a 120 s timeout (`PERF_KB`, `PERF_SHAPES`).
- `fix-candidate-r6.sh [<core>] [<dest>]`: copies a tree to `<dest>` and applies the R6-1 candidate there.
- `cases-r6.txt`, `cases-r6-tworec.txt`, `cases-r6-notes.txt`: for round 4's `../review-s5b-r4/floor-r4.sh <core>
  <cases>`, which runs `hawthorne decide` end to end on a scratch run of both mocks (exit 0 decided, 2 lint, 3 floor).

## Findings

### R6-1. A digit in a joined run ends the walk: `A or X2 or B`, `A, 2, B` are decided as A (low-medium: fails open vs main)
- **Where:** `lib/hawthorne/run.sh:614` (`re2`), with the step at `:646`. Both gaps in `re2` are `[^A-Za-z0-9]*`, so
  the remaining text can't start with a digit. A non-option capital's boundary is `[^A-Za-z]` (round 5 widened it so
  `B2` counts). So `X` in `X2` matches with `2` as its boundary. The step keeps the boundary, so `s` becomes `2 or B`,
  and `re2` fails on the `2`. The walk ends without reaching `B`. A bare number between separators (`A, 2, B`,
  `A / [1] / B`) and a number after a capital and hyphen (`A or X-19 or C`) stop it the same way. So does a number after
  the prefix (`A or Option 2 B`), because the prefix's tail is `[^A-Za-z0-9]+`.
- **Classification:** **fails open vs main** (38b791d refuses every form). It is **not new in round 5**: 8eed67b and
  6b7cc36 decide the same forms, except `A or X-19 or C`, which 6b7cc36 refused and round 4's stepping freed. 0.4.0
  decides all of them (R11 holds). It is **not a documented limit**. `release-notes.md:45-47` say "Every capital in a run
  joined by those separators is checked", and say a non-option capital frees nothing "unless another joined capital
  follows it". `:47` adds "A capital followed by a digit counts as a letter". By that text, `A or X2 or B` is refused.
  It's realistic only for a version-like name between two letters (`A, V2, or B`), so it's unlikely by accident.
- **Repro:** `unit-r6.sh $TMPDIR/r6/main $TMPDIR/r5/pre $TMPDIR/r6/head $TMPDIR/r6/cand2` gives main 1, HEAD 0 for
  `A or X2 or B`, `A, V2, or B`, `A or A2 or B`, `A, S3 or B`, `A or X9/B`, `A, I2, B`, `A / [1] / B`, `A or X-19 or C`,
  `A, 2, B`, `A or 3 or B` and `A or Option 2 B`. The same holds under `UNIT_LOCALE=en_US.utf8`. End to end,
  `floor-r4.sh $TMPDIR/r6/head cases-r6.txt` exits **0, `D-n decided-by-hawthorne`**, on both mocks for the first five.
  `floor-r4.sh $TMPDIR/r6/main cases-r6.txt` exits **3** for them. `cases-r6-tworec.txt` shows the same on a second
  Recommendation line under `A because it's smaller.`: HEAD 0, main 3, on both mocks.
- **Fix:** in `re2`, make each `[^A-Za-z0-9]` a `[^A-Za-z]`:
  `re2="^[^A-Za-z]*(${sep}[^A-Za-z]*)+([Oo][Pp][Tt][Ii][Oo][Nn][Ss]?[^A-Za-z]+)?([A-Z])([^A-Za-z]|\$)"`
  (`fix-candidate-r6.sh $TMPDIR/r6/head $TMPDIR/r6/cand2`). Every refusal it adds has a non-letter on each side of an
  option letter, which main's `hw_names_other` refuses too. In both unit tables, no row has main 0 and cand2 1. The
  candidate keeps every allowed twin: `A, V2, because B needs a migration`, `A because C-19 says so`, `A or 2 files: …`
  and `A or Option 2 files: …` are still decided.
  On cand2, `tests/test-status-people-review-s5b-r5.sh` (366), `-s5b-r4.sh` (536), `-s5b.sh` (258), `-s5-r3.sh` (223)
  and `test-hawthorne-decide-floor.sh` (420) all pass unchanged, 1,803 cases. `unit-r5.sh` gives HEAD's column on every
  round-5 case, and `cases-r6-notes.txt` changes only `A or X2 or B` (0 to 3, both mocks). Notes: drop nothing, and
  `:47` then holds as written.
- **Tests (a new file; the earlier s5b files are locked):** `A or X2 or B`, `A, V2, or B`, `A, 2, B`, `A / [1] / B`,
  `A or X-19 or C`, `A or Option 2 B` and the second-line form refused on both mocks, each next to an allowed twin
  (`A, V2, because B needs a migration.`, `A or 2 files: it's smaller.`, `A because C-19 says so.`).
- **Source:** claude, and codex (`codex exec`: `A or X2 or B`, `A or A2 or B`, `A or X-19 or C`, `A / [1] / B`).

### R6-2. The release notes, against the code (low: docs)
- **:45-47** promise more than the code does, as R6-1 shows. With R6-1's fix they hold. Without it, they need a
  known-limit line: "A digit inside the joined run (`A or X2 or B`, `A, 2, B`) ends the check."
- **:24-26** (R5-5's third item, still open): "A Recommendation is refused only for the second-choice forms listed
  below". It is also refused when it doesn't open with a letter the floor reads: `either A or B works` and `"A" or "B"`
  both exit 3 with "option A isn't the brief's recommendation (none)" (`cases-r6-notes.txt`, both mocks). It is also
  refused when two Recommendation lines disagree. All of these fail closed. A suggested wording: "…refused for the
  second-choice forms below, or when it doesn't open with one option letter".
- **:45** "markdown, quotes or spaces around either letter": quotes around the **leading** letter (`"A" because …`) are
  refused as "none", because `hw_letter` reads `*` and `(` but not quotes. Main does the same. It fails closed.
- Every other floor example in the notes matches the code end to end, on both mocks (`cases-r6-notes.txt` on HEAD).
  Decided: `A because B needs a migration`, `plan B`, `B-tree`, `A because C-19's floor …`, `A, I think, …`, `A or A`,
  `A because C-19 says so`, ZWSP in `or`, `A vs B`, `A then B`, `A, or perhaps B`. Refused: `A or B`, `A/B`, `A OR B`,
  `Option A or Option B`, `A or OPTION B`, `A, B`, `A & C`, `A + B`, `A; B`, `A | B`, `A and B`, `**A** or **B**`,
  `A or X or B`, `A, I or B`, `A or B2`, `A, C-19 says so`.
- **Classification:** documentation. Nothing fails open beyond R6-1.
- **Source:** claude.

### R6-3. The walk is quadratic in the joined run's length (low: fails closed; new in round 5)
- **Where:** `lib/hawthorne/run.sh:643-647`. Each step copies the rest of the line (`s=${s:…}`), once per joined
  capital.
- **Classification:** not fail-open. Main takes 0.04 s on every shape. HEAD takes about 10 s at 100 KB and 27-38 s at
  200 KB, on a line of `, X` repeated. Twice that per `decide`, since the floor runs on the brief and on the logged
  entry. It would pass a lead's 120 s Bash timeout at about 350 KB. The first floor call runs before `hw_file_brief`, so
  a timeout there writes nothing. No real brief comes near that: a real joined run is under ten capitals.
- **Repro:** `perf-r6.sh $TMPDIR/r6/main $TMPDIR/r5/head $TMPDIR/r6/head`. Shapes `walk-X`, `walk-X-then-B`,
  `walk-or-X-then-B` and `lead-repeated` take 6-10 s on HEAD, against 0.03-0.05 s on main and 8eed67b. The other six
  shapes take under 0.11 s on every tree, including 100 KB of separators with or without a final `B`, separators only,
  and non-ASCII bytes. `PERF_KB=200 PERF_SHAPES="walk-X walk-X-then-B lead-repeated" perf-r6.sh …` confirms the
  quadratic growth.
- **Fix:** none needed for 0.5.0. A later version could stop the walk after, say, 64 capitals and refuse. That fails
  closed and refuses nothing a real brief writes.
- **Source:** claude, and codex (`codex exec`: 16,000 ` / X` links take 2.9 s, against 0.04 s on main).

## Checked and dropped
1. **Round 5's repros on HEAD (check 1):** `unit-r5.sh $TMPDIR/r6/main $TMPDIR/r5/pre $TMPDIR/r5/head $TMPDIR/r6/head`.
   R5-1's five forms and R5-2's five forms (`A or OPTION B`, `A, OPTION B`, `A / OPTION-B`, `A or Options B`,
   `A or B2`) give HEAD 1. R5-4's `A or A` and `A and A alone` give HEAD 0. End to end: `floor-r4.sh $TMPDIR/r6/head`
   with `../review-s5b-r5/cases-r5.txt` and `cases-r5-tworec.txt` exits 3 for every R5-1/R5-2 form and 0 for R5-4's,
   on both mocks. Round 4's `cases-rec.txt` has R4-1's 19 refused and R4-2's three decided. R4-3's documented limits are
   decided (`A or I guess B`, `A or, I'd say, B`, `A or Opt. B`), and R5-3's ZWSP form is decided (documented, :50-51).
   The Confidence lines in `cases-r5.txt` give the same exits as round 5 reported.
2. **Termination (check 2):** each pass consumes at least a separator and a capital (2+ bytes), since only the
   boundary is kept, so `s` gets shorter every pass. Empty, separators only, `A or`, `A, , , , ,`, `\xff\xfe` bytes and
   100-200 KB lines all end (`unit-r6.sh`, `perf-r6.sh`). A capital can't hide inside a separator or the prefix and be
   skipped: inside `or`, `and` and `option` a capital always has a letter after it, and the joined letter needs a
   non-letter there.
3. **Stepping over non-option capitals (check 2):** `A or A or B`, `A, I, A or B`, `A, I, X, O, B`,
   `(A) or (A) or (B)` and `A, I, A, X, A, O, A, Z, A or B` are refused. `A, A, A`, `A or I or A`,
   `Option A or Option A` and the same run without `B` are decided. Main gives the same on every one of these.
   With options A-D and `(E. defer)`, `A or X or D`, `A, F, D`, `A, I, E` (the deferral) and `A or D2` are refused,
   `D or D or C` is refused and `D, F, G, H` is decided, all the same as main.
4. **`Option` prefix spellings (check 2):** `OPTIONS B`, `option- B`, `Option:B`, `option-B`, `OpTiOn B`, `Option(B)`,
   `**OPTION B**`, `Options: B`, `OPTION<NBSP>B` and `A, X or OPTION B` are refused on HEAD, as on main.
   `A or OptionB` is decided on main and HEAD alike (no boundary before the B). `A or Option Option B` is decided on
   HEAD and refused on main. That's the documented "any other word" class (:52-53), like `A or Opt. B`.
5. **The locale:** `UNIT_LOCALE=en_US.utf8 unit-r6.sh` gives the same table as under C, so the floor's
   `local LC_ALL=C` holds for `=~`, `${#…}` and `${s:…}`, including invalid UTF-8 bytes.
6. **Anything main refuses that HEAD now decides (check 3):** against 8eed67b, HEAD decides only R5-4's forms (`A or A`,
   `A, A, A`, `Option A or Option A`), and main decides those too. Against main, what HEAD decides beyond R6-1 is D-4 A's
   narrowing (a reason naming another option), documented at :41-42, plus the documented "other word" limits.
   Codex's `codex review` P2 (`A or possibly B; either works`) and its `A / [X](#x) / B` both belong to that class
   (:52-53, `A, or perhaps B`). Dropped as documented known limits.
7. **Both mocks end to end (check 5):** every case file above runs `hawthorne decide` on scratch runs of `web` and
   `workspace`, and gives the same exits on both. A decided case leaves `D-n decided-by-hawthorne`, and a refused one
   exits 3. The two-line form in `../review-s5b-r5/cases-r5-tworec.txt` had no `What would change it:` line, so on HEAD a
   brief that gets past the floor hits the lint instead (exit 2). `cases-r6-tworec.txt` adds the line.
8. **Tests:** `tests/test-status-people-review-s5b-r5.sh` is new (`git diff --stat 8eed67b..HEAD`), mode 100755,
   clean under `shellcheck -x -S style`, with no run of twelve digits. It has 366 cases on both mocks, each refused form
   next to an allowed twin. It pins R4-3's limits as allowed, which is a documented limit, not an implementation detail.
   `git diff --name-status main...HEAD -- tests` shows only added files.
9. **Verify logs:** I didn't run `agent-verify` (a run was in progress). The stamp is `full` at 12:55:50, after HEAD's
   commit at 12:47:49, and passes 185/185. That includes `test-status-people-review-s5b-r5.sh` (366), `-s5b-r4.sh`
   (536), `-s5b.sh` (258), `-s5-r1/-r2/-r3` and `test-hawthorne-decide-floor.sh` (420). gitleaks found no leaks in 9
   commits, and the added lines have nothing risky. No stack module checks this repo, so nothing was typechecked or
   linted by a stack; shellcheck runs inside `tests/run.sh`.
10. **Change report:** `.agent/change-report.md` is stale (09:49). I didn't regenerate it. From git, `main...HEAD`
    touches 8 files: `lib/hawthorne/run.sh` and `lib/status/decisions.sh` (the decide floor and the lint, the risk paths
    plan T10 and T12 explain), the spec's `decisions.md` and `release-notes.md`, and four new test files. It has no
    dependency changes, no adapter files and no deleted tests.
11. **Codex touched nothing:** `git status --short` after both runs shows only the untracked round-4 and round-5
    reports.

## Codex second opinion
- `codex review --base main`: one P2, `A or possibly B; either works` decided (main 1, HEAD 0). That's the documented
  "joined by any other word" limit (:52-53), which D-4 A approved. Dropped (item 6).
- `codex exec` (REVIEW.md, fail-opens vs main not in the notes, and termination):
  - `A or X2 or B`, `A or A2 or B`, `A or X-19 or C` and `A / [1] / B` give main 1, HEAD 0. That's R6-1, matching
    `unit-r6.sh`.
  - `A / [X](#x) / B` is the "other word" class. Dropped.
  - The walk terminates, and 16,000 ` / X` links take 2.9 s against main's 0.04 s. That's R6-3.
- Both models reached the digit class on their own. I've seen nothing outside the documented limits that both missed.

## How likely a seventh round finds more
With R6-1's candidate, the gaps in `re2` take every non-letter byte. The walk now stops only at letters: lowercase
words, capitalised words, `Opt.`, a ZWSP inside `or`, `Option Option`. All of them are in the documented "any other word"
and invisible-character limits (:50-53). A seventh round would review one changed line. I'd put the chance that it finds
a new fail-open vs main, outside those documented classes, at about 10-20% (a guess). Without the fix, R6-1 stays open
and the notes need a known-limit line (R6-2).

## Decision (for the lead to file: the caller asked for no tracked edits, so I haven't run `kit-status decision add`)

### D-?: Does R6-1 (a digit inside a joined Recommendation run, `A or X2 or B`, which main refuses and S5b decides) get a one-line tightening fix before S5b merges, or become a 0.5.0 known limit?   [blocks: core-status-people S5b merge, release-0-5-0 T2]  [reversible: yes]
**Why it matters now:** D-13 A gives a fail-open vs main one tightening fix, and D-5 A made round 5 tonight's last.
R6-1 is still open, and the notes say these forms are refused (`release-notes.md:45-47`).
**Context:**
- Main 38b791d refuses all 11 forms. HEAD, 8eed67b and 6b7cc36 decide them, so round 5 didn't cause it. 0.4.0 decides
  them, so R11 holds (this report, R6-1).
- The candidate (`.agent/tmp/review-s5b-r6/fix-candidate-r6.sh`) changes one line. All 1,803 existing floor cases pass
  unchanged, and it refuses nothing main decides.
- Only a version-like name between two letters hits it, so a lead is unlikely to write it by chance (a guess).
**Options:**
  A. A fix round at the check-in: the candidate, a new test file, a short guard review of the one line. About 1 h.
  B. Known limit: one notes line, fixed in 0.5.1. About 10 min. The gap stays open against main.
  (C. defer: the same as B. That's the run's default.)
**Recommendation:** A, because it's one line, it only narrows, and it makes the notes true. Confidence: medium.
  What would change it: no hour before release-0-5-0 T2, then B. If it turns out wrong: round 7 finds another
  spelling. Undoing it is one revert.
**Timeline impact:** A: S5b's merge moves about 1 h. B: about 10 min.
