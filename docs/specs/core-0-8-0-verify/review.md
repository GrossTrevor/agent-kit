fix-needed

# Review: ship/core-0-8-0-s1-core-0-8-0-verify (core-0-8-0-verify, R1-R24)

Base: `85360f50434e16729c3349985494daa6667ae860` (main). Reviewer: Claude (reviewer agent), with a Codex second opinion
(`codex exec`, run; four findings, two kept, two dropped below). Unattended Hawthorne run: nothing here asks the user.

## Change report (`.agent/change-report.md`, RISK, 25 files)

- Needs attention: `ADAPTER.md` and `lib/adapter.sh` (adapter risk path). Both are explained by the spec: R5, R6, R7,
  R21 and R23 (the guard paragraph, the `attention` verb and `AV_SECTION`, `kit_probe_tool` exit 4, the new key's
  row and default). No dependency changes, no deleted tests.
- "untested: 21 files" is the core's own accounting (no stack module maps `lib/` files to tests here); the repo's one
  test step, `tests/run.sh`, ran in `full`'s log `full-01-extra-tests-run-sh.log`: 318 tests, 0 failed, and every new
  test file ran (`test-verify-guard-keys-b68-0-8-0.sh` 132, `test-verify-attention-0-8-0.sh` 117,
  `test-verify-scan-excludes-0-8-0.sh` 100, `test-verify-scanners-all-0-8-0.sh` 145,
  `test-verify-semgrep-probe-kit-0-8-0.sh` 58, `test-tools-na-version-0-8-0.sh` 91,
  `test-kit-info-scan-excludes-0-8-0.sh` 33).
- No guard regression: of 45 candidate lines, none the base's guard refused is let through now (the branch refuses 6
  more than the base). Every finding below is a gap that remains, not one this branch opened.

## Findings

