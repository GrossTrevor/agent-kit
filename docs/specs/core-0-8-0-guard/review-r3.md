fix-needed

# Review r3: review r2's fix round alone, 5ba7770..8e04173 (ship/core-0-8-0-s6-core-0-8-0-guard, core-0-8-0-guard)

This is the extra review AGENTS.md requires for a guard fix round (campaign core-0-8-0 D-6 A, D-9 A). The range is
748b5f3 (the user's locked edit, N3/B-113), ab7ff92 (tests/test-verify-guard-r2-0-8-0.sh), d899008 (the fix:
lib/verify/config.sh, ADAPTER.md, release-notes.md) and the merges 9bfd90d and 8e04173. adec7fa (D-1 A confirmed)
is docs only. The spec is docs/specs/core-0-8-0-guard/ (R1-R11, D-1 A). The previous reviews are review.md (r1) and
review-r2.md (r2).

All repros are in `.agent/review/s6-r3/` and ran on scratch copies under $TMPDIR. HEAD is `git archive 8e04173` and
the prototype is HEAD plus proto-fix.diff. Nothing in the main checkout was edited or run. agent-verify was not run,
because the lead's `full` is running in this checkout.
- `cmp3.sh <lines>`: three guards on each line: main's frozen guard (tests/fixtures/guard-main-config.sh), 5ba7770
  (before this round) and NEW_CORE.
