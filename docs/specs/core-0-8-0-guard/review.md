fix-needed

# Review r1: ship/core-0-8-0-s6-core-0-8-0-guard (core-0-8-0-guard) against main

HEAD ec22f8c, merge-base c4730e0. Spec: docs/specs/core-0-8-0-guard/ (requirements R1-R11, design §1-§9, plan.md
Needs attention 2, 5, 6; decisions D-1 A). Repros: `.agent/review/s6-r1/` (each runs on its own with `bash <path>`;
scratch dirs under $TMPDIR, removed at the end). The main one is `e2e-repro.sh`: a failing test through
`$CORE/bin/agent-verify fast --all` on a scratch web mock (the structural file's mkkit harness, copied).

## Change report (agent-verify diff)

Needs attention: `ADAPTER.md` (adapter risk path). The spec explains it: R9 (the `EXTRA_FAST_CMD` bullet). The
report's "untested: file" lines for `lib/verify/config.sh` and the three new test files are its stack heuristic (no js
or py stack covers them). The latest `full` log (`.agent/logs/full-01-extra-tests-run-sh.log`, 21:52, after HEAD's
commit at 21:32) shows `tests/run.sh` 338/338. Every guard file passed there: structural (368), cost (54) and the
nine locked guard files. There are no dependency changes and no deleted tests. The fixture is byte-for-byte main's
`lib/verify/config.sh` (`cmp` against c4730e0).

## Findings

- [confirmed] medium · lib/verify/config.sh:225 · R2/D-1 A: the split spelling in the `$'..'` clause misses a key split by `$'..'` or `$".."`. `env PROTECTED_$'TESTS'$'\075'x <step>` and `env PROTECTED_$"TESTS"$'\075'x <step>` exit 0 through `fast --all`, and the step sees `PROTECTED_TESTS=x`. (`export PROTECTED_$'TESTS'$'\075'x` and `PROTECTED$'_TESTS'$'\075x'` too.) The same line split by `"` is refused. Main misses it too, so it isn't a loosening. It is the form D-1 A widened clause 4 for: `ksp`'s separator `["'\\]*` can't cross the `$` of `$'`/`$"`, and t has dropped the `$'` after the key. Release notes lines 24-25 claim the split key is covered. · repro: .agent/review/s6-r1/e2e-repro.sh (F2), .agent/review/s6-r1/cand1.txt via cmp.sh · fix: build `ksp` with `(\$?["'\\])*` between letters, not `["'\\]*`. Prototyped in a scratch copy (`proto-fix.sh`): F2 is refused, and every guard test passes (11 files, 1,591 checks). · source: claude, codex (codex exec found it independently: `echo BASE_$'BRANCH'$'suffix'`)
- [confirmed] low · lib/verify/config.sh:252-253, 259-260 (with the wrappers at :199-211) · R7: a line main's guard refuses now runs. `echo $SPECS_DIR` followed by 33 or more nested `${e:-` holding a quoted `'{'` and the matching `}`, then `{a,b}` or `{1..2}`, exits 2 on main. On the branch it exits 0 through `fast --all`, and the step runs. The 33-deep `$(echo … ')' …){a,b}` form behaves the same way. At depth 31 and 32 the line is still refused. Cause: past the depth limit `av_guard_strip_raw` stops without setting AV_UNSURE, because no `=`, `++` or `--` follows. So u2 never reaches `$SPECS_DIR{a,b}` for the brace rule, and the naive t strip can't balance the quoted `{`. The line sets no key, so there is no security impact. But R7 is a property, and the release notes' line 12 ("Nothing the old guard refused runs now (R7)") is false as shipped. R5's "runs otherwise" doesn't settle it: R7 says "for every line". · repro: .agent/review/s6-r1/e2e-repro.sh (F1, with its depth-31 control), deep.txt via cmp.sh (old=2 new=0 at depth 33 and 40) · fix: in both failure branches of `av_guard_strip_raw`, also set AV_UNSURE when `av_guard_m "$rest" '(^|[^$])\{[^}]*(,|\.\.)'` matches (the brace rule's trigger). Prototyped: F1 is refused, R5's 33-deep controls still exit 0, and every guard test passes. · source: claude
- [confirmed] low · lib/verify/config.sh:199-211 · R5: the depth counter is taken from the environment. AV_GD isn't set when the file is sourced, and `av_extra_fast_guard` doesn't make it local, so an inherited AV_GD is read. With `AV_GD=32`, every scan is "no confident end", R2 stops refusing, and `env PROTECTED_TESTS$'\075x' <step>` runs with the step seeing `PROTECTED_TESTS=x`. With `AV_GD=bogus`, `agent-verify fast` dies with exit 1 (`bogus: unbound variable`) on the anchor control, a line that runs without it. The step doesn't run, but the exit isn't 0 or 2. A repo config can't set AV_* (`av_reserved`), so only the caller's environment reaches this. The driver clears every other inherited AV_* state (`lib/verify/run.sh:11`, `:182`, "never taken from the environment"). · repro: .agent/review/s6-r1/e2e-repro.sh (F3) · fix: `AV_GD=0` beside `AV_GUARD_DEPTH=32`, and `local AV_GD=0` at the top of `av_extra_fast_guard`. Prototyped: both F3 cases behave as without AV_GD, and every guard test passes. · source: codex (exec), confirmed end to end by claude
- [dropped] codex review P2 (config.sh:234-236, "the structural branch discards an unsure `$'..'`/`$".."` after a split key or `+`, so a later `=` gets through"): no line found that sets a key or that main refuses. A setting form must put `=` or an expansion start right after the key in t, which the old op rule or R1's t check refuses. Tried `env PROTECTED_"TESTS"$"x$(" =x step` (old 0, new 0, sets nothing) and `export PROTECTED_TESTS+$"$(: "=x; step` (new 2).
- [dropped] codex exec, config.sh:185 ("33 nested `( )` inside `$( )` aren't depth-counted"): plain parentheses are a local counter in `av_guard_end_`, not recursion. They can't overflow the stack (no 139), and R5's limit is about nested expansion scans. No exit other than 0 or 2 and no loosening could be shown.
- [dropped] R7 hunt with no further hit: `fuzz-r7.sh` ran 12,000 random lines (seeds 1-4) over 60 tokens around the keys (split keys, `$'`, `$"`, `+`, `++`, `--`, braces, arithmetic). `fuzz-r7-deep.sh` ran 10,000 more (seeds 11-14) with 33-deep tokens. Neither found a line with old=2 and new≠2, or any exit other than 0 or 2. The depth wrappers restore AV_GD on every return path (each `av_guard_end_`/`av_guard_dq_` return goes back through its wrapper, and an `exit` ends the shell). Every call site is a condition, so `set -e` can't stop a wrapper before it restores AV_GD.
- [dropped] R6 cost: shapes the cost test doesn't measure (clause 4's occurrence loop with `PROTECTED_TESTS$"x$(` repeated, the same with a fully split key, quote runs, `xKEY$"x${`) each decide in 0.36 s or less at 1,024 bytes (`cost.sh`).

