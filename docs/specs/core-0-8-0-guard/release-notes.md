# core-0-8-0-guard: release notes

The CHANGELOG lines and MIGRATION text for release-0-8-0 (S7, which owns CHANGELOG.md, VERSION, README.md and
MIGRATION.md), the new test files and the known limits. Built from requirements.md (R1-R11), plan.md's "Needs
attention" 3, 5, 6 and 9, decision D-1 (decided by Hawthorne, review in the morning), and the wording read from
`lib/verify/config.sh` (`av_guard_struct`, `av_extra_fast_guard` and its comment) and ADAPTER.md's `EXTRA_FAST_CMD`
bullet. Backlog B-90 and B-96 (review r3 of core-0-8-0-verify) are fixed here; S7 marks them `done`.

## CHANGELOG lines

A guard tightening for `EXTRA_FAST_CMD`: one structural rule instead of a chase over spellings, a smaller cap and a
depth limit. Nothing the old guard refused runs now (R7), including past the depth limit: there the guard reads the
whole line read so far as the old guard does (quote marks and backslashes out) and refuses a `{` followed later by `,`
or `..`, because such a group could expand into a key name. A `++` or `--` split by quote marks or backslashes is read the
same way.

**Changed: the structural rule (R1)**
- A guard key (`AV_GUARD_KEYS`, `AV_STEP_HIDDEN_KEYS`) not preceded by a name character, `$` or `{` and followed
  directly by an expansion start (`${`, `$(`, `$name`, `$1`, `$@`, `$*`, `$#`, `$?`, `$$`, `$!`, `$-` or a backquote),
  after any quote marks or backslashes, is refused naming the key, with no `=` needed and whatever the expansion holds
  (`${e:-=x}`, `$(echo =x)`, `$SUFFIX` with `SUFFIX==x` in the config). The split spellings are covered
  (`PROTECTED_"TESTS"$e`, `PROTECTED_TEST\S$e`, `SPEC'S_DIR'$*`, and a key split by `$'..'` or `$".."`: `PROTECTED_$'TESTS'`). This closes review r3's four bypasses (a split key
  and two expansions, a bare `{` in `${ }`, a backquote in `"..."` in an expansion, an `=` from an expansion's value).

**Changed: `$'..'` and `$".."` after a key (R2, with D-1)**
- A guard key followed (after any `+`, quote marks and backslashes) by `$'` or `$"` whose string has a confident end
  is refused (`env PROTECTED_TESTS$'\075x'`, `env PROTECTED_TESTS$''=x`). By D-1 A the clause also covers the split key,
  split by quote marks, backslashes, `$'..'` or `$".."` between its letters (`export PROTECTED_"TESTS"$'\075'=x`,
  `env PROTECTED_$'TESTS'$'\075'x`). With no confident end the guard decides as before: a `$` before a closing
  quote is a regex anchor and runs (`grep -q '^BASE_BRANCH$' f || <step>`), and the line is refused when an `=`, `++`
  or `--` follows.

**Changed: `+` and arithmetic forms (R3)**
- A guard key followed by `+` and then an expansion start is refused (`export PROTECTED_TESTS+$e=x`,
  `export PROTECTED_TESTS+$()=x`, `export PROTECTED_TESTS+"$e"=x`).
- On a line with arithmetic (`((`, `$[`, `[[`, `:(` or the word `let`), a key followed by blanks and then an expansion
  start is refused (`((PROTECTED_TESTS $e = 1))`). `echo PROTECTED_TESTS $e` still runs.

**Changed: the cap is 1,024 bytes, was 4,096 (R4)**
- A line over 1,024 bytes is refused before any scan, with `EXTRA_FAST_CMD is over 1024 bytes (<n>)`. Bytes are
  counted, not characters. Review r3 measured 15 to 30 s for a line just under the old cap.

