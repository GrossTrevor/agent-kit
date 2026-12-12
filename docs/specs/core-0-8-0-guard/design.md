# core-0-8-0-guard: design

## 1. Components

One package, the core. Every change is in `lib/verify/config.sh`, plus ADAPTER.md's prose and new test files. The
driver, the stack modules, the kit hooks and Hawthorne's policy don't change, and neither does any adapter key or
pinned source. No data model, no API, no migration, no production action.

`av_extra_fast_guard` today reads the line five ways (s, t, u, u2, u2t) and refuses a key followed by an assigning
operator in any of them. The scanners `av_guard_end` and `av_guard_dq` read an expansion's end the way bash does, so
that `av_guard_strip_raw` can take the expansion out and see what follows. Review r3 showed that this reading can still
be fooled, so this spec adds a check that doesn't depend on reading the expansion at all.

## 2. The structural check (R1 to R3)

A new function, `av_guard_struct <s> <t> <key> <arith>`, runs first in the per-key loop, right after the
`[[ "$s" == *"$k"* || "$t" == *"$k"* ]] || continue` line and before any strip. It refuses through
`av_guard_refuse "$k"` when:
- s matches `${pre2}${k}["'\\]*${xr}` or t matches `${pre2}${k}${xr}`, where
  `xr='(\$[{(A-Za-z_0-9@*#?$!-]|`)'` (an expansion start) and `pre2` is the existing `(^|[^A-Za-z0-9_\${])`. Both forms
  are needed: s alone misses a split key, and t alone misses a key followed by quote marks and then `$'`, since t has
  dropped the `$` of `$'` and `$"`;
- the same, with `\+` between the key and the quotes (R3);
- `arith` is set and t matches `${pre2}${k}[[:blank:]]+${xr}` (R3);
- for each occurrence of the key in s that isn't preceded by a name character, `$` or `{`: after an optional `+` and
  any run of `"`, `'` and `\`, the text starts with `$'` or `$"`, and `av_guard_end` finds its end (R2). With no
  confident end, nothing is decided here: `av_guard_strip_raw` already sets `AV_UNSURE` when an `=`, `++` or `--`
  follows.

A prototype of exactly this (scratch copy, 2026-12-12) refuses every review r3 line tried. Run against the locked
guard tests, it fails only the controls listed in §5.

Why `$'` and `$"` are treated apart: `'^BASE_BRANCH$'` and `"^BASE_BRANCH$"` (a regex anchor before the closing quote)
are common, and three locked test files keep them as controls. When the `$` is inside the quotes, the next quote mark
is the closing one, and bash can't read an unquoted `$'` there without a closing quote later on the line. So a
confident end is what tells the two apart. When the end exists, the line is refused even if the `$` was really inside
quotes (`grep -q '^BASE_BRANCH$' f && echo 'done'`): that's a false refusal, and it fails closed.

## 3. The depth limit (R5)

`av_guard_end` and `av_guard_dq` call each other recursively, with no bound today. A depth counter, `AV_GD`, is
restored on every return. Past `AV_GUARD_DEPTH=32` levels, the scan returns 1 ("no confident end"). Every caller
already treats 1 as unsure and refuses when an `=`, `++` or `--` follows. The implementer may thread the depth through
as an argument or wrap the two functions. Either way, no path may leave the counter raised after a return, and the
tests check two keys in a row to catch that. 32 is far beyond anything a real step nests, and far below the about
2,000 levels where bash's stack overflows.

## 4. The cap and cost (R4, R6)

`AV_GUARD_MAX` drops from 4096 to 1024, and the message is unchanged apart from the number. With R1 refusing most
key-adjacent expansions up front, the slow paths left are keys after `$` (`$SPECS_DIR"$(` repeated), which the strips
still walk. The prototype at 1,024 bytes measured 0.80 s for the worst shape (`$SPECS_DIR"$(`), 0.71 s for
`$SPECS_DIR${` and 0.45 s for `$PROTECTED_TESTS"$(`, and every nesting shape under 0.12 s. R6's 5-second bound leaves
room for a loaded machine. The timing cases go in their own test file, run alone (CLAUDE.local.md: two agent-verify
runs at once slowed a 3 s control past its bound).

## 5. Locked edits (the user's, at the 2026-12-12 check-in, before the night)

