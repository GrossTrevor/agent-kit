# core-0-9-0-gate: release notes

The CHANGELOG lines and MIGRATION text for release 0.9.0 (S9 owns CHANGELOG.md, VERSION and README.md), the test files and
the known limits. Built from requirements.md (R1-R17), plan.md's "Defaults taken", D-1 A, D-2 A, D-3 A and the code on the
stage branch. It closes B-159, B-161, B-162, B-163, B-145 and B-146.

## CHANGELOG lines

The verify stamp and the Stop gate's change list now agree on every file, and neither can lose a repo or a file without
saying so. For ordinary names nothing moves: the fingerprint is byte-identical to 0.8.3's, so existing stamps still hold.

**Fixed: a fingerprint that didn't cover every file (B-159, B-162, B-163; R1 to R6)**
- In a workspace, `kit_fingerprint` prints nothing and fails when the repo list fails or is empty. An empty list used to
  hash to a fixed value that every later stamp check matched.
- A repo's directory name is no longer put into a `sed` script. A name such as `a|;d;#` used to drop that repo from the
  fingerprint, so its edits passed the gate.
- A killed `regular_files_z` gives no fingerprint; it used to give one that missed files.
- `kc_repos` reads `kit_list_repos`' output in the C locale, so a repo whose name holds a control byte after an invalid UTF-8
  byte is no longer skipped. It returns 1 when a repo can't be entered (the others are still listed), when a
  repo that `WORKSPACE_REPOS` matches has a newline in its path, or when its list can't be read.
- `kc_repos` returns 0 whenever it finishes its list (D-1 A), so a non-zero status means a failed list. `kit-info tidy` and
  the other callers that read the status no longer fail when the last match of `WORKSPACE_REPOS` isn't a repo. Under
  `noglob` it returns 1, as in 0.8.3 (D-2 A).

**Fixed: the change list and the fingerprint could disagree (B-161, B-145; R7 to R11)**
- Both apply `FINGERPRINT_EXCLUDE` through one function, to the real name, in the C locale. A pattern that can match a
  newline used to leave a file out of one and not the other, so a change could pass the gate with no verify.
- In a UTF-8 locale, `kc_changed_paths` and `kc_nul_paths` no longer drop a control byte that follows an invalid UTF-8 byte.

**Fixed: a failed repo or file list read as "nothing changed" (review r1)**
- `kit_changed_source` fails, printing nothing, when the repo list fails, so the Stop gate refuses. It used to pass: with
  `SHELLOPTS=noglob`, a workspace's unverified changes got through.
- `agent-verify` stops at "changed files" when a workspace's repo list fails. A list cut short used to leave repos unchecked
  under a stamp that covered them.
- The same places fail when bash can't create the temp file a long list needs (a full disk, no free file descriptor). The
  loop used to run zero times.

**Fixed: `agent-verify` could check the wrong repo (review r2)**
- In a UTF-8 locale, a workspace repo whose name holds a control byte after an invalid UTF-8 byte was looked up one byte
  short. When a clean repo with that shorter name existed, the changed one was never checked, and the run still stamped it.

**Fixed: a repo's directory name could run as a command in `agent-verify diff` (review r1)**
- In a workspace, the change report put the name into a `sed` script, and GNU sed's `e` flag runs a shell command. The name
  is now only text.

**Changed: control bytes in names are printed escaped (B-146; R12, R13)**
- The Stop hook's "Changed (first 5)" lines and `agent-verify diff` (its terminal lines and `change-report.md`, "Changed
  files" and a workspace repo's own name included: D-3 A) write each byte 0x01 to 0x1f and 0x7f of a name as `\x` and two
  hex digits, so a name can't send the terminal an escape sequence. Rules still match the exact name.

## MIGRATION text

Under `## 0.8.3 to 0.9.0` in MIGRATION.md. No new adapter key and no changed default. For a kit's users and scripts:
- A workspace with no repo in it yet has no fingerprint: `agent-verify fast` and `full` FAIL there and write no stamp. The
  Stop gate still lets a session end there while nothing changed. `src/*` doesn't match a directory whose name starts with
  a dot, so a workspace holding only such repos counts as empty.
