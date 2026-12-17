# core-0-8-3: plan

Two Stop gate fixes (K-22: B-141, K-23: B-142) and release 0.8.3: one spec, one ship branch `ship/core-0-8-3`, four
tasks in a chain. A patch: no adapter key, command, flag, default, hook file or installer change.
Inputs: requirements.md (R1-R18, M1, M2), design.md, tasks.md (T1-T4), decisions.md (D-1 A). Every decision in the
`repo` log is decided. Line numbers are those of `2531c94`, whose code is v0.8.2's.

## Open questions

None. Nothing here needs a production action: the push, the PR, the merge, the tag and the sync are the user's (R17).

## Needs attention

1. **The design misses a worse form of B-141: a root-level file whose name starts with `-`.** `kc_repo_lines` hands it
   to `sha256sum` as an option. Reproduced on 0.8.2 with the web mock, 2026-12-17:
   - `-e.ts` or `-c` at a repo's root: `sha256sum` refuses its whole batch, so in a small repo the fingerprint is the
     hash of no input. `agent-verify fast` PASSes and stamps it, and no later edit to any file changes it.
   - `--help`: the same effect, with a different constant. `-` and `--`: only that file is missed.

   R5 and R8 (which names leading dashes) already require the fix, so it's in T1: `regular_files_z` prints such a name
   as `./<name>`. `sha256sum --` isn't enough, because `-` alone still means stdin. Tried in a scratch copy: all five
   names are then seen.
2. **R9 can't hold for those checkouts.** 0.8.2's value there is the faulty one, so R5 wins. The plan reads R9 as "and no
   root-level name starts with `-`", and MIGRATION says such a checkout needs one new verify run. The lead should put
   that clause in R9, and the `./` rule in design.md, before T1 starts.
3. **The change list needs `-e` too.** The design adds it only to the fingerprint's `grep`. In `kc_repo_changed`
   (`lib/kit-common.sh:110`) the pattern `-e.` is read as the option `-e` with the pattern `.`: every path is left out
   and the Stop hook exits 0 (reproduced). `--help` and `-V` also empty the list. `kc_exclude_ok` calls all three
   usable, so only `-e` there closes it. Same file, same task.
4. **T1 alone opens the hole T2 closes.** After T1, "no fingerprint" is an empty string, and three comparisons take
   empty for equal (Reader check). The branch isn't reviewed, and no release check runs, until T2 is merged.
5. **`VERSION`'s date is UTC** (R11) and this machine is on Pacific time: take it from `date -u +%F` at the commit.
6. **+1 review for a fix round** (R15). The fix round's brief forbids changes beyond the findings it names.

## Reader check: who could take "no output" for a match

Searched `lib/`, `bin/`, `hooks/`, `tools/`, `templates/` for the five functions, the stamp functions and `preflight-ok`.
design.md's table is complete. Nothing in `lib/moab/`, `tools/`, `templates/` or `bin/` reads a fingerprint directly.

**Would be fooled; T2 fixes each:**

| where | how |
|---|---|
| `lib/hawthorne/run.sh:285` | preflight writes an empty first line into `preflight-ok` and says PASS |
| `lib/hawthorne/run.sh:440` | init: `"" == ""` when that line is empty |
| `lib/status/check.sh:243` | an empty stamp file equals no fingerprint, so the "source changed" mismatch isn't reported |
| `lib/status/check.sh:291` | the same, and it says "on this exact tree" |

**Safe, no change:**
- They need 64 hex digits: `lib/kit-common.sh:151` (`kit_stamp_write`), `:162`-`:165` (`kit_stamp_ok`), `:187`
  (`kit_trusted_stamp_write`), `lib/verify/evidence.sh:103`, `lib/verify/diff.sh:67`, `hooks/kit-record-verify.sh:77`.
  So `lib/hawthorne/run.sh:265` (`kit_stamp_ok`) and `lib/verify/modes.sh:19` (`kit_stamp_write`) are safe too.
