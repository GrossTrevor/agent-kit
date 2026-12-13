fix-needed

# Review r2: the r1 fix round alone, c223d73..ddb36ce (ship/core-0-8-0-s6-core-0-8-0-guard, core-0-8-0-guard)

This is the extra review AGENTS.md requires for a guard fix round. The range is a530294 (test), 6006c1b (fix) and the
merge ddb36ce. The spec is docs/specs/core-0-8-0-guard/ (R1-R11, D-1 A), and r1 is docs/specs/core-0-8-0-guard/review.md.
Repros are in `.agent/review/s6-r2/`. Each runs on its own with `bash <path>`, makes scratch dirs under $TMPDIR and
removes them at the end. The main repro is `e2e-r2.sh`, a failing test through `$CORE/bin/agent-verify fast --all` on a
scratch web mock (r1's harness, copied). `cmp3.sh <lines>` runs three guards on each line: main's frozen guard
(tests/fixtures/guard-main-config.sh), c223d73's guard and the checkout's.

## What holds

- **F1-F3 are fixed.** r1's `e2e-repro.sh` passes with REPRO_CORE set to the checkout, apart from r1's two backlog
  lines (r1-e2e-at-ddb36ce.out).
- **The new test file catches each revert.** HEAD passes 516/516 (not 508). Reverting F1 alone gives 70 failures,
  F2 alone 36 and F3 alone 57 (revert-check.sh, revert-check.out).
- **F1's separator can't loosen.** `(\$?["'\\])*` matches everything `["'\\]*` did. It can only add earlier matches
  to av_guard_struct's occurrence loop, and an earlier match can't hide an old one: that needs a key with a border
  (a prefix that is also a suffix), and none of the six keys has one. The added matches only refuse.
- **No R7 loosening from F1 or F3 in the fuzz.** fuzz-r2.sh ran 12,000 lines (seeds 21-24) with split-key, `$$`,
  brace and 33-deep tokens, against main and c223d73. It found no line that main or c223d73 refuses and the checkout
  runs, and no exit other than 0 or 2. The new guard refuses about 90 more lines per 3,000 than c223d73; see N2.
- **F3's `local AV_GD` covers every scanner call.** Every call to av_guard_end and av_guard_dq is in config.sh. Each
  one comes from av_guard_struct (:236) or av_guard_strip_raw (:254, :261), and only av_extra_fast_guard calls those
  two (:328, :333). Nothing in lib/, bin/, hooks/ or tools/ calls a scanner from outside it.
- **Fail-closed holds.** The new regexes compile, and av_guard_m still exits 2 on a pattern it can't compile.
- **R6 cost holds.** cost-r2.sh times 1,024-byte shapes aimed at both new regexes. The F2 trigger's worst case is
  0.515 s against 0.511 s before the fix round. The split-separator loop's worst is 0.154 s (`P$"R$"…S$"x$(`). r1's
  cost shapes all stay under 0.37 s.
- **Change report.** `agent-verify diff` is LOW with nothing needing attention. The latest `fast` log
  (.agent/logs/fast-01-extra-tests-run-sh.log, 22:59, after ddb36ce at 22:39) shows tests/run.sh at 339/339. Every
  guard file passed, the r1 file at 516.
- **`full` is out of date.** Its last run was at 21:52, before the fix round, so the scanners haven't seen these
  commits. The verifier should run `agent-verify full`.

## Findings

- [confirmed] low · lib/verify/config.sh:255, :262 · N1, R7: F2's fix is incomplete. The trigger reads the raw rest of the line, but main reads u2t, which has the deep expansion stripped, `$$` stripped, and quote marks and backslashes removed. So two shapes past depth 32 that main refuses (exit 2) now run (exit 0, step runs, through `fast --all`). One puts `{` after `$$`: `echo $SPECS_DIR` + 33× `${e:-` + `'{'` + 33× `}` + `$${a,b}`, and `$${1..2}`. The other splits the `..` with a backslash or quote: `{1.\.3}` after 33 nested `$(echo … ')'…)` (codex), and `{1'.'.3}`, `{1".".3}`. At depth 31 these are refused, and c223d73 ran them too, so this is r1's F1 left open. No key is set. But release-notes.md:12-13 says R7 holds "including past the depth limit", and that is false. · repro: .agent/review/s6-r2/e2e-r2.sh (N1, with a depth-31 control and r1's line as controls); cmp3.sh on cand-dollar-brace.txt and cand-codex-exec.txt (main=2 r1=0 new=0, LOOSENED-vs-main) · fix: run the trigger on the rest read as u2t is, with `$'` and `$"`, quote marks and backslashes taken out. Also let it match after `$$`: `(^|[^$]|\$\$)\{[^}]*(,|\.\.)`. Prototyped together with N2's fix in proto2-r2.sh (proto2-r2.out): every N1 and codex line is refused, and all 12 guard test files pass. New cases go in a new test file, because the r1 file is locked now. · source: claude ($$), codex ({1.\.3})
- [confirmed] medium · N2 · lib/verify/config.sh:255, :262 (docs at :244-245, :296-298, ADAPTER.md:251-253, release-notes.md:41-44 and :70-75) · R2 and R9, undocumented new false refusals. The F2 trigger fires for any expansion with no confident end, not only one stopped by the depth limit. Lines main and c223d73 run (exit 0) now exit 2 and the step never runs. R2's own anchor case followed by a brace group: `grep -q '^BASE_BRANCH$' f || echo {a,b}`, `grep -q "^BASE_BRANCH$" f || echo {a,b}`, `grep -q '^SPECS_DIR$' list && cp x{,.bak}` (the unterminated `$'` or `$"` has no confident end). A `case` inside `$( )` after a key, then a brace group: `echo $SPECS_DIR$(case x in x) echo y;; esac); cp f{,.bak}`, or `… | awk '{print $1, $2}'`. Past depth 32, any later brace group, even a quoted one: `echo $SPECS_DIR<33 deep>'x'<close>; ls {a,b}`, `…<33 deep>'{a,b}'<close>` (codex). R2 says that with no confident end the guard decides "as today", and R5 says "runs otherwise". The guard comment, strip_raw's header and ADAPTER.md still say only `=`, `++` or `--` refuses. MIGRATION's text lists four false refusals, and these aren't among them. · repro: .agent/review/s6-r2/e2e-r2.sh (N2 lines, with no-brace controls); cmp3.sh on cand-docs.txt, cand-codex-quoted.txt and cand-codex-exec.txt (main=0 r1=0 new=2) · fix: fire the trigger only when the scan stopped at the depth limit. The wrappers set `AV_DEEP=1` when they stop there; it's set to 0 at load, made local in av_extra_fast_guard, and cleared before each scan in strip_raw. For any other failure, main's scan fails the same way, so main never refuses there and the trigger isn't needed. Prototyped in proto2-r2.sh: the R2 anchor and `case` lines run again, as on main. Only the past-depth lines are still refused, and all 12 guard files pass. Then document that one remaining false refusal ("past 32 levels, a brace group with `,` or `..` anywhere after the key, quoted or not"). It goes in the guard comment (:296-298), strip_raw's header (:244-245), ADAPTER.md:251-253, release notes R5 bullet (:41-44) and MIGRATION's false-refusal list (:70-75), with one example each (R9). · source: claude, codex (codex review P2 and codex exec #2)
- [confirmed] low · N3 · tests/test-verify-guard-r1-0-8-0.sh:167, :172, :215-216 · If setup fails, the new test skips its whole end-to-end half and still passes. `new_git … || return 2` returns from run_mock with no `bad`, and the callers at :215-216 ignore the status. `finish` counts only assertions. With a `git` first on PATH that fails `git init`, the file exits 0 with 98/98 checks instead of 516, and there are no end-to-end result lines. · repro: .agent/review/s6-r2/p3-setup-fail.sh (p3-setup-fail.out) · fix: `run_mock web || bad "web: the end-to-end half ran"` (and the same for workspace), or `bad` before each `return 2`. The file is locked on HEAD (AGENTS.md, D-1/R45), so the user makes this one edit at the check-in. Until then, a new r2 test file can re-run the r1 end-to-end lines with a setup that fails loudly. · source: codex (codex review P3)
- [dropped] codex exec #3 (config.sh:230): `: BASE_$'BRANCH'$"x$(case x in x) :;; esac)" =` exits 0 on main, c223d73 and the checkout, while the plain-key form exits 2. This isn't a loosening (main=0), and the line sets nothing. The form that would set the key, `env BASE_$'BRANCH'$"$(case x in x) :;; esac)"=x step`, is refused by all three, because R1 refuses it on t (cand-codex-exec.txt). Filed as a backlog line below.
- [dropped] R7 hunt on F1's wider separator and F3's `local AV_GD`: the border-free argument above, plus 12,000 fuzz lines in three-way comparison (fuzz-r2-seed21..24.out). No loosening, and no exit other than 0 or 2.
- [dropped] R6 cost: no 1,024-byte shape tried went over 0.52 s (cost-r2.out, r1-cost-at-ddb36ce.out).

Codex second opinion: run. `codex review --base c223d73` gave two findings: P2 (quoted brace text past depth, folded
into N2) and P3 (the test's setup, confirmed). `codex exec`, prompted with the REVIEW.md priorities and scoped to
c223d73..ddb36ce, gave three: #1 (`{1.\.3}`, folded into N1), #2 (the grep anchor, folded into N2) and #3 (dropped
above). The run logs are in Claude Code's task outputs and weren't copied.

## Docs (R9, R10)

- release-notes.md:12-13 claims R7 holds past the depth limit. It doesn't until N1 is fixed.
- release-notes.md lines 41-44 and 70-75, ADAPTER.md:251-253, and the comments at config.sh:244-245 and :296-298 need
  N2's remaining false refusal.
- The test-file list matches `git diff --name-only main...HEAD -- tests/`. If the fix round adds a file, add it to the
  list.
- The CHANGELOG's split-key wording at lines 18 and 24-26 matches the code now.

## Next round

The fix for N1 and N2 changes the guard again, so it gets its own review (r3) before the merge, per AGENTS.md. Have it
re-run fuzz-r2.sh and cmp3.sh with REPRO_CORE set to the fixed checkout. proto2-r2.sh was checked on the candidate
files and the 12 guard test files only, not fuzzed.

## Backlog

- follow-up: The fail-closed rule ("no confident end, then `=`, `++` or `--` later") reads only the contiguous key, not
  D-1 A's split spellings. `: BASE_$'BRANCH'$"x$(case x in x) :;; esac)" =` runs on main and on the branch, and the
  plain-key form is refused. No form that sets a key was found: one that would is refused by R1 on t. (codex exec #3,
  cand-codex-exec.txt.)
- follow-up: tests/test-verify-guard-structural-0-8-0.sh:169, :174 and :209-210 has the same `new_git … || return 2`
  and ignored `run_mock` status as N3 (read, not run). It's locked, so this is a user edit at a check-in.
- limit: once N2 is fixed as suggested, past 32 levels of nesting after a key, any later brace group with `,` or `..`
  refuses the line, quoted or not. The guard can't tell quoting past the limit. That is R5's "runs otherwise" given up
  for R7, and it needs the R9 example.