- [confirmed] HIGH — `lib/verify/config.sh:72-101` (`av_guard_strip`), R1 and R4. The stripper counts `{`/`}`, `(`/`)`
  and backquotes on `t`, the copy with quote marks and backslashes already removed, so a closing delimiter that is
  quoted or escaped inside the expansion ends it early, `u` keeps a `}`, `)` or backquote between the key and the `=`,
  and no check matches. Each line below sets the key for the step in bash and passes the guard (exit 0); R1 names
  exactly these forms (a key, then `${…}`, `$(…)` or a backquoted command, then `=`). The R4 property test passed only
  because its generator (`EXPS` in `tests/test-verify-guard-keys-b68-0-8-0.sh`) never puts a quoted or escaped
  delimiter, or a `case` pattern, inside an expansion.
  Repro (end to end, `agent-verify fast --all` on the web mock, the b68 test's `mkkit` and `refused` helpers; the step
  wrote `PROTECTED_TESTS=x` and fast printed `VERIFY fast: PASS (3 steps)`):
  `env PROTECTED_TESTS${e:+'}'}=x <step>`, `env PROTECTED_TESTS$(: ')')=x <step>`, `env PROTECTED_TESTS$(: \))=x <step>`,
  ``env PROTECTED_TESTS`: '\`'`=x <step>``.
  Also let through, called directly (one child bash: `MODE=fast LOGDIR=<scratch>`, source `lib/verify/run.sh` and
  `config.sh`, `EXTRA_FAST_CMD=<line>; av_extra_fast_guard`, exit 0; and `bash -c '<line>; export PROTECTED_TESTS;
  printenv PROTECTED_TESTS'` printed a value): `env PROTECTED_TESTS${e:+"}"}=x …`, `env PROTECTED_TESTS${e//x/\}}=x …`,
  `env PROTECTED_TESTS$(: ")")=x …`, `env PROTECTED_TESTS$(: '(')=x …`, `env PROTECTED_TESTS${e:+'{'}=x …`,
  `env PROTECTED_TESTS$(case x in x) : ;; esac)=x …`, `export PROTECTED_TESTS$(: ')')=x`,
  `(( PROTECTED_TESTS${e:+'}'} = 1 ))`, ``((PROTECTED_TESTS`: '\`'`+=1))``.
  Suggested fix: strip on the raw line `s` (not `t`), skipping `'…'`, `"…"` and `\x` while counting delimiters, and
  fail closed: a key directly followed by `${`, `$(` or a backquote whose end the scan can't find unambiguously (an
  unbalanced count, a `case` inside `$(…)`) is refused when an `=` or an R2/R3 operator follows anywhere later on the
  line. Recheck the locked controls (r7, r8 and b68's `ran` lines) still run. Regression test: a new file,
  `tests/test-verify-guard-keys-b68-r9-0-8-0.sh`, with the lines above through `fast --all` on both mocks, and a
  property generator whose expansions hold quoted and escaped `}`, `)`, `(`, `{` and backquotes. Source: claude.

- [confirmed] MEDIUM — `lib/verify/config.sh:122-139`, R3 and R5. Arithmetic spellings that set a key, are neither
  refused nor listed as "not read" in the comment, ADAPTER.md or the release notes (R5 asks for the spellings it
  doesn't read). Requirements' "Out of scope" doesn't name any of them. Each sets the key in bash and passes the guard:
  `((PROTECTED_TESTS++1))` (sets 1), `((PROTECTED_TESTS--1))` and `((PROTECTED_TESTS---1))` (set -1), and
  `++`/`--` directly after the key followed by a digit generally (R3's "not followed by a name character" was meant
  for `--count`); `: $[-- PROTECTED_TESTS]`, `[[ "-- PROTECTED_TESTS" -eq 0 ]]` and `x=abc; : ${x:(-- PROTECTED_TESTS)}`
  (set -1: arithmetic contexts that hold neither `((` nor `let`, so the spaced `--` rule never applies).
  Repro (end to end, as above): `((PROTECTED_TESTS++1)); export PROTECTED_TESTS; <step>` and
  `: $[-- PROTECTED_TESTS]; export PROTECTED_TESTS; <step>` each gave `VERIFY fast: PASS (3 steps)`, the step's file
  `PROTECTED_TESTS=1` and `PROTECTED_TESTS=-1`. Suggested fix (adds refusals only, which the spec allows): refuse `++` or
  `--` directly after a key whatever follows (keep the "not a name character or `-`" condition for the spaced form
  only, so `grep KEY --count f` still runs), and count `$[` and `[[` (and `:(` in `${…}`) as arithmetic lines for the
  spaced `-- KEY` rule; `grep -- KEY f` holds none of them. If any is kept unread instead, list it in the comment,
  ADAPTER.md and the release notes. Regression test: the same new file. Source: claude.

- [confirmed] MEDIUM — `lib/verify/config.sh:122-139`, R1 and R5. Two more spellings after a key that set it and are
  neither refused nor documented: brace expansion (`export PROTECTED_TESTS{=x,}`, `declare -x PROTECTED_TESTS{=x,}`,
  `let PROTECTED_TESTS{=1,}`, `env PROTECTED_TESTS{,}=x <step>`, `export PROTECTED_TESTS{,}=x`) and an ANSI-C string
  that expands to nothing (`env PROTECTED_TESTS$'\0'=x <step>`: `t` reads `PROTECTED_TESTS0=x`, a longer name). The
  documented gap is "a name built by an expansion or an ANSI-C escape inside it"; here the name is whole and the
  expansion comes after it, as in R1. Repro (end to end): `export PROTECTED_TESTS{=x,}; <step>` gave
  `VERIFY fast: PASS (3 steps)` and the step's file `PROTECTED_TESTS=x`; the others, called directly, exit 0 with
  bash printing `x`. Suggested fix: refuse a key directly followed by `{` when the braces hold `,` or `=` (the locked
  control `--base=${BASE_BRANCH:-main}` has the key after `{`, not before it), and strip `$'…'`/`$"…"` (as an
  expansion) directly after the key on the raw line before the `u` checks; or list both as not read. Regression test:
  the same new file. Source: claude.

- [confirmed] LOW — `ADAPTER.md:230-232`, R5. ADAPTER.md says "`-- NAME` and `++ NAME` with a blank between count only
  on a line with `((` or the word `let`", but the code (`config.sh:136`, `\+\+[[:blank:]]+KEY` with no arithmetic
  condition) and R3 refuse `++ NAME` on any line. Repro: `EXTRA_FAST_CMD='grep ++ PROTECTED_TESTS f'`, then
  `av_extra_fast_guard` called directly exits 2 ("EXTRA_FAST_CMD sets PROTECTED_TESTS"). The function comment and the
  release notes (`release-notes.md:23`) say it right. Suggested fix: ADAPTER.md: "`++ NAME` across blanks counts
  anywhere; `-- NAME` only on a line with `((` or the word `let`". Doc only, no test. Source: claude.

- [confirmed] LOW — `lib/verify/diff.sh:243` (`diff_ws_one`), R7 and R9. In a workspace, a repo with no changed files
  and no attention lines returns before rendering (`(( n_files || n_risk )) || return 0`), so a section a module wrote
  to `AV_SECTION` is dropped; the single-repo path shows it. Repro (from the repo root):
  `bash -c '. lib/verify/diff.sh; diff_collect() { base=main mb=1234567890 n_files=0 n_risk=0 level=NONE; msec=$'"'"'\001demo\nSection\n'"'"'; }; AV_REPO_LABEL=repo DW_BODY=/dev/stdout DW_SUM=/dev/stdout; diff_ws_one; echo exit=$?'`
  prints only `exit=0`; with `diff_render ""` in place of `diff_ws_one` it prints `### demo` and `Section`. Suggested
  fix: `(( n_files || n_risk )) || [[ -n "$msec" ]] || return 0`. Regression test: a new file,
  `tests/test-verify-attention-ws-section-0-8-0.sh`, on the workspace mock with a clean repo whose module writes a
  section. Source: codex.

- [confirmed] LOW — `lib/install/tools.sh:165-167` (`ki_tools_run --install`), R19. Exit 4 is handled on the first
  probe only: when the first probe fails, the install succeeds and the second probe exits 4, a required tool shows
  `BROKEN`, joins "Needs attention" and the exit is 1. R19: "whatever the tool's need … SHALL NOT be in Needs attention
  or change the exit". Repro (from the repo root, a bash heredoc): source `lib/install/tools.sh`; stub `_ki_bin` (echo
  /dev), `mkdir` (no-op), `ki_tools_list` (`demo\trequired\tdemo note`), `ka_has` (0), `ki_hint`, `ki_install`
  (sets `demo_installed=1`) and `_ki_run` (first call: print `initial probe failed`, return 1; after the install:
  print `disabled on this host`, return 4); `ki_tools_run --install` printed `demo       BROKEN     disabled on this
  host; fix: synthetic hint`, `Needs attention: demo`, exit 1. Suggested fix: after the second `ki_probe`, the same
  `(( rc == 4 ))` branch as the first (`_ki_row "$name" - "not applicable here: $why"; continue`). Regression test: a
  new file, `tests/test-tools-na-install-0-8-0.sh`. Source: codex.