- They test `kit_changed_source`'s exit status: `hooks/kit-require-verify.sh:54`, `:55`, `lib/verify/evidence.sh:91`,
  `lib/verify/graph.sh:57`, `:84`, `lib/verify/workspace.sh:52`, `:84`, and its own loop at `lib/kit-common.sh:121`.
- `deps_fingerprint` (`lib/stacks/js.sh`) is another function, about installed dependencies.

## Locked-file check

No locked test, fixture or mock changes, and the user has no edit to make.
- No key is added, so `kit-info-defaults.tsv`, `kit-info-full.tsv` and `keys-0.2.3.tsv` stay. Their two patterns
  (the default, and `^(\.agent/|notes/)`) don't match the empty string, so health prints no new line for them.
- No test reads ADAPTER.md's `FINGERPRINT_EXCLUDE` row (`:89`). The tests that read ADAPTER.md check other sections
  (Approved config, Notifier, "Install, tools and enable"). Change only the row's last cell.
- `tests/test-kit-common.sh` pins three fingerprints as literal hashes. They pass with T1's approach, the two additions
  above included (run in a scratch copy).
- No agent or skill source changes, so no render sum moves.

## Defaults taken (so nobody asks)

- *Size of T2:* M here, S in tasks.md, because sizes count the new tests, as core-0-8-2's did.
- *`^$`* is refused, as design.md says, though it leaves out nothing.
- *Wording with no fingerprint:* `check.sh` keeps its present lines ("source has changed since", "source changed since
  the last passing"). `kc_exclude_ok`'s reason is already on stderr. `init` keeps its present refusal.
- *A workspace repo whose directory name breaks the `sed` prefix* (one holding `|`, or a backslash and a digit): 0.8.2
  silently left that repo out; now there is no fingerprint, so verify FAILs. That is the safe side of R6. T3 lists it
  under Known limits.
- *`kc_repos` lists repos in the locale's order* (reproduced: `B a` in C, `a B` in en_US.UTF-8), so a workspace with
  mixed-case repo names has one fingerprint per locale. It can only refuse, never pass, and fixing it would move
  existing stamps (R9). T3 lists it, T4 files it, and R8's generator varies file names only.
- *No e2e task:* `kit-info slots e2e` gives the kit's Playwright slot, for UI journeys and HTTP endpoints. This spec
  changes shell libraries; the new tests drive the real commands and hook on scratch repos.
- *No formal model* (design.md).

## How the tasks run

- One package; `agent-verify paths` shows no package graph. `agent-verify fast` takes about 15 minutes, so a task's
  verify is the named test files. The lead runs `fast` after T2's merge and `full` on T3's head, in the background, one
  at a time, never beside release-check. The lead's `agent-verify` is the installed release, so only the new tests
  exercise this code.
- Tests first, inside each id: the test-writer commits only the new test file, `test(Tn): …`. The implementer runs `git
  merge --ff-only <its branch>`, writes only the code files and commits `feat(Tn): …`. A wrong committed test is fixed in
  another new file. T2's test-writer starts from a ship branch that holds T1.
- A task that needs a file it doesn't own stops and reports it.
- **Every new test file** (R18): mode 100755 before its first commit; `shellcheck -x -S style` clean from the repo root;
  no run of twelve digits; `tests/test-clean.sh` passes. It sources `tests/lib.sh`, calls the core by path (`$CORE/…`),
  works under `$WORK`, unsets the adapter keys it sets, and needs no git history of this repo. Odd names are written as
  `$'\xff'` escapes, never raw bytes. Capture first, then grep.
- **Property tests** (R8-R10) use a fixed seed, print it, and print the failing case. They list generated cases from an
  array or a NUL-separated file, and fail if zero cases ran.
- Commit named paths only, never `-A` or `.`, and commit before reporting.

## Tasks

### T1: The fingerprint covers every file or isn't printed (K-22, K-23)
- verify: `bash tests/test-fingerprint-0-8-3.sh && bash tests/test-kit-common.sh && bash tests/test-kit-stop-gate.sh && bash tests/test-kit-stamp-trusted.sh && bash tests/test-stamp-record.sh && bash tests/test-verify-stamp.sh && bash tests/test-verify-gate.sh && bash tests/test-verify-changed-fail.sh && bash tests/test-verify-workspace.sh && bash tests/test-changed-paths-0-8-2.sh && bash tests/test-core-0-8-2-review-r1.sh`
- goal: `kc_exclude_ok`, the change list's refusal, and a fingerprint that covers every file or isn't printed
- requirements: R1, R2, R4, R5, R6, R7a, R7b, R8, R9, R10, R18
- size: M (code ~40 lines; the test ~250)
- milestones: M2
- deps: none
- owns: `tests/test-fingerprint-0-8-3.sh` (new, test-writer); `lib/common.sh`, `lib/kit-common.sh` and the comment at
  `lib/verify/evidence.sh:101` (implementer)
- risk: high. Every stamp, the Stop hook and `agent-verify` go through these functions, and a fault here fails open.
- **Red before the change** (both mocks unless a case says otherwise; the workspace mock needs a copy with
  `VERIFY_STAMP` set, as `tests/test-kit-stop-gate.sh` makes):
  - R1: each pattern in requirements.md's table, and the empty value, with a change: `kit_changed_source` returns 1 with
    no stdout, and stderr says "matches the empty string". `(` already returns 1; only its reason is red. A change only
    under `docs/` refuses as well.
  - R2: the hook exits 2 for each; the message names `FINGERPRINT_EXCLUDE` and `kit-info health`. For `(`, only the
    `FINGERPRINT_EXCLUDE` part is red.
  - The pattern `-e.` with a change to `plain.ts`: the change list holds it, and the hook exits 2 (Needs attention 3).
  - R5: in a UTF-8 locale, editing an untracked and a tracked `a<0xFF>.ts`, and a name with a control byte after the
    invalid one, gives a new fingerprint. In both locales, with each of `-e.ts`, `-c`, `--help`, `-` and `--` at the
    root: editing that file, and editing `plain.ts` beside it, each give a new one (for `-` and `--`, only the first
    is red).
  - R6: no stdout and non-zero, from `kit_fingerprint` and `kit_scope_fingerprint`, for a pattern matching the empty
    string, for `(`, a corrupt index, and a `grep` stub on PATH that exits 2 only when given `-z`. In the workspace, the
    fault sits in the second repo only, then in the first only.
  - R6, the good side: one line of 64 hex digits and exit 0 from a caller with `pipefail` set, when the last path listed
    is a link to `/dev/null`, and when it is a mode-000 file (skip that one as root, and say so).
  - R7a: with no fingerprint, `kit_stamp_write` and `kit_trusted_stamp_write` return 1 and leave no file; `kit_stamp_ok`
    returns 1 against a stamp holding the hash of no input (compute it; that is what 0.8.2 wrote) and an empty one.
  - R7b: `agent-verify fast` FAILs and leaves no stamp with `x|`, changed and clean, and with `(`, clean. Run `full` for
    one of them.
  - R8 [PROPERTY] and R10 [PROPERTY]. R10 runs each generated pattern with no stamp, with 0.8.2's hash-of-no-input
    stamp, and with the stamp 0.8.2's formula gives for this tree.
- **Regression pins, green already:**
  - R4: nothing changed, every pattern above: the hook exits 0, with and without a stamp.
  - R9 [PROPERTY], its exceptions left out: the test holds 0.8.2's formula as its own function (as `test-kit-common.sh` writes the documented
    one), so it needs no git history. The generator leaves out root-level names that start with `-`.
  - R7b with `(` and a change, and with a corrupt index: `fast` FAILs at "changed files". R2's two exemptions still exit
    0 with a bad pattern. `^$` with a change and no stamp already exits 2; with a matching stamp it's red.
  - A name with an embedded newline (`a.md\nb.ts`, `x\ndocs/y.ts`) is covered: `grep -z` anchors only at the name's ends.