**Changed: the depth limit of 32 (R5)**
- `av_guard_end` and `av_guard_dq` read at most 32 levels of nesting; deeper is "no confident end", so the line is
  refused when an `=`, `++` or `--` follows the key and runs otherwise. One more false refusal comes with it: past 32
  levels of nesting after a key, a `{` anywhere on the line followed later by `,` or `..`, quoted or not, closed or not,
  refuses the line (`echo $SPECS_DIR` and 33 nested `${e:-`..`}`, then `; echo {a,` exits 2), because past the limit the guard can't tell quoting.
  The line is also refused when a `++` or `--` follows, spelled with quote marks or backslashes inside it (`echo
  $SPECS_DIR` and 33 nested `${e:-`..`}`, then `; echo +"+"` exits 2). For every line of at most 1,024 bytes the guard
  exits 0 or 2, never 139. The depth counter (`AV_GD`) is set to 0 when the guard loads and inside `av_extra_fast_guard`, so a value
  in the caller's environment changes nothing.

**Fixed: B-90 and B-96**
- B-90: 2,000 `${` under the old cap overflowed bash's stack (exit 139), and a line just under the old cap took 15 to
  30 s to scan. The line is now over the cap and exits 2 with the cap's message; nesting inside the cap stops at 32.
- B-96: review r3's four bypasses (a split key and two expansions, a bare `{` in `${ }`, a backquote in `"..."` in an
  expansion, an `=` from an expansion's value). The structural rule (R1) closes them.

**Measured cost (the cost test, on the ship branch, at the 1,024-byte cap)**
- Worst shape: 0.571 s (`$SPECS_DIR${` repeated; 0.573 s when re-measured on this branch), inside S6's 2 s exit
  criterion and R6's 5 s test bound.
- `$SPECS_DIR"$(` repeated 0.427 s, `$PROTECTED_TESTS"$(` repeated 0.327 s, `SPECS_DIR"$(` repeated 0.001 s;
  500 nested `${` or `$(` after `$SPECS_DIR` (1,015 bytes) 0.011 s; 336 nested `"$(` (1,023 bytes) 0.008 s.
- B-90's 4,014-byte line is refused by the cap in 0.000 s (it was exit 139).

## MIGRATION text

For MIGRATION.md's "0.7.0 to 0.8.0" section (S7 carries it in):

A kit's own `EXTRA_FAST_CMD` can now exit 2 on `fast` where it ran before. Nothing changes for a line that doesn't set
or sit next to a guard key.

- A line over 1,024 bytes (the cap was 4,096) exits 2. Move the step into a script file and put its path in
  `EXTRA_FAST_CMD`.
- A line with a guard key (`PROTECTED_TESTS`, `BASE_BRANCH`, `SPECS_DIR`, `LOCAL_DB_HOSTS` and the other guard keys)
  directly before an expansion exits 2, even when it only reads the key. Move the step into a script file.
- The four new false refusals (accepted because the guard fails closed; each runs from a script file):
  - `grep "PROTECTED_TESTS$x" f`
  - `printf '%s\n' PROTECTED_TESTS"$x-tail"=value`
  - `echo SPECS_DIR$1`
  - `grep -q '^BASE_BRANCH$' f && echo 'done'` (R2: a regex anchor before a closing quote, then another quote mark
    later on the line)
- One more, only past the depth limit: a line with a guard key followed by more than 32 levels of nested expansion,
  and then a `{` anywhere on the line followed later by `,` or `..` (quoted or not, closed or not), exits 2
  (`echo $SPECS_DIR` + 33 nested `${e:-`..`}` + `; echo {a,`). The same past 32 levels when a `++` or `--` follows,
  spelled with quote marks or backslashes inside it (`echo $SPECS_DIR` + 33 nested `${e:-`..`}` + `; echo +"+"`). Move
  the step into a script file.
- A kit with its own tests that pin a line over 1,024 bytes or one of the lines above as running updates them.

## Test files

New under `tests/` on this branch (`git diff --name-only main...HEAD -- tests/`):
- `tests/fixtures/guard-main-config.sh`
- `tests/test-verify-guard-cost-0-8-0.sh`
- `tests/test-verify-guard-r1-0-8-0.sh`
- `tests/test-verify-guard-r2-0-8-0.sh`
- `tests/test-verify-guard-r3-0-8-0.sh`
- `tests/test-verify-guard-r4-0-8-0.sh`
- `tests/test-verify-guard-structural-0-8-0.sh`

