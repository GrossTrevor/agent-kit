fix-needed

# Review r3: fix-review-r2-core-0-8-0-verify, the review-r2 fix round (core-0-8-0-verify)

Scope: `git diff ship/core-0-8-0-s1-core-0-8-0-verify fix-review-r2-core-0-8-0-verify`: `f69adfa` (tests) and `58390be`
(fix); `lib/verify/config.sh`, ADAPTER.md's `EXTRA_FAST_CMD` paragraph, `docs/specs/core-0-8-0-verify/release-notes.md`,
`tests/test-verify-guard-keys-b68-r10-0-8-0.sh`. Spec: requirements.md R1-R5, design.md §2; `review-r2.md` (six
findings). Reviewer: Claude (reviewer agent, attended day review), with a Codex second opinion. Worked from the main
checkout on `git archive` copies of both branches; nothing checked out or committed.

## Change report and evidence

- `agent-verify diff` was not run: it reads the checked-out branch, and neither branch was checked out (brief). By hand:
  4 files, `A` for the new test only (mode 100755), no locked test changed (`--diff-filter=MD -- tests/` empty), no
  dependency change. ADAPTER.md is the adapter risk path, explained by R5.
- The fix branch's `fast` log (`.claude/worktrees/agent-aeb61c3ce9ac0102d/.agent/logs/fast-01-extra-tests-run-sh.log`,
  written after `58390be`) ran `test-verify-guard-keys-b68-r10-0-8-0.sh` (193) and every earlier guard file (r9 188,
  b68 132, 0-6-2 113, d13 120, r7 66, r8 38): 322 tests, 0 failed.