- **Traps:**
  - `local -x LC_ALL=C` covers all of `kc_repo_lines`, `read` included, and the function only runs in a pipeline's
    subshell. Keep it so, or the caller's locale changes.
  - Read `PIPESTATUS` in the very next command. Don't put `pipefail` inside `kc_repo_lines`: `regular_files_z` returns 1
    when the last path isn't a regular file, and `xargs` exits 123 for an unreadable one. Both are allowed.
  - `kc_exclude_ok` goes after `kc_repo_changed`'s "nothing changed" return (R4) and before its `grep`.
  - Prefix `./` only to names starting with `-`; on every name it would move every stamp (R9).
  - The reason goes to stderr, without the pattern or a file name. `grep`'s own error is silenced in `kc_exclude_ok`
    only; git's stays visible (`tests/test-verify-changed-fail.sh`).
  - R8's generator: no pair of names that differ only by a real newline against a literal `\n`, since the change list
    prints both alike. Iterate over the generated names, not the list's lines: B-145 can drop a control byte there.
    Generate no name the default pattern leaves out, and none git ignores.
  - Use C and the UTF-8 locale `locale -a` shows, as `tests/test-changed-paths-0-8-2.sh:36`-`:40` does. With none, it
    prints that the UTF-8 cases are NOT RUN, and the task's report says so.

