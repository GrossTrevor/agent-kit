# core-0-9-0-gate: plan

Stage S7 of the campaign core-0-9-0: the Stop gate follow-ups (B-159, B-161, B-162, B-163, B-145, B-146). One spec, one
stage branch from main, four tasks in one chain, run as one Hawthorne night (10 hours), one foreground task at a time.
Inputs: requirements.md (R1-R17, M1, M2), design.md, tasks.md (T1-T4), decisions.md (D-1, D-2 and D-3 decided A), campaign.md (S7's exit
criteria, Scope limits, Delegation). Line numbers are main's at `95c157e` (S1 to S5 merged). S6 is finished on
`ship/core-0-9-0-s6-core-0-9-0-notify` and unmerged; it touches none of S7's files, and none of its new tests reads
what S7 changes (checked below), so the two stages merge in either order.

## Open questions

None. The locked-test recount below found two, filed as D-2 and D-3 and decided by the user at the 2026-12-22 check-in:
- D-2 A: `kc_repos`' glob branch returns 1 while noglob is set (globs it can't expand are a failed list); D-1 A holds
  everywhere else. No locked edit.
- D-3 A: the change report's "Changed files" list escapes control bytes too (R12 as written). One locked edit, the
  user's, on the S7 stage branch before `moab prep` (Locked edits needed, item 2). `tests/test-verify-diff-paths-0-8-2.sh`
  is red there (2 assertions at :129) until T3 merges, and the lead expects it.

## Needs attention

1. **Locked edits: design.md's "none expected" is refuted, narrowly.** The recount (below) ran 247 test files that drive
   the gate, `agent-verify`, the changed functions or a status-sensitive `kc_repos` caller. They ran on a scratch copy of
   `95c157e` with stand-in T1, T2 and T3. 246 pass; the one failure is `test-hawthorne-fold-review-r5.sh:278` (D-2). A
   second break appears only if T3 escapes the report's "Changed files" list (D-3). With D-2 A and D-3 B, the night
   needs no locked edit. With D-2 B or D-3 A, the edits are under "Locked edits needed", each tested.
2. **The order is T1 → T2 → T3 → T4, as tasks.md has it.** T1 and T2 share `lib/common.sh`, and T2 and T3 share
   `lib/kit-common.sh`. If D-3 is A, `tests/test-verify-diff-paths-0-8-2.sh` is red on the stage branch from prep until
   T3 merges: exactly the two R18 assertions at :129. The lead reads that file in `fast` after T1 and T2 as expected,
   and nothing else as expected.
3. **Spec points the plan settles under "Defaults taken"** (none needs the user):
   - R9 against R10: 0.8.3's `kc_changed_paths` drops a byte from B-145's trigger names in a UTF-8 locale. R10 fixes
     that on purpose, so R9's byte-identity is tested in C for every name without a newline, and in UTF-8 for names
     without B-145's trigger (an invalid UTF-8 byte followed by a control byte).
   - R13's "exact name" is what each matcher sees on 0.8.3: the list entry, with a newline written `\n`. T3 changes
     only what is printed.
   - design.md leaves two choices to the planner: the escape goes in `diff_collect` and `diff_untested` (where `attn`,
     `removed` and the untested lines are built), and `kc_changed_paths` reads its own diff records (see T2).
4. **Constraints from locked tests that design.md doesn't name** (each one would turn a locked test red; they're in the
   task briefs):
   - with nothing changed, `kit_changed_source` succeeds whatever the pattern is: `kc_exclude_ok` runs only when the
     list has a record (`test-fingerprint-0-8-3.sh:172-185`, its R4);
   - `kc_repo_changed`'s final `sort -u` stays in the caller's locale (`test-changed-paths-0-8-2.sh` R23 compares
     with 0.8.1 in a UTF-8 locale over names like `f1.js`/`f10.js`, whose order differs from C);
   - the exclude runs through `grep` found on PATH, with `-z` before `-e` (the stubs at `test-fingerprint-0-8-3.sh:270`
     and `test-core-0-8-2-review-r1.sh:310`);
   - `lib/kit-common.sh` keeps exactly one line holding `kc_repo_changed() {`, and `lib/verify/diff.sh` exactly one
     holding `diff_collect() {` (no `xdiff_collect() {` either: `grep -cF`). 0.8.1's `diff_collect` must still work in
     the copy, so diff_render reads no variable that only the new `diff_collect` sets (`test-changed-paths-0-8-2.sh:436-445`).
5. **A behaviour change for users (R1, R17):** a workspace with no repo cloned yet now has no fingerprint. `agent-verify
   fast` and `full` FAIL there (at "record untested items", `lib/verify/evidence.sh:103`), and Hawthorne preflight
   refuses. The Stop gate still passes it while nothing changed. No locked test builds such a workspace (the batch).
6. **A likely review finding the spec leaves out:** `kit_changed_source` still reads `kc_repos` through `done < <(…)`
   (`lib/kit-common.sh:126`), so a killed repo list there gives an empty change list, and the gate passes. That's the
   same class as B-159, on the list's side. design.md says `kit_changed_source` "stays as it is". If the review
   confirms it, the fix is a tightening the campaign's Delegation lets the lead make (capture `kc_repos` with
   `|| return 1`, and keep the `kc_repo_changed "$r" "$root"` call, R14), with a test in a new file. Otherwise it goes
   to Known limits.
7. **No e2e task.** `kit-info slots e2e` gives the kit's Playwright slot, which covers UI journeys and HTTP endpoints. This
   spec changes a hook, shell libraries and a report, and no user journey. The new tests drive the hook and
   `agent-verify` by path on scratch copies of both mocks.
