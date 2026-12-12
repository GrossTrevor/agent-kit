# core-0-8-0-guard: the EXTRA_FAST_CMD guard's structural rule

Backlog B-90 and B-96, from review r3 of core-0-8-0-verify (`docs/specs/core-0-8-0-verify/review-r3.md`). Campaign
core-0-8-0 D-6 A promised "a small new guard spec (refuse any key followed directly by an expansion, a 1 KiB cap, a
depth limit) [that] gets its own review before S6", and D-8 A made it stage S6, with the release moved to S7.

**Status:** approved by the user, 2026-12-12 (milestones as below).

**Open decisions:** none.

**Decided in this spec, no brief needed** (each one tightens, and stays inside D-6 A):
- **One structural rule ends the chase over spellings.** Every guard round so far found new spellings (r1 6, r2 4,
  r3 4), because the guard tried to read an expansion after a key the way bash does. Instead, a key followed directly
  by any expansion is refused, whatever the expansion holds. The scanners stay as a second layer for the forms the
  rule doesn't reach (a key after `$` or `{`). Nothing is taken out, so nothing the guard refuses today runs after
  this change (R7).
- **Review r3's findings 2 and 3 (a bare `{` in `${ }`, a backquote inside `"..."`) aren't fixed in the scanners.**
  Every repro for them has the key directly before the expansion, so R1 refuses them. Changing the scanners would be a
  second guard change for no line that R1 lets through.
- **Past the depth limit, a scan is unsure.** It returns "no confident end", so the line is refused when an `=`, `++`
  or `--` follows the key, as an unbalanced expansion is today. That keeps one failure path, not two.
- **The new false refusals are accepted** (fail closed): `grep "PROTECTED_TESTS$x" f`, `PROTECTED_TESTS"$x-tail"=value`
  as an argument, `echo SPECS_DIR$1`, and an anchored pattern followed later by another single-quoted string
  (`grep -q '^BASE_BRANCH$' f && echo 'done'`, R2). A step that needs one goes in a script file. ADAPTER.md says so.

**Already decided:**
- campaign core-0-8-0 D-6 A (the three parts, and the fix round's own review before the merge);
- campaign core-0-8-0 D-8 A (stage S6 tonight from main, depending on S1; the release is S7);
- campaign core-0-7-0 D-7 A (no night task owns a locked test; the user makes a locked edit at the check-in).

## Context

`agent-verify fast` runs a repo's `EXTRA_FAST_CMD`, and the guard (`av_extra_fast_guard`, `lib/verify/config.sh`)
exits 2 when that line sets one of the guard keys (`AV_GUARD_KEYS`, `AV_STEP_HIDDEN_KEYS`): a step must never set the
repo's own `PROTECTED_TESTS`, `BASE_BRANCH`, `SPECS_DIR` or `LOCAL_DB_HOSTS`. Users: kit authors and agents writing a
repo's `.kit/verify.env`. After S1, review r3 found four bypasses on main and on the stage branch alike:
1. HIGH: a split key, then a simple expansion, then one only the raw scanner reads (`env PROTECTED_"TESTS"$e$(: ')')=x`);
2. MEDIUM: a bare `{` inside `${ }` counted as nesting (`env PROTECTED_TESTS${e:+{}=x`);
3. MEDIUM: a backquote inside a double-quoted string inside an expansion;
4. MEDIUM: the `=` comes from an expansion's value or sits inside the operator (`env PROTECTED_TESTS${e:-=x}`,
   `export PROTECTED_TESTS+$e=x`, `env PROTECTED_TESTS$SUFFIX` with `SUFFIX==x` in the config).

It also found that nesting has no depth bound: 2,000 `${` under the 4,096-byte cap overflow bash's stack (exit 139, B-90).
And a line just under the cap can take 15 to 30 s to scan. Every bypass was there before S1; none is a regression.
Measured on a prototype of R1 to R5 (2026-12-12, scratch copy): every r3 repro tried exits 2. At a 1,024-byte cap,
the worst shape that R1 doesn't refuse (`$SPECS_DIR"$(` repeated) takes 0.8 s, and nesting never reaches bash's stack
limit. The whole `tests/run.sh` on it: 330 of 331 files pass. The one that doesn't is the locked edit (design.md §5).

## Requirements

Here, a *guard key* is any name in `AV_GUARD_KEYS` or `AV_STEP_HIDDEN_KEYS`. *The line* is `EXTRA_FAST_CMD`. *Refused*
means the guard prints `agent-verify: EXTRA_FAST_CMD sets <key>: ...` (or the cap or depth message), exits 2, and the
step never runs. *t* is the line with quote marks, the `$` of `$'` and `$"`, and backslashes taken out, as today.

An *expansion start* is `${`, `$(`, `$` and then a name character or digit, `$@`, `$*`, `$#`, `$?`, `$$`, `$!`, `$-`,
or a backquote.