### T2: The callers, the health line and the key's row (K-22, K-23)
- verify: `bash tests/test-fingerprint-callers-0-8-3.sh && bash tests/test-contract.sh && bash tests/test-kit-info.sh && bash tests/test-hawthorne-preflight-stamp.sh && bash tests/test-hawthorne-init-ship-plan-0-8-1.sh && bash tests/test-install-mocks.sh && bash tests/test-hawthorne-specs-untracked.sh && bash tests/test-kit-common.sh && bash tests/test-verify-workspace.sh`
- goal: preflight, init and `kit-status --check` never take "no fingerprint" for a match; health FAILs the pattern
- requirements: R3, R7c, R7d, R7e, R13, R18
- size: M (code ~15 lines; the test ~170)
- milestones: M2
- deps: T1
- owns: `tests/test-fingerprint-callers-0-8-3.sh` (new, test-writer); `lib/hawthorne/run.sh` (preflight and init),
  `lib/status/check.sh`, `bin/kit-info` (`cmd_health`), `ADAPTER.md` (`:89`) (implementer)
- risk: medium. Small edits, but they close a hole T1 opens.
- The last three locked tests are added to tasks.md's list. The first pins "no `preflight-ok` after a failed preflight";
  the other two pin `check.sh`'s "on this exact tree".
- **Red before the change, on a branch that holds T1:**
  - R3: `kit-info health` prints exactly one `FAIL adapter` line naming the key and the reason, for an empty value, `x|`
    and `(`. `tools/kit-install.sh`, under the scratch `HOME` of `tests/lib.sh`, refuses such a kit, and the scratch
    `HOME` is unchanged.
  - R7c: preflight with a verify that passes and a bad pattern prints a `bad` line and `preflight: FAIL`, exits 1, and
    removes a `preflight-ok` left from before.
  - R7d: init with a bad pattern and a `preflight-ok` whose first line is empty, then the slug: refused.
  - R7e: `kit-status --check` with a bad pattern and an empty stamp, and one holding only a newline: no "on this exact
    tree". On `ship/<slug>` in a phase `check_verify` looks at (`check.sh:237`-`:244`), it reports the mismatch.
  - R13: ADAPTER.md's row says the pattern must not match the empty string.
- **Regression pins, green already:** the default pattern and both mocks give no new health line; preflight then init
  passes on a good tree; a good stamp still reads "on this exact tree"; init refuses an empty first line on a good tree.