## Dropped

- [dropped] codex: when scanners failed and a module's `attention` then fails, the FAIL line names only the attention
  call (R16's `at "<first scanner>"; also failed: …` is lost). Exit 1, no stamp, and the `scanners failed:` list is
  printed; already in release-notes.md "Known limits". Out of scope for a fix here; backlog it.
- [dropped] codex: an empty `SCAN_EXCLUDES_UNTRACKED` item is dropped by the adapter cache (`lib/adapter.sh:190`, every
  list key) before R13's validation, so neither a warning nor a health FAIL. Nothing is excluded, so the scan covers
  more; already a known limit (B-87).
- [dropped] semgrep's reading of `--exclude /<item>` (anchored or not) couldn't be checked: semgrep can't run here
  (`semgrep --version` timed out: the proxy refuses its network call). The release notes' "scans more, never less" for a
  semgrep that reads it differently is unverified: an unanchored reading would skip a tracked `pkg/<item>`. Backlog a
  check against a real semgrep (B-87 covers the stub).
- [dropped] `kit-info tools`' R35 gitleaks PATH check (`tools.sh:177`) reads a kit probe's exit 4 as "doesn't work",
  so a kit answering 4 under one PATH and 0 under the other would print the "too old" hint. No realistic repro.
- [dropped] array subscripts (`PROTECTED_TESTS[0]=1`, `(( PROTECTED_TESTS[0] = 1 ))`, `declare -x PROTECTED_TESTS[0]=1`)
  and `${x:-- PROTECTED_TESTS}`: bash sets nothing in the step's environment (checked: `printenv` empty).
- [dropped] spellings the spec puts out of scope: a name built by an expansion or ANSI-C escape inside it, `read`,
  `printf -v`, `mapfile`, `for`, a nameref; a newline between the key and `=` (R2 says blanks; a config line can't hold
  one).
- [dropped] Excludes: no path found that excludes a tracked file or one outside the item, adds an item to `full`'s
  commit scan (`av_gitleaks_config` defaults to `git`; only `audit.sh:60` passes `dir`), reads the key from a repo
  config or the environment (`ka_val` only), or writes a warning into the gitleaks toml (computed before the redirect).
  A real gitleaks 8 run confirmed `'''^out(/|$)'''` skips `out/a.txt` and still reports `src/a.txt`.
- [dropped] T8/T10: no path found where a failed scanner or `attention` call ends with exit 0 or a stamp; the TSV and
  `attention-full.txt` are emptied when `run.sh` is sourced with `MODE=full` (`bin/agent-verify` sets MODE and LOGDIR
  first), and `av_ws_each` runs repos in the same shell, so rows from every repo reach `av_scan_fail_if_any`.

## Codex second opinion

Run: `codex exec "Review the diff against 85360f5… per REVIEW.md …"` (completed). Four findings: two confirmed above
(workspace section, install exit 4), two dropped (documented known limits). `codex review --base` was not run
separately; the `exec` form carried REVIEW.md's priorities and the spec.
