# core-0-8-3: 0.8.3, the two Stop gate holes

Two kit issues that core-0-8-2 filed (B-142, B-141), and the release that ships them. A patch release: fixes only
(roadmap R2, repo D-8 A).

**Status:** approved by the user, 2026-12-17. Amended by the lead the same day, after the planner's check: the rows on
names and patterns that start with `-`, and R9's exceptions. R5 and R8 already required that fix. After review round 1:
R6's `xargs` clause, which R5 already required.

**Open decisions:** none.

**Already decided:**
- core-0-8-3 D-1 A (2026-12-17): 0.8.3 lands before v0.9.0, with a target of 2026-12-17.
- repo D-8 A, roadmap R2: a patch adds no adapter key and no command, and changes no default.
- AGENTS.md, Kit hooks: a broken rule refuses, it never allows. So a pattern that would leave out every file is refused,
  as B-142 proposes, rather than read as "leave out nothing".
- From release-0-6-0 to core-0-8-2: the tarball is built once, after the last review round; release notes list test
  files from the diff, checked again after every fix round.

## Context
**The problem.** The Stop hook lets an agent finish only when no source changed since the last passing verify. Two
faults make it say yes when it should say no:
- **B-142:** a `FINGERPRINT_EXCLUDE` that matches the empty string (an empty value, or a stray `|` as in `x|`) leaves out
  every file. The hook sees no changes and passes unverified work.
- **B-141:** in a UTF-8 locale, `grep` drops a file name that isn't valid UTF-8 from the verify fingerprint, so editing
  that file keeps the old stamp good. The same line also hides a failing `grep`.

**Current behaviour.** Probed on 0.8.2 (`ae0be48`) with the mocks and GNU grep 3.12, 2026-12-16:

| case | 0.8.2 does | expected |
|---|---|---|
| pattern empty, or `x\|`, unverified change, no stamp | the Stop hook exits 0 | it refuses |
| `\|x`, `(x\|)`, `x\|\|y`, `x*`, `x?`, `a{0}`, `^`, `$`, `.*`, `[[:space:]]*$` | the change list is empty | it refuses |
| untracked `a<0xFF>.ts` edited, UTF-8 locale | the same fingerprint | a new one |
| a file named `-e.ts` or `-c` at the repo's root | the fingerprint is the hash of no input, so after one verify every edit to any file passes the Stop hook | a new one per edit |
| pattern `-e.`, unverified change | read as an option: the change list is empty, and the Stop hook exits 0 | it's a pattern |
| pattern `(`, or a corrupt git index | the fingerprint is the hash of no input, exit 0 | no fingerprint |

In the last row the Stop hook already refuses, because its change list fails first. But `kit_stamp_write` writes that
hash as a passing stamp, and `hawthorne init` compares it with the one preflight recorded.

Only the badly named file drops out; the files around it stay in the fingerprint. The C locale isn't affected.

**The violated requirements:** core-0-8-2 R22 and R24 (the change list fails closed, and lists exactly the changed
files) hold for the change list, but not for the fingerprint it is compared with.

**Who it's for:** the user, who relies on "done" meaning verified, and every kit that syncs 0.8.3. The web kit installed
on this machine has a pattern that doesn't match the empty string, so B-142 doesn't reach it today.

**Why now:** v0.9.0's nights run under this gate.

## Requirements

### B-142 (K-23): a pattern that leaves out everything
- R1. IF `FINGERPRINT_EXCLUDE` matches the empty string, or isn't a valid extended regular expression, THEN
  `kit_changed_source` SHALL return 1 whenever anything changed, print no path, and say on stderr which of the two it is.
- R2. WHEN R1 applies in a checkout with a change and no exemption (a background task, the escape hatch) THE Stop hook
  SHALL exit 2, and its message SHALL name `FINGERPRINT_EXCLUDE` and `kit-info health`.
- R3. `kit-info health` SHALL print one `FAIL adapter` line for such a pattern, naming the key and the reason. So
  `tools/kit-install.sh`, which refuses on any `FAIL adapter` line, refuses before it writes anything.
- R4. WHEN nothing changed in the checkout THE Stop hook SHALL pass whatever the pattern is, as in 0.8.2.

### B-141 (K-22): the fingerprint covers every file, or there isn't one
- R5. THE fingerprint SHALL cover every tracked and untracked, not ignored, readable regular file that the pattern
  doesn't exclude, whatever bytes its name holds and whatever the locale.