- **Traps:**
  - `KIT_HEX64` lives in `lib/kit-common.sh`, which `kit-status` never loads and `hawthorne` loads only in its stamp
    branch. Under `set -u` it would abort there. Test for a non-empty fingerprint instead; R6 guarantees the rest.
  - Preflight computes the fingerprint after the verify step, which may write files, and before `bad` is tested.
  - `hline FAIL adapter "$(kc_exclude_ok … 2>&1)"` alone prints an empty line for a good pattern: test the status.
  - `(` must not print `grep`'s own message as a second line.

### T3: REL-0.8.3
- verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh && bash tests/test-clean.sh`
- goal: the release files, the review, release-check, and the tarball built once
- requirements: R11, R12, R14, R15, R16, R17, R18
- size: S
- milestones: M2
- deps: T1, T2
- owns: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, `docs/specs/roadmap-1-0/tasks.md`
- risk: medium. The order matters: release files, `full` PASS, review, any fix round and its own review, release-check
  in the background (`release-check: PASS 0.8.3`), then `tools/make-release.sh` once.
- Beyond R11 and R12's text:
  - CHANGELOG's B-141 bullet covers names that start with `-`, and B-142's covers a pattern that starts with `-`. 0.8.2's
    known limit about names that aren't valid UTF-8 is fixed, so it isn't carried over. New known limits: those in "Out
    of scope", and the two workspace ones in "Defaults taken".
  - MIGRATION: a checkout with a root-level name starting with `-` needs one new verify run.
  - MIGRATION, approvals: a run approved under 0.8.2 should stay approved. `hw_approval_hash`
    (`lib/hawthorne/overlay.sh:364`) covers the overlay and the run file's scope and limits, and no task here touches
    either. Confirm with `git diff --stat v0.8.2 HEAD -- lib/hawthorne/overlay.sh templates/` (expect: nothing).
  - R14: `git diff v0.8.2 HEAD -- lib/adapter.sh` prints nothing.
  - "Tests:" comes from `git diff --name-only v0.8.2 HEAD -- tests/`, run again after every fix round.
  - The reviewer writes to the main checkout's absolute `.agent/review/` path; line 1 is `approve`, `fix-needed` or
    `spec-question`.
  - Push, PR, merge, tag and sync go to the user as copy-ready steps.

### T4: The backlog, by the lead on main after the user merges
- verify: `kit-status backlog list --status all`
- goal: B-141 and B-142 `done "core 0.8.3, core-0-8-3"`, and the entries below filed
- requirements: none (the follow-ups "Out of scope" names)
- size: S
- milestones: none
- deps: T3
- owns: `docs/specs/backlog.md`, through `kit-status backlog` only
- risk: low
- File: an unreadable file is left out of the fingerprint; a workspace with an empty repo list gets the hash of no input;
  the workspace repo order by locale ("Defaults taken"); and any review finding left open.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2 | The fingerprint covers every file or isn't printed, and a pattern matching the empty string is refused (K-22, K-23) |
| T2 | M | T1 | M2 | Preflight, init and kit-status --check never match on no fingerprint; the health line; ADAPTER.md's row (K-22, K-23) |
| T3 | S | T1,T2 | M2 | Release 0.8.3: VERSION, CHANGELOG, MIGRATION, ticks, review, release-check, tarball |
| T4 | S | T3 | - | The backlog: B-141 and B-142 done and the follow-ups filed, by the lead on main after the merge |

M2's critical path is T1 → T2 → T3. M1 is met. T4 is on no milestone's path.

```mermaid
graph TD
  T1["T1 fingerprint and pattern (M)"] --> T2["T2 callers, health, docs (M)"]
  T1 --> T3["T3 release, review, tarball (S; +1 review)"]
  T2 --> T3
  T3 --> T4["T4 backlog (S; lead, after merge)"]
```
