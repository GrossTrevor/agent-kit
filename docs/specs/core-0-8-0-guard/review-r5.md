approve

# Review r5: review r4's fix round alone, 892aed9..19570b3 (ship/core-0-8-0-s6-core-0-8-0-guard, core-0-8-0-guard)

This is the extra review AGENTS.md requires for a guard fix round (campaign core-0-8-0 D-6 A, D-9 A, D-10 A). The range
is c75e65c (new tests/test-verify-guard-r4-0-8-0.sh), 39150d8 (lib/verify/config.sh: `av_guard_ops`, called at both
past-depth call sites of `av_guard_strip_raw` as `av_guard_brace "$out$rest" || av_guard_ops "$rest"`; Q2's comment;
ADAPTER.md; release-notes.md) and the merges 449c720 and 19570b3. The spec is docs/specs/core-0-8-0-guard/ (R1-R11).
The earlier reviews are review.md (r1), review-r2.md (r2), and .agent/review/core-0-8-0-guard-r3.md and -r4.md.

The verdict follows the D-10 A stopping rule. No finding is class (a), no (b) comes from this round, and there is no (c)
and no broken test or cost bound. The two confirmed findings are class (d), docs only. They go to the Backlog as
follow-ups for the release notes and S7.

All repros are in `.agent/review/s6-r5/` and ran on scratch copies under $TMPDIR: HEAD is `git archive 19570b3`. Nothing
in the main checkout was edited or run, and agent-verify was not run (the lead's `full` is running there). Main's guard
is tests/fixtures/guard-main-config.sh at 19570b3. `cmp4.sh` is r4's cmp3.sh with the middle guard moved to 892aed9
(the base of this round), so a regression against the base shows as `LOOSENED-vs-base`.

## What holds

- **Q1 is fixed as r4 proposed.** HEAD's code matches r4's proto-fix.diff (comments aside). cmp3.sh on all 107 lines of the cand-*.txt files in
  s6-r2/, s6-r3/ and s6-r4/ shows 0 LOOSENED-vs-main and 0 BADEXIT (cmp3-all-head.out). r4's 14 Q1 lines are now
  refused.
- **Reading `"$rest"`, not `"$out$rest"`, is enough.** At both call sites `$out` ends with the deep key, a name
  character, so no split `++`/`--` can join across `$out` and `$rest`. Main's u2t and HEAD's u2t hold the same text up
  to and including the deep key, so every rule over text before the key matches the same in both (t catches
  `+"+"SPECS_DIR...` anyway). Past the key, every main u2/u2t rule needs one of three things:
  - an `=`, literal in any reading, which the raw `*=*` test on `$rest` already catches;
  - a `++` or `--`, which av_guard_ops now reads as u2t does, anywhere in `$rest` (a superset of main's tail);
  - a `{` then `,`/`..`, which av_guard_brace catches over `"$out$rest"`.

  Main's strip deletes only directly after a key, so it can't join a `+` before a deleted expansion to one after it.
  So a `++` in main's tail is always a `++` in av_guard_ops' reading of `$rest`. Group A of cand-r5.txt puts split
  `++`/`--` before the deep key and between key occurrences (lines 1-7): HEAD = main on all of them.
- **Both call sites agree.** Group B (lines 8-13) goes through the `"$`/`$"` site (av_guard_dq), including a deep
  `$(echo` inside `"..."`. Main refuses all six and HEAD refuses all six. 892aed9 ran them (Q1). The revert check
  catches each site alone (below).
- **AV_DEEP and AV_UNSURE across keys and iterations.** AV_DEEP is still cleared at the top of each inner iteration
  (config.sh:278) and read right after the failing scan. It is `local` in the guard (:348). Group C (lines 14-24) has
  two keys, the deep one first or second, and a second occurrence of the same key that is deep, plain or unbalanced.
  There is no LOOSENED line. The one new refusal there (line 23: a deep `$SPECS_DIR`, then `$SPECS_DIR${ +"+"`, which
  main runs) is the documented `++`/`--` false refusal. The first scan stopped at the depth limit, and a split `++`
  follows. Group D (`=` with AV_UNSURE, lines 25-29) gives HEAD = 892aed9 everywhere. Line 29 (`"+=" x` after a deep
  key) is refused, as since r1: the documented "`=` anywhere after the key" refusal.
- **No regression against 892aed9.** The change only adds an `|| av_guard_ops` to an existing condition, and no line in
  any corpus or fuzz run is LOOSENED-vs-base or ran-vs-base.
- **R6 holds at the 1,024-byte cap.** av_guard_ops is two global replacements and two globs, linear in the line.
  cost-r5.sh holds r4's shapes plus five aimed at it: a deep key repeated with `+'`, `-$"$'` and `+$'` rests, and
  `"$(` deep with `+\`. The worst is 0.735 s (`$SPECS_DIR${` repeated; base 0.712 s). cost-r2.sh at the checkout's
  guard gives 0.722 s worst (cost-r2-head.out). Both are well under S6's 2 s and R6's 5 s.
- **The tests.** All 15 guard test files pass on the HEAD copy (guard-tests-head.out). The new r4 file passes
  635/635, and the others pass 3, 323, 54, 113, 132, 186, 188, 120, 66, 38, 516, 345, 355 and 368.
- **The revert check catches the fix** (revert-check.sh, revert-check.out). The r4 test file fails:
  - 267 cases with 39150d8's config.sh change reverted alone;
  - 257 with av_guard_ops dropped at the first call site only;
  - 11 with it dropped at the second call site only (the `"$`/`$"` site);
  - 29 with av_guard_ops' `$'`/`$"` removal dropped.
- **Docs, partly.**
  - The release-notes test-file list matches `git diff --name-only main...HEAD -- tests/`: seven entries, the fixture
    and the r4 file included.
  - Every `**` pairs per line in release-notes.md and ADAPTER.md.
  - "R7 holds past the depth limit" (release-notes.md:12, :140) is true on every corpus and fuzz run here, so it can
    stay.
  - Q2's comment now states one rule (config.sh:329-330, consistent with :337-339).
  - The `++`/`--` false refusal is named in all five places (ADAPTER.md:261-262, release-notes.md:47-49, :85-86,
    :124-126, config.sh:266-270 and :329-330). Its example is wrong in most of them; see R1 below.

## Findings

- [confirmed] low · class (d) docs, R9 · ADAPTER.md:262, docs/specs/core-0-8-0-guard/release-notes.md:48-49 and
  :86, lib/verify/config.sh:270 and :329-330 · R1. The example given for the new past-depth false refusal doesn't show
  it. ADAPTER.md and the R5 bullet say "(the same line, then `+"+"`)", and the "same line" is
  `echo $SPECS_DIR<33 nested ${e:-..}>; echo {a,`. Each reading fails to show the rule:
  - Appended after `; echo {a,`: 892aed9 already refuses that line by the `{` rule (main=0 base=2 new=2).
  - Put right after the deep block (`echo $SPECS_DIR<33>+"+"`): main refuses it too (main=2 base=2 new=2), so it is no
    false refusal at all.
  - Only `; echo +"+"` or ` x +"+"` after the deep block shows it (main=0 base=0 new=2), and no doc spells it out.

  The MIGRATION bullet and the config.sh comment give only the token `+"+"`. av_extra_fast_guard's comment (:329-330),
  which R9 asks to give one example per new false refusal, gives none, and its "Also accepted" sentence (:337-339)
  lists only the `{` one. Why (d), not (c): the refusal is named in every doc place and each place says when it
  applies; only the example is missing or wrong.
  · repro: `.agent/review/s6-r5/doc-check.sh` (doc-check.out, R1 part); cand-r5.out lines 30-33
  · fix: use the form the r4 test pins (tests/test-verify-guard-r4-0-8-0.sh:105), written out:
    `echo $SPECS_DIR` + 33 nested `${e:-`..`}` + `; echo +"+"`. Put it in ADAPTER.md:262, release-notes.md:48-49 and
    :86, and add it to the "Also accepted" sentence of av_extra_fast_guard's comment (:337-339).
  · source: claude, and codex exec #1 independently
- [confirmed] low · class (d) docs, R10 · docs/specs/core-0-8-0-guard/release-notes.md:101 and :132-133 · R2. The text
  under the test-file list still says "the five test files are T4's (the r1 file ..., the r2 file ..., the r3 file
  ...)". The diff now holds six test files besides the fixture, and the r4 file's cases aren't described. The "Open
  after review r4" intro ("review r3 ... confirmed three more") doesn't count review r4's two findings, though the bullet
  under it does.
  · repro: `.agent/review/s6-r5/doc-check.sh` (doc-check.out, R2 part: 6 files, and the two doc lines)
  · fix: "the six test files", plus "the r4 file review r4's Q1 and its R9 pins". Add "and review r4 read the r3 fix
    round alone and confirmed two more (Q1, Q2)".
  · source: claude, and codex exec #2 independently
- [dropped] codex review P2 (tests/test-verify-guard-r4-0-8-0.sh:256-260: the end-to-end lines carry the step's absolute
  scratch path twice, so a long TMPDIR pushes a case past the 1,024-byte cap). Reproduced, but only at an unrealistic
  length. The longest line is 288 bytes before the path. With a 321-byte TMPDIR the file passes 635/635, and with a
  421-byte one it fails 196 cases (long-tmpdir.sh, long-tmpdir.out). It fails loudly: the cases assert "not refused by
  the size cap", so a cap refusal can't pass as the guard's. Common TMPDIRs are well under 100 bytes. There's no broken
  test in any real configuration, so this is a hardening note for the Backlog.
- [dropped] av_guard_ops reading `"$rest"` misses a split `++`/`--` in `$out`: no line found. The trace is under "What
  holds" (Group A, lines 1-7: HEAD = main).
- [dropped] AV_DEEP or AV_UNSURE leaking across keys or iterations: no line found (Group C, lines 14-24, and 12,000 fuzz
  lines).
- [dropped] New false refusals outside the docs, class (c): every one of the 30 NEW-REFUSAL lines in the fuzz (main and
  892aed9 run them, HEAD refuses) has a 33-deep block and a `++`/`--` split by quote marks, backslashes, `$'` or `$"`
  after it (newref-classified.out: 30 DOC-OPS, 0 UNDOC). The cand-r5.txt ones are the same (lines 23, 32, 33, 35, 41,
  45). `$'+'$'+'` (line 45) and a split `++` inside the deep expansion's own text (line 41) are the least obvious
  spellings, and the docs' "a `++` or `--` follows, spelled with quote marks or backslashes inside it" covers both.
- [dropped] Class (a), a real bypass: none. No line in any corpus, fuzz or end-to-end run is refused by main and run by
  HEAD, so there was nothing to run under bash for a key value. av_guard_struct (unchanged here) also refuses any key
  directly followed, after quote marks, backslashes or `+`, by an expansion. So past the depth limit a key name can
  only follow `$`, `{` or a name character, which reads the key or names another variable.
- [dropped] R6 at the cap: worst 0.735 s (cost-r5.out).

Codex second opinion: run.
- `codex review --base 892aed9` gave one finding, P2 on the r4 test's scratch-path length, dropped above
  (codex-review.out).
- `codex exec`, a review scoped to 892aed9..19570b3 with REVIEW.md's priorities and R6/R7/R9 named, asked for defects
  with exact inputs and not for bypass strings. It gave two findings, the two docs findings R1 and R2, both confirmed
  above (codex-exec.out). It found no guard defect: its direct runs of the three suffixes match cand-r5.out.

## Reruns at HEAD (19570b3)

- cmp3.sh on every cand-*.txt in s6-r2/, s6-r3/ and s6-r4/ (107 lines): 0 LOOSENED-vs-main, 0 BADEXIT
  (cmp3-all-head.out).
- cmp4.sh on cand-r5.txt (52 lines; gen-cand.sh): 0 LOOSENED-vs-main, 0 LOOSENED-vs-base, 0 BADEXIT. There are 6
  NEW-REFUSAL lines, all the documented `++`/`--` false refusal (cand-r5.out).
- The e2e scripts, at HEAD, through `$CORE/bin/agent-verify fast --all`:

  | script | passed | not-ok lines (all the documented `{` then `,`/`..` false refusal past depth 32) |
  |---|---|---|
  | e2e-r2.sh | 12/14 | N2's `ls {a,b}` |
  | e2e-r3.sh | 22/24 | P3's `'{1'.'.3'` |
  | e2e-r4.sh | 18/20 | the R9 `; echo {a,` line |

  The Q1 not-ok lines from r4 are gone (e2e-r2-head.out, e2e-r3-head.out, e2e-r4-head.out).
- fuzz-r5.sh is r4's fuzz-r4.sh with the middle guard at 892aed9 and tokens=r5: r4's set plus `$'+'`, `$'-'`, `$"+"`,
  `$"-"`, `"$x"`, `''`, deep blocks with a split `++`/`--` inside, `$SPECS_DIR${ `, `$'{'`, `"{"`.
  - Seeds 51-54, 3,000 lines each: 0 LOOSENED-vs-main, 0 ran-vs-base, 0 BADEXIT.
  - There are 30 NEW-REFUSAL lines, all classified DOC-OPS (fuzz-r5-head-seed51..54.out, classify-newref.sh,
    newref-classified.out).
- cost-r2.sh (cost-r2-head.out) and cost-r5.sh (r4's cost-r4.sh plus av_guard_ops shapes; cost-r5.out): see R6 above.
- Revert check: see above.
- The 15 guard test files: all pass (guard-tests.sh, guard-tests-head.out).

## Next round

None needed for the guard: nothing in this review changes it. The two docs fixes don't touch a guard, a hook or the
installer, so AGENTS.md's extra-review rule doesn't apply to them.

## Backlog

- No class (b) limit comes from this round: no line main refuses runs at HEAD, past the depth limit or anywhere else.
  The standing limit from r3/r4 stays as already recorded: past the depth limit the guard reads only `=`, `++`, `--`
  and `{` then `,`/`..`, each read as u2t reads it. Any rule later added to the u2/u2t loop needs a past-depth check
  read the same way.
- follow-up (R1, docs): give the past-depth `++`/`--` false refusal a full example that main runs and the guard refuses,
  in ADAPTER.md:262, release-notes.md:48-49 and :86, and av_extra_fast_guard's comment (:337-339). Use `echo $SPECS_DIR`
  + 33 nested `${e:-`..`}` + `; echo +"+"`, as tests/test-verify-guard-r4-0-8-0.sh:105 pins. S7 copies the wording into
  MIGRATION.md, so fix it before then.
- follow-up (R2, docs): release-notes.md:101 should say "the six test files" and describe the r4 file. :132-133 should
  count review r4's two findings.
- follow-up (codex review P2): the end-to-end halves of the guard test files put absolute scratch paths into
  EXTRA_FAST_CMD. Past a ~330-byte TMPDIR the longest r4 line crosses the cap and the file fails loudly. A future new
  test file could use a short step path (a symlink or a relative path in the scratch repo) so the inputs stay under the
  cap whatever TMPDIR is.
- kit-issue (as r3, r4): the Stop hook can ask a read-only reviewer to run `agent-verify fast` in a checkout where the
  lead's run is already going (B-116).