- `e2e-r3.sh`: a failing test through `$CORE/bin/agent-verify fast --all` on a scratch web mock (r2's harness).

## What holds

- **N2 is fixed.** The R2 anchor and `case` lines run again, as on main (r2's e2e-r2.sh at HEAD: 12/14). The two
  not-ok lines are the `33-deep ... ; ls {a,b}` false refusal, which is accepted and now documented
  (e2e-r2-at-head.out).
- **r2's N1 lines are fixed.** cmp3.sh on all four of r2's cand-*.txt at HEAD shows 0 LOOSENED-vs-main and no
  BADEXIT (cmp3-r2cands-head.out).
- **N3 is fixed.** 748b5f3 adds `|| bad` to both `run_mock` calls in the r1 and structural files. The r1 file passes
  516/516 and the structural file 368/368.
- **AV_DEEP doesn't leak.**
  - Only the two wrappers set it, on their depth-limit return (config.sh:204, :210). Nothing else calls
    av_guard_end_ or av_guard_dq_, so no scan stops at depth without setting it.
  - Every nested failure propagates with `|| return 1` (:120, :138, :161, :177, :181). So no scan sets it and still
    succeeds.
  - strip_raw clears it at the top of every inner iteration (:262), right before the only scan it reads it after. That
    makes av_guard_struct's scans (:237), earlier keys and earlier occurrences irrelevant.
  - It's 0 at load (:200) and `local` in av_extra_fast_guard (:332). The value is always set, so `set -u` holds.
  - An environment AV_DEEP of unset, 0, 1 or x, or AV_GD=40 with AV_DEEP=1, gives the same exit on all 85 candidate
    lines (checked with cmp3.sh `DEEP=`/`GD=`).
- **"A failure that isn't the depth limit fails on main too" holds.** av_guard_end_ and av_guard_dq_ are byte-for-byte
  main's (the diff against the fixture is only the renames). A scan that fails before reaching the limit fails at the
  same point on main. av_guard_strip (u) has no depth limit, so u is main's u.
- **The new test catches the revert.** The r2 file passes 345/345 at HEAD. With the whole fix reverted it fails 99,
  with only N2's half reverted 37, and with only N1's half reverted 62 (revert-check.sh, revert-check.out).
- **All 13 guard test files pass at HEAD:** 3, 323, 54, 113, 132, 186, 188, 120, 66, 38, 516, 345 and 368
  (guard-tests-head.out).
- **R6 cost holds.** cost-r3.sh runs r2's 1,024-byte shapes plus five new ones aimed at av_guard_brace. The worst is
  0.688 s at HEAD and 0.681 s at 5ba7770 (`$SPECS_DIR$(` repeated). The prototype's worst is 0.873 s on the same
  shape (cost-r3.out). All are well under R6's 5 s and the cost test's bound.
- **Fuzz, 8 x 3,000 lines at HEAD.** fuzz-r3.sh ran seeds 31-34 with r2's token set and seeds 35-38 with extra
  `$$`-quote and split-dot tokens. It found 0 LOOSENED-vs-main and 0 BADEXIT (fuzz-r3-seed31..38.out). The fuzzer
  doesn't reach the shapes below, which need three or more specific tokens in order (see Backlog).

## Findings

- [confirmed] low · lib/verify/config.sh:242-247 (av_guard_brace), called at :267 and :274 · P1, R7, introduced by this round. Past depth 32, a `$$` followed by a quote mark before a brace group runs, though main refuses it. So did 5ba7770, before this round. Example: `echo $SPECS_DIR` + 33× `${e:-` + `x` + 33× `}` + `$$'{a,b}'`, and the same with `$$"{a,b}"`, `$$''{a,b}` or `$$'{1..3}'`. Main=2, 5ba7770=2, HEAD=0, and the step runs through `fast --all`. At depth 31 all three refuse. Cause: main's strip consumes `$$` before its u2t reading. av_guard_brace instead runs `${1//\$[\'\"]/}` on the raw text, so the `$'` match eats the second `$` of `$$`. That leaves `${a,b}`, which the `(^|[^$]|\$\$)\{` prefix skips. No key is set, but release-notes.md:12-14 now claims R7 holds past the depth limit. · repro: .agent/review/s6-r3/e2e-r3.sh (P1 lines, depth-31 control); cmp3.sh on cand-r3.txt (cand-r3.out: 14 LOOSENED-vs-main, 12 of them r2=2) · fix: see the combined fix after P2. A narrower fix for this case alone: `r=${1//\$\$/_}` before the `$'`/`$"` removal. · source: claude
- [confirmed] low · lib/verify/config.sh:246 (`[^}]*` in av_guard_brace) and :267/:274 (the brace check reads only `$rest`) · P2, R7, open on the branch since r1's F2 trigger (main=2, 5ba7770=0, HEAD=0), so not new in this round. av_guard_brace is weaker than main's u2t reading. Main strips the expansion after every key occurrence, including one inside the brace group, before it matches `KEY\{[^}]*(,|\.\.)`. Two shapes run that main refuses:
  - (a) the expansion's `}` hides the `,`: `echo $SPECS_DIR` + 33× `${e:-` + `'{'` + 33× `}` + `{xSPECS_DIR${e:-x},b}` (Codex's line). The same with `$(echo })` or `..b`, and with PROTECTED_TESTS.
  - (b) the group opens before the deep key, so `$rest` holds no `{` at all: `echo SPECS_DIR{xSPECS_DIR` + 33× `$(echo ` + `'(}'` + 33× `)` + `,b}` (also `..b`).
  - Main sees `SPECS_DIR{xSPECS_DIR,b}` and refuses. HEAD exits 0 and the step runs. At depth 31 all three refuse. The quoted `'{'` or `'(}'` keeps the quote-free strip (u) from balancing, which is why those shapes need it.
  · repro: .agent/review/s6-r3/e2e-r3.sh (P2 lines, depth-31 control); cmp3.sh on cand-codex.txt and cand-span.txt (cand-codex.out, cand-span.out) · fix (covers P1 and P2, prototyped in proto-fix.diff): pass `"$out$rest"` instead of `"$rest"` at :267 and :274, and match `'\{.*(,|\.\.)'` on the u2t-read text. That means any `{` followed anywhere later by `,` or `..`, with no `[^}]` and no `$` prefix rule. Main's refusals past the depth point are its u2/u2t rules. Each needs an `=`, `++` or `--` after the deep key (already checked), or a `{` followed by `,` or `..` (deletion keeps order, so they're raw characters in the same order). The prototype result: 0 LOOSENED-vs-main on all 85 candidate lines (proto-cand.out); e2e-r3.sh P1 and P2 all pass (e2e-r3-proto.out, 22/24, with the 2 P3 lines below); all 13 guard files pass, the r2 file at 345/345 (guard-tests-proto.out); worst cost 0.873 s; fuzz-all.sh on it gives 0 LOOSENED-vs-main and 0 BADEXIT in 8 x 3,000 lines, and all 45 lines it refuses that main and 5ba7770 run hold a 33-deep block (fuzz-r3-proto-seed31..38.out). It widens the accepted false refusal (next finding), so the docs change with it. New cases go in a new test file (the r2 file is locked now). · source: codex (codex exec #1, line (a)); claude (P1, the (b) shape, the fix)
- [confirmed] low · ADAPTER.md:259-261, release-notes.md:44-46 and :79-81, config.sh:254-256 and :321-323 · P3, R9. Past depth 32, a `{` with `..` or `,` and no closing `}` refuses the line, though it isn't a brace group and main runs it: `echo $SPECS_DIR` + 33× `${e:-` + `x` + 33× `}` + `; echo '{1'.'.3'` gives main=0, 5ba7770=0, HEAD=2 (the u2t reading makes `{1..3`), and `; echo {a,` gives main=0 and HEAD=2. The docs name the false refusal as "any later brace group with `,` or `..`", which doesn't cover these. · repro: .agent/review/s6-r3/e2e-r3.sh (P3, with a control); cmp3.sh on cand-codex.txt (last two lines) · fix: with the P1/P2 fix, word it in all five places as "past 32 levels of nesting after a key, a `{` anywhere on the line followed later by `,` or `..` (quoted or not, closed or not) refuses the line". Keep one example each (R9). · source: codex (codex exec #2)
- [dropped] codex review P2 (`$\{a,b}` past depth runs at HEAD, while 5ba7770 refused it): main runs it too (cand-codex.out: main=0 r2=2 new=0). R7 is measured against main, and 5ba7770's refusal was one of N2's false refusals. No loosening.
- [dropped] AV_DEEP leaks, reset placement and environment values: none found. The trace and checks are under "What holds".
- [dropped] R6 cost: no shape went over 0.9 s, HEAD or prototype (cost-r3.out).

Codex second opinion: run.
- `codex review --base 5ba7770` gave one finding, P2 `$\{a,b}`, dropped above.
- The first `codex exec` prompt asked for exact bypass lines, and Codex declined it with no findings. The second asked
  for a defensive review with REVIEW.md's priorities, scoped to 5ba7770..8e04173. It gave two findings: #1, confirmed
  as P2(a) and generalized, and #2, confirmed as P3.
- The logs are in Claude Code's task outputs and weren't copied.

## Docs (R9, R10)

- release-notes.md:12-14 ("including past the depth limit") is false until P1 and P2 are fixed.
- The test-file list at release-notes.md:86-94 matches `git diff --name-only main...HEAD -- tests/` with the r2 file
  added. Add the fix round's new file if it adds one.

## Next round

The P1/P2 fix changes the guard again, so per AGENTS.md it gets its own review (r4) before the merge. Have r4 rerun
these on the fixed checkout:
- cmp3.sh on cand-r3.txt, cand-codex.txt, cand-span.txt and r2's cand-*.txt;
- e2e-r3.sh, where P3 stays not-ok until it's accepted and documented;
- fuzz-all.sh and revert-check.sh.

## Backlog

- follow-up: The R7 property generators (r2's test file, fuzz-r2.sh, fuzz-r3.sh) don't reach multi-token shapes:
  a 33-deep expansion followed by `$$'{a,b}'`, or a key plus an expansion inside a brace group. The fix round's new test
  file could add these as composite tokens: a 33-deep block, `$$'{a,b}'`, `{xKEY${e:-x},b}`, and
  `KEY{xKEY<33 $(echo>'(}'<33 )>,b}`.
- limit: Past the depth limit, the guard only reads "is there an `=`, `++`, `--`, or a `{` then `,`/`..`". Any later
  rule added to the u2/u2t loop needs a matching past-depth check, or R7 breaks the same way.
  av_guard_strip_raw's header should say that.
- kit-issue: The Stop hook (kit-require-verify.sh) asked this read-only reviewer to run `agent-verify fast`, because
  the branch's own changes count as changed source in this checkout. The lead had said not to run it, since two runs
  in one checkout collide. A reviewer session has no way to tell the hook so.