Counted against every test file on main's HEAD (`5c05e6a`) by running the whole `tests/run.sh` on the prototype (§2
to §4): 330 of 331 files pass, and shellcheck is clean on 416 files. The one failing file is
`tests/test-verify-guard-keys-b68-r10-0-8-0.sh`, with six checks. S5's five new test files (on
`ship/core-0-8-0-s5-core-0-8-0-lean`) don't name the guard. One locked file changes, with three edits:

1. Lines 169-170: delete the `ran` control `printf '%s\n' PROTECTED_TESTS"$x-tail"=value >/dev/null; <step>` (four
   checks, both mocks). R1 refuses it now; it's the false refusal D-6 A's rule has to make.
2. Line 236: delete the same line from the direct `control.txt` list (one check). It can't move to `refuse.txt`, whose
   check (a) needs bash to set the key, and this line sets nothing.
3. Line 362: the "at the cap" filler goes from `seq 1 1900` (3,805 bytes) to `seq 1 500` (1,005 bytes), under R4's
   1,024-byte cap (one check).

The edit is deletions plus a smaller filler, so it passes under today's guard as well as the new one: 186 of 186 on
main's tree and on the prototype's. So it lands on main today with nothing red, and the refusal it gives up is
asserted again in T2's new file (R1). The patch is `.agent/actions/13-s6/t1-locked.patch`, applied and committed by the
user's action script, `.agent/actions/13-s6-t1-locked.sh`.

## 6. Tests

New files only, each mode 100755, `shellcheck -x -S style` clean, with no run of twelve digits:
- `tests/test-verify-guard-structural-0-8-0.sh` (R1 to R3, R5, R7, R8, R11):
  - review r3's lines from `f1-split.txt`, `f2-brace.txt`, `f3-bq-in-dq.txt` and `f4-op-in-exp.txt`, written out in
    the file. Each is checked to set the key in a child bash, refused directly, and refused through `fast --all` on
    both mocks (the r10 file's `mkkit` harness, copied), with `SUFFIX==x` in the config for the config-value line;
  - R2's anchor controls (`'^KEY$'`, `"^KEY$"`) still run, and `$'\075x'` and `$''=x` are refused;
  - a seeded generator (`GK_SEED`, printed on failure) for a key, optional split quotes, 0 to 2 simple expansions,
    then any expansion and `=x`: every line that bash sets the key with is refused;
  - R7: the same generator and review r3's corpus shapes also run against main's guard. Tests may not need git history
    (AGENTS.md), so the file carries a frozen copy of main's `lib/verify/config.sh` as a new fixture
    (`tests/fixtures/guard-main-config.sh`), sourced in its own child bash, and checks that old 2 ⇒ new 2 on every
    line;
  - R5: 33 nested `${` and `"$(` after `$SPECS_DIR`, with and without a trailing `=x`, give 0 and 2 respectively, and
    500 nested give exit 0 or 2, never 139; two keys in a row after a deep scan are still both read.
- `tests/test-verify-guard-cost-0-8-0.sh` (R4, R6): 1,024 bytes runs, 1,025 is refused before any scan (bytes, under
  a UTF-8 locale too), and review r3's four worst shapes at the cap plus 500-deep nesting each decide within 5 s.
- R9 and R10 are doc checks in the structural file: ADAPTER.md and the guard's comment name the cap (1024), the depth
  (32), and one false-refusal example each.

## 7. Failure modes

- An ERE bash can't compile: `av_guard_m` exits 2 (refuses), as today.
- The depth counter left raised by an early return would make later scans read as unsure. That fails closed (more
  refusals), never open, and the two-keys test catches it.
- A kit whose `EXTRA_FAST_CMD` is over 1,024 bytes, or has a key directly before an expansion, now exits 2 on
  `fast`. The message says why, and the release notes and MIGRATION.md (written by the release, S7) tell kit authors
  to move the step into a script file.

## 8. Security

This is the security boundary between a repo's config and its own verify keys, and it only tightens: R7 checks that
nothing the S1 guard refuses gets through. The fix round gets its own review before the merge (D-6 A; AGENTS.md "+1
review").

## 9. Formal model

None. The guard is a pure function of one line, with no state across calls; the property generator and the old-vs-new
check are the right tools.
