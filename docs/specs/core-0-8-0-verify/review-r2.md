fix-needed

# Review r2: ship/core-0-8-0-s1-core-0-8-0-verify, the review-r1 fix round (core-0-8-0-verify)

Scope: `git diff HEAD^1 HEAD` at the merge `Merge fix(review) r1 (core-0-8-0-verify)`: `f68069c` (tests) and `4a7202a`
(fix). Spec: requirements.md R1-R5, R7, R19; design.md §2; `review.md` (r1, six findings). Reviewer: Claude (reviewer
agent), with a Codex second opinion. Unattended Hawthorne run: nothing here asks the user.

## Change report and evidence

- `agent-verify diff`: RISK; Needs attention `ADAPTER.md` and `lib/adapter.sh` (adapter risk path), both explained by
  the spec (R5's guard paragraph in this round; R6/R7/R21/R23 earlier). No dependency changes, no deleted tests. The
  round adds three test files (mode 100755) and changes no locked test (`git diff HEAD^1 HEAD --diff-filter=MD -- tests/`
  is empty).
- The post-merge `fast` log (`.agent/logs/fast-01-extra-tests-run-sh.log`) ran all three new files:
  `test-verify-guard-keys-b68-r9-0-8-0.sh` (188), `test-verify-attention-ws-section-0-8-0.sh` (9),
  `test-tools-na-install-0-8-0.sh` (11); 321 tests, 0 failed.
- No loosening. Old guard (`HEAD^1`'s `lib/`) and new guard, each called as `bin/agent-verify` runs it
  (`set -uo pipefail`, source `lib/verify/run.sh` and `config.sh`, `EXTRA_FAST_CMD=<line>; av_extra_fast_guard` in a
  subshell), over 7643 lines (r1's repro lines and the r1 reviewer's corpus, 3500 generated key + expansion + `=` lines
  with quoted, escaped and nested delimiters, 4000 random token lines): old 2 / new 2: 2460; old 0 / new 2: 1009;
  old 0 / new 0: 4174; old 2 / new 0: none; no exit other than 0 or 2.
- Every one of r1's 25 repro lines is refused end to end: through `agent-verify fast --all` on scratch copies of both
  mocks (the r9 test's `mkkit` fixture), each exits 2 naming `PROTECTED_TESTS` and the step never runs.
- `diff.sh` (`diff_ws_one`) and `tools.sh` (`rc == 4` after the install's probe): correct; `msec` is set by
  `diff_collect` (`diff.sh:132`), and the new branch matches the first probe's. No other behaviour changed.
- release-notes.md `## Test files`: the ten new files and `tests/mocks/web/kit/adapter.conf` plus the two fixtures under
  "The user's locked edits" match `git diff --name-only 85360f50434e16729c3349985494daa6667ae860 HEAD -- tests/` (13).

## Findings

Repro form A (direct): from the repo root, `bash -c 'MODE=fast LOGDIR=$1; . lib/verify/run.sh; . lib/verify/config.sh;
EXTRA_FAST_CMD=$2; av_extra_fast_guard; echo guard=$?' _ <scratch dir> '<line>'` prints `guard=0`, and
`env -i PATH="$PATH" bash -c '<line>'` prints `x` (the key's value in `printenv`'s environment). Repro form B (end to
end): the r9 test's `mkkit` and config on scratch copies of the web and workspace mocks, `EXTRA_FAST_CMD=<line>` with
`<step>` the fixture's `gk-step.sh`, then `agent-verify fast --all`: `VERIFY fast: PASS (3 steps)` (web) and
`(4 steps)` (workspace), and the step's file holds `PROTECTED_TESTS=x`. Every line below was let through by `HEAD^1`
too: these are r1-class gaps the round left open, not loosenings.

- [confirmed] HIGH — `lib/verify/config.sh:195-196` (`av_guard_strip_raw`, the `"$` branch), R1, r1 finding 1 not
  fixed for a double-quoted spelling. A double-quoted string that starts with an expansion right after a key is
  removed whole, `=x` inside it included, so putting r1's own repro lines' closing quote after the `=` passes every
  view (`u` still counts delimiters on `t`, where the quotes are gone). Repro B, each `PASS` on both mocks with the step
  seeing `PROTECTED_TESTS=x`: `env PROTECTED_TESTS"${e:+'}'}=x" <step>`, `env PROTECTED_TESTS"$(: ')')=x" <step>`,
  `export PROTECTED_TESTS"$(: ')')=x"; <step>`. Repro A also: `env PROTECTED_TESTS"$(: \))=x" printenv
  PROTECTED_TESTS`, `env PROTECTED_TESTS"${e//x/\}}=x" printenv PROTECTED_TESTS`, `env BASE_BRANCH"${e:+'}'}=x"
  printenv BASE_BRANCH`. Suggested fix: don't drop a double-quoted string; treat a `"` (and `$"`) right after the key
  or after a stripped expansion as transparent (drop the one character and keep stripping), so the `=` inside stays
  next to the key; this also removes the false refusal in the LOW docs finding below. Recheck the r7, r8, b68 and r9
  controls. Regression test: a new file, `tests/test-verify-guard-keys-b68-r10-0-8-0.sh`, with these lines through
  `fast --all` on both mocks and a property generator that wraps an expansion and the operator in double quotes
  (`KEY"<exp>=x"`, `KEY$"<exp>"=x`). Source: claude.

- [confirmed] MEDIUM — `lib/verify/config.sh:130-140` (`av_guard_end`, `$"…"`), R1 and the round's own claim
  (ADAPTER.md:222-223, release-notes.md:29: "`$".."` ... right after a key are expansions too", "found the way bash
  reads it"). `$"…"` is scanned as a plain search for the next unescaped `"`, but bash reads it as a double-quoted
  string, with nested `$( )` and `${ }` whose own quotes don't end it. Repro B: `env PROTECTED_TESTS$"$(: ")")"=x
  <step>` gives `PASS` on both mocks, step sees `PROTECTED_TESTS=x`. Repro A also: `env PROTECTED_TESTS$"${e:+"}"}"=x
  printenv PROTECTED_TESTS`, `export PROTECTED_TESTS$"$(: ")")"=x`. Suggested fix: read `$"` with `av_guard_dq` on
  the text after the `$` (AV_END + 1), or the transparent-quote fix above. Regression test: the same new file.
  Source: claude.

- [confirmed] MEDIUM — `lib/verify/config.sh:162-178` (`av_guard_end`'s main loop), R1. Inside `$( )` only `(`/`)` are
  counted and inside `${ }` only `{`/`}`; a nested expansion of the other kind isn't entered (the `$` case handles only
  `$'`), so a `)` inside a nested `${ }`, or a `}` inside a nested `$( )`, ends the outer expansion early and with
  confidence (no `AV_UNSURE`). Repro B, `PASS` on both mocks with `PROTECTED_TESTS=x`: `env
  PROTECTED_TESTS$(: ${x#)})=x <step>`, `env PROTECTED_TESTS${e:+$(: })}=x <step>`. Repro A also: `export
  PROTECTED_TESTS$(: ${x#)})=x`, `export PROTECTED_TESTS${e:+$(: })}=x`. Suggested fix: in the loop, on `$` followed by
  `{` or `(` (and on `$"`), recurse with `av_guard_end` (and `av_guard_dq`) as for `$'`, and on a bare backquote as now;
  anything else unbalanced stays `AV_UNSURE`. Regression test: the same new file, with generated expansions that nest
  `${ }` inside `$( )` and the reverse, each holding the other's closing delimiter. Source: claude.

- [confirmed] MEDIUM — `lib/verify/config.sh:248-253`, R1 (the round's new fallback for a key spelled with quote marks
  or a backslash). The fallback (`AV_UNSURE=1` when `t` holds the key followed by `${`, `$(` or a backquote and the line
  holds an `=`) is an `elif` that runs only when the raw line `s` doesn't hold the key's name; naming the key plainly
  anywhere else on the line switches it off, and neither `av_guard_strip` on `t` nor `av_guard_strip_raw` on `s` (which
  never sees the split name) reads the quoted delimiter. AGENTS.md's trap: "a fix round that merges two independent
  checks into one `elif` drops the second". Repro B, `PASS` on both mocks with `PROTECTED_TESTS=x`:
  `: PROTECTED_TESTS; env PROTECTED_"TESTS"$(: ')')=x <step>`, `: PROTECTED_TESTS; env PROTECTED_TEST\S${e:+'}'}=x
  <step>`, `: PROTECTED_TESTS; export PROTECTED_"TESTS"$(: ')')=x; <step>` (each is refused without the leading
  `: PROTECTED_TESTS;`). Repro A also: `env PROTECTED_"TESTS"$(: ')')=x printenv PROTECTED_TESTS`. Suggested fix: make
  the fallback independent of `s` (for example, apply it whenever `t` holds more occurrences of the key than `s`), or
  run the raw scanner on `s` with quote marks and backslashes removed only inside the key's name. Regression test: the
  same new file. Source: claude.

- [confirmed] LOW — `lib/verify/config.sh:104-211` (`av_guard_dq`, `av_guard_end`, `av_guard_strip_raw`), cost
  (AGENTS.md: keep a guard's cost bounded). For each occurrence of a key followed by an expansion with no end, the scan
  copies and walks the rest of the line one `${r:i:1}` at a time (linear per character in a UTF-8 locale), so the cost
  grows about cubically. Repro (`$TMPDIR` script, `LC_ALL=C.UTF-8`, guard called directly as in A): `EXTRA_FAST_CMD`
  = `echo ` plus 600 copies of `PROTECTED_TESTS${` (10 KB) took 375 s (exit 0; bash can't parse the line, so nothing
  is let through), and 500 copies of `PROTECTED_TESTS"$(` (9 KB) 254 s. At 5 KB (300 copies) 49 s on HEAD against
  17 s on HEAD^1: the shape was there before, the round tripled it. Ordinary 10 KB lines take under 2 s. It fails safe
  (the step doesn't run while the guard scans). Suggested fix: refuse an `EXTRA_FAST_CMD` over a fixed length (say
  4 KiB) before any scan, as `kit-guard-bash.sh` refuses oversized input, and/or `local LC_ALL=C` in the scanner and
  pass offsets instead of copying substrings. Regression test: the same new file, a timed case (a 10 KB line refused or
  passed within a few seconds). Source: claude.

- [confirmed] LOW — `ADAPTER.md:220-245` and `release-notes.md:29, 35-40, 145-150`, R5. Two read-only spellings the
  round now refuses aren't in ADAPTER.md or the release notes (the function comment has the first): (a) a key spelled
  with quote marks or a backslash, followed by `${`, `$(` or a backquote, refused when the line holds an `=` anywhere,
  before the key too: `X=1 grep PROTECTED_"TESTS"${e} f` exits 2 (HEAD^1: 0), while ADAPTER.md only says "an `=` later
  on the line"; (b) a double-quoted string after a key that starts with an expansion is removed whole, literal text
  included, where ADAPTER.md and the notes say `"$e"`: `printf '%s\n' PROTECTED_TESTS"$x-tail"=value` exits 2 (HEAD^1:
  0) though bash prints `PROTECTED_TESTS-tail=value` and sets nothing. Suggested fix: (b) goes away with the HIGH fix;
  list (a) in ADAPTER.md's false refusals and release-notes.md's Known limits. Doc only. Source: codex (b), claude (a).

## Dropped

- [dropped] A `#` comment inside `$( )` hiding a `)` or a quote from bash but not from the scanner needs a newline in
  the line; a config line can't hold one (r1 dropped the newline forms on the same grounds). Not reachable from a repo's
  config.
- [dropped] `env PROTECTED_TESTS"$e`: "`"=x …`, `KEY"${e:+'}"=x … # '}` and similar candidates: refused (by `u` or
  `AV_UNSURE`), or bash sets nothing.
- [dropped] A trailing ` # KEY` comment as the plain mention in the MEDIUM `elif` finding: `av_cfg_value` drops a
  trailing ` # comment` from a config value, so it is refused end to end; the `: PROTECTED_TESTS;` form above isn't.
- [dropped] Deep recursion (`"$(` nested 1000 times, `${e:+` 1500 times, `$(` 3000 times): finishes in under 4 s,
  exit 0, no crash; bash sets nothing on those lines.
- [dropped] `diff_ws_one`: a clean repo whose module wrote a section keeps `DW_LEVEL` and adds nothing to the counts;
  whether a section alone should raise the level isn't this round's question (R7 asks only that it's shown).
- [dropped] Harness rows where the generated line itself printed `KEY=...` (`env`, `export -p`, `set -o`): artefacts of
  reading stdout, not the key being set.

## Codex second opinion

Run: `codex exec "Review only the fix round on this branch: the diff from HEAD^1 to HEAD … per REVIEW.md and AGENTS.md
… Report only bugs you can demonstrate with an exact repro."` (completed). One finding, confirmed and folded into the
LOW docs finding as (b): the `"$` branch removes literal text with the expansion (`PROTECTED_TESTS"$x-tail"=value`,
refused on HEAD, run on HEAD^1). It found no defect in `diff_ws_one` or the exit-4 change, and didn't attempt a bypass.
`codex review --base` was not run separately; the `exec` form carried the round's scope and REVIEW.md.