- **Every r2 `[confirmed]` repro is refused now.** Directly (r2's 17 setting lines: old 0, new 2, and bash sets the key
  on each) and end to end (the same 17 through `agent-verify fast --all` on scratch copies of `tests/mocks/web` and
  `tests/mocks/workspace`, the r10 test's `mkkit` fixture: exit 2, the step never runs, on both mocks). r2's docs
  finding: `X=1 grep PROTECTED_"TESTS"${e} f` is refused and now listed; `PROTECTED_TESTS"$x-tail"=value` runs.
- **No loosening found.** Old guard (ship branch `lib/`) and new guard, each called as the driver calls it (`set -uo
  pipefail`, source `run.sh` and `config.sh`, `EXTRA_FAST_CMD=<line>; av_extra_fast_guard` in a subshell), over
  297,149 lines: 108 repro lines from every guard review file (r1, r2, b68, core-0-6-2 r1-r8, release-0-6-2), 4,000
  structured and 3,000 random-token lines, 30,000 generated key + expansion + `"`/`$"` + `=` lines (plain and split
  keys, nesting to depth 2), 100,000 random snippets after a key and 160,000 generated expansion bodies (`${`, `$(`,
  backquote, `"$(`, `$"${`, ... with random delimiters, quotes, escapes). old 2 / new 2: 195,791; old 0 / new 2:
  18,023; old 0 / new 0: 75,807; old 2 / new 0: 7,528; no exit other than 0 or 2 on this corpus. Each of the 7,528
  old-2/new-0 lines was run under `env -i PATH=... bash -c` with a `step`/`printenv` shim that dumps its environment
  and an EXIT trap: bash sets no guard key on any of them. They are literal text inside a `"..."` or `$"..."` after a
  key (`env PROTECTED_TESTS$"}"=x`, `PROTECTED_TESTS"$x-tail"=value`) and two `$( )` holding an unparseable `${`;
  the round's claim holds (the notes name only the `"$x-tail"` form, which is enough: these were false refusals).
- Cap: `local LC_ALL=C` takes effect inside the function and is restored after; 4095-, 4096- and 4097-byte lines of
  2-byte UTF-8 characters give 0, 0, 2 under `LANG=en_US.UTF-8`. `AV_GUARD_MAX` is assigned when `config.sh` is sourced
  and `AV_*` is reserved in a repo config, so nothing reaches the step around it.
- Every repro below is let through by the ship branch too, except F5: these are gaps the round left, not loosenings.

## Findings

Repro files: `.agent/tmp/review-r3-core-0-8-0-verify/` (`repro-r3.sh <old tree> <new tree>` prints old exit, new exit
and the keys bash sets for every line; `guard.sh`, `sets.sh`, `bin/step`, the line files named below; `r3-e2e.sh` is
the r10 test's `mkkit` harness with `R3_LINES=<file>` and `R3_EXTRA_CFG=<config line>`, run from a tree's `tests/`).
Form A: the guard called directly exits 0, and `sets.sh` shows bash puts the key in `step`'s environment. Form B:
`agent-verify fast --all` on both mocks gives `VERIFY fast: PASS (3 steps)` (web) / `(4 steps)` (workspace) and the
step's file holds `PROTECTED_TESTS=x` (or the key named).

- [confirmed] HIGH — `lib/verify/config.sh:282` (the split-key fallback), R1, r2 finding 4 only partly fixed. The
  fallback fires only when the quote-free line holds the key followed directly by `${`, `$(` or a backquote. Put any
  expansion the scans do read first (`$e`, `$1`, `"$e"`, `$"$e"`, `$*`) and then one only the raw scanner reads
  correctly: `t`'s naive strip misreads the quoted delimiter, `s` never sees the split name, and the fallback's regex
  doesn't match. Repro B (both mocks, PASS, step sees the key): `env PROTECTED_"TESTS"$e$(: ')')=x <step>`,
  `env PROTECTED_TEST\S$e${e:+'}'}=x <step>`, `export PROTECTED_"TESTS"$1$(: ')')=x; <step>`,
  `env PROTECTED_"TESTS""$e"$(: ')')=x <step>`, `export SPEC'S_DIR'$*$(: ${x#)})${e:+$(: })}=x; <step>`,
  `true && export LOCAL_DB_'HOSTS'$"$e"$(: ")")$!=x; <step>` (`f1-split.txt`). The 30,000-line generator found 342
  such lines, all split keys, none with a plain key. Suggested fix: widen the regex to the key followed by any `$` or a
  backquote (`"$k"'(\$|`)'`); `fbcheck.sh` shows every one of the 342 lines matches it. Better still, run
  `av_guard_strip_raw` on `s` with quote marks and backslashes removed only inside the key's spelling. Regression test:
  a new file (`tests/test-verify-guard-keys-b68-r11-0-8-0.sh`) with these lines through `fast --all` on both mocks,
  and a generator case that puts a split key, 1-2 simple expansions, then a quoted-delimiter expansion and `=x`.
  Source: claude.

- [confirmed] MEDIUM — `lib/verify/config.sh:133,185-187` (`av_guard_end`) and `:80-86` (`av_guard_strip`), R1, and
  ADAPTER.md:223 / release-notes.md:27 ("found the way bash reads it"). Inside `${ }` both scanners count a bare `{`,
  but bash doesn't: it ends a `${` at the first unquoted `}`, and only a nested `${` nests (`bash -c 'echo
  [${e:+{}=x}]'` prints `[=x}]`). So the scan finds a later, confident end and strips the `=` with it. Repro B:
  `env PROTECTED_TESTS${e:+{}=x <step> }`, `env PROTECTED_TESTS"${e:+{}=x}" <step>` (step sees `PROTECTED_TESTS=x}`),
  `export PROTECTED_TESTS${e//={}+=x; <step> }`, `env PROTECTED_TESTS${e#{([}=x <step> }` (`f2-brace.txt`). Suggested
  fix: in `${ }`, stop counting `{` (line 175 already recurses into a nested `${`), so the first `}` outside quotes,
  escapes and nested expansions ends it; the same in `av_guard_strip`. Regression test: the r11 file, and a
  generator case with a bare `{` (and `{(`, `={`) in a `${ }` body before `}=x`. Source: claude.

