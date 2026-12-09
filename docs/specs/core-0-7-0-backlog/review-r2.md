fix-needed

# Review r2: the F1-F4 fix round on ship/core-0-7-0-s3-core-0-7-0-backlog (core-0-7-0-backlog)

Scope: only the fix round, the merge `04ee2bd` ("Merge fix(review) F1-F4": `82a572d` test, `7f9ee79` fix), against
the first review (`review.md`, F1-F4). Reviewer: claude, with a Codex second opinion (`codex exec` on
`git diff 04ee2bd^1 04ee2bd`; it ran and reported 4 findings: 2 match R2-1 and R2-2 below, 2 dropped below).

## F1-F4: fixed

- F1 (export path after `=` or `:`): `bash .agent/review/repro-backlog.sh` section A now prints `A: no leak`.
  `HOME=/home/alice`, `cwd:/opt/acme`, `--out=~/z`, `PATH=/usr/bin:/home/alice/bin`, `x,/srv/data`, `[/etc/hosts]`
  all become `[path]` (`.agent/review/repro-r2.sh`, P2, line L5).
  R18 still holds: with `IDENTIFIER_PATTERNS=(` export prints 0 bytes on stdout, exits 2 and names IDENTIFIER_PATTERNS
  (P1); `bin/kit-status` runs under `set -uo pipefail`, so the scrub's failure fails the pipeline.
  The new pass leaves legitimate text alone: `and/or`, `S/M`, `B-1/B-2`, `12/09`, `TCP/IP`, `w/o`, `n/a`, `I/O`, `1/2`,
  markdown links (`[the docs]([link])`) and bare links (`[link]`) are unchanged (P2, lines L1-L2). `2026/12/09`
  becomes `[path]`, but that is report_scrub's own a/b/c rule, the same before the fix (`.agent/review/repro-r2-check.sh`, Q3).
- F2 (` · **` in a one-line field): section B now refuses both adds with `by: can't hold ' · **'` and
  `target: ...` (exit 2, nothing written). `set target`, `set done` and `set dropped --reason` refuse it too.
- F3 (`--check` vs `bl_parse`): section C now gives `B-4: no kind line ...` and `B-5: unknown status "dropped"`; a
  `dropped: <why>` status passes. No backlog file: no backlog line (P4a). The repo's seeded
  `docs/specs/backlog.md` (B-1..B-63) gives 0 MISMATCH backlog lines, both copied into a scratch repo (P3) and with
  `bin/kit-status --check` in this checkout. Several problems in one file give one line each (P4b, 7 lines for 7
  problems), except R2-2 below.
- F4 (`?` glob): `bash .agent/review/repro-glob.sh` now adds B-2 with size `?` beside a file named `x` and refuses
  `--size x` (rc=2).

## The new test and the release notes

- `tests/test-status-backlog-review-fixes.sh`: mode 100755, `shellcheck -x -S style` clean, no twelve-digit run, no git
  history needed; 82/82 pass here. Run against the pre-fix tree (`git archive 04ee2bd^1`), it fails every F1-F4 group
  on both mocks (F1 5, F2 23, F3 3, F4 3 per mock), so it is meaningful. It doesn't cover R2-1 or R2-2.
- The other backlog files pass here (`test-status-backlog`, `-props`, `-export`, `-check`, `test-backlog-seed`: 0
  `not ok`).
- release-notes.md: the Test files list equals `git diff main --name-only -- tests/` (9 files). Its `--check` bullet
  ("one MISMATCH line per problem ... an unknown kind or status") is false today because of R2-2, and true again once
  R2-2 is fixed.
- Note for the verifier: this checkout's `.agent/logs/*-extra-tests-run-sh.log` predate the fix merge and don't list
  `test-status-backlog-review-fixes.sh`; the final `agent-verify full` must run after the merge.

## Findings

- [confirmed] R2-1, medium, `lib/status/backlog.sh:322` (R20, regression from the F3 fix). `bl_check` passes
  `bl_parse`'s whole array to jq as one argument (`--argjson P "$P"`). Linux caps a single argument at 128 KiB, so once
  the parsed backlog passes that (about 480 entries of ordinary length, far fewer with long `Source` lines; the file
  is append-only and dropped entries stay), a clean backlog makes `--check` print
  `jq: Argument list too long` and `MISMATCH backlog: docs/specs/backlog.md can't be read`, and exit 1. `list` still
  reads the same file. The pre-fix `bl_check` read the file on stdin and reported nothing.
  Repro: `bash .agent/review/repro-r2-check.sh`, Q2 (N=300 clean, N=500 the false MISMATCH); the same script on
  `git archive 04ee2bd^1` reports nothing for N=500.
  Fix: feed the array on stdin, e.g. `p=$(jq -r --arg kinds "$BL_KINDS" '. as $P | ...' <<<"$P")`, and a new test
  file with a clean backlog over 128 KiB of parsed JSON asserting no MISMATCH backlog line. Source: claude and codex.
- [confirmed] R2-2, low, `lib/status/backlog.sh:329-335` (R20 "each problem", release-notes.md `--check` bullet;
  regression from the F3 fix). The kind and status checks are one `if/elif` chain, so an unknown kind hides any status
  problem in the same entry: kind `bogus` with status `maybe` gives only `B-1: unknown kind "bogus"` (pre-fix: two
  lines). Codex shows the same with a `merged into` a missing id. The comment at `:316` only means to skip the status
  check when the kind line can't be read (one missing line, one problem).
  Repro: `bash .agent/review/repro-r2-check.sh`, Q1 (one line); on `git archive 04ee2bd^1`, two lines.
  Fix: end the kind chain after the unknown-kind branch, and run the status checks in a second `if` guarded only by
  `$en.kind != ""`; a new test case with kind `bogus` and status `maybe` expecting two lines. Source: claude and codex.

## Dropped

- [dropped] The new pass also rewrites `</details>` to `<[path]>`, `+/-` to `+[path]` and `x//y` to `x/[path]`
  (Q3). Over-redaction, the safe direction, and no requirement keeps HTML tags in an export. Not a bug.
- [dropped] `~alice/projects` (a home path with a user name) survives the export, with or without `=` before it (P2,
  line L6). Pre-existing: report_scrub's own path rule only knows `~/`, so `--report` and `kit-info bug-report` have
  the same gap, and the first review's F1 covered the `=`/`:` shapes only. Out of scope for this round; worth a
  backlog follow-up beside B-60 (the lead files it).
- [dropped] Codex: `cwd:/@private` survives. The pass uses report_scrub's own first-character class, and report_scrub
  lets ` /@private` through with a space before it too; a path segment starting with `@` is not a home path or user
  name shape. Same pre-existing class as B-60.
- [dropped] Codex: with `IDENTIFIER_PATTERNS='\[path\]'`, the pass emits a `[path]` token after the identifier pass.
  A pattern that matches the scrubber's own redaction token is not a real configuration, and the token holds no
  identifier. Not a leak.
