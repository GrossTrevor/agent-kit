# core-0-9-1: design

Two code changes and a release, in one spec. No adapter key, command, flag, default, hook file, data model or API.

R1 to R4 and R11 were tried in a scratch copy of 53c49a9 on 2026-12-24. The prototype is a sketch, not the
implementation: its results are below, and it missed one form, which R1 now names.

## The guard: `lib/verify/config.sh`

Everything goes in `av_guard_struct`, the check that reads only the line (s) and its quote-free form (t), or in the
patterns and the arithmetic test at the top of `av_extra_fast_guard`.

- **B-119 (R1).** A new step before the split-key loop. For each `{` not after `$`, take the text after it. If that text
  has a `,` or `..`, and the key in it isn't after a name character, `$` or `${`, the key is in the group, unless an
  unquoted blank comes first. bash never expands a group across an unquoted blank, which is what tells
  `cp {a,b} "$SPECS_DIR"` from `env {a,KEY}=x`. A blank inside quotes or an expansion doesn't end the group.
  The split key has to be looked for in s with the existing `ksp` pattern: t has lost the quotes, so in t a quoted blank
  looks unquoted. That's the form the prototype missed.
- **B-120 (R2).** The "what may come before a key" patterns, `pre` and `pre2` in both functions, also take `$` and one
  digit. `$10KEY` isn't a case: bash reads `$1` and then `0KEY`. The loop's rules use `pre` too, so this one does reach
  the u2/u2t loop, but as a wider prefix on rules that exist, not as a new rule (R6).
  The rules for `++` and `--` before a key use neither pattern, so they take the parameters as well. The D-4 A form, any
  expansion between the operator and the key, is a check in `av_guard_struct`, on arithmetic lines only.
- **B-121 (R3).** The `arith` test gains three patterns: a name character then `[`, `${...:` not followed by `-`, `+`,
  `=` or `?`, and a declaring word with an option holding `i`, after any other option words.
  D-4 A adds a fourth, `]=`. The rules `arith` switches on don't change.
- **B-112 (R4).** In the split-key loop, a `$'` or `$"` string with no confident end now refuses when `=`, `++` or `--`
  follows, the same test `av_guard_strip_raw` makes for the plain key.
- **B-115 (R6, D-1 A).** `av_guard_strip_raw`, `av_guard_brace` and `av_guard_ops` don't change. What still reaches them
  past the limit is a key after a name character, `$` or `{`, because the structural check refuses any other key
  directly before an expansion. `$KEY` and `${KEY` read a key, and R1 takes `{KEY`. So new rules need no past-depth twin
  as long as they stay in the structural check. The `LIMIT:` comment changes to say that.

### What the prototype showed

| check | 0.9.0's guard | prototype |
|---|---|---|
| the probe lines in requirements.md's table that set a key | run | refused |
| fuzz, seed 4242, 40 s: key-setting lines let through | 79 of 251 | 3 of 253 |
| fuzz, seed 555, 50 s | not run | 3 of 421 |
| fuzz, seed 91, 50 s, every line nested 33 deep after the key | 46 of 485 | 0 of 490 |
| the 15 locked guard files | pass | pass |
| the same, with B-115's structural rule added (D-1 B, not chosen) | | 182 checks fail in five files |

Every prototype miss is the split key after a quoted blank (R1). The deep row is D-1 A's evidence: 0.9.0's misses there
come in through B-119's, B-120's and B-121's openings, and closing those closes them with the past-depth code unchanged.
R5's nested filler must expand to nothing (`${e:-${e:-}}`): one that leaves a character never sets the key, so the test
would prove nothing.

### Tests (new files)

- `tests/test-verify-guard-holes-0-9-1.sh`: R1 to R4, R6, R9 and R10. Each refused line is first shown to set the key in
  a child bash (B-112's line and R10's false refusals set nothing, and say so), then refused directly and through
  `agent-verify fast --all` on both mocks, the step never running. ADAPTER.md and the comment are checked for R10.
- `tests/test-verify-guard-property-0-9-1.sh`: R5 and R7, with `tests/fixtures/guard-0-9-0-config.sh`, a byte-for-byte
  copy of `v0.9.0`'s `lib/verify/config.sh`. Lines and seed can be set from the environment, as the 0.8.0 files do.
- R8's cost cases go in the holes file, with R8's wide 5 s margin.

## `tools/release-check.sh` (R11)

Line 15's template goes from `release-check.XXXXXX` to `release-check-XXXXXX`. Everything below it, `$S/tmp` included,
then has no dot of its own. The locked checks on this script (`tests/test-install-review-s4c-round2.sh`, `-round3.sh`,
`tests/test-release-files.sh`) read other lines. The new `tests/test-release-check-scratch-0-9-1.sh` runs the script's
own `mktemp` line in a scratch `TMPDIR` and checks the name.

Only the failing test was tried without the dot, not a whole release-check in the sandbox. T4 is the first full proof.
If something else fails there, the user runs it from a normal terminal, as for 0.9.0.

## Release

As 0.8.3's: one release commit (VERSION, CHANGELOG, MIGRATION), the roadmap ticks in their own commit, one review of the
text, then release-check in the background and make-release once. There's no `release-notes.md`; the CHANGELOG entry is
written from this spec and the diff.

The roadmap has a "0.9.1" paragraph but no rows, so on approval the lead adds, on main, a `## v0.9.1` heading and rows
as
0.8.3's spec commit did: K-24 (B-119, B-120, B-121 and B-112, size L, +1 review), K-25 (B-115, S), K-26 (B-274, S) and
REL-0.9.1. The row format allows one `(B-<n>)` at the end; K-24 names B-119 there and the rest in its text. The
paragraph changes to match D-1 and D-2. `tests/test-backlog-seed.sh` runs before that commit.

## Time

Estimates, from the runs named in D-3: the guard with its reviews about 5 to 7 hours, the release about 2 to 5. Together
that's 7 to 12 hours against a 10-hour night, so two nights are the safer plan. It fits one only if the guard's review
approves by about round 2.

## Failure modes

| failure | effect |
|---|---|
| a pattern bash can't compile | `av_guard_m` exits 2: refused, as today |
| a repo's real `EXTRA_FAST_CMD` meets a new false refusal | `fast` exits 2 naming the key; MIGRATION.md gives the script-file way out |
| a new rule loosens an old one | R7's property and the 15 locked files go red |
| the review finds a key-setting line past 32 levels | D-1 is reopened, with that line as the new fact |
| the brace scan is slow on many `{` | R8's cases at the cap fail |
| release-check still fails in the sandbox | T4 stops with the log's tail; the user runs it in a terminal |

## Authorization and security

The guard keeps a repo's own config line from changing the keys that protect its tests and base branch. ADAPTER.md says
it isn't a boundary, and that stays true: a script the step runs can set anything. This release only adds refusals. The
fixes publish the spellings, as 0.9.0's Known limits already do. No secrets, network access or new permissions.

The user owns approval, any locked edit, the push, the PR, the merge, the tag, the GitHub release and the sync into
kits.

## State machine

None.

## Formal model

None: a pure function of one line. R5 and R7 are property tests.

## The user's steps

None before the work. At the hand-off the lead gives the push, PR, tag, GitHub release and per-kit
sync as copy-ready steps. After 0.9.1 ships, the line about release-check in `CLAUDE.local.md` ("From the core-0-9-0
campaign") can go.