- [confirmed] MEDIUM — `lib/verify/config.sh:111-126` (`av_guard_dq`), R1, same claim. A double-quoted string inside
  `$( )` or `${ }` is ended at the first unescaped `"`, but bash reads a backquote inside it whole, `"` included, so
  the outer scan resumes inside the backquote and ends the expansion early, with confidence. A backquote later on the
  line keeps the leftover from reading as unsure. Repro B: ``env PROTECTED_TESTS$(: "`: ")"`")=x <step>; : `:` ``,
  ``env PROTECTED_TESTS$(: "`echo ")"`")=x <step>; echo `:` ``, ``env PROTECTED_TESTS${e:+"`: "}"`"}=x <step>; : `:` ``
  (`f3-bq-in-dq.txt`). Suggested fix: in `av_guard_dq`, on a backquote skip to the next unescaped backquote (return 1
  when there is none), as `av_guard_end`'s backquote branch does. Regression test: the r11 file, and a generator case
  that puts a backquote holding `"` and a closing delimiter inside a double-quoted string inside `$( )` and `${ }`.
  Source: claude.

- [confirmed] MEDIUM — `lib/verify/config.sh:199-234` and the regexes at `:289-296`; ADAPTER.md:250 and
  `config.sh:263` (the "Not read" list), R1/R5. The assigning operator can come from an expansion's value or sit
  inside the operator, and nothing reads either: the strip removes the expansion and the `=` with it. Repro B (both
  mocks PASS, step sees the key): `env PROTECTED_TESTS${e:-=x} <step>`, `env PROTECTED_TESTS"${e:-=}"x <step>`,
  `env PROTECTED_TESTS$(echo =x) <step>`, ``env PROTECTED_TESTS`echo =x` <step>``, `env PROTECTED_TESTS$'\075x'
  <step>`, ``env PROTECTED_TESTS`: =/`${#+=x <step> }``, `export PROTECTED_TESTS+$e=x; <step>`, `export
  PROTECTED_TESTS+$()=x; <step>`, `((PROTECTED_TESTS $e = 1)); export PROTECTED_TESTS; <step>`,
  `((PROTECTED_TESTS+$e=1)); export PROTECTED_TESTS; <step>` (`f4-op-in-exp.txt`); and with no `=` on the line at
  all, `env PROTECTED_TESTS$SUFFIX <step>` with the repo config also holding `SUFFIX==x` (`f4-config-value.txt`,
  `R3_EXTRA_CFG='SUFFIX==x'`), or a `$(cat <file>)` the repo controls. R1's wording names an operator after the
  expansions, so this is outside its letter, but the ADAPTER.md list of what isn't read doesn't name it either, and
  the spec's stance ("refuses more spellings and accepts the false refusals", fail-closed) points to refusing.
  Suggested fix: refuse a key (not after `$`, `{` or a name character) followed directly, after any quote marks, by
  any expansion (`$`, a backquote, `$'..'`), and a key followed by `+` or by blanks and then an expansion on an
  arithmetic line; list the new false refusals (`grep PROTECTED_TESTS$x f`) in ADAPTER.md and the notes. If the lead
  prefers not to widen the guard, the alternative is a doc fix: name "the operator or its `=` produced by an
  expansion (a default, a command's output, an ANSI-C escape, a config value)" under "Not read", and file the gap in
  the backlog. Regression test: the r11 file with these lines, either refused or (doc option) none. Source: claude.

- [confirmed] LOW — `lib/verify/config.sh:118-121,175-178` (the round's new recursion on `${` and `$(`), the guard's
  "Any internal error exits 2" (`config.sh:264`). Nesting is now recursion with no depth bound, so a line under the
  cap overflows bash's stack: `echo SPECS_DIR` followed by 2,000 `${` (4,014 bytes) makes the guard exit 139
  (SIGSEGV, "core dumped"); the ship branch exits 0 on it in about a second. End to end (`e2e-lines`, last line,
  1,950 `${`): `agent-verify fast --all` dies with exit 139 on both mocks, and the step doesn't run, so it fails
  closed, but not with 2 and not with the guard's message. Repro: `repro-r3.sh`, section F5. Suggested fix: carry a
  depth and return 1 (unsure) past a small limit, say 64, so the caller refuses when an `=`, `++` or `--` follows.
  Regression test: the r11 file, 2,000 nested `${` and `"$(` after a key decided with exit 0 or 2 within a few
  seconds. Source: claude.

- [confirmed] LOW — `lib/verify/config.sh:268-271` (the cap) and the r10 test's cost case (`atcap`), cost. The cap
  bounds the scan but not to "a few seconds": just under 4,096 bytes, `echo SPECS_DIR` then `SPECS_DIR"$(` repeated
  takes 30 s, `SPECS_DIR${` 21 s, `SPECS_DIR"${` 30 s, `PROTECTED_TESTS"$(` 15 s (exit 0; bash can't parse any of
  them). The r10 test's "at the cap" line is 3,805 bytes of `a `, which never enters the scanner, so the worst case
  under the cap is untested. Fails safe (nothing runs while the guard scans). Repro: `repro-r3.sh` F6, `cost1`-`cost3`.
  Suggested fix: pass offsets instead of copying `sub=${r:i}` per nested call and per key occurrence, or lower the
  cap (1,024 bytes would bring these under 1 s); state the bound in the release notes. Regression test: the r11 file,
  the worst shapes above at the cap decided within 5 s. Source: claude.

- [confirmed] LOW — `docs/specs/core-0-8-0-verify/release-notes.md:114-129` ("Test files"), AGENTS.md (release notes
  list test files from the diff, checked again after every fix round). `git diff --name-only <stage start>
  fix-review-r2-core-0-8-0-verify -- tests/` lists `tests/test-verify-guard-keys-b68-r10-0-8-0.sh`; the notes don't,
  and still say "the ten new files". Suggested fix: add it ("review r2: quoted expansions, `$"`, cross-nesting, split
  key, cost") and make it eleven. Doc only. Source: claude.

## Dropped

- [dropped] Loosening: none. All 7,528 lines the ship branch refused and the round lets through set no key in bash
  (above).
- [dropped] Transparent `"` read across real quote boundaries (a closing quote after a key taken as an opening one,
  `env "PROTECTED_TESTS"$(: ')')=x step "a"`, `"$` with no end): refused, or bash sets nothing. `av_guard_dq` is only a
  confidence check there; the strip carries on token by token, so a misaligned quote can't hide an `=`.
- [dropped] Text inside double quotes that bash reads differently from the unquoted reading the strip continues with
  (`$'` and `$"` literal inside `"..."`, `'` inside a double-quoted `${ }`): bash produces non-empty text, so no key
  is set, or bash itself can't parse it (`"${e:-'}"`).
- [dropped] `av_guard_count`: `t` is `s` with characters deleted, so it can't lose an occurrence of a key, and no key
  overlaps itself: `AV_N` is never below `ns`.
- [dropped] Around the cap: bytes are counted (above); `EXTRA_FAST_CMD` from the environment is checked the same way.
- [dropped] A name built by pathname expansion (`env PROTECTED_TEST?=x step` with a file of that name) and a nameref:
  "a name built by an expansion" and namerefs are documented as not read.
- [dropped] The r10 test's `atcap` label (3,805 bytes is not at the cap): folded into the LOW cost finding.

## Codex second opinion

Codex second opinion: NOT RUN (codex exec waits on stdin, which is an open socket in this environment, and the template forbids a redirect; killed after 3 min, as the earlier run after 4.5 h). One run between those did start and finish: asked for exact lines that put a guard key into a command's environment, it declined ("I can't provide exact Bash inputs that bypass it") and reported nothing, so it adds no second opinion. Every finding above is Claude's, each with a repro.