`guard-main-config.sh` is main's `lib/verify/config.sh` as the stage started, frozen for R7's "nothing loosens"
property; the six test files are T4's (the r1 file holds review r1's F1-F3 cases, the r2 file review r2's N1 and N2,
the r3 file review r3's P1 and P2, the r4 file review r4's Q1). The cost file prints each shape's time as `# cost <shape>: <seconds> s`.

Named separately, the user's locked edits:
- `tests/test-verify-guard-keys-b68-r10-0-8-0.sh` has a locked edit (`test(T1)`, 05919fe), made by the user at
  the 2026-12-12 check-in on main before the merge-base, so the diff above doesn't show it. It drops the
  `PROTECTED_TESTS"$x-tail"=value` control (end to end on both mocks and in the direct list) and shrinks its "at the cap"
  filler from 3,805 to 1,005 bytes.
- `tests/test-verify-guard-r1-0-8-0.sh` and `tests/test-verify-guard-structural-0-8-0.sh` have a locked edit
  (748b5f3): each now fails when its end-to-end setup fails (review r2 N3, backlog B-113), made by the user at the
  2026-12-13 check-in.

Re-check this list against the diff after any fix round.

## Known limits

What the guard still doesn't read. The scanners and the repo's other checks are the second layer for these.
- A key name built by an expansion (`$a$b` where the pieces join into a guard key) isn't read: the guard never runs
  anything and never reads an expansion's value.
- A key set without an `=` on the line isn't seen (the guard looks for `=`, `++` and `--` after a key).
- A key named inside a brace alternation (`env {PROTECTED_TESTS,X}=x <step>`, `export {PROTECTED_TESTS,X}=x`) or
  after an empty positional parameter (`env $1PROTECTED_TESTS=x <step>`) still sets it and runs, as on 0.7.0 (review
  r1; backlog follow-ups for a later release).
- B-89's and B-96's forms reached through `$KEY` or `${KEY...}` (reading a key, never setting it) are out of scope
  (requirements.md, "Out of scope") and stay with the scanners.
- Review r3's findings 2 and 3 (a bare `{` in `${ }`, a backquote inside `"..."`) aren't fixed in the scanners: every
  repro has the key directly before the expansion, so R1 refuses it. A form that doesn't put a key there still reaches
  the scanners as before.
- The four false refusals above, the one past the depth limit (a `{` followed later by `,` or `..` after more than 32
  levels of nesting, quoted or not, closed or not, or a `++` or `--` spelled with quote marks or backslashes), and any line over 1,024 bytes, are refused even when harmless; a script file is the way
  out.
- The hook guards (`hooks/kit-guard-*.sh`) and Hawthorne's guard are unchanged.

### Open after review r5 (nothing open)

Review r2 (`review-r2.md`) read the r1 fix round alone and confirmed three findings; review r3 read the r2 fix round
alone and confirmed three more; review r4 read the r3 fix round alone and confirmed two; review r5 read the r4 fix round
alone and approved under campaign D-10 A's stopping rule (no line that sets a key gets through; its two docs findings
are fixed here).
- N1 (low), N2 (medium) and N3 (low) are fixed. N1 and N2: the brace trigger fires only when a scan stopped at the
  depth limit. `tests/test-verify-guard-r2-0-8-0.sh` holds the cases. N3: 748b5f3 (the user's locked edit) makes the r1
  and structural files fail when their end-to-end setup fails.
- Review r3's P1, P2 and P3 are fixed by the r3 fix round. P1 and P2: past the depth limit the brace check reads the
  whole line read so far plus the rest as `u2t` is read, and matches a `{` followed anywhere later by `,` or `..`
  (`tests/test-verify-guard-r3-0-8-0.sh` holds the cases). P3: the wider false refusal that costs is documented in the
  R5 bullet and the MIGRATION list. R7 holds past the depth limit.
- Review r4's Q1 and Q2 are fixed by the r4 fix round. Q1: past the depth limit a `++` or `--` split by a quote mark, a
  backslash, `''`, `$'..'` or `$".."` is read as `u2t` reads it (`av_guard_ops`), so main's refusal holds
  (`tests/test-verify-guard-r4-0-8-0.sh` holds the cases). Q2: the `av_extra_fast_guard` comment states the one past-depth rule.
