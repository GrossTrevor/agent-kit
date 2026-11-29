approve

# core-status-people: S5b review, round 7 (T12 round 6, D-6 A, guard review), with the Codex second opinion

Branch `ship/core-0-4-0-s5b-core-status-people` at efcec32. Scope: ce0b28a (`re2` in `hw_brief_floor`,
`lib/hawthorne/run.sh:614`, every `[^A-Za-z0-9]` became `[^A-Za-z]`; `docs/specs/core-status-people/release-notes.md`)
and its test 7957e5a (`tests/test-status-people-review-s5b-r6.sh`). Trees: `$TMPDIR/r7/head` (`git archive efcec32`),
`$TMPDIR/r6/main` (38b791d), `$TMPDIR/r6/head` (8ba1450, round 5's fix), `$TMPDIR/r5/pre` (6b7cc36, T12 round 1).
HEAD's `run.sh` is byte-identical to round 6's `cand2` (the R6-1 candidate).

**Verdict: approve.** R6-1 is closed: all 11 forms are refused on HEAD, on both mocks. Nothing main refuses is newly
decided by round 6. Timing is unchanged from round 6. Round 6 does add a few false refusals (`A, 2 orB`), which fail
closed (R7-1). Three findings are about the notes only: R7-2 (the digit sentence reads broader than the rule), R7-3
(the timeout sentence) and R7-4 (`smaller.Confidence`, T10's line). Everything that fails open against main falls
inside the documented "not joined" and "other word" classes and predates round 6, so this report has no decision brief.

- [confirmed] low (false refusal, fails closed; new in round 6), `lib/hawthorne/run.sh:612-614`, `.agent/tmp/review-s5b-r7/unit-r7.sh` + `cases-r7.txt`: `A, 2 orB`, `A, 2 ORB`, `A 2 ANDB`, `A, 2andB` refused, main decides; fix (0.5.x, optional): `or`/`and` in `sep` need a non-letter or the end after them; source: claude, codex
- [confirmed] low (docs), `docs/specs/core-status-people/release-notes.md:51-52`, `.agent/tmp/review-s5b-r7/unit-r7-codex.sh`: "A digit inside a joined run doesn't end the check" reads as covering `A or X2B`, which is decided (documented class, not new); fix: add a clause; source: codex, claude
- [confirmed] low (docs), `docs/specs/core-status-people/release-notes.md:57`, `.agent/tmp/review-s5b-r7/timeout-r7.sh`: "a timeout writes nothing" is false when the timeout hits the second floor call: an open D-n is left; fix: reword; source: claude
- [confirmed] low (docs, T10's line, outside round 6), `docs/specs/core-status-people/release-notes.md:36`, `.agent/tmp/review-s5b-r7/unit-r7-codex.sh`: `smaller.Confidence: high` is refused as "confidence is missing", not because the floor "can't tell it from the field"; fix: reword; source: codex
- [dropped] `A or [A](#option-a) or B`, `A or <strong>B</strong>` (codex review P2): main 1, HEAD 0, but 6b7cc36 and 8ba1450 give 0 too. These are the "other word" class that round 6 dropped (`A / [X](#x) / B`). Not round 6's.
- [dropped] `A: andB is the name of the module` (codex review P2): main 0, HEAD 1, refused since T12 round 1 (6b7cc36). A false refusal that fails closed, with the same root as R7-1, so it's folded into R7-1.
- [dropped] `A or Option 2 or B`: main 1, HEAD 0, 8ba1450 0. Here `Option` is a word, not a prefix (the class of `A or Option Option B`, round 6 item 4). Not round 6's.

Repros: untracked, written with the file tools, under `.agent/tmp/review-s5b-r7/`. Each takes core dirs.
- `unit-r7.sh <core> ...`: round 6's unit harness with 64 new digit and repeated-letter cases (0 decided, 1 refused).
- `unit-r7-codex.sh <core> ...`: Codex's candidates, with their space and word twins and the `smaller.Confidence` lines.
- `cases-r7.txt`: for `../review-s5b-r4/floor-r4.sh <core> cases-r7.txt` (`hawthorne decide` end to end, both mocks).
- `timeout-r7.sh <core> [<repeats>] [<seconds>]`: a 150 KB Recommendation under `timeout 25` on a web-mock run.

## Checks

### 1. R6-1's 11 forms, on HEAD, both mocks: refused
`unit-r6.sh $TMPDIR/r6/main $TMPDIR/r6/head $TMPDIR/r7/head`: main 1, 8ba1450 0, HEAD 1 for `A or X2 or B`, `A, V2, or B`,
`A or A2 or B`, `A, S3 or B`, `A or X9/B`, `A, I2, B`, `A / [1] / B`, `A or X-19 or C`, `A, 2, B`, `A or 3 or B` and
`A or Option 2 B`. No other row of round 6's 72 changed between 8ba1450 and HEAD. End to end,
`floor-r4.sh $TMPDIR/r7/head cases-r7.txt` exits **3** for all 11 on `web` and `workspace`, and **0** for the twins
(`A, V2, because B needs a migration`, `A or 2 files: it's smaller`, `A because C-19 says so`, `A, A2, A3`,
`A, 10, 20, 30 files`). `../review-s5b-r6/cases-r6-tworec.txt` (second Recommendation line) gives 3, 3, 0 on both mocks.

### 2. Main against HEAD, digit and repeated-letter mixes
From `unit-r7.sh $TMPDIR/r6/main $TMPDIR/r6/head $TMPDIR/r7/head` (main, round 6's input, HEAD):
- **The caller's four:** `A, 2, A` 0 0 0 (decided, as on main). `A or 2 or B` 1 0 1. `A2 or B` 1 1 1: refused as "none",
  since `hw_letter` doesn't read `A2` as a letter, as on main. `A or B-2` 1 1 1.
- **Newly refused, as main refuses:** `A, 2, A, 3, B`, `A, A2, B`, `A or 2B`, `A, 2B`, `A, 12, 34, B`, `A 1/2 B`,
  `A, 1.5, B`, `A, 2-3, B`, `A or 2 or 3 or 4 or B`, `A, X2, Y3, Z4, B`, `A or Option2 B`, `A, 2 or B`,
  `A<NBSP>2<NBSP>or<NBSP>B`, and with options A-D `A, 4, D` and `A or X9 or E` (the deferral). Each goes 1 0 1.
  `A or 2A2 or B` (Codex's) goes from 0 to 1 too.
- **Still decided, as on main:** `A or A2`, `A 2 or A 3`, `A, A2, A3`, `A, X2, Y3, Z4`, `A, 2 files, A again`,
  `A (v2) is fine`, `A: 3 files, 2 tests`, `A, 10, 20, 30 files`, `D, 2, D, 3` and `A, F2, G3, H4` (wide).
- **Refused on every tree:** `A2, A3, A4`, `A2.` and `A2 because …` ("none", as on main), `A or B2C`, `A or X² or B`,
  `A, ٢, B` (non-ASCII bytes are non-letters under `LC_ALL=C`) and `D2 or C`.
- **Main 1, HEAD 0, the same on 8ba1450 (not round 6's):** `A, X2Y, B`, `A, X2B`, `A, V2 B`, `A, 2x, B`,
  `A, 1.5x, or B`, `A (v2) or B`, `A (cheap) or B`, `A or Option 2 or B`, and the D-4 A reasons
  (`A because 2 of B's tests fail`, `A, v2, because B is v1`, `A, 2 days, vs B at 5`, `A (2 files) then B later`).
  See R7-2 for the capital-after-digit ones. The rest are the "other word" class (:55-56).
- **Main 0, HEAD 1:** R7-1.

### 3. Timing (R6-3): unchanged
`perf-r6.sh $TMPDIR/r6/main $TMPDIR/r6/head $TMPDIR/r7/head` at 100 KB gives the following.

| shape | main | round 5 fix (8ba1450) | HEAD |
|---|---|---|---|
| `walk-X` | 0.03 s | 9.97 s | 9.80 s |
| `walk-X-then-B` | 0.04 s | 10.38 s | 9.77 s |
| `walk-or-X-then-B` | 0.04 s | 5.93 s | 6.29 s |
| `lead-repeated` | 0.03 s | 5.95 s | 6.03 s |

The other six shapes take under 0.06 s on every tree, and every tree gives the same exit codes. The gaps can now hold
digits, but a step still keeps only the boundary byte, so each pass still eats a separator and a capital. The walk
still terminates, at the same cost.

### 4. The release notes' floor lines, against the code
`floor-r4.sh $TMPDIR/r7/head ../review-s5b-r6/cases-r6-notes.txt web` gives what the notes say for every example.
- **Decided:** `A because B needs a migration`, `plan B`, `B-tree`, `C-19's floor`, `A, I think, because …`, `A or A`,
  `A because C-19 says so`, ZWSP in `or`, `A vs B`, `A then B`, `A, or perhaps B`.
- **Refused:** `A or B`, `A/B`, `A OR B`, `Option A or Option B`, `A or OPTION B`, `A, B`, `A & C`, `A + B`, `A; B`,
  `A | B`, `A and B`, `**A** or **B**`, `"A" or "B"` (none), `A or X or B`, `A, I or B`, `A or B2`, `A, C-19 says so`,
  `A or X2 or B` (now 3, was 0) and `either A or B works` (none).
- Two Recommendation lines that disagree are refused, as round 6 checked. That code path is unchanged.

Round 6's new :26-28 holds. Its new :51-52 holds for its own examples (R7-2). Its new :57 is half right (R7-3).

## Findings

### R7-1. A digit before a glued `or`/`and` now joins the next letter: `A, 2 orB` is refused (low: false refusal, fails closed)
- **Where:** `lib/hawthorne/run.sh:612` (`sep`) with `:614` (`re2`). `[Oo][Rr]` and `[Aa][Nn][Dd]` don't need a non-letter
  after them, and the gap after `sep` can be empty. So `orB` reads as `or B`, and `ORB` as `OR B`. This was already true
  right after the lead (`A orB`, `A, ORB`, `A: andB is the name of the module`, `A (orB) is the module`): main 0,
  6b7cc36 1, 8ba1450 1, HEAD 1. Round 6 lets the gap before `sep` hold digits, so a digit no longer shields it.
- **Repro:** `unit-r7.sh $TMPDIR/r6/main $TMPDIR/r6/head $TMPDIR/r7/head`. `A, 2 orB`, `A, 2 ORB`, `A, 2 andB`,
  `A 2 ANDB` and `A, 2 ORC` give 0 0 1. `unit-r7-codex.sh` gives the same for Codex's `A, 2orB` and `A, 2andB`. End to end,
  `floor-r4.sh $TMPDIR/r7/head cases-r7.txt` exits **3** on both mocks for `A, 2 orB`, `A, 2 ORB` and `A 2 ANDB`. The
  twin `A, 3 ORMs are fine` is decided (0 0 0).
- **Classification:** false refusal. It fails closed, it's low, and it's partly new in round 6. No real brief glues an
  option letter to `or` after a number. The pre-round-6 half (`A: andB …`, an identifier) is likelier, and it isn't
  documented.
- **Fix (optional, 0.5.x):** require a non-letter or the end after `or` and `and`, for example
  `sep='([Oo][Rr]([^A-Za-z]|$)|[Aa][Nn][Dd]([^A-Za-z]|$)|/|…)'`. That shifts the `BASH_REMATCH` indices
  `:644` and `:646` read (4 and 5), so it needs its own test file and guard review. Or add a known-limit line: "`or` or `and`
  glued to a letter (`A: andB …`, `A, 2 orB`) is read as the separator, so the brief is refused."
- **Source:** claude (the digit forms), and codex (`codex exec`: `A, 2orB`, `A, 2andB`; `codex review` P2: `andB`).

### R7-2. The new digit sentence reads broader than the rule: `A or X2B` is decided (low: docs; known limit, documented class)
- **Where:** `release-notes.md:51-52` ("A digit inside a joined run doesn't end the check"), against `run.sh:640-647`.
  After a capital, the walk goes on only through a separator. So in `A or X2B`, `A or A2B`, `A or A2A or B`,
  `A or X2Y or B`, `A, X2Y, B` and `A or O2B`, the capital after the digit isn't joined, and the brief is decided.
- **Repro:** `unit-r7-codex.sh $TMPDIR/r6/main $TMPDIR/r5/pre $TMPDIR/r6/head $TMPDIR/r7/head` gives 1 0 0 0 for each.
  Their twins with a space or a word in place of the digit give the same on 8ba1450 and HEAD: `A or X B`, `A or A B`,
  `A or XY or B`, `A or API or B`, `A, I think, B` (1 1 0 0 or 1 0 0 0).
- **Classification:** **known limit, documented class, not new in round 6.** It fails open against main, like every
  line of that class. :48-49 say a non-option capital is a second choice only if "another **joined** capital follows
  it". :55-56 say a second option joined by any other word is decided. `X2B` is `X B` with `2` in place of the space.
  No release decides less than this one: 6b7cc36, 8ba1450 and HEAD all decide these forms. The only change is that the
  sentence round 6 added invites the opposite reading.
- **Fix (docs):** after "…refused as well." add: "A capital right after a digit or a space, without a separator
  (`A or X2B`, `A or X B`), isn't joined, so that brief is decided as A."
- **Source:** codex (`codex exec`: `A or A2B`, `A or A2A or B`), and claude (the twins and the class).

### R7-3. "A timeout writes nothing" is false when the timeout hits the second floor call (low: docs, fails closed)
- **Where:** `release-notes.md:57`, against `cmd_decide` (`run.sh:718-731`). The floor runs on the brief (`:718`). Then
  `hw_file_brief` adds the entry to `decisions.md` (`:722`), and the floor runs again on the logged entry (`:729`). A
  timeout during the second call leaves an **open** D-n that Hawthorne filed.
- **Repro:** `timeout-r7.sh $TMPDIR/r7/head 50000 25` (a 150 KB `A, X, X, …` line, about 17 s per floor call) exits
  **124** after 25 s. `decisions.md` then holds `D-1 … **Status:** open · **Raised:** … by hawthorne`. With no
  timeout, the same brief is decided in 35.9 s.
- **Classification:** docs. It fails closed: the entry is open, not decided, and a retry gets it back through "already
  asked: D-n (open)". Only lines of about 150 KB and up can hit it under a lead's 120 s Bash timeout.
- **Fix (docs):** "…and a timeout leaves the brief unanswered (it may already be filed as an open entry)."
- **Source:** claude.

### R7-4. `smaller.Confidence: high`: refused, but not for the reason the notes give (low: docs; T10's line, outside round 6)
- **Where:** `release-notes.md:36`, against `hw_conf_present` (`run.sh:584-589`). The key needs a boundary in front, so
  `smaller.Confidence:` isn't the field. With no other field, the floor refuses with "confidence is missing". It isn't
  "can't tell it from the field".
- **Repro:** `unit-r7-codex.sh`. With `smaller.Confidence: high` on the line after the Recommendation, or on the line
  itself, main gives 0 and 6b7cc36, 8ba1450 and HEAD give 1. With `Confidence: high. smaller.Confidence: high.` all
  give 0.
- **Classification:** docs. The outcome matches the notes, and it fails closed.
- **Fix (docs):** "`smaller.Confidence: high` is not read as the field, so a brief with no other Confidence field is
  refused."
- **Source:** codex (`codex exec`).

## Also checked
- **Tests:** `tests/test-status-people-review-s5b-r6.sh` is new (`git diff --name-status main...HEAD -- tests` shows
  only added files). It's mode 100755, clean under `shellcheck -x -S style`, and has no run of twelve digits. It pins
  all 11 R6-1 forms and the second-line form as refused, each next to an allowed twin. The twins are behaviour
  (`A or X2 over B`, `A or 2 files`, `A because C-19 says so`), not implementation details.
- **Verify logs:** I didn't run `agent-verify` or `tests/run.sh`, as asked. The stamp is `full` at 13:26:54, after
  ce0b28a (13:18:51) and the merge efcec32. `full-01-extra-tests-run-sh.log` shows 186/186 pass, including `-s5b-r6.sh`
  (216), `-s5b-r5.sh` (366), `-s5b-r4.sh` (536), `-s5b.sh` (258), `test-hawthorne-decide-floor.sh` (420) and shellcheck
  (267 files). No stack module checks this repo.
- **Change report:** `.agent/change-report.md` is stale (09:49), and I didn't regenerate it. From git, this round
  touches `lib/hawthorne/run.sh` (a risk path, the floor, which plan T12 and D-6 A explain), `release-notes.md` and one
  new test file. It has no dependency changes and no deleted tests.
- **Codex touched nothing:** `git status --short` after both runs shows only the three untracked earlier reports.

## Codex second opinion
- `codex review --base main`: two P2s.
  - `A or [A](#option-a) or B` decided: the "other word" class, the same on 6b7cc36 and 8ba1450. Dropped.
  - `A: andB is the name of the module` refused: R7-1's root, refused since T12 round 1. Folded into R7-1.
- `codex exec` (REVIEW.md, fail-opens and false refusals vs main, the notes):
  - `A or A2B`, `A or A2A or B`: R7-2.
  - `A, 2orB`, `A, 2andB`: R7-1.
  - `smaller.Confidence`: R7-4.
  - It also confirmed `A or 2A2 or B` and `A or O2B` against main, 8ba1450 and HEAD, which match `unit-r7-codex.sh`.
- Both models reached the glued-`or` class on their own. Neither found a form that round 6 freed.

## Before the merge
No fix is needed for S5b. The lead's options, all docs-only and fail-closed:
1. R7-2's, R7-3's and R7-4's notes clauses, and R7-1's known-limit line, as one docs commit (about 10 min, a guess).
2. Or leave R7-1's `sep` tightening for 0.5.x, with its own test file and review.
