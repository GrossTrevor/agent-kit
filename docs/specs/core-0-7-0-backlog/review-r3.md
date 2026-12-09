fix-needed

# Review r3: the R2-1/R2-2 fix round on ship/core-0-7-0-s3-core-0-7-0-backlog (core-0-7-0-backlog)

Scope: only the fix round `git diff 66585f2 f6e3d08` (`3df7ab1` test, `7003659` fix, `f6e3d08` docs), against the
second review (`review-r2.md`, R2-1 and R2-2). Reviewer: claude, with a Codex second opinion (`codex exec` on
`git diff 66585f2 f6e3d08`; it ran and reported 1 finding, confirmed below as R3-1). `agent-verify` was not run here
(a run was already going in this checkout); the test files named below were run directly.

Then the R3-1 fix round, `git diff a36e5ae~3 a36e5ae` (`5cb3920` test, `7977980` fix, `a36e5ae` docs): see "R3-1: fix
checked". Its Codex pass (`codex exec` on that diff) ran and reported 1 finding, confirmed below as R3-2.

## R2-1 and R2-2: fixed

- R2-1 (128 KiB argument): `bash .agent/review/repro-r2-check.sh` Q2 now prints `no backlog line from --check` for
  N=500 (129178 bytes of `list --json`), where it printed `can't be read` before. `bl_check` feeds the parse to jq on
  stdin (`lib/status/backlog.sh:341`); the `|| { mismatch ... can't be read }` fallback is unchanged.
- R2-2 (unknown kind hides the status): Q1 now prints two lines, `unknown kind "bogus"` and `unknown status "maybe"`.
  The kind check (`:332-333`) and the status check (`:334-339`) are separate `if`s.

## No other `--check` behaviour changed

`bash .agent/review/repro-r3-check.sh` section D runs the same fixtures through `bin/kit-status --check` from the
pre-fix tree (`git archive 66585f2`) and from this checkout. Identical output for: duplicate id, id out of order,
missing kind line, missing status line, both lines missing, kind and status lines swapped, `merged into` a missing id,
`merged into` an existing id, every valid status form (`open`, `specced x`, `done x`, `dropped: x`), an unknown status
alone, an unknown kind with a good status, and no backlog file. The only differences are the four unknown-kind entries
that also carry a status problem (unknown status, no status line, `merged into` a missing id, `dropped` without a
reason): each now gives its second line, as R20 asks. This repo's own `docs/specs/backlog.md` (B-1..B-65, with B-64
and B-65 now `done ...`) gives 0 `MISMATCH backlog:` lines.

## The new test and the docs

- `tests/test-status-backlog-r2-fixes.sh`: mode 100755 (`git ls-files -s`), `shellcheck -x -S style` clean from the
  repo root with shellcheck 0.11.0, no twelve-digit run, no git history (only `new_git` scratch repos), synthetic data;
  30/30 pass here. On the pre-fix tree (section E) it fails 12 cases, 6 per mock (R2-2 4, R2-1 2), so it is
  meaningful. Its 128 KiB guard measures `list --json`, which is smaller than the parse `bl_check` holds, so the bound
  is conservative. It doesn't cover R3-1.
- No existing test file changed in the range. The other backlog files pass here (`test-status-backlog`, `-check`,
  `-props`, `-export`, `-review-fixes`, `test-backlog-seed`: 0 `not ok`).
- release-notes.md: the Test files list equals `git diff main --name-only -- tests/` (10 files, all 100755). The
  removed Known-limits bullet is right for R2-1 and R2-2. The `--check` bullet ("one MISMATCH line per problem") is
  true for every fixture in section D but still false for R3-1's shape.
- backlog.md: B-64 and B-65 `done core-0-7-0-backlog, ...` parse as `done .+`, so `--check` accepts them.

## R3-1: fix checked

- `bash .agent/review/repro-r3-check.sh` sections F (empty kind) and G (typo in the kind label), each beside status
  `maybe`, now give two lines: `B-1: no kind line ...` and `B-1: unknown status "maybe"`. Section D is unchanged from
  the R2 round (same 16 fixtures, same output); in particular kind and status lines swapped and a missing kind line
  (status line first) are still one line each.
- `7977980` changes only `:334` (`$en.kind == "" and $en.status == ""`) and the comment at `:316-317`.
- `tests/test-status-backlog-r3-fixes.sh`: mode 100755 (`git ls-files -s`), `shellcheck -x -S style` clean from the
  repo root with shellcheck 0.11.0, no twelve-digit run, no git history (only `new_git` scratch repos), synthetic data;
  18/18 pass here. Copied onto the pre-fix tree (`git archive f6e3d08`) it fails 8 cases, 4 per mock (the two
  "reported too" and the two "give two lines" cases), so it is meaningful. It covers the swapped shape; the
  missing-kind-line shape stays covered by `test-status-backlog-r2-fixes.sh` and the locked `test-status-backlog-check.sh`.
