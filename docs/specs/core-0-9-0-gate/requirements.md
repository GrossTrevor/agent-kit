# core-0-9-0-gate: the Stop gate follow-ups

Stage S7 of the campaign `docs/specs/core-0-9-0/campaign.md`: backlog B-159, B-161, B-162, B-163 (the fingerprint and
the change list) and B-145, B-146 (how changed paths are read and printed). It depends on nothing and starts from main.

+1 review: every task changes what the Stop gate reads (`kit_fingerprint`, `kit_changed_source`) or prints. The
stage's fix round gets its own review before the merge (AGENTS.md, campaign.md S7).

Decisions, in `decisions.md` (decided by the user at the 2026-12-22 check-in, when the spec was approved):
- D-1 A: `kc_repos` returns 0 whenever it finishes, so a non-zero status means a failed list (B-159, R1, R2).
- D-2 A: while noglob is set, `kc_repos`' glob branch returns 1, because globs it can't expand are a failed list (R2).
- D-3 A: the change report's "Changed files" list is escaped too (R12), with one locked edit the user makes on the
  stage branch before `moab prep` (plan.md, Locked edits needed).

## Context

The verify stamp holds `kit_fingerprint`'s hash of the source tree, and the Stop hook (`hooks/kit-require-verify.sh`)
blocks an agent's stop while `kit_changed_source` lists a change and the stamp doesn't match. 0.8.2 made the change
list read git's paths exactly, and 0.8.3 made the fingerprint cover every file or print nothing. Their reviews left
six entries, each in a release's Known limits:

- **B-159.** In a workspace, `kit_fingerprint` (`lib/common.sh:465-473`) reads the repo list through `done < <(kc_repos
  …)`, which hides a failure. An empty list hashes no input, a fixed value every later stamp check matches.
- **B-161.** The change list matches `FINGERPRINT_EXCLUDE` against a name whose newline is already written as `\n`
  (`kc_repo_changed`, `lib/kit-common.sh:103-117`). The fingerprint matches the raw name (`kc_repo_lines`,
  `lib/common.sh:451`). A kit pattern that can match a newline leaves a file out of one and not the other, so a stamp
  survives an edit (`x-a.b$`) or the gate passes with no verify at all (`x-a..b$`). Reproduced in 0.8.3's review r1.
- **B-162.** `kit_fingerprint` puts a workspace repo's directory name into a `sed` script (`lib/common.sh:471`). A name
  like `a|;d;#` runs as script and deletes that repo from the fingerprint, so its edits pass the gate. Reproduced in
  0.8.3's review r1.
- **B-163.** `kc_repo_lines` checks git, grep and xargs but not `regular_files_z` (`lib/common.sh:455-456`). A kill of
  that filter alone still prints a fingerprint. Reproduced in 0.8.3's review r2 by injecting the kill.
- **B-145.** In a UTF-8 locale, bash's `read` drops a control byte after an invalid UTF-8 byte, so `kc_changed_paths`
  and `kc_nul_paths` (`lib/kit-common.sh:60-95`) list such a name one byte short. 0.8.3 fixed this for the fingerprint
  only (`local -x LC_ALL=C`, `lib/common.sh:448`).
- **B-146.** Since 0.8.2, the Stop hook's "Changed (first 5)" lines and the change report print names as they are, apart
  from a newline. A control byte (an escape sequence among them) reaches the terminal and the report.

The users are the agents the Stop gate holds to verify, and the user, who relies on a stamp meaning that exact tree
passed.

## Requirements

### The fingerprint (B-159, B-162, B-163)

- R1. IF, in a workspace, `kc_repos` exits non-zero or lists no repo THEN `kit_fingerprint` SHALL print nothing and
  return 1, as it does for a failing git since 0.8.3. Every caller then has no fingerprint: verify FAILs with its
  existing message, the stamp is neither written nor matched, and Hawthorne's preflight check reports it.
- R2. THE `kc_repos` SHALL return 0 whenever it finishes listing, whatever its last glob test found (D-1 A), and SHALL
  list exactly what it lists today. IF noglob is set THEN its glob branch SHALL return 1 (D-2 A).