- R6. IF the pattern is refused under R1, `git ls-files` fails, `grep` exits above 1, or `xargs` exits with anything but
  0 or 123 (a file that can't be read), in any repo of the checkout,
  THEN `kit_fingerprint` and `kit_scope_fingerprint` SHALL print nothing on stdout and return non-zero. Otherwise they
  SHALL print one line of 64 hex digits and return 0.
- R7. WHEN there is no fingerprint (R6):
  (a) no stamp, trusted or not, is written, and no stamp matches;
  (b) `agent-verify fast` and `full` FAIL in a kit-enabled checkout;
  (c) `hawthorne preflight` FAILs and leaves no `preflight-ok`;
  (d) `hawthorne init` refuses, even if `preflight-ok`'s first line is empty;
  (e) `kit-status --check` doesn't say "on this exact tree", even if the stamp file is empty.
- [PROPERTY] R8. For generated file names (invalid UTF-8, control bytes after an invalid byte, spaces, quotes,
  backslashes, tabs, newlines, accents, leading dashes), in both mocks and in the C and a UTF-8 locale: changing the
  content of any file that `kit_changed_source` lists SHALL change the fingerprint, and the fingerprint SHALL be the
  same in both locales.
- [PROPERTY] R9. For a checkout whose file names are valid UTF-8 and none of whose root-level names starts with `-`, with
  a pattern that is valid, ASCII, doesn't start with `-` and doesn't match the empty string, the fingerprint SHALL equal
  0.8.2's, so an existing stamp stays good after the upgrade. One exception: a pattern that counts characters (`.`, a
  bracket, a class) over non-ASCII names, where 0.8.2 gave one value per locale. R8's single value wins.
- [PROPERTY] R10. For every generated pattern that matches the empty string, with or without a stamp, a checkout that
  has a change SHALL NOT get past the Stop hook, R2's exemptions aside.

### Release (REL-0.8.3)
- R11. VERSION SHALL be `0.8.3`, and CHANGELOG.md's first `## ` heading `## 0.8.3 (<date>)`, the release commit's UTC
  date. The entry says it is a patch (no adapter key, command, flag or default), has one bullet per entry with its B-id
  and row, "Tests:" with the files `git diff --name-only v0.8.2 HEAD -- tests/` shows, and **Known limits**: 0.8.2's that
  still hold, and those under "Out of scope" here.
- R12. MIGRATION.md SHALL gain `## 0.8.2 to 0.8.3`:
  - the sync and reinstall steps;
  - a kit whose pattern matches the empty string is now refused by the installer, agent-verify and the Stop hook; how to
    check for it, and how to fix it (delete the stray `|`, or delete the line to get the default);
  - a checkout that holds a badly named file, or one whose root-level name starts with `-`, needs one new verify run;
  - the fingerprint now matches the pattern byte by byte, as the change list has done since 0.8.2, so a pattern with
    non-ASCII characters, or one that counts characters over non-ASCII names, can need one new verify run;
  - whether a run prepared under 0.8.2 must be approved again, checked against `hw_approval_hash` and the diff.
- R13. ADAPTER.md's `FINGERPRINT_EXCLUDE` row SHALL say the pattern must not match the empty string.
- [PROPERTY] R14. `KA_KEYS`, every key's default and `KA_FUNCTIONS` SHALL equal v0.8.2's.
- R15. The branch SHALL get a review with the second opinion before release-check. This is gate code, so a fix round gets
  its own review, and its brief forbids changes beyond the findings it names.
- R16. Only after the last review round, `tools/release-check.sh` SHALL print `release-check: PASS 0.8.3`, and
  `tools/make-release.sh` SHALL build the tarball and its `.sha256` once.
- [PROPERTY] R17. Nothing syncs the release into a kit, runs `tools/kit-install.sh` for real, tags, pushes, merges,
  opens a PR or publishes.

### Every task
- R18. Existing test files and fixtures stay unchanged; new cases go in new files, mode 100755, `shellcheck -x -S style`
  clean from the repo root, with no run of twelve digits. Nothing kit-specific and no person's name. `agent-verify full`
  PASSes on the branch's head.

## What changes, and what must not
Changes: `lib/common.sh`, `lib/kit-common.sh`, a comment in `lib/verify/evidence.sh` (T1); `lib/hawthorne/run.sh`,
`lib/status/check.sh`, `bin/kit-info`, `ADAPTER.md` (T2); two new `tests/test-*-0-8-3.sh` files; `VERSION`,
`CHANGELOG.md`, `MIGRATION.md`, the roadmap and the backlog.
Must not change: `lib/adapter.sh`, every file in `hooks/`, the guards, the installer, agents and skills (so no locked
render sum moves), any existing test file, fixture or mock, and any kit. The user has no locked edit to make.

## Out of scope
- A pattern that excludes every real path without matching the empty string, such as `.`. It can't be told from a
  deliberate one without guessing at paths; the documented way to turn the gate off is an empty `VERIFY_STAMP`. A known
  limit.
- A file that can't be read (mode 000) is still left out of the fingerprint (probed). Failing on it would stop verify in
  any checkout that holds one. T4 files it.
- A workspace whose repo list comes back empty still gets the hash of no input (read, not reproduced). T4 files it.
- B-143 and B-144 (other readers of git's paths), B-145 (the change list's copy of the control-byte fault) and B-146.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, D-1 answered | none |
| M2 | release-check PASS 0.8.3 and the tarball built | 2026-12-17 |

M2's target is D-1 A. The user gave no date for M1.