R1. [PROPERTY] WHEN the line or t holds a guard key that isn't preceded by a name character, `$` or `{`, and is
followed directly by an expansion start (in the line itself, after any run of quote marks and backslashes), THE guard
SHALL refuse the line, naming the key. This covers the split key (`PROTECTED_"TESTS"$e`, `PROTECTED_TEST\S$e`,
`SPEC'S_DIR'$*`), `${`, `$(`, `$name`, `$1` and a backquote, whatever the expansion holds (`${e:-=x}`, `$(echo =x)`,
`$SUFFIX` with `SUFFIX==x` in the config).

R2. WHEN a guard key under R1's conditions is followed (after any `+`, quote marks and backslashes) by `$'` or `$"`,
and that string has an end the guard finds with confidence (`av_guard_end`), THE guard SHALL refuse the line
(`env PROTECTED_TESTS$'\075x'`, `env PROTECTED_TESTS$''=x`). WHEN it has no confident end, THE guard SHALL decide as
today: a `$` before a closing quote is a regex anchor (`grep -q '^BASE_BRANCH$' || <step>` runs), and the line is
refused when an `=`, `++` or `--` follows.

R3. WHEN a guard key under R1's conditions is followed by `+` and then (after any quote marks or backslashes) an
expansion start, THE guard SHALL refuse the line (`export PROTECTED_TESTS+$e=x`, `export PROTECTED_TESTS+$()=x`).
WHILE the line is arithmetic (it holds `((`, `$[`, `[[`, `:(` or the word `let`, as the guard decides today), WHEN a
guard key under R1's conditions is followed by blanks and then an expansion start, THE guard SHALL refuse the line
(`((PROTECTED_TESTS $e = 1))`).

R4. WHEN the line is longer than 1,024 bytes, THE guard SHALL refuse it before any scan, with a message naming the
length and the cap (`AV_GUARD_MAX`, today 4,096). Bytes are counted, not characters, as today.

R5. [PROPERTY] WHEN a scan of an expansion (`av_guard_end`, `av_guard_dq`) is nested more than 32 levels deep, THE scan
SHALL return "no confident end", so the line is refused when an `=`, `++` or `--` follows the key and runs otherwise.
For every line of at most 1,024 bytes, THE guard SHALL exit 0 or 2, never anything else (no 139).

R6. For every line of at most 1,024 bytes, THE guard SHALL decide (exit 0 or 2) within 5 seconds. The tests measure
review r3's worst shapes at the cap (`SPECS_DIR"$(`, `$SPECS_DIR"$(`, `$SPECS_DIR${` and `$PROTECTED_TESTS"$(`
repeated, and 500 nested `${`, `$(` and `"$(` after `$SPECS_DIR`).

R7. [PROPERTY] Nothing loosens: for every line, IF the guard on main (0.7.0's guard plus S1) refuses it, THEN the new
guard SHALL refuse it too. Checked on review r3's corpus shapes and a seeded generator, against the base's
`lib/verify/config.sh` copied into the test's scratch tree.

R8. WHEN a line only reads a key, with the key followed by something other than R1's to R3's forms, THE guard SHALL
behave as today: every control in the locked guard tests that runs today still runs, apart from
the lines the user's locked edit names (design.md §5).

R9. THE guard's comment in `lib/verify/config.sh` and ADAPTER.md's `EXTRA_FAST_CMD` paragraph SHALL state the rule,
the 1,024-byte cap, the depth limit, and the new false refusals with one example each, and say that a step needing
one belongs in a script file.

R10. THE spec SHALL have `release-notes.md`, with "Changed:" lines for R1 to R5, Known limits (what the guard still
doesn't read: a name built by an expansion, a key set without `=`), and the test files from the diff.

R11. Every review r3 repro line in `f1-split.txt`, `f2-brace.txt`, `f3-bq-in-dq.txt` and `f4-op-in-exp.txt` (written
out in a new test file, not read from `.agent/tmp`) SHALL be refused directly and through `agent-verify fast --all` on
both mock kits, with the step never running. That includes the config-value form (`SUFFIX==x` in the repo config).

## What changes, and what must not

- Changes: `lib/verify/config.sh` (the guard), ADAPTER.md's `EXTRA_FAST_CMD` paragraph, new test files, and the
  locked edit the user makes at the check-in (design.md §5).
- Must not change: any other key, the driver (`bin/agent-verify`), the kit hooks, Hawthorne's policy, any `agents/` or
  `skills/` source, or a render sum. No new adapter key: `AV_GUARD_MAX` and the depth stay internal (`AV_*` is reserved
  in a repo config).

## Out of scope

- Reading an expansion's value (the guard never runs anything).
- Review r3's findings 2 and 3 in the scanners (covered by R1, above).
- B-89's and B-96's forms reached through `$KEY` or `${KEY...}` (reading a key, never setting it).
- The hook guards (`hooks/kit-guard-*.sh`) and Hawthorne's guard.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, locked edit made and planned, for tonight's stage | 2026-12-12 |
| M2 | core-0-8-0-guard merged into main, after its fix round's own review | 2026-12-13 |