Codex second opinion: run. `codex review --base main` gave one P2 (dropped above). `codex exec` with the REVIEW.md prompt gave three: F2 (confirmed), F3 (confirmed) and the parenthesis depth (dropped).

## Docs (R9, R10)

ADAPTER.md's bullet and the guard's comment state the rule, 1024, 32, the four false refusals and the script file,
and they match the code. release-notes.md lists the three new test files, matching `git diff --name-only
main...HEAD -- tests/`. It names T1's locked edit separately. Two of its lines are wrong until the fixes land: line 12
(R7, see F1) and lines 24-25 (the split key under D-1, see F2). The fix round updates them, and the test-file list if it
adds a file.

## Backlog

Pre-existing on main and outside R1-R5 (a key preceded by something, not followed by an expansion). None is a
regression, but the first two set a guard key with a literal `=` on the line, end to end:
- follow-up: Brace alternation sets a guard key: `env {PROTECTED_TESTS,X}=x <step>` and `export {PROTECTED_TESTS,X}=x` exit 0 on main and on this branch, and the step sees `PROTECTED_TESTS=x` (e2e-repro.sh "B brace alternation"). `{` before the key is excluded from pre2, and the op rule needs the key directly before the operator.
- follow-up: An empty positional parameter glued before a key: `env $1PROTECTED_TESTS=x <step>` (also `$9`, and `(($1PROTECTED_TESTS=3))`) exits 0 on main and on this branch, and the step sees the key (e2e-repro.sh "B positional prefix"). The digit of `$1` reads as a name character before the key. The known limit "a name built by an expansion" may cover it, but the line holds the whole key and a literal `=`.
- limit: Arithmetic the guard doesn't recognise, with the operator taken from a config value: `: ${a[PROTECTED_TESTS $OP 5]}` (an array subscript) and `: ${x: PROTECTED_TESTS $OP 1}` (a substring offset), with `OP==` in the repo config, set the key in the shell (cand1.txt via cmp.sh). Neither is in R3's arithmetic list, and both fall under the known limit "a key set without `=` on the line".
