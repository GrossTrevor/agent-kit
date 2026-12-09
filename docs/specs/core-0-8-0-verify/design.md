# core-0-8-0-verify: design

## 1. Where the code goes

| file | change | requirement |
|---|---|---|
| `lib/verify/config.sh` | `av_extra_fast_guard`: three more checks, a new comment | R1-R5 |
| `lib/verify/run.sh` | `scan_step`: a step that records a failure instead of exiting; `finish` prints module attention lines in `full` | R8, R15-R17 |
| `lib/verify/scan.sh` | `av_scan` per scanner group with `scan_step`; `av_semgrep_works` (kit first); the untracked excludes; probes print their version on success | R10, R12-R15, R20 |
| `lib/verify/modes.sh` | `mode_full`: module attention, then `av_scan_fail_if_any` before `write_stamp` | R8, R16, R17 |
| `lib/verify/diff.sh` | `diff_module_attention` in `diff_collect`; `### <module>` sections in `diff_render` | R6, R7, R9 |
| `lib/verify/stacks.sh` | `AV_SECTION` exported by `av_call` when set | R7 |
| `lib/verify/paths.sh` | semgrep's line asks `av_semgrep_works` | R10 |
| `lib/verify/audit.sh` | gitleaks' `dir` config and semgrep get the untracked excludes | R12 |
| `lib/install/tools.sh` | exit 4 in `ki_probe`; the version after the note | R19, R20 |
| `lib/adapter.sh` | `SCAN_EXCLUDES_UNTRACKED\|l\|\|…`, appended after `FORECAST_WORKDAYS` | R11, R23 |
| `bin/kit-info` | health FAILs an invalid item | R13 |
| ADAPTER.md | the guard paragraph; the verb table (`attention`), `AV_SECTION`; `kit_probe_tool` exit 4; the key's row | R5, R6, R7, R21, R23 |
| MIGRATION.md | one "New adapter keys" row | R23 |
| `tests/mocks/web/kit/adapter.conf` | one added line: `SCAN_EXCLUDES_UNTRACKED=mock-out` | R23 |

## 2. The guard (R1-R5)

The guard keeps its two copies of the line: `s` (raw) and `t` (quote marks, `$'`/`$"` and backslashes removed). It
adds a third, `u`: `t` with every expansion that directly follows a key name removed, repeatedly, until none is left
(`${…}` with nested braces counted, `$(…)` with nested parentheses counted, `` `…` ``, `$name`, `$1`-`$9`, `$@`,
`$*`, `$#`, `$?`, `$$`, `$!`, `$-`). A key is refused when, in `s`, `t` or `u`:
- (today) it is followed by an operator ending in `=`, or (raw line only) by a backslash;
- (R1) in `u`, the same operator check catches `KEY${e}=x`, `KEY$e=x`, `KEY$(:)=x`;
- (R2) it is not preceded by `$`, `{` or `[A-Za-z0-9_]`, and is followed by `[[:blank:]]+` then an assigning
  operator: `(<<|>>|[-+*/%&|^])?=` not followed by `=`, and not `!=`, `<=`, `>=`, `==`;
- (R3) `KEY[[:blank:]]*(\+\+|--)` not followed by `[A-Za-z0-9_-]`, `(\+\+|--)KEY`, `\+\+[[:blank:]]+KEY`, and
  `--[[:blank:]]+KEY` only on a line where `((` or the word `let` appears (so `grep -- BASE_BRANCH f` and
  `grep BASE_BRANCH --count f` still run).

A crash in the guard (a bad pattern) exits 2, never 0 (fail-closed; the guard's `exit 2` path is the only exit other
than returning). The property test (R4) generates lines that put the R1-R3 spellings where bash assigns (prefix,
`export`, `declare`, `((…))`, `$((…))`, `let`), runs each in a child bash with the key unset and `export KEY; printenv
KEY` appended, and for every line where the child printed a value, wants the guard to refuse it. Lines bash can't parse
are skipped and counted.

The new comment says what the guard recognises, what it refuses that only reads (R5), and points at ADAPTER.md for the
spellings it doesn't read. ADAPTER.md's paragraph is rewritten to the same list. 0.6.2's shipped release notes stay as
shipped.

## 3. Module `attention` (R6-R9)

Protocol row (ADAPTER.md's verb table): `attention <merge-base>` | Needs attention lines, one a line | 0, 3. And one
row in the environment table: `AV_SECTION` | a file the module may write markdown to, for its section of the change
report (`attention` only).

`diff_collect` (per repo) calls, for each applied module, after `deps-diff`: `AV_SECTION=$LOGDIR/attention-<name>.md`
(removed first), `av_call <mod> <name> attention "$mb"`; exit 3 → nothing; exit 0 → each non-empty line becomes
`- **<name>**: <line>` in `attn` and counts in `n_risk`; a non-empty `AV_SECTION` file becomes `### <name>` plus its
first 200 lines in a new `msec` string that `diff_render` prints inside "Needs attention", after the hook lines; any
other exit → `av_stack_fail "<name> attention"`. No merge-base: not called (as `deps-diff`).

In `full`, `mode_full` runs `av_ws_each av_full_attention` after the scanners and before `write_stamp`: the same
`av_call`, outside any `step` (as `deps-diff` is), so a module that answers exit 3 adds no step line and `PASS (<n>
steps)` counts don't change (R22). Its lines go to `$LOGDIR/attention-full.txt` (prefixed with the repo's name in a
workspace), and `finish` prints them after `diff_hooks`' lines. A failing call is `av_stack_fail "<name> attention"`,
which exits before `write_stamp`, so the stamp is never written.

## 4. Scanner probe and excludes (R10-R14)