- A script that reads file names from `change-report.md` sees a tab as `\x09` (and other control bytes the same way).
- A kit function that relied on `kc_repos` returning 1 for a last match that isn't a repo now gets 0.

## R14 to R16

No locked test, fixture, render sum, adapter key, or skill or agent source was changed by the night. The one locked edit,
`tests/test-verify-diff-paths-0-8-2.sh:122`, is the user's (`bb8318f`, D-3 A). Each entry's case is in a new test file, shown
red on the code before its task and green after it, on both mock kits where it applies to both. The put-back test of
0.8.1's functions (`tests/test-changed-paths-0-8-2.sh` R23) passes unchanged.

## Test files

New: `tests/test-fingerprint-repos-0-9-0.sh` (T1), `tests/test-changed-exclude-0-9-0.sh` (T2) and
`tests/test-path-print-0-9-0.sh` (T3), and the review fix rounds' `tests/test-gate-review-r1-0-9-0.sh`,
`tests/test-gate-review-r1b-0-9-0.sh`, `tests/test-gate-review-r2-0-9-0.sh` and `tests/test-gate-review-r3-0-9-0.sh`.

Locked edit, the user's: `tests/test-verify-diff-paths-0-8-2.sh`.

## Known limits

To file in the backlog at the check-in, once S6 is merged (its branch holds B-238 to B-242, so an id taken on this branch
would be used twice):
- A workspace whose own path ends in a newline isn't gated, and `agent-verify fast` exits 0 there without a stamp. 0.8.3 does
  the same (review r4).
- `av_coverage` (`lib/verify/graph.sh`) doesn't check its two loops over the changed files. If bash can't create their temp
  file, files no module checked aren't recorded as untested. Read, not reproduced.
- Other loops over a here-string have the same gap for shorter lists, when no file descriptor is left: the stacks loops in
  `lib/verify/workspace.sh` and `lib/verify/diff.sh`, and the policy-file loop over `KC_READ` in `lib/kit-common.sh`, which
  could drop deny rules. Read, not reproduced.
- Other readers of `kc_repos` still ignore its status, so a failed list reads as a short one: `tools/kit-enable.sh` (it can
  enable part of a workspace and exit 0), `bin/kit-metrics`, `bin/kit-info`, `lib/slots/surface.sh`, `lib/slots/brief.sh`,
  `lib/status/store.sh`, `lib/hawthorne/policy.sh`, `lib/hawthorne/run.sh`, `lib/hawthorne/report.sh`, `lib/moab/stage.sh`,
  `lib/metrics/history.sh` and `av_ratchet_attention`.
- Other loops still read repo names in the caller's locale: `av_ws_base_warnings` and `av_ws_cwd_repo`
  (`lib/verify/workspace.sh`), the ratchet, `lib/status/store.sh`, `lib/status/handoff.sh`, `lib/tidy.sh`, `bin/kit-metrics`,
  `lib/slots/brief.sh` and `lib/slots/surface.sh`. Read, not reproduced.
- `DIFF_CMD` inherits the workspace's repo list on stdin (`lib/verify/diff.sh`). A command that reads stdin would drop the
  remaining repos from the change report. Read, not reproduced; 0.8.3 has it too.
- `diff_render` (`lib/verify/diff.sh`) ignores a file list it can't read back. A whole `agent-verify diff` fails earlier, at
  the same list, so no report is lost today.
- Step labels, `full`'s attention lines and warnings print a workspace repo's name as it is, control bytes included.
- Bytes 0x80 to 0x9f aren't escaped (R12 stops at 0x7f), and some terminals act on them.

By design:
- Lines that stack modules write, and dependency lines, aren't escaped. Neither is a backtick or other markdown in a name.
- `kit_list_repos` prints one repo a line, so a repo path that holds a newline isn't supported there: its changes can pass
  the Stop gate, as in 0.8.3.
- git's own error messages in the change list are now in English, because git runs in the C locale there.
- The pipeline status checks were run on bash 5.3 only; no older bash was available.