- R3. IF `regular_files_z` exits with a status above 1 THEN `kc_repo_lines` SHALL fail, so there is no fingerprint. Status
  1 (the last path isn't a regular file) stays normal.
- R4. THE `kit_fingerprint` SHALL add each workspace repo's directory name to its lines without passing the name to `sed`,
  `awk -v`, a regex or any other interpreter as code, and under the C locale.
- R5. [PROPERTY] For any workspace repo directory name a filesystem allows, `a|;d;#`, `a\1`, `a&b` and `a/b|c` among
  them, an edit to any source file in that repo SHALL change the fingerprint.
- R6. [PROPERTY] For any tree, and any repo directory names holding none of `|`, `\`, `&` (the bytes 0.8.3's `sed`
  script treats specially), the fingerprint SHALL be byte-identical to 0.8.3's, on both mock kits. No existing stamp
  moves.

### The change list (B-161, B-145)

- R7. THE change list (`kc_repo_changed`, so `kit_changed_source`) and the fingerprint (`kc_repo_lines`) SHALL apply
  `FINGERPRINT_EXCLUDE` through one shared function, to the raw name, read NUL-separated, under the C locale. The list
  SHALL write a newline as `\n` only after the match.
- R8. [PROPERTY] For any valid `FINGERPRINT_EXCLUDE`, the newline-matching `x-a.b$` and `x-a..b$` and a class like
  `x-a[^z]b$` among them, and any name, a changed file SHALL be left out of the change list exactly when an edit to it
  leaves the fingerprint unchanged. This holds on both mock kits.
- R9. [PROPERTY] For every name without a newline, `kit_changed_source`'s output (order included) and `kc_changed_paths`'
  SHALL be byte-identical to 0.8.3's.
- R10. THE `kc_changed_paths` and `kc_nul_paths` SHALL read git's output under the C locale, so in a UTF-8 locale they list
  every name whole, B-145's trigger (a UTF-8 lead byte, `\x01`, then a later control byte) included.
- R11. [PROPERTY] After any call to `kc_changed_paths`, `kc_nul_paths`, `kc_repo_changed`, `kit_changed_source` or
  `kit_fingerprint`, the caller's `LC_ALL` SHALL be as it was: unset stays unset, and a value stays that value.

### What's printed (B-146)

- R12. WHEN the Stop hook or `agent-verify diff` (the terminal output and `change-report.md`) prints a changed or removed
  file's name THE kit SHALL write each byte 0x01 to 0x1f and 0x7f as `\x` and two lowercase hex digits. The `\n` the list
  already holds for a newline prints as it is.
- R13. [PROPERTY] Escaping SHALL happen only where a name is printed. Every list that is matched (the exclude, risk
  paths, vendored paths, protected tests, packages, the stamp) SHALL see the exact name, and for names without such a byte
  the printed text SHALL be byte-identical to 0.8.3's.

### Compatibility, tests and docs

- R14. [PROPERTY] Every locked test SHALL pass unchanged. `kit_changed_source` SHALL keep calling `kc_repo_changed <repo>
  <cfgroot>`, and `agent-verify diff` SHALL keep calling `diff_collect`. The locked `tests/test-changed-paths-0-8-2.sh`
  R23 puts 0.8.1's copies of those two functions back into a copy of the core and compares.
- R15. THE stage SHALL add no adapter key and change no `agents/*.md` or `skills/*/SKILL.md` source, render sum, locked
  fixture or locked test.
- R16. Each entry's case SHALL be reproduced by a new test file, shown red on main and green on the stage branch, on
  both mock kits (`tests/mocks/web`, `tests/mocks/workspace`) where the case applies to both.
- R17. `release-notes.md` SHALL list each behaviour change: an empty workspace now has no fingerprint (verify FAILs in
  it), `kc_repos`' status, the escaped names a reader of the Stop hook or the change report now sees, and the six
  entries closed.

## What changes

- `lib/common.sh`: `kc_repos` (R2), `regular_files_z`'s status check in `kc_repo_lines` (R3), `kit_fingerprint` (R1, R4),
  and the shared exclude function (R7).
- `lib/kit-common.sh`: `kc_nul_paths`, `kc_changed_paths`, `kc_repo_changed` (R7, R10), and the print escape (R12).
- `hooks/kit-require-verify.sh` (the "Changed (first 5)" lines) and `lib/verify/diff.sh` (where names are put into
  the report), R12.
- The spec's `release-notes.md`.
- Must not change: what `kit_changed_source` and `kc_changed_paths` return for any name without a newline, the stamp
  format, the gate's decisions apart from R1's no-fingerprint case, `kit-guard-bash.sh`, `kit-guard-tests.sh`,
  `policy.sh`, any adapter key, skill or agent source.

## Out of scope

- A backtick or other markdown in a name, in the change report. Only control bytes are escaped.
- Names that stack modules print in their own "Needs attention" lines.
- B-115's structural rework of the guard's raw-text fallback. It's a different file.
- A workspace repo listed by `kit_list_repos` whose path has a newline: `kc_repos` is line-based. Backlog, if it matters.

## Milestones

Dates proposed from the campaign's forecast (one stage a night, S6 waiting on its merge). Change them at approval.

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned on main | 2026-12-22 |
| M2 | S7 merged on main after its review | 2026-12-24 |