`av_semgrep_works` (scan.sh): if `ka_has kit_probe_tool`, run `timeout <t> ka_call kit_probe_tool semgrep`, `<t>` from
`KI_TOOL_TIMEOUT` (whole number above 0, else 60), and map the exit as R10 says; exit 3, or no such function, runs
`av_semgrep_probe`. `av_scan_code` and `paths.sh:86` call it. `kit-info tools` is unchanged here: `ki_probe` already
asks the kit first.

`av_untracked_excludes` (scan.sh) prints the valid, untracked items for `$ROOT`, once a run per repo: for each item of
`ka_val SCAN_EXCLUDES_UNTRACKED`, validate (R13), then `git -C "$ROOT" ls-files -z -- "<item>"`: any output → warn
"SCAN_EXCLUDES_UNTRACKED: <item> is tracked in <repo>; it is scanned" and skip; else print it. Its failure (git can't
run) prints nothing and warns: no exclude, so the scan covers more, never less. `av_semgrep_args` appends
`--exclude <item>` for each; `av_gitleaks_config` takes an argument `dir|git`, and only `dir` (audit) appends
`'''^<item, regex-escaped>(/|$)'''`. kit-info health runs the same validation over the adapter's value and FAILs each
invalid item (`FAIL scan-excludes <item>: <why>`).

## 5. Every scanner (R15-R18)

`scan_step <label> <cmd…>` (run.sh) runs exactly as `step` (log, tail on failure, the warning count) but on failure
appends `<repo label>\t<label>\t<log>` to `$LOGDIR/scan-failures.tsv` and returns 1 instead of calling `fail_now`. A
SKIP still applies as for `step`. `av_scan` uses it:
- code: `scan_step "rule packs exist"` and only then `scan_step "semgrep, new findings"`; or the fallback / missing
  steps as today;
- secrets: `scan_step "gitleaks works"` and only then `scan_step "secret scan, branch commits"`;
- values: `scan_step "risky values in added lines"`.
`av_scan_fail_if_any` (modes.sh, after `av_ws_each av_scan` and the attention step, before `write_stamp`): if the TSV
has rows, print `scanners failed:` then `  <label> (<repo>): <log>` per row, and `fail_now` with `at "<first
label>"`, plus `; also failed: "<label>", …` when there is more than one. The TSV is truncated at the start of every
run. `step` is unchanged, so R18 holds by construction.

## 6. Probes (R19-R21)

`ki_probe` maps `kit_probe_tool`'s exit 4 to a new return 4 with the first line. `ki_tools_run` prints
`_ki_row <name> - "not applicable here: <line>"` for it, before the optional/required branch, so it never reaches
`attention`. On return 0, `ki_probe` prints the probe's first non-empty output line; `ki_tools_run` appends it, cut to
60 characters, after the note: `<note> · <version>`, or `<version>` alone with no note. `av_gitleaks_ok` echoes the
version line it read, and `av_semgrep_probe` echoes `semgrep --version`'s first line, both on success only.
`agent-verify paths` discards both (`>/dev/null` today), so its rows don't change.

## State machine

No states. The scanner pass is a list walked once; its only memory is the failures file, emptied at the start of the
run.

## Authorization

- `SCAN_EXCLUDES_UNTRACKED` is the kit's: adapter-only, as `VALUE_EXCLUDE` (F-8). A repo's config and the environment
  can't set it, so an agent can't narrow the scanners from inside a repo.
- `kit_probe_tool` and a module's `attention` run with the same rights as today's adapter functions and module verbs.
- The guard runs in agent-verify, as today; nothing here touches a hook.

## Failure modes

| failure | result |
|---|---|
| the guard's pattern is malformed | exit 2: refused, never run (fail-closed) |
| `kit_probe_tool semgrep` hangs | the timeout: semgrep counts as not working; fallback or FAIL |
| `git ls-files` fails for an item | the item isn't excluded, a warning: the scan covers more |
| an item is tracked, or invalid | the item isn't excluded, a warning; health FAILs an invalid one |
| a module's `attention` exits 2 or crashes | the run fails at "<name> attention"; in `full`, no stamp |
| the scanner failures file can't be written | `fail_now` at once: a failure is never lost |
| two scanners fail in two repos | both listed, the first in the FAIL line |

## Security and privacy

- C-23 narrows a scanner, reshaped as the 0.4.0 plan's F-6 asked: untracked paths only, adapter-only, and (D-2 A) never
  the scan of committed history, where an allowlist entry could only hide what was committed.
- The guard change only adds refusals.
- Version lines are a tool's own `--version` output, cut to 60 characters; no paths or environment are printed.

## Production actions

None.

## Formal model

None: no concurrency or states. R4, R14 and R17 are property tests instead.

## Locked edits (the user's, at the check-in before S1)

Recounted against every test file on main at 7302a96:
- `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`: one line appended to each,
  `SCAN_EXCLUDES_UNTRACKED` (an empty default; the full fixture's demo kit doesn't set it). They fail
  `tests/test-kit-info.sh` until T6 lands, so they go on the stage branch as a `test(T5)` commit, as 0.7.0's 15fd9af did.
- None else: no `agents/*.md` or `skills/*/SKILL.md` changes (render sums don't move); the scanner-failure assertions
  in `tests/test-verify-exit.sh:199` and `tests/test-verify-review-s2e.sh:198` match the line's start, which R16 keeps;
  the `kit-info tools` row checks in `tests/test-tools-check.sh:138-145` and `tests/test-tools-install.sh:212-218`
  read the first 23 characters and an unanchored note pattern; `tests/test-verify-paths.sh:186-189` reads `agent-verify
  paths`, which doesn't change; no locked test pins a probe's exit 4.