8. **`agent-verify fast` takes about 15 minutes here, and `full` longer** (S4 measured 27-28). Start each in the background and
   wait for its notification. Never run two at once, or beside another test run. The lead runs `fast` after each merge
   and `full` once per reviewed head. Tasks run in worktrees, where `full` doesn't run. I didn't run `agent-verify paths`
   (the lead's brief); this is one package with no package graph.
9. **Tonight's `agent-verify`, `kit-status` and `hawthorne` on PATH are the installed 0.8.3.** The night's own gate and
   stamps use 0.8.3's fingerprint, so S7's code is exercised only by its tests, which call `$CORE/…` by path.
10. **The review** goes at `.agent/review/ship/core-0-9-0-s7-core-0-9-0-gate.md` (the stage branch's name), written to
    the main checkout's absolute path. Every task is +1 review, so each fix round is reviewed again before the merge.
    Budget four rounds (S5 took six, S6 two).
11. **The exit criteria map to tasks** as follows:
    - "every core-0-9-0-gate task is done, and `tests/run.sh` passes on the stage branch with shellcheck run": T1-T4,
      then the lead's `fast` (check that its shellcheck line isn't "NOT RUN").
    - "no fingerprint for an empty or failed repo list (B-159) or a killed filter (B-163)", "a repo name like `a|;d;#`
      stays in the fingerprint (B-162)": T1's test. "the change list and fingerprint agree on a newline-matching pattern
      (B-161)": T2's test.
    - "for ordinary names the fingerprint is byte-identical to 0.8.3's on both mock kits": T1's R6 and T2's R9 (against
      0.8.3's text, embedded), plus the locked pins `test-kit-common.sh:69-71`.
    - "no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user
      made it": no task owns one. The only candidates are the user's D-2 B and D-3 A edits.
    - `release-notes.md`, and the review with the Codex second opinion: T4, then the lead.
12. **Time** (an estimate, from S5's 6.3-6.5 h for four M tasks and six rounds, and S6's run): three code tasks at about
    45 to 70 minutes each (the property tests dominate), about 3 hours; T4 about 30 minutes; three to five review rounds
    at 30 to 40 minutes, 1.5 to 3.5 hours; the lead's `full` runs, about 30 minutes each, 1 to 2 hours. That's about 6
    to 9 hours, inside the 10-hour budget. If it runs short, the night ends with T4's notes and an open finding rather
    than an unreviewed fix.

## Locked tests (the recount, against every test file on `95c157e`)

**Method.** Every tracked `tests/*.sh` (412) was searched for `kc_repos`, `kit_fingerprint`, `kc_repo_lines`,
`kc_changed_paths`, `kc_nul_paths`, `kc_repo_changed`, `kit_changed_source`, `kit_scope_fingerprint`,
`kc_repo_fingerprint`, the stamp functions, `regular_files_z`, `kc_exclude_ok`, `kc_grep_v`, the Stop hook,
`agent-verify`, `Changed (first`, `change-report`, `noglob`, and the commands that fail on `kc_repos`' status (fold,
tidy, plan-pins, `--check`, handoff, `specs-ignored`, `kit-info repos`). That gave 247 files. They ran on a scratch copy
of `95c157e` (`git archive`, no history) with stand-ins written to design.md:
- T1: `return 0` at the end of `kc_repos`; `kit_fingerprint` captures the list, refuses on a failure or an empty one,
  and prefixes in a bash read loop under C; `ps[2] <= 1`.
- T2: `kc_exclude_z`; `kc_changed_paths -z` (C locale, reading both git commands itself); `kc_nul_paths` under C;
  `kc_repo_changed` through a filter that checks the pattern only when a record arrives; the final `sort -u` in the
  caller's locale.
- T3: `kc_print_path` in the hook, and in the risk, vendored, removed and untested lines.

**Result:** 246 pass. The one failure is `tests/test-hawthorne-fold-review-r5.sh:278` (D-2), which passes on HEAD.
Separately, on a copy that also escapes "Changed files":
`tests/test-verify-diff-paths-0-8-2.sh:129` fails twice (D-3), and the other 34 tests that read the report or run
`agent-verify diff` all pass there (34 of 34, with the edit to :122 applied). Both answers to D-2 were run: A (noglob check) gives fold r5 158/158,
`test-hawthorne-guard-r2-0-6-2.sh`, `test-kit-common.sh` and `test-contract.sh` green; B's edit passes on HEAD and on
the stand-in. S6's six new test files (on its branch) build workspaces with repos and call none of the changed functions.

| file:line | what it pins | task | locked edit needed |
|---|---|---|---|
| `test-changed-paths-0-8-2.sh:436-445` (R23 `put_back`) | 0.8.1's `kc_repo_changed` and `diff_collect` appended to a copy of the core; `grep -cF "<fn>() {"` must be 1, and `declare -f` must match | T2, T3 | no, while each definition line stays unique and named as today (Needs attention 4) |
| `test-changed-paths-0-8-2.sh:459-505` (R23) | `kit_changed_source`, the change report and the gate's exit and message equal 0.8.1's, plain names, in a UTF-8 locale | T2, T3 | no: plain names have no control byte, and the final `sort -u` stays in the caller's locale. Passes with the stand-ins |
| `test-changed-paths-0-8-2.sh:120-158, 159-170` (R18) | real names, `\n` for a newline, in C and UTF-8; excludes and the regular-file filter on the real name | T2 | no. GNU grep 3.12 (the scripts' grep) doesn't anchor `^`/`$` at a newline inside a `-z` record, so the default pattern excludes no name here, raw or escaped |
| `test-changed-paths-0-8-2.sh:224-243` | the gate's message names `-n`, `new\nline.js` and `caf\xe9.js` as `  - <name>` | T3 | no: none has a byte 0x01-0x1f or 0x7f, and the escape keeps `\xe9` (C locale) |
| `test-changed-paths-0-8-2.sh:245-284` (R22) | git failing in status or diff, before or after printing: exit 1, git's error shown, the gate refuses | T2 | no, while each git read keeps its exit sentinel |
| `test-changed-paths-0-8-2.sh:286-342` (R24) | generated names (newline, `\n`, tab, accent, `->`, dashes) listed exactly | T2 | no: no generated name can match the default pattern (no `m`/`o` piece), raw or escaped |
| `test-fingerprint-0-8-3.sh:172-185` (R4) | a bad pattern with nothing changed: the list succeeds and prints nothing | T2 | no, while `kc_exclude_ok` runs only when a record arrives |
| `test-fingerprint-0-8-3.sh:187-222` (R1, R2) | a bad pattern with a change: exit 1, nothing on stdout, the reason on stderr; the gate names the key | T2 | no, while nothing reaches stdout on failure (capture, then print) |
| `test-fingerprint-0-8-3.sh:224-262` (R5) | `a.md\nb.ts` and `x\ndocs/y.ts` are in the fingerprint under the default pattern | T2 | no: same grep behaviour as R18 |
| `test-fingerprint-0-8-3.sh:263-320, 345-350` (R6) | a `grep` stub that fails when given `-z` before `-e` and its input holds a name; git ls-files failing; a corrupt index, with and without pipefail; the caller's `$-`, `SHELLOPTS` and `LC_ALL` unchanged | T1, T2 | no, while the exclude is `grep -zEv -e` on PATH, `kit_fingerprint` sets pipefail itself, and no option or locale leaks |
| `test-fingerprint-0-8-3.sh:321-337` (R6 good side) | a last path that's a link to /dev/null, or unreadable: one line, 0.8.2's value | T1 | no: `regular_files_z`'s 1 stays normal (R3) |
| `test-fingerprint-0-8-3.sh:353-376` (R7a), `:377-399` (R7b) | no fingerprint: no stamp, no match; `fast`/`full` FAIL; the control workspace (src/a, src/b) PASSes | T1 | no: its workspaces have two repos |
| `test-fingerprint-0-8-3.sh:413-462` (R8) | `kit_changed_source` lists every generated name (C) and every edit moves the fingerprint | T2 | no: no piece can make the default pattern match |
| `test-fingerprint-0-8-3.sh:463-497` (R9) | `kit_fingerprint` equals 0.8.2's formula (`sed "s|  |  $r/|"` for `src/a`, `src/b`); a 0.8.2 stamp still passes the gate | T1, T2 | no: the bash prefix is byte-identical for those names (passes with the stand-ins) |
| `test-fingerprint-callers-0-8-3.sh` (all) | preflight, init, `--check` and health with no fingerprint; workspace of `src/pkga`, `src/pkgb` | T1 | no |
| `test-core-0-8-3-review-r1.sh` | xargs' statuses other than 0 and 123 give no fingerprint, in one repo of a workspace too | T1, T2 | no, while `ps[3]` stays xargs' status: if a stage is added, the indexes are recounted |
| `test-core-0-8-2-review-r1.sh:340-375` (F6) | a grep stub that fails when an argument holds the pattern: the list, the gate and `diff` fail, and the stub was asked | T2, T3 | no: `kc_exclude_ok` (grep from PATH) still runs first on a non-empty list, and diff.sh's `kc_grep_v` calls stay |
| `test-kit-common.sh:69-71, 83-97` | the fingerprint pins (repo, workspace, `^lib/`); `kc_repos` lists `src/a`, `src/b`, not `src/notrepo` (last, a plain directory), output only | T1, T2 | no: the pins are 0.8.3's values (R6) |
| `test-kit-common.sh:118-122`, `test-kit-hooks-health.sh:52-75` | R39: no `$(ka_get`, `$(ka_list`, `< <(ka_get` or piped `ka_get` in the hooks, `lib/kit-common.sh`, or any `lib/common.sh` function they reach; R41: `ka_call` only for three functions; `kc_repos` still reachable from the hooks | T1-T3 | no, a constraint: new helpers read keys with `ka_val` only |
| `test-kit-stop-gate.sh:89, 228-240, 296, 321-361`, `test-kit-stop-gate-lead-verify-0-8-1.sh:97` | the message's `Changed (first 5):` line, at most five `  - ` lines, plain names, workspace prefixes | T3 | no |
| `test-verify-diff-paths-0-8-2.sh:122, 129` | "Changed files" holds the raw tab of `migrations/ta<TAB>b.ts` | T3 | **only under D-3 A**: edit 2 below |
| `test-verify-diff-paths-0-8-2.sh:130-131, 140-151` | the risk line `migrations/new\nline.ts`, the vendored accent line, deleted tests by real name | T3 | no: no control byte in those names |
| `test-verify-diff.sh`, `test-verify-attention*.sh` | tabs and ESC in dependency lines and stack modules' own attention lines, not in file names | T3 | no: those lines aren't escaped (out of scope) |
| `test-verify-changed-fail.sh` | git failing at "changed files" fails `fast` | T2 | no |
| `test-hawthorne-fold-review-r5.sh:275-278` | workspace fold under noglob: exit 2, "can't list the repos", nothing changed | T1 | **D-2**: none under A; edit 1 below under B |
| `test-hawthorne-guard-r2-0-6-2.sh` (noglob) | the guard's repo list under noglob | T1 | no: `policy.sh:736` ignores the status (`|| true`) |
| `test-contract.sh:211-216`, `test-kit-info.sh:184-189` | `kit-info repos` with a plain directory last: output only, no exit check | T1 | no |
| `test-enable-personal.sh:112`, `test-kit-health-precommit.sh:621, 703` | copies of old code (a pinned 0.5.0 enable script, health's text) that mention `kc_repos`' status | T1 | no: nothing compares them with the live files |
| tidy, plan-pins, `--check`, handoff, metrics, workspace verify tests (`test-kit-info-tidy*.sh`, `test-plan-pins*.sh`, `test-status-check-workspace*.sh`, `test-status-handoff.sh`, `test-metrics-*.sh`, `test-verify-workspace*.sh`) | callers that fail, or don't, on `kc_repos`' status | T1 | no: none builds a workspace whose last glob match is a plain directory and asserts a failure |
| `tests/fixtures/*`, `tests/mocks/*`, render sums | (nothing S7 changes is pinned there: no adapter key, no skill or agent source) | - | no (R15) |

## Locked edits needed (the user's, on the S7 stage branch, before `moab prep`; only for the answers that need them)

1. **D-2 B only.** `tests/test-hawthorne-fold-review-r5.sh:278`, from:
   ```
         has "$L: because it can't list the repos" "can't list the repos"
   ```
   to:
   ```
         has "$L: because it can't list the repos" "can't list the repos|no repos to fold in"
   ```
   Passes on HEAD and with the stand-in T1 (158/158 each). Under D-2 A, no edit.
2. **D-3 A only.** `tests/test-verify-diff-paths-0-8-2.sh:122`, the second element of `want=(…)`, from
   `$'- migrations/ta\tb.ts'` to `'- migrations/ta\x09b.ts'` (the rest of the line unchanged). Red on HEAD (2
   assertions at :129) until T3 merges; green with the stand-in T3 that escapes the list. Under D-3 B, no edit.

With D-2 A and D-3 B there is nothing to edit.

## Defaults taken (so nobody asks)

- *Sizes count the new tests*, as S1 to S6 did, so T3 is M (tasks.md says S: its code is about 30 lines, its test
  about 200).
- *T1, `kc_repos`* (R2, D-1 A): `return 0` after the glob loop. Under D-2 A, also `[[ $- != *f* ]] || return 1` before
  that loop, glob branch only, with a comment citing D-2. The `kit_list_repos` branch is unchanged.
- *T1, `kit_fingerprint`* (R1, R4): `kc_fp_repos=$(kc_repos "$main") || return 1`, then `[[ -n "$kc_fp_repos" ]] ||
  return 1`. The loop reads the captured list through a here-string. Each repo's lines go through a helper that
  prints `${l%%  *}`, two spaces, the name, `/`, then `${l#*  }`, in a `while IFS= read -r` loop under `local -x
  LC_ALL=C`. That is 0.8.3's `s|  |  name/|` split at the first two spaces, so the output is byte-identical. There's
  no `sed`, no `awk -v` and no regex on the name. pipefail inside the `$( )` and the per-repo `|| exit 1` stay. It
  still calls `kc_repos`, `kc_repo_lines` and `regular_files_z` by those names, because T1's test injects faults by
  name.
- *T1, `kc_repo_lines`* (R3): `(( ps[0] == 0 && ps[1] <= 1 && ps[2] <= 1 && (ps[3] == 0 || ps[3] == 123) ))`, and the
  comment above it names `regular_files_z`'s 1.
- *T1, comments* (D-1 A): the comments describing the old status, at `lib/verify/ratchet.sh:132-133`,
  `lib/verify/workspace.sh:80-81`, `lib/hawthorne/policy.sh:735` and `tools/kit-enable.sh:63`, say instead that a
  non-zero status is a failed list, and their `|| true` stays. That's comment text only, never code, in those four
  files.
- *T2, the shared exclude* (R7): `kc_exclude_z() { local kc_xz_r=0; LC_ALL=C grep -zEv -e "$1" || kc_xz_r=$?; ((
  kc_xz_r <= 1 )); }` in `lib/common.sh`. `kc_repo_lines` calls it where the inline grep was, and `ps[1]` becomes
  `ps[1] == 0` (the function returns 0 or 1, never grep's 1). `kc_exclude_ok` is unchanged and still runs first.
- *T2, one reader per git command*: `kc_changed_paths <repo> [-z] [--files] [<base>]` reads both of its git commands
  itself (status, and the `diff --name-only -z --no-renames <base>...HEAD`), each with its exit sentinel, into a bash
  array of raw records (prefixed name). It prints only at the end, on success. With `-z` it prints them
  NUL-terminated through `sort -zu`; without it, each with `\n` for a newline through `sort -u`, both under the
  function's `local -x LC_ALL=C`. That's today's line form, byte for byte. `kc_nul_paths` keeps diff.sh's two
  `--diff-filter=D` reads only and gains `local -x LC_ALL=C` (R10), with no other change.
- *T2, `kc_repo_changed`* (R7, R9, R14): keeps its name, arguments and base logic. The list is `all=$( set -o pipefail;
  kc_changed_paths "$root" -z "${args[@]}" | <filter> "$ex" ) || return 1`, then `[[ -z "$all" ]] || printf '%s\n'
  "$all" | sort -u`: the same final sort, in the caller's locale. The filter, a new prefixed helper, reads the first
  NUL record. With none, it returns 0 and prints nothing, without checking the pattern (0.8.3's R4). Otherwise it runs
  `kc_exclude_ok`, then feeds the first record and the rest through `kc_exclude_z`. It writes each surviving record
  with `\n` for a newline, under C, and checks every stage's status. No temp file; nothing is printed on failure.
  `kit_changed_source` is untouched.
- *T3, the print function* (R12, R13): `kc_print_path` in `lib/kit-common.sh` reads names one per line on stdin, under
  `local -x LC_ALL=C`. It writes each line as is when it has no byte 0x01-0x1f or 0x7f; otherwise it writes each such
  byte as `\x` and two lowercase hex digits. A list entry never holds a raw newline (it's already `\n`), so lines are
  names. It never touches a backslash or a byte above 0x7f. The hook becomes `head -n 5 <<<"$changed" | kc_print_path |
  sed 's/^/  - /'`.
- *T3, the report*: in `diff_collect`, the risk and vendored `attn` lines and the `removed` lines print
  `$(kc_print_path <<<"$f")`; in `diff_untested`, the item line prints through it. `risk_label`, `kit_vendored` and
  `kit_protected_test` still get `$f` as today. Under D-3 A, `diff_render`'s "Changed files" list (`:230`) prints
  through it too, computed in `diff_render` from `$files` (no new variable). Stack modules' own lines and dependency
  lines are left alone (out of scope).
- *No formal model* (design.md).

## How the tasks run

- One package. A task's verify is its named test files run with `bash` from the repo root, plus the whole shellcheck
  list. The lead runs `agent-verify fast` in the background after each merge into the stage branch, and `full` once
  per reviewed head.
- **Order: T1 → T2 → T3 → T4, one at a time.** Each task starts from a stage branch holding every task before it. A
  task edits only what it owns; one that needs another file stops and reports it.
- Inside each id, tests come first. The test-writer commits only its new test file, `test(Tn): …`, red where the plan
  says so, after proving it green on a throwaway prototype of the change. The implementer runs `git merge --ff-only
  <the test-writer's branch>`, changes only what it owns, and commits `feat(Tn): …` (T4: `docs(T4): …`). Only the
  implementer's branch merges into the stage branch. Each agent commits before it reports. A wrong committed test is
  fixed in another new file, never edited (AGENTS.md, D-1, R45). Fix-round tests go in new files named
  `tests/test-gate-review-r<N>-0-9-0.sh` (free on HEAD).
- **For every agent's brief** (tasks.md, S6's journal, AGENTS.md Traps):
  - Before a new test file's first commit: mode 100755 (`git ls-files -s`), `shellcheck -x -S style <file>` clean from
    the repo root (0.11: SC2329, SC2154 for `printf -v` names), no run of twelve digits (write `touch -d @<epoch>`), no
    email outside `@example.(invalid|com|org)`, and `bash tests/test-clean.sh` passes. The test guard locks the file
    after that commit, and `tests/run.sh` fails on info notes too.
  - Prefix every new local and helper in `lib/common.sh` and `lib/kit-common.sh` (`kc_fp_`, `kc_xz_`, `kc_cp_`,
    `kc_pp_`…), because shellcheck reads a sourced lib as part of each file that sources it, and SC2153 fires there.
    Run the whole `tests/run.sh` shellcheck list from the repo root, not only your own files:
    `{ ls bin/*; ls lib/*.sh lib/*/*.sh hooks/*.sh tests/*.sh tools/*.sh tests/mocks/*/kit/*.sh 2>/dev/null; } | sort -u | xargs shellcheck -x -S style`
  - Don't run `agent-verify`; the lead runs it after the merge. Call `code <name> <want>` with two arguments. Show each
    new check red on main (the test-writer names in its report which cases were red and which were green already).
    Edit only with the file tools; write probes that name an env file or the user's Moab verbs to a file, never on a
    Bash line.
  - Every new test sources `tests/lib.sh`, sets `WORK=$(cd "$WORK" && pwd -P)` and `GIT_CEILING_DIRECTORIES="$WORK"`,
    and unsets `VERIFY_STAMP VERIFY_STAMP_TRUSTED FINGERPRINT_EXCLUDE AGENT_SKIP_VERIFY_GATE AGENT_VERIFY_SKIP SKIP
    RISK_PATHS VENDORED_PATHS DIFF_CMD HAWTHORNE_RUN LC_CTYPE GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE`. It calls the core
    by path (`$CORE/lib/…`, `$CORE/hooks/…`, `$CORE/bin/…`) on copies of both mocks' kits under `$WORK`, and needs no
    git history. It compares bytes with `LC_ALL=C` and runs the code under test in C and in a UTF-8 locale (`locale -a`;
    "NOT RUN" when there's none, and when the file system refuses a non-UTF-8 name). It captures output before grepping,
    and gives each refusal a passing nearest neighbour. Property cases use a fixed, printed seed (`SEED=<n>` reruns)
    and fail when fewer than 100 cases ran. Keep each new file under about 3 minutes.
  - **The 0.8.3 text is embedded, never read from git** (tests/run.sh also runs inside a kit's vendored core). Each
    function S7 changes is byte-identical at `95c157e` to its text in the 0.8.3 release (`git diff v0.8.3 95c157e` touches
    only `kit_test_edits_allowed` in those files), so the test-writer copies it from main's file into a quoted
    heredoc. As `test-changed-paths-0-8-2.sh:345-445` does, the test then appends it to a copy of the core's lib
    file (the last definition wins) and checks `declare -f` there equals the heredoc's, stopping with `exit 2` when it
    doesn't. Don't also require the name to be defined once (a later task may add a helper).

## Tasks

### T1: The fingerprint covers every repo, or isn't printed (+1 review)
- goal: `kc_repos` returns 0 when it finishes (D-1 A; D-2), and `kit_fingerprint` refuses a failed or empty repo
  list and a killed `regular_files_z`, and adds repo names without an interpreter
- requirements: R1, R2, R3, R4, R5, R6 (R11 for `kit_fingerprint`)
- size: M (code ~40 lines; the test ~280)
- milestones: M2
- deps: none
- owns:
  - test-writer: `tests/test-fingerprint-repos-0-9-0.sh` (new)
  - implementer: `lib/common.sh` (`kc_repos` at `:405-421`, `kc_repo_lines` at `:445-457`, `kit_fingerprint` at
    `:465-474`, one new prefixed helper next to it); the comment lines only of `lib/verify/ratchet.sh:132-133`,
    `lib/verify/workspace.sh:80-81`, `lib/hawthorne/policy.sh:735` and `tools/kit-enable.sh:63`
- verify: `bash tests/test-fingerprint-repos-0-9-0.sh && bash tests/test-fingerprint-0-8-3.sh && bash tests/test-fingerprint-callers-0-8-3.sh && bash tests/test-kit-common.sh && bash tests/test-core-0-8-3-review-r1.sh && bash tests/test-hawthorne-fold-review-r5.sh && bash tests/test-kit-hooks-health.sh && bash tests/test-clean.sh`, then in a background loop every `tests/test-stamp*.sh`, `tests/test-kit-info-tidy*.sh`, `tests/test-plan-pins*.sh`, `tests/test-status-check-workspace*.sh`, `tests/test-status-handoff.sh`, `tests/test-verify-workspace*.sh`, `tests/test-contract.sh`, `tests/test-kit-info.sh` and `tests/test-hawthorne-guard-r2-0-6-2.sh`, and the shellcheck list. No build needed.
- risk: high. The fingerprint is what a stamp means; a wrong value moves every stamp (R6), and a hole lets unverified
  work past the gate. `kc_repos`' status feeds tidy, plan-pins, `--check`, handoff, fold and `specs-ignored`.
- **Red before the change** (both mocks where it applies; workspace cases on copies of the workspace mock's kit with
  `VERIFY_STAMP=.agent/verify-stamp`):
  - R1, empty: a workspace with no `src/`, an empty `src/`, and only a plain directory under it. `kit_fingerprint`
    and `kit_scope_fingerprint` print nothing and exit non-zero; `kit_stamp_write` fails and writes nothing; a stamp
    holding the hash of no input (what 0.8.3 stamped there) doesn't match (`kit_stamp_ok` 1); `agent-verify fast`
    exits 1 with `VERIFY fast: FAIL` and no stamp; `hawthorne preflight` doesn't pass and leaves no preflight-ok. The
    Stop hook still exits 0 there with nothing changed (green already, pinned).
  - R1, failed: after sourcing the libraries, the test redefines `kc_repos` to print one real repo and `return 3`, and
    to print one then `kill -KILL "$BASHPID"`. `kit_fingerprint` prints nothing and fails in both.
  - R2: with a plain directory sorting last (`src/zz`), a glob matching nothing, and the `kit_list_repos` branch, the
    exit is 0 and the list equals 0.8.3's `kc_repos` (embedded). In repo mode it's the one repo. `kit-info tidy` and
    `kit-info tidy --script` in a workspace with `src/zz` exit 0, without "couldn't list the kit's repos". Under D-2 A,
    `set -f` gives exit 1 and nothing listed; under D-2 B, exit 0 and nothing listed. Either way there's no
    fingerprint.
  - R3: `regular_files_z` redefined to pass its first record, then `kill -KILL "$BASHPID"` (and a twin that exits 2).
    `kit_fingerprint`, `kc_repo_fingerprint` and `kit_scope_fingerprint` print nothing and fail, in the web repo and in
    one repo of a workspace only. The twin that ends with 1 (last path a link to /dev/null) still prints 0.8.3's value.
  - R5 [PROPERTY]: workspace repos whose directory names include `a|;d;#`, `a\1`, `a&b`, `-x`, two spaces, a tab,
    `\x01`, `\xe9\x01\x01` (B-145's trigger, when the file system allows it), plus at least 100 names generated from
    pieces `| ; d # \ & 1 a space tab - \xe9 \x01` (no newline: out of scope). Also `a/b|c` as a nested repo (a kit
    copy with `WORKSPACE_REPOS=src/*/*` added). For each, an edit to a source file in that repo moves
    `kit_fingerprint`, in C and in a UTF-8 caller locale, and the value is the same in both.
  - R11 (kit_fingerprint's part): with the caller's `LC_ALL` unset, `C`, and a UTF-8 locale, `${LC_ALL-unset}`, `$-`
    and `SHELLOPTS` are as before, and `${#ACC}` is still 1 (UTF-8) or 2 (C, unset), so the locale itself is back.
- **Green already, pinned:** R6 [PROPERTY]. At least 100 generated workspace and web trees (names without `|`, `\`, `&`
  or a newline, accents, tabs, invalid UTF-8, dashes; repo directory names from the same pieces; the default pattern and
  generated ones). `kit_fingerprint` and `kit_scope_fingerprint` equal those of a copy of the core with 0.8.3's
  `kc_repos`, `regular_files_z`, `kc_exclude_ok`, `kc_repo_lines`, `kc_repo_fingerprint` and `kit_fingerprint`
  (`lib/common.sh:405-421, 429, 432-444, 445-474` on main) put back, in C and UTF-8.
- **Traps:** Needs attention 4; the defaults above. `kit_fingerprint` must still fail without the caller's pipefail
  (`test-fingerprint-0-8-3.sh:314`).

### T2: One exclude, raw names, the C locale (+1 review)
- goal: the change list and the fingerprint apply `FINGERPRINT_EXCLUDE` through one function to the raw NUL-separated
  name under C, and `kc_changed_paths` and `kc_nul_paths` read git's output under C
- requirements: R7, R8, R9, R10, R11, R14 (the `kc_repo_changed` part)
- size: M (code ~70 lines; the test ~300)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-changed-exclude-0-9-0.sh` (new)
  - implementer: `lib/common.sh` (`kc_exclude_z` next to `kc_exclude_ok`; `kc_repo_lines`' grep stage and `ps[1]`);
    `lib/kit-common.sh` (`kc_nul_paths` at `:60-68`, `kc_changed_paths` at `:73-96`, `kc_repo_changed` at `:103-115`,
    one new prefixed filter helper, and the comments above them)
- verify: `bash tests/test-changed-exclude-0-9-0.sh && bash tests/test-fingerprint-repos-0-9-0.sh && bash tests/test-changed-paths-0-8-2.sh && bash tests/test-fingerprint-0-8-3.sh && bash tests/test-core-0-8-2-review-r1.sh && bash tests/test-core-0-8-3-review-r1.sh && bash tests/test-clean.sh`, then in a background loop `tests/test-fingerprint-callers-0-8-3.sh`, every `tests/test-kit-stop-gate*.sh`, `tests/test-verify-changed-fail.sh`, every `tests/test-verify-diff*.sh`, `tests/test-kit-common.sh` and `tests/test-kit-hooks-health.sh`, and the shellcheck list
- risk: high. The change list decides whether the gate asks for verify at all; a list that drops a file lets work past
  the gate, and a changed order changes the gate's message (R9, R23).
- **Red before the change** (both mocks; patterns set in copies of the mocks' kits):
  - R7/B-161: a changed file `x-a<newline>b`. With `x-a.b$`, it's absent from `kit_changed_source` and an edit leaves
    the fingerprint unchanged. With `x-a..b$`, it's listed (as `x-a\nb`), an edit moves the fingerprint, and end to end
    the Stop hook blocks the stop (exit 2) where main lets it through with no verify. With `x-a[^z]b$`, it's absent
    from both.
  - R8 [PROPERTY]: at least 100 cases. Generated patterns (from fragments `.`, `..`, `[^/]`, `[^z]`, `[[:space:]]`,
    `[[:cntrl:]]`, `x-a`, `b$`, `^t/`, anchors and `|`; each passes `kc_exclude_ok`). Generated names (newline,
    literal `\n`, tab, `\x01`, accent, `\xe9`, dashes; two names never print alike). For every changed file: listed in
    `kit_changed_source` exactly when an edit to it moves `kit_fingerprint`. Run in C.
  - R10/B-145: untracked, committed (the diff read) and deleted names `d\xe9\x01\x01.ts` and `b\xff\x01.ts`, under
    `LC_ALL=<UTF-8>` and `LANG=<UTF-8>` alone. `kc_changed_paths` (with and without a base) lists them whole, and
    `kc_nul_paths`, read as diff.sh reads deletions, lists the deleted one whole.
  - R11: for `kc_changed_paths`, `kc_nul_paths`, `kc_repo_changed`, `kit_changed_source` and `kit_fingerprint`, with
    the caller's `LC_ALL` unset, `C`, and UTF-8: `${LC_ALL-unset}`, `$-` and `SHELLOPTS` unchanged, and `${#ACC}` as
    before (green already for the value on main; pinned).
- **Green already, pinned:** R9 [PROPERTY], at least 100 cases. Generated trees on both mocks with names without a
  newline: case and punctuation that sort differently in en_US (`B.js`, `a.js`, `_x`, `-y`, `f1.js`/`f10.js`), tabs,
  `\x01`, accents, `->`, spaces. Patterns: the default and generated ones that don't match the empty string, plus
  refused ones with and without a change. Stdout, stderr's presence and the exit of `kit_changed_source`, and of
  `kc_changed_paths` line form (with and without `--files` and a base), equal those of a copy of the core with 0.8.3's
  `kc_nul_paths`, `kc_changed_paths`, `kc_grep_v`, `kc_repo_changed` and `kit_changed_source` (`lib/kit-common.sh:56-130`
  on main) put back. Run in C for every such name, and in a UTF-8 locale for names without B-145's trigger (Needs
  attention 3).
- **Traps:** Needs attention 4. `kit_changed_source` keeps calling `kc_repo_changed <repo> <cfgroot>` and stays
  untouched (R14). On failure nothing reaches stdout. Bash variables can't hold NUL: never capture the `-z` stream into
  a variable, and use no temp file (AGENTS.md Traps).

### T3: Escape control bytes where names are printed (+1 review)
- goal: the Stop hook's "Changed (first 5)" lines and `agent-verify diff`'s lines write each byte 0x01-0x1f and 0x7f
  of a file name as `\xHH`, while every matcher still sees the exact name
- requirements: R12, R13
- size: M (code ~30 lines; the test ~220)
- milestones: M2
- deps: T2
- owns:
  - test-writer: `tests/test-path-print-0-9-0.sh` (new)
  - implementer: `lib/kit-common.sh` (`kc_print_path` only, beside `kc_grep_v`); `hooks/kit-require-verify.sh` (line 64
    only); `lib/verify/diff.sh` (`diff_untested` line 71, `diff_collect` lines 141, 143 and 195; under D-3 A also
    `diff_render` line 230)
- verify: `bash tests/test-path-print-0-9-0.sh && bash tests/test-changed-exclude-0-9-0.sh && bash tests/test-changed-paths-0-8-2.sh && bash tests/test-verify-diff-paths-0-8-2.sh && bash tests/test-verify-diff.sh && bash tests/test-core-0-8-2-review-r1.sh && bash tests/test-clean.sh`, then in a background loop every `tests/test-kit-stop-gate*.sh`, `tests/test-kit-hooks-health.sh`, `tests/test-verify-attention*.sh` and `tests/test-fingerprint-0-8-3.sh`, and the shellcheck list
- risk: medium. A hook every session runs at each stop; an escape in the wrong place would change what a matcher sees
  (R13) or the gate's message for plain names (R23).
- **Red before the change** (both mocks; the workspace's names are prefixed `src/a/`):
  - R12, the gate: new files named with `\x1b[31m`, `\x01`, a tab, `\x1f` and DEL. The message's `  - ` lines show
    `\x1b[31m`, `\x01`, `\x09`, `\x1f` and `\x7f` as text, lowercase, and stderr holds no byte 0x01-0x1f or 0x7f
    other than the newlines and the message's own tabs (none today). A file with a newline still shows `\n`. The exit
    is 2 before a stamp and 0 after `kit_stamp_write`, as on main.
  - R12, the report: with `VENDORED_PATHS=third_party`: `migrations/<name>.ts` (risk), `third_party/<name>.js`
    (vendored), a deleted protected `tests/<name>.test.ts` (removed), and the untested items an `agent-verify fast`
    without stack modules records. Each shows the escaped name in change-report.md and in the terminal summary lines,
    and the counts and level equal main's. Under D-3 A, the "Changed files" list is escaped too; under D-3 B the
    test pins it raw and says so in a comment naming D-3.
  - R13: `RISK_PATHS='ctl=[[:cntrl:]]'` labels a name with `\x01` "ctl" (the matcher saw the raw byte), and the line
    prints it escaped. `FINGERPRINT_EXCLUDE` with `[[:cntrl:]]` leaves such a file out of the gate's list (the gate
    passes); a protected test with a tab in its name is still found when deleted.
- **Green already, pinned:** R13 [PROPERTY]. At least 100 generated names without a byte 0x01-0x1f or 0x7f (accents,
  `\xe9`, backslashes, quotes, spaces, newlines printed `\n`, dashes). The gate's stderr and exit, and `agent-verify
  diff`'s output and report, equal those of a copy of the core with main's `hooks/kit-require-verify.sh` (72 lines,
  embedded whole) and 0.8.3's `diff_untested`, `diff_collect` and `diff_render` (`lib/verify/diff.sh:61-76, 129-208,
  210-232`) put back.
- **Traps:** Needs attention 4 (R23's `put_back` of `diff_collect`). The escape reads under C: in a UTF-8 locale
  bash's `read` and `sed` can drop or refuse bytes after an invalid one. The hook keeps R39 (no `$(ka_get`) and gains
  no `ka_call`.

### T4: Release notes, and the stage's review
- goal: `release-notes.md` covers the stage: CHANGELOG lines, MIGRATION text, the test files, D-1 to D-3, the closed
  entries and the known limits; then the review with the Codex second opinion, and each fix round reviewed again
- requirements: R14, R15, R16 (stated, from the lead's runs), R17
- size: M (docs ~100 lines)
- milestones: M2
- deps: T3 (and through it T1, T2)
- owns: `docs/specs/core-0-9-0-gate/release-notes.md` (new). No test-writer: it changes no code.
- verify: `bash tests/test-clean.sh && bash tests/test-release-files.sh`; then the lead runs `agent-verify fast` in the
  background (it runs `tests/run.sh` with shellcheck) and checks that its shellcheck line isn't "NOT RUN"
- risk: low. Docs only; S9 copies the notes into CHANGELOG.md.
- **Must hold:**
  - the format of `docs/specs/core-0-9-0-notify/release-notes.md` (on S6's branch) or
    `docs/specs/core-0-9-0-report/release-notes.md`; no edit to CHANGELOG.md or VERSION (S9's);
  - the test files from `git diff --name-only main HEAD -- tests/` on the stage branch, checked again after every fix
    round, with any locked edit listed as the user's (their commit on the stage branch, not the night's);
  - the behaviour changes (R17): a workspace with no repo has no fingerprint, so verify FAILs there and preflight
    refuses (Needs attention 5); `kc_repos` returns 0 when it finishes, plus D-2's noglob answer; the escaped names a
    reader of the Stop hook or the change report now sees, and where (D-3); the six entries closed (B-159, B-161,
    B-162, B-163, B-145, B-146, the last partly if D-3 is B);
  - known limits: `kit_changed_source`'s unchecked repo list (Needs attention 6), unless a fix round fixed it; under
    D-3 B, the "Changed files" list; stack modules' own lines; names with a newline in `kit_list_repos`' output; open
    review findings, since the lead can't file backlog entries (CLAUDE.local.md, 0.8.0).

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2 | Fingerprint refuses a failed or empty repo list and a killed filter, names added without sed (+1 review) |
| T2 | M | T1 | M2 | One exclude on raw names under C for the change list and the fingerprint (+1 review) |
| T3 | M | T2 | M2 | Escape control bytes where the gate and the change report print names (+1 review) |
| T4 | M | T3 | M2 | Release notes and the stage's review |

```mermaid
graph LR
  T1["T1 fingerprint (+1 review)"] --> T2["T2 one exclude, raw names (+1 review)"]
  T2 --> T3["T3 escaped names (+1 review)"]
  T3 --> T4["T4 release notes and review"]
```
