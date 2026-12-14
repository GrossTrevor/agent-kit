fix-needed

# Review r4: review r3's fix round alone, 8e04173..892aed9 (ship/core-0-8-0-s6-core-0-8-0-guard, core-0-8-0-guard)

This is the extra review AGENTS.md requires for a guard fix round (campaign core-0-8-0 D-6 A, D-9 A). The range is
2ea8203 (new tests/test-verify-guard-r3-0-8-0.sh), ced0730 (the fix: lib/verify/config.sh, ADAPTER.md,
release-notes.md) and the merges 9110f07 and 892aed9. The spec is docs/specs/core-0-8-0-guard/ (R1-R11, D-1 A). The
earlier reviews are review.md (r1), review-r2.md (r2) and .agent/review/core-0-8-0-guard-r3.md (r3).

All repros are in `.agent/review/s6-r4/` and ran on scratch copies under $TMPDIR. HEAD is `git archive 892aed9`, and
the prototype is HEAD plus `proto-fix.diff`. Nothing in the main checkout was edited or run, and agent-verify was not
run in it (the lead's `full` is running there). `cmp3.sh` is r3's three-way compare, unchanged: main's frozen guard
(tests/fixtures/guard-main-config.sh), 5ba7770, and NEW_CORE.

## What holds

- **P1, P2 and P3 are fixed as r3 proposed.** HEAD matches r3's prototype. cmp3.sh on all 85 lines of r2's and r3's
  cand-*.txt shows 0 LOOSENED-vs-main and 0 BADEXIT (cmp3-all-head.out). e2e-r3.sh passes 22/24 and e2e-r2.sh 12/14.
  The four not-ok lines are all the documented false refusal (`; echo '{1'.'.3'` and `; ls {a,b}` past depth 32;
  e2e-r3-head.out, e2e-r2-head.out).
- **`$out` is what main's u2 holds before the deep key.** At both call sites (config.sh:273, :280), `$out` is every
  earlier key occurrence of this key with the expansions after it stripped, then the text up to and including the
  deep key. That is the prefix of main's u2 for the same key. Main's u2t past that point is the deep key plus the rest
  with a leading run of expansions deleted. av_guard_brace's reading only deletes `$`, quote marks and backslashes,
  and deletion keeps order. So every `{` ... `,`/`..` pair in main's u2t is also in `u2t("$out$rest")`. A `..` can't
  be made by main's strip, because the strip deletes only right after a key, which ends in a name character.
- **AV_DEEP:** unchanged since r3's trace. It's cleared at the top of each inner iteration (:268), set only by the two
  wrappers (:204, :210), and `local` in the guard (:338).
- **The revert check catches the fix.** tests/test-verify-guard-r3-0-8-0.sh passes 355/355 at HEAD. With ced0730's
  config.sh change reverted alone it fails 117, with only the `"$out$rest"` half reverted 30, and with only the regex
  reverted 117 (revert-check.sh, revert-check.out).
- **R6 holds.** The worst HEAD shape is 0.613 s (`$SPECS_DIR${` repeated). The new shapes aimed at
  `\{.*(,|\.\.)` over `"$out$rest"` stay at or under 0.11 s (cost-r4.out). cost-r2.sh on the checkout's guard gives
  0.587 s worst (cost-r2-head.out). That's well under R6's 5 s and S6's 2 s.
- **Docs, partly.** The test-file list in release-notes.md matches `git diff --name-only main...HEAD -- tests/` (six
  entries, the r3 file included). The B-90 and B-96 credits match `kit-status backlog show B-90` / `B-96`. 05919fe and
  748b5f3 are the commits named, and B-113 is on main's backlog. Every `**` pairs per line in release-notes.md and
  ADAPTER.md. The new false-refusal wording, with the `; echo {a,` example, is in ADAPTER.md:259-261,
  release-notes.md:44-46 and :80-82 (the Known-limits bullet at :120 carries the wording and points back to these), and
  config.sh:259-260 and :327-329.
- **All 14 guard test files pass at HEAD** (tests/test-verify-guard-*.sh, tests/test-verify-config-guard-keys*.sh):
  3, 323, 54, 113, 132, 186, 188, 120, 66, 38, 516, 345, 355 and 368 (guard-tests-head.out).

## Findings

- [confirmed] low · lib/verify/config.sh:273 and :280 (past-depth branch of av_guard_strip_raw) · Q1, R7. Open on the
  branch since the depth limit came in, not introduced by this round: 5ba7770 runs these too. This round's docs now
  claim R7 holds past the depth limit (release-notes.md:12, :135; config.sh:261 LIMIT). Past depth 32, a `++` or `--`
  after the deep expansion that is split by a quote mark, a backslash, `''`, `$'..'` or `$".."` runs, though main
  refuses it.
  - Examples: `echo $SPECS_DIR` + 33× `${e:-` + `'{'` + 33× `}` + `+"+"`. The same with `+'+'`, `+\+`, `-'-'`,
    `"+"+`, `+$'+'`, `+$"+"`, `+''+` (Codex), and a blank before them.
  - The same through 33 nested `$(echo ` holding `'('` or `')'`, inside `"..."`, with PROTECTED_TESTS or BASE_BRANCH,
    and on a `((` line.
  - Main=2, 5ba7770=0, HEAD=0, and through `fast --all` the step runs. At depth 31, and with a plain `++`, all refuse.
  - Cause: main's raw strip reads the whole deep expansion, drops a `"` or `''` after it, and u2t then reads
    `$SPECS_DIR++`, which its `${pre}${k}(\+\+|--)` rule refuses. Past the limit, HEAD's fallback tests `++` and `--`
    on the raw `$rest` only. av_guard_brace reads u2t but looks only for `{` then `,`/`..`. The quoted `{` or `)` in
    the deep text keeps the quote-free strip (u) from balancing it.
  - Two lines from the fuzz on HEAD are this shape (fuzz-r4-head-seed42.out).
  · repro: `.agent/review/s6-r4/e2e-r4.sh` (failing test through `$CORE/bin/agent-verify fast --all`; 12 not-ok Q1
  lines at HEAD in e2e-r4-head.out, plus the 2 expected R9 lines); `cmp3.sh cand-r4.txt` (cand-r4.out: 14
  LOOSENED-vs-main, controls as expected) and `cmp3.sh cand-codex-r4.txt` (cand-codex-r4-head.out)
  · fix (prototyped in proto-fix.diff): past the depth limit, also test `++`/`--` on `$rest` read as u2t is read. Add
    `av_guard_ops <text>` (drop `$'`, `$"`, then quote marks and backslashes; 0 on `*"++"*` or `*--*`). At :273 and
    :280, write `{ (( AV_DEEP )) && { av_guard_brace "$out$rest" || av_guard_ops "$rest"; }; }`.
    - Main's u2/u2t rules past the deep key each need an `=` (literal in any reading, already tested raw), a `++`/`--`
      (now tested as u2t reads them), or a `{` then `,`/`..` (av_guard_brace).
    - Prototype results: 0 LOOSENED-vs-main on all 107 candidate lines (cmp3-all-proto.out,
      cand-codex-r4-proto.out). e2e-r4.sh passes 18/20; the 2 not-ok lines are the documented R9 false refusal
      (e2e-r4-proto.out). e2e-r3.sh is unchanged at 22/24 (e2e-r3-proto.out). 0 LOOSENED and 0 BADEXIT in 4 × 3,000
      fuzz lines (fuzz-r4-proto-seed41..44.out). All 14 guard test files pass on it, the r3 file at 355/355 (guard-tests-proto.out). Cost is unchanged (cost-r4.out).
    - It adds a false refusal in the same family as the existing "`=`, `++` or `--` anywhere after the key": past depth
      32, a quote-split `+"+"` or `-'-'` anywhere later on the line (`echo $SPECS_DIR<33-deep> x +"+"`: main=0,
      prototype=2).
    - Docs to change with it: the R5 bullet ("refused when an `=`, `++` or `--` follows the key", read with quote marks
      and backslashes out past the limit), ADAPTER.md:254-256, the strip_raw header and LIMIT line (config.sh:256-262),
      and release-notes.md:12-14 and :135.
    - New cases go in a new test file, since the r3 file is locked now.
  · source: claude (and codex exec #1, the `+''+`/`-''-` lines through 33 `$(echo `)
- [confirmed] low · lib/verify/config.sh:319-320 · Q2, R9. The av_extra_fast_guard comment still states r2's
  past-depth rule: "a brace group holding `,` or `..` anywhere later on the line also refuses it ... and also after
  `$$`". Nine lines further down (:327-329) the same comment states the r3 rule ("a `{` anywhere on the line followed
  later by `,` or `..`, quoted or not, closed or not"). The guard refuses lines the old sentence leaves out:
  `...<33-deep>; echo {a,` (no closing `}`, so not a brace group) and `echo {a $SPECS_DIR<33 $(echo>; echo b,c` (the
  `{` comes before the key). Main runs both and HEAD refuses both. R9 asks the comment to state the rule; it now states
  two. · repro: `.agent/review/s6-r4/doc-check.sh` (doc-check.out) · fix: replace :319-320 with the r3 wording, or
  drop it and leave :327-329 (with the Q1 fix, add the u2t-read `++`/`--`) · source: claude
- [dropped] codex review P3 (tests/test-verify-guard-r3-0-8-0.sh:235-238: `refused()` accepts any exit 2 without
  checking the "sets <key>" message, so a line refused by the cap would pass): no line in the file comes near the cap.
  The longest end-to-end line after the step path is substituted is 418 bytes (measured on a scratch copy). The
  revert check shows the end-to-end cases fail when the fix is reverted, so they do exercise the depth branch. Nothing
  to demonstrate; asserting the message is a fair hardening for the next new test file (Backlog).
- [dropped] codex exec #2 (R9 overstates: `echo $SPECS_DIR${e:-'{'} a,b $SPECS_DIR<33 $(echo ')'>` runs, though the
  docs say "a `{` anywhere on the line ... refuses"): reproduced (cand-codex-r4-head.out: main=0, HEAD=0). The `{`
  sits in an expansion already stripped after an earlier key occurrence, which main's u2 strips too. The docs
  over-state an accepted false refusal, in the safe direction: no line main refuses runs because of it. A precision
  edit is in the Backlog.
- [dropped] AV_DEEP leaking across keys or scans, `$out` missing text, av_guard_brace's u2t reading hiding a `{`, `,`
  or `..`: none found. The traces are under "What holds".
- [dropped] R6 at the cap: worst 0.613 s at HEAD and 0.663 s in the prototype (cost-r4.out).

Codex second opinion: run.
- `codex review --base 8e04173` gave one finding, P3 on the r3 test's `refused()`, dropped above (codex-review.out).
- `codex exec`, a defensive review scoped to 8e04173..892aed9 with REVIEW.md's priorities and R7/R9/R6 named, gave
  two findings. #1 is the `+''+`/`-''-` R7 regression, confirmed as part of Q1. #2 is the R9 overstatement, dropped
  above (codex-exec.out). It timed R6 probes at 0.614 s worst.

## Reruns at HEAD

- cmp3.sh on every cand-*.txt in s6-r2/ and s6-r3/ (85 lines): 0 LOOSENED-vs-main, 0 BADEXIT. On cand-r4.txt: 14
  LOOSENED (Q1). See cmp3-all-head.out.
- e2e-r3.sh 22/24 and e2e-r2.sh 12/14. Every not-ok line is the documented false refusal.
- fuzz-r4.sh (r3's fuzz-r3.sh plus r3's Backlog composite tokens and r4's split `++`/`--` tokens), seeds 41-44,
  3,000 lines each:
  - HEAD: 2 LOOSENED-vs-main (seed 42, both Q1's shape), 0 BADEXIT.
  - Prototype: 0 and 0.
  - Every line HEAD or the prototype refuses that main and 5ba7770 run holds a 33-deep block.
- cost-r2.sh and cost-r4.sh: see R6 above.
- Revert check: see above.
- The 14 guard test files: all pass (guard-tests-head.out).

## Next round

The Q1 fix changes the guard again, so per AGENTS.md it gets its own review (r5) before the merge. Have r5 rerun:
- cmp3.sh on s6-r2/, s6-r3/ and s6-r4/ cand-*.txt;
- e2e-r4.sh, where only the two R9 lines should stay not-ok;
- fuzz-r4.sh with new seeds, and revert-check against the new test file.

## Backlog

- follow-up: the R7 generators (the r2 and r3 test files' seeded lines, fuzz-r3.sh) have no quote-split `++`/`--`
  tokens (`+"+"`, `-'-'`, `+\+`, `+''+`, `+$'+'`). Q1's shape needs a deep block with a quoted delimiter, then one of
  these, after a `$KEY`. Add them to the next new test file's generator (fuzz-r4.sh has them).
- follow-up: the end-to-end `refused()` helpers in the guard test files accept any exit 2. A future new test file
  could also assert `EXTRA_FAST_CMD sets <key>` (codex review P3), so a cap refusal can't stand in for the guard.
- follow-up: the past-depth false-refusal wording says "a `{` anywhere on the line". A `{` inside an expansion already
  read after an earlier occurrence of the same key doesn't count (codex exec #2). "Anywhere on the line, outside an
  expansion already read after the key" is the precise form. It errs safe, so this is wording only.
- limit (restating r3's): past the depth limit the guard reads only `=`, `++`, `--` and `{` then `,`/`..`. Q1 shows
  each of those has to be read the way main's u2t reads it, not raw. Any rule later added to the u2/u2t loop needs a
  past-depth check read the same way.
- kit-issue (as r3): the Stop hook can ask a read-only reviewer to run `agent-verify fast` in a checkout where the
  lead's run is already going (B-116).