- No existing test file changed. All backlog files pass here: `-r3-fixes` 18, `-r2-fixes` 30, `-review-fixes` 82,
  `-check` 90, `test-status-backlog` 347, `-props` 212, `-export` 182, `test-backlog-seed` 50, 0 `not ok`. This
  repo's own backlog still gives 0 `MISMATCH backlog:` lines.
- release-notes.md lists the new test file; the list still equals `git diff main --name-only -- tests/`.
- R3-1 is fixed. The suggested fix above was incomplete, though: it uses an empty status as the sign that the status
  line moved up, and an empty kind next to an empty or missing status line also gives an empty status (R3-2).

## Findings

- [confirmed] R3-1, low, `lib/status/backlog.sh:334` (R20 "each problem", release-notes.md `--check` bullet; the
  residue of R2-2, unchanged by this round: same output at `66585f2`). The status check is skipped whenever bl_parse
  read no kind, which covers two different shapes: a missing kind line (the status line moves up into its place, so
  bl_parse reads no status either: one missing line, one problem, as intended) and a kind line that is present but
  empty or unreadable, with the status line in its own place. In the second shape a bad status is never reported:
  `- **Kind:**  · **Size:** S · **Target:** none` (empty kind) or `- **Kindd:** idea ...` (typo in the label), each
  followed by `- **Status:** maybe ...`, gives only `B-1: no kind line ...`; fixing the kind line then surfaces the
  status on a second `--check`, which is R2-2's symptom.
  Repro: `bash .agent/review/repro-r3-check.sh`, sections F and G (one line each; `list --json` shows
  `"kind":"","status":"maybe"`).
  Fix: skip only when no status was read either: `| (if $en.kind == "" and $en.status == "" then .` at `:334`, and
  update the comment at `:316-317`; a new test file with an empty-kind entry and a typo-label entry, each with status
  `maybe`, expecting two lines, and a missing kind line still expecting one. `bash .agent/review/repro-r3-fix.sh`
  applies that one change to a scratch copy of HEAD: F and G give two lines, a missing kind line still gives one, and
  `test-status-backlog-r2-fixes`, `-review-fixes`, `-check`, `test-status-backlog` and `-props` pass on it (0 fail).
  If the lead would rather ship now: file it as a backlog follow-up and put back a Known-limits bullet, since the
  `--check` bullet overstates it. Source: codex (confirmed by claude).

- [confirmed] R3-2, low, `lib/status/backlog.sh:334` (R20 "each problem", release-notes.md `--check` bullet; left by
  the R3-1 fix, which this review suggested). bl_parse gives `""` both for a status line that isn't there and for one
  that holds an empty status, so `$en.kind == "" and $en.status == ""` still skips the status check when the status
  line is the problem: an entry with `- **Kind:**  · ...` (empty kind) followed by `- **Status:**  · **Filed:** ...`
  (empty status, H), or by no status line at all (I), gives only `B-1: no kind line ...`. A second `--check`, after
  the kind is fixed, shows `no status line`. Repro: `bash .agent/review/repro-r3c.sh`, H and I at HEAD (one line
  each); Codex's own repro is H.
  Fix: skip the status check only when the status line sits where the kind line belongs. In bl_parse, add a private
  `ks: (($b[0] // "") | startswith("- **Status:** "))` beside `line`/`end`, drop it in `bl_public`
  (`map(del(.line, .end, .ks))`), and at `:334` use `(if $en.kind == "" and $en.ks then .`. `repro-r3c.sh` applies that
  to a scratch copy of HEAD: H and I give two lines (`no kind line`, `no status line`); swapped lines (J) and a
  missing kind line (K) still give one; `list --json` has no new field; and `-r3-fixes`, `-r2-fixes`,
  `-review-fixes`, `-check`, `test-status-backlog`, `-props` and `-export` pass on it (0 fail). One visible change:
  an entry with both lines missing (L) goes from one line to two (`no kind line`, `no status line`), which R20's
  "an entry missing its kind or status line" reads as two problems; no test pins it either way. A narrower variant
  (`.sl`: the second line is a status line, `.agent/review/repro-r3b.sh`) fixes H but not I. Needs a new test file
  with H and I expecting two lines and J and K one. If the lead would rather ship now: file it as a backlog
  follow-up and add a Known-limits bullet, since the `--check` bullet overstates it. Source: codex (H), claude (I),
  confirmed by claude.

## Dropped

- None.
