# core-0-9-0-locked: plan

Stage S3 of the campaign core-0-9-0: locked test edits a plan pins (B-136) and flagging a task that owns a locked file
(B-50). One spec, one stage branch (`ship/core-0-9-0-s3-core-0-9-0-locked`), five tasks. It runs unattended as one
Hawthorne night, one foreground task at a time.
Inputs: requirements.md (R1-R22 with R9a, M1, M2), design.md, tasks.md (T1-T5), decisions.md (D-1 B, decided),
campaign.md (S3's exit criteria, Scope limits, Delegation). Every decision in the `repo` log is decided. Line numbers
are main's at `cd3443b`, which holds S2 (core-0-9-0-approve, merged as `f7f6c15`); design.md's numbers still match it.

## Open questions

1. **R7 and R8 against three locked S2 assertions: D-2 (brief written, for the lead to file; the default below).**
   R7 writes `pinned.json` into the approved directory for every run, and R8 fails the supervisor's check without it.
   Three locked tests assert that a run's directory holds exactly `record.json settings.json`:
   `tests/test-hawthorne-approved-copy.sh:143` (`check_copy`, called after every start and resume in that file),
   `tests/test-hawthorne-approve-review-r1-0-9-0.sh:322` and `tests/test-hawthorne-approved-copy-sessions.sh:285`.
   None of their plans pins anything. As written, T3 turns all three red and parks.
   **Default (B):** `pinned.json` and `record.json`'s `pinned_sha` are written only when the run file's `.pinned`
   isn't empty. `hw_check_copy` requires both, and the sha to match, when the record names `pinned_sha`, and
   requires no `pinned.json` when it doesn't. The condition keys on the record, which the lead can't write, never
   on the run file. That is R5's rule ("nothing pinned is 0.8.3's") carried to the directory. With nothing pinned, the
   guard finds no `pinned.json` and unlocks nothing (R11), which is the same answer as `[]`. No locked edit is needed.
   **Option A** (R7 as written) needs the user's three edits today on the stage branch, each
   `"record.json settings.json"` → `"pinned.json record.json settings.json"`. They stay red from the edit until T3
   merges, so T1's verify (`tests/test-hawthorne-approved-copy.sh`) and the lead's `fast` runs after T1 and T2 fail in
   between, and they'd need excluding by hand.
   The brief is at `.agent/tmp/core-0-9-0-locked-pinned-json.md` (it passes `dec_lint`). File it on main before
   prep with `kit-status decision add core-0-9-0-locked --file <it> --by planner`, then `/decide core-0-9-0-locked`.
   Unanswered, the night takes B (campaign Delegation: "how a review finding that only tightens is fixed" doesn't
   cover it, so it's named here, and the lead records it with `hawthorne decide` as the recommended option).

Nothing here needs a production action. Pushes, PRs, merges and installs are the user's.

## Needs attention

1. **No locked edit tonight, under D-2's default (B).** The recount below found no other test, fixture or render sum
   that this spec turns red. If the user answers D-2 with A, the three edits in Open question 1 go on the stage branch
   today, before `moab prep`, in a commit `test(T3): locked edits for core-0-9-0-locked (the user's, D-2 A)`. T1's
   and T2's verify lines then drop `tests/test-hawthorne-approved-copy.sh` until T3 merges.
2. **Tonight's run uses the installed release (0.8.3), so the pinned table has no effect tonight.** The `hawthorne`,
   test guard and shell guard on PATH are 0.8.3's. S3's code is exercised only by its tests, and `.agent/allow-test-edits`
   still refuses `start` through the kit's `WEAKENED_FILES`, as it did before. This plan pins nothing, and has no
   pinned-edits section, which 0.8.3 wouldn't read. Any locked edit the night needs stays the user's, at a check-in.
   B-136's first real night is the first after 0.9.0 is installed. Until a check-in changes `agents/planner.md` (a
   pinned source), the lead writes a stage's table at prep (requirements.md, Out of scope).
3. **+1 review: T2 (the test guard) and T3's `hw_check_copy`, `hw_write_approved` and `hw_write_record`** (the
   supervisor's check before each session, and the files the guard trusts). The fix round of either gets its own review
   before the merge, and its brief forbids changes beyond the findings it names (AGENTS.md). Budget one more round
   (M2 on 2026-12-21). The review goes at `.agent/review/ship/core-0-9-0-s3-core-0-9-0-locked.md` (B-179), written
   to the main checkout's absolute path (CLAUDE.local.md, 0.8.0).
4. **`agent-verify fast` and `full` take 27-28 minutes.** Start each in the background and wait for it. Never run two at
   once, and never beside another test run (CLAUDE.local.md, 0.7.0: two at once slowed a 3 s control past its limit).
   `full` runs once per reviewed head. `tests/test-moab.sh` (in T3's verify) is the slowest single file.
5. **Known limits for T5's release notes.** None of these is fixed tonight, and each is outside what requirements.md
   lets change:
   - `hooks/kit-guard-bash.sh:567`'s snapshot message still tells the agent to have the user
     `touch .agent/allow-test-edits`, which a run now ignores (R9a; that file doesn't change).
   - `kit-info health` still WARNs when a kit's `WEAKENED_FILES` doesn't list the override (`bin/kit-info:216`, pinned
     by `tests/test-kit-hooks-health.sh:167`), though the core now refuses it itself (R16).
   - A workspace repo's own `.agent/allow-test-edits` isn't refused at prep: R15 reads the main checkout only. R9
     ignores it in a run.
   - R19's notes appear in a repo, and in a workspace with `CHECK_WORKSPACE_REPOS=on`. A default workspace gets none
     (Defaults).
   - A pinned file is open all night to every agent of the run.
   - A Bash `sed -i` on a locked test isn't seen by the test guard (requirements.md, Out of scope).
6. **The exit criteria map to tasks** as follows:
   - "`hawthorne start` no longer accepts the blanket flag": R16, T3.
   - "shown at prep": R4, T1.
   - "covered by the approval hash": R5, T1.
   - "unlocks only its files for that run": R10, T2.
   - "refusal cases for an unpinned file": R11, T2.
   - "and for a table edited after approval": R6 in T3, and the hash in T1.
   - `release-notes.md`: T5.
   - The review: the lead, after T5.

## Locked-file recount (every test file on `cd3443b`)

Searched every tracked file under `tests/` (420 files, `tests/lib.sh`, `tests/stub-claude.sh`, the mocks and
`tests/fixtures/*` included) for the following:
- every test that runs `hawthorne preflight`, `init` or `start` with `.agent/allow-test-edits` present;
- every test that compares an approval hash with a literal or recomputes it;
- every test that reads `record.json`'s fields or lists the approved directory;
- every test that runs the test guard, or the shell guard's snapshot rule, with `HAWTHORNE_APPROVED` set;
- every test that compares `hawthorne init`, `overlay` or `questions` output exactly;
- every test that compares `kit-status --check` output byte for byte, or counts its notes;
- every test that reads the text of the files T2 changes.

**The edits the night would need: three, all from R7 (Open question 1, D-2), and none under its default B:**

| locked test | line | today's expectation | the edit under D-2 A |
|---|---|---|---|
| `tests/test-hawthorne-approved-copy.sh` | 143 | `find "$DIR" -mindepth 1` lists `record.json settings.json` | `"pinned.json record.json settings.json"` |
| `tests/test-hawthorne-approve-review-r1-0-9-0.sh` | 322 | the same, after `resume --budget` | the same |
| `tests/test-hawthorne-approved-copy-sessions.sh` | 285 | the same, after the gate cases | the same |

**R5 holds, checked:** the planned jq (`+ (if ((.pinned // []) | length) > 0 then {pinned} else {} end)` inside
`hw_approval_hash_of`, `lib/hawthorne/overlay.sh:438-442`), run on the fixed files of
`tests/test-hawthorne-approved-copy.sh:367-372`, gives the following:
- the pinned literals: `HASH_RUN` `b5ccca37…`, `:373`, for `fixed-run` and `fixed-more`; `HASH_STAGE` `0a0fd2b7…`,
  `:374`, for `fixed-stage`;
- the same hashes with `.pinned` set to `[]` or `null`;
- a different hash with one row.

`jq -S` sorts the keys, so adding `{}` changes no byte.

**No edit, but each holds the implementer to something:**

| locked test | what it pins | the constraint |
|---|---|---|
| `test-hawthorne-approved-copy.sh:373-377`; `test-hawthorne-overlay-onfailure.sh:83-87` | the approval hash of fixed files; `overlay.sh` sourced with only `CORE_HOME`, `OVERLAY` and `RUN_JSON` set, under `set -u` | the new term reads only the run file. `hw_approval_hash_of` needs no `lib/plan-pins.sh` and no new variable. `overlay.sh` gains no top-level code: the gate sources it too (`hooks/hawthorne-gate.sh:85`) |
| `test-hawthorne-approved-copy.sh:133-137`, `test-hawthorne-approve-review-r1-0-9-0.sh:318-321`, `test-hawthorne-resume-budget-record.sh:178`, `:189` | `record.json`'s `approval`, `copy_sha`, `by` and `written_at`, each read on its own; no test reads the record's keys | `pinned_sha` is an added key; the four keep their names and values |
| `test-hawthorne-approve-review-r2-0-9-0.sh:207-213`, `test-hawthorne-approved-copy.sh:212-221` | a refused start or resume writes nothing under `approved/` | R6's check comes after `hw_check_approved` and before `hw_write_approved` in `cmd_start` (`session.sh:161-162`) and `cmd_resume` (after `:246`, before the copy block at `:250`) |
| `test-hawthorne-overlay-cross-session.sh:141-143`, `:155-158`; `test-hawthorne-overlay-onfailure.sh:95-111` | an edited overlay is refused with the lint's message, never "changed after it was approved" | `hw_check_approved` stays first; the table check never runs before it |
| `test-contract.sh:131` | with `.agent/allow-test-edits` present and the web mock's `WEAKENED_FILES` listing it, `start` says `allow-test-edits exists, which unlocks existing tests` | R16's built-in refusal comes after the kit's `WEAKENED_FILES` loop in `hw_refuse_weakened` (`session.sh:78-81`); `MOCK_SKIP_GATE` (`:130`) still refuses first |
| `test-hawthorne-init-ship-plan-0-8-1.sh:93-97` (`stdout_as_before`, used at `:187`, `:199`, `:212` and `:250`) | `hawthorne init`'s stdout is exactly two lines | R4's block is printed only when `.pinned` isn't empty |
| `test-hawthorne-init-blocked.sh:61-63`, `:157-176`; `test-hawthorne-init-ship-plan-0-8-1.sh:201-204`; `test-status-repo-log.sh:138-142` | `questions` sections read from `### <heading>` to the next blank line or heading; no test pins the `questions: N groups` count | T4's two sections use `section()` as it is (`run.sh:301`), each starting with a blank line, after "tasks with no verify command" and before "tasks already blocked" or after it. They're absent when empty |
| `tests/fixtures/status-check-ws-0.4.0.txt` (via `test-status-check-workspace.sh`) | `--check`'s bytes in a default workspace | `check_tasks` doesn't run there (`lib/status/check.sh:257-258`), and ws-demo's `- owns:` names `lib/*.sh` only, so no note is added either way |
| `test-status-check-workspace-owns.sh:73-83`, `:117-132` | MISMATCH counts and exit codes with `CHECK_WORKSPACE_REPOS=on`; the continuation case owns `src/pkga/tests/pair.sh`, which isn't on the base | R19 adds notes only, and only for files on the base; exit codes stay |
| `test-kit-guard-tests.sh:105`, `:153-157`, `:242-244`, `:288-290`; `test-kit-guard-tests-inplace.sh:78`, `:112-123` | with `HAWTHORNE_APPROVED` unset, the override allows from each root, and the block names `touch .agent/allow-test-edits` | R13: unset, the guard's answers and messages are 0.8.3's. Every test that runs a kit guard sources `tests/lib.sh`, whose `:10` unsets `HAWTHORNE_APPROVED` (checked: all of them do) |
| `test-kit-guard-tests-repo-globs-order.sh:60-75` | the override passes with `kit_test_globs` exit 3; a crash refuses even with the override | R12: nothing before the protected-test match moves |
| `test-kit-common.sh:185-198`; `test-kit-guard-bash.sh:283-285` | `kit_test_edits_allowed` true for each root; the override lets `npx vitest run -u` through | R9a's change returns 1 only when `HAWTHORNE_APPROVED` is non-empty |
| `test-hawthorne-session-env.sh:149-150` | no `hooks/*.sh`, `lib/kit-*.sh` or `lib/hawthorne/policy.sh` contains the text `HAWTHORNE_RUN` | T2's edits to `hooks/kit-guard-tests.sh` and `lib/kit-common.sh`, comments included, never name it. design.md's "Why `HAWTHORNE_APPROVED`, not …" paragraph isn't copied into a comment there |
| `test-kit-hooks-health.sh:167` | a workspace kit whose `WEAKENED_FILES` lacks the override gets a WARN | `bin/kit-info` doesn't change (R22) |
| `test-hawthorne-approved-copy.sh:383`; `test-release-files.sh`; `test-kit-info-fold.sh` | `hawthorne --help` is 29 lines; AGENTS.md's help ranges | no flag, verb or help line changes (R22). The new source lines go below the headers (`bin/hawthorne:39`, `bin/kit-status:53`) |
| `test-hawthorne-approved-copy-sessions.sh:81-94` | a driver sources the core's libs and calls `hw_write_approved start` and `hw_segment` | under B, nothing pinned leaves the directory as it is. `hw_check_copy` keeps its output contract: one line naming the failed check, return 1 |
| `test-moab.sh`, `test-moab-flags-0-9-0.sh` | stages prepared, started and resumed with no table and no override | R6 compares `[]` with `[]`, and R15 and R16 don't fire |

No locked test writes a `## Pinned locked edits` section, sets `.pinned`, or runs a kit guard with
`HAWTHORNE_APPROVED` set. `tests/stub-claude.sh` calls no kit guard.

## Defaults taken (so nobody asks)

- *Sizes count the new tests*, as S1 and S2 did. T4 is M where tasks.md says S.
- *No function has two owners.* tasks.md gives `cmd_init`'s first check (R15) to T3, but T1 owns `cmd_init` whole. T1
  therefore writes the R15 refusal for `init`, as a helper next to `hw_plan_verifies` (`hw_refuse_override`, its name
  the night's). T3 calls that helper from `cmd_preflight` and `hw_refuse_weakened` without editing it. T1 also adds the
  helper that reads one spec's table from `init`'s source (`hw_plan_pins <slug> [<ship>]`, through `hw_spec_cat` as
  `hw_plan_verifies` does, `run.sh:334-335`). T3's R6 check calls it.
- *The hash term goes in `hw_approval_hash_of`* (`overlay.sh:438-442`), the function holding the jq. design.md names
  `hw_approval_hash` (`:443`), its one-line wrapper.
- *T3 also owns `hw_write_record`* (`overlay.sh:490-498`), which design.md doesn't name. `resume --budget` rewrites the
  record through it (`session.sh:283`), and `pinned_sha` must survive that. Its value comes from the directory's
  `pinned.json`, which `hw_check_copy` has just verified (`:270`), and never from the run file.
- *`pp_table` reads the Task index ids from the plan text it is given.* R2 says "the plan's `## Task index`", and
  design.md's signature takes the plan on stdin only.
- *R2's `..`:* a `file` cell that holds `..` anywhere refuses (R2's "holds"). design.md says "segment"; the stricter
  reading wins, so a file named `a..b` can't be pinned.
- *An empty `HAWTHORNE_APPROVED` is unset for the test guard* (R9 "set and not empty", R13 "unset or empty"). The gate's
  "set even when empty" rule (`hooks/hawthorne-gate.sh:52-53`) is the gate's own.
- *The guard resolves both sides:* the prefix `$HOME/.local/state/<KIT_NAME>/hawthorne/approved/` and
  `HAWTHORNE_APPROVED`, each with `realpath -e`. `hw_write_approved` accepts a `~/.local/state` that is a symlink: its
  loop starts below it (`overlay.sh:505-511`). A literal prefix would then never match, and every pinned edit would
  park.
- *`pp_locked` loads `lib/kit-common.sh` and `lib/kit-rules.sh` only when `kit_protected_test` isn't defined yet.*
  Sourcing `kit-common.sh` again resets `KC_TGLOBS` (`:339`). No function name clashes with `kit-status`'s or
  `hawthorne`'s (checked).
- *R4's block goes to stdout*, only when `.pinned` isn't empty, a row per line: `  <slug> <task>  <file>  (<change>)`.
- *R3 keeps every row,* including rows for tasks outside `--only` or already done. The user sees them at prep, and
  per-task unlocks are out of scope.
- *R6's refusal* is design.md's text. It comes after `hw_check_approved` and before any copy is written, in both
  `start` and `resume`.
- *R15 and R16 share one text:* design.md's `refused: .agent/allow-test-edits exists, which unlocks every existing
  test. Delete it, and pin the locked edits in plan.md's ## Pinned locked edits instead.` In `preflight` it is a
  refusal (exit 2) before any check line, as design.md says. R16 uses it only when the kit's `WEAKENED_FILES` has no
  entry for `.agent/allow-test-edits`.
- *R18's time:* `git log -1 --format=%ct <source> -- <plan path>` on the source `init` reads. A source of "the working
  tree", or none, gives no section.
- *R19's notes go in `check_tasks`* (design.md). `--check` runs that in a repo, and in a workspace with
  `CHECK_WORKSPACE_REPOS=on` (`check.sh:257-258`). A default workspace gets no notes, as it gets no git checks today.
- *R20:* `check_branches_ws` (`check.sh:55-80`) keeps its own reading of every `- owns:` bullet for its branch check.
  `pp_owns` narrows the same awk to one task, and `--check` uses it through `pp_unflagged` (R19). Rewiring the branch
  check would risk `test-status-check-workspace-owns.sh` for no requirement.
- *No e2e task.* `kit-info slots e2e` gives the kit's Playwright slot, for UI journeys and HTTP endpoints. This spec
  changes shell libraries and a hook, and the new tests drive the real commands and hooks on scratch copies of both
  mocks.
- *No formal model* (design.md).

## How the tasks run

- One package; `agent-verify paths` shows no package graph. A task's verify is its named test files, run with bash.
  The lead runs `agent-verify fast` in the background after each merge into the stage branch, and `full` once per
  reviewed head. Tasks run in worktrees, where `full` doesn't run.
- **Order: T1 → T2 → T3 → T4 → T5, one at a time.** Each task starts from a stage branch that holds every task merged
  before it. T4 depends on T1 only, so a parked T2 or T3 doesn't stop B-50. Nothing runs side by side, so the shared
  files below never meet in parallel. Within a shared file, every function has one owner:

  | file | T1 | T2 | T3 | T4 |
  |---|---|---|---|---|
  | `lib/plan-pins.sh` (new) | `pp_table`, `pp_owns`, `pp_locked`, `pp_unflagged` | `pp_pinned_ok` (added after T1's) | calls only | calls only |
  | `lib/hawthorne/run.sh` | `cmd_init`; new `hw_plan_pins`, `hw_refuse_override` | - | `cmd_preflight` | `cmd_questions` |
  | `lib/hawthorne/overlay.sh` | `hw_approval_hash_of`, `cmd_overlay` | - | `hw_write_record`, `hw_write_approved`, `hw_check_copy` | - |
  | `lib/hawthorne/session.sh` | - | - | `cmd_start`, `cmd_resume`, `hw_refuse_weakened`, and one new helper for R6 | - |
  | `lib/kit-common.sh` | - | `kit_test_edits_allowed` | - | - |
  | `hooks/kit-guard-tests.sh` | - | the whole hook | - | - |
  | `lib/status/check.sh` | - | - | - | `check_tasks` |
  | `bin/hawthorne`, `bin/kit-status` | one source line in `bin/hawthorne` | - | - | one source line in `bin/kit-status` |

  A task that needs a function it doesn't own stops and reports it.
- Inside each id, tests come first. The test-writer commits only its new test file, `test(Tn): …`, red where the plan
  says so. The implementer runs `git merge --ff-only <the test-writer's branch>`, changes only what it owns, and
  commits `feat(Tn): …` (T5: `docs(T5): …`). Only the implementer's branch merges into the stage branch. Each agent
  commits before it reports. A wrong committed test is fixed in another new file, never edited (AGENTS.md, D-1, R45).
- **Every new test file:**
  - mode 100755 before its first commit;
  - `shellcheck -x -S style` clean from the repo root (shellcheck 0.11: SC2329, and SC2154 for `printf -v` names);
  - no run of twelve digits (write `touch -d @<epoch>`; run ids such as `20261219T220000Z` are fine);
  - `tests/test-clean.sh` passes;
  - it sources `tests/lib.sh`, and `unset`s `HAWTHORNE_APPROVED`, `HAWTHORNE_RUN` and `HAWTHORNE_NOW` at the top;
  - it calls the core by path (`$CORE/bin/…`, `$CORE/hooks/…`);
  - it works under `$WORK` with the throwaway `HOME`, on both mocks (`tests/mocks/web`, `tests/mocks/workspace`), with
    synthetic data only, no git history and no timing;
  - it captures output first, then greps it;
  - each guard-side requirement has both sides: the refused case and its nearest neighbour that passes.
- **Property cases** (R14) use a fixed seed, print the seed and any failing case, and fail if fewer than 100 cases ran.
- Commit named paths only, never `-A` or `.`. A path under `.kit/` on a command line is refused by the shell guard,
  so write such fixtures with the file tools.

### For the implementer briefs (S1b and S2 journals, design.md)

- A subshell that answers by exit status needs a status of its own for "no match", since bash exits 1 on a fatal
  error.
- Check here-string loops with `|| exit 2` (or `|| return 1`). Capture a command's output before looping over it: a
  `< <(cmd)` loop hides `cmd`'s failure.
- Test `-f` together with what it must also be (`-r`, not `-L`), and list files with `find -print0`, never a glob.
- Feed large JSON to jq on stdin, never through `--argjson` (128 KiB). `pinned.json` is capped at 1 MiB in the guard.
- In a campaign stage, the review goes at `.agent/review/ship/core-0-9-0-s3-core-0-9-0-locked.md`.

## Tasks

### T1: The shared library and the table at init
- goal: `lib/plan-pins.sh` with the table and `- owns:` readers; `init` reads, checks, stores and prints `.pinned`
  and refuses while the override exists; `overlay` prints it; the approval hash covers it
- requirements: R1, R2, R3, R4, R5, R15 (for `init`), R20, R22
- size: M (code ~130 lines, the top of M; the test ~300)
- milestones: M2
- deps: none
- owns:
  - test-writer: `tests/test-plan-pins.sh` (new)
  - implementer: `lib/plan-pins.sh` (new: `pp_table`, `pp_owns`, `pp_locked`, `pp_unflagged`); `bin/hawthorne` (one
    source line after `:39`); `lib/hawthorne/run.sh` (`cmd_init`, and the new `hw_plan_pins` and
    `hw_refuse_override` next to `hw_plan_verifies`); `lib/hawthorne/overlay.sh` (`hw_approval_hash_of`,
    `cmd_overlay`)
- verify: `bash tests/test-plan-pins.sh && bash tests/test-hawthorne-approved-copy.sh && bash tests/test-hawthorne-init-ship-plan-0-8-1.sh && bash tests/test-hawthorne-init-blocked.sh && bash tests/test-hawthorne-overlay-onfailure.sh && bash tests/test-hawthorne-overlay-cross-session.sh && bash tests/test-contract.sh`
- risk: medium. The approval hash decides whether every run's approval holds (R5 keeps it byte-identical with nothing
  pinned), and `init` is the start of every run; the reading is shared by three later tasks.
- **Red before the change** (both mocks):
  - R1, R3: a plan with the section and two rows gives a run file whose `.pinned` holds `{slug, file, task, change}` in
    row order, with backticks stripped. The heading matches in any case, and the section ends at the next `## `. A
    duplicate row is kept once; one file pinned to two tasks is two rows. A two-spec run holds both specs' rows. With
    `--ship <slug>=<branch>` holding a different table, the branch's table wins, as for verify commands (B-107).
  - R2: each of the following refuses `init` (exit 2), naming the row, and writes no run file (`current` and the
    `run-*.json` list unchanged): an empty cell; an absolute `file`; one holding `..`; one holding `*`, `?` or `[`;
    one holding a control character; a `task` not in the Task index. Neighbours that pass: a `file` cell without
    backticks; a path with a space.
  - R4: `init`'s stdout gains the `pinned locked edits (the test guard unlocks these files for this run only):` line
    and a row per line. `overlay` prints the same block, right before its "Ask the user" line.
  - R5: one row changes the hash. Changing a row's `change` in the run file after `approve` makes `start` refuse with
    "the overlay or scope changed after it was approved".
  - R15 (`init`): `.agent/allow-test-edits` in the main checkout makes `init` refuse after a passed preflight, naming
    the file and the pinned-edits section, with no run file written.
  - R20, through a driver that sources `lib/common.sh` and `lib/plan-pins.sh`:
    - `pp_owns` takes the bullet and its more-indented continuation lines under `### <id>` only;
      `` `lib/x.sh` (`fn`) `` gives `lib/x.sh`; a backticked word without `/` or `.` isn't a path.
    - `pp_locked` is 0 for a test-glob path on the base (the web mock's `*.mockspec`, the workspace mock's
      `*/checks/*.t`, the built-in `tests/*`), and 1 for a new one or a non-test path.
    - `pp_unflagged` lists `task\tfile` for an unpinned locked path, not for one pinned to that task, but does list
      one pinned to another task, and skips done tasks.
- **Green already, pinned:**
  - With no section, `.pinned` is `[]`, `init`'s stdout is its two lines, and `overlay`'s output is unchanged.
  - The hash of `test-hawthorne-approved-copy.sh`'s fixed files equals its literals, with `.pinned` absent, `[]` or
    `null`.
  - Without the override, `init` behaves as before.
- **Traps:** `hw_approval_hash_of` keeps its name, inputs and output, and `overlay.sh` stays functions only (the
  gate sources it). `lib/plan-pins.sh` needs only `lib/common.sh` at source time. `kit-status`'s Task index importer
  must ignore the new table (it reads `## Task index` only). The `|`-line skip in `hw_plan_verifies` (`run.sh:337`)
  already ignores table rows, so a row naming a task id can't become a verify command.

### T2: The test guard in a run (+1 review)
- goal: while `HAWTHORNE_APPROVED` is set, the override is ignored by the test guard and by the shell guard's snapshot
  rule, and a locked test is editable only when the approved directory's `pinned.json` names it
- requirements: R9, R9a, R10, R11, R12, R13, R14
- size: M (code ~50 lines; the test ~300, the property case among them)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-kit-guard-tests-pinned.sh` (new)
  - implementer: `hooks/kit-guard-tests.sh`; `lib/kit-common.sh` (`kit_test_edits_allowed`, `:40-42`, only);
    `lib/plan-pins.sh` (`pp_pinned_ok`, added after T1's functions)
- verify: `bash tests/test-kit-guard-tests-pinned.sh && bash tests/test-kit-guard-tests.sh && bash tests/test-kit-guard-bash.sh && bash tests/test-kit-guard-tests-inplace.sh && bash tests/test-kit-guard-tests-repo-globs-order.sh && bash tests/test-kit-common.sh && bash tests/test-kit-hooks-health.sh && bash tests/test-kit-fail-closed.sh && bash tests/test-hawthorne-session-env.sh`
- risk: high. The guard answers every Edit and Write of every agent, and a mistake either unlocks tests or refuses
  unrelated edits. It must fail closed to "not pinned" (a block), never to a guard failure.
- **Red before the change** (both mocks; an approved directory built by hand under the throwaway `HOME`, at
  `$HOME/.local/state/<KIT_NAME>/hawthorne/approved/<16 hex>/<run>/`, with `settings.json` and `pinned.json`):
  - R9: with `HAWTHORNE_APPROVED` naming that copy and `pinned.json` `[]`, an edit of a locked test is blocked while
    `.agent/allow-test-edits` sits in the repo root, in a linked worktree's main checkout, or in the workspace root.
  - R9a: with the same setting, `npx vitest run -u` is blocked despite the override.
  - R10: a pinned locked test is allowed (exit 0), the same file in a linked worktree is allowed, and a workspace
    repo's file pinned as `<repo>/<rel>` is allowed. An unpinned locked test is blocked, saying it isn't pinned for
    this run, with no `touch .agent/allow-test-edits` hint.
  - R11: each of the following blocks a pinned file exactly as a locked test is blocked (exit 2, the "isn't pinned"
    line, never "can't run"), and leaves an unrelated non-test edit allowed (exit 0):
    - `HAWTHORNE_APPROVED` relative; holding `..`; outside the approved prefix; a symlink resolving outside it; a
      directory; missing;
    - `pinned.json` missing; a directory; not JSON; an object; an array of strings; a `file` that is a number; over
      1 MiB.
  - R12: a pinned file under `VERIFY_STAMP_TRUSTED` is still blocked with its own message. A pinned vendored path
    still asks. A `kit_test_globs` crash still refuses. Each answer is the one it gets unpinned.
  - R14 [PROPERTY]: at least 100 generated pinned lists and edited paths, with a fixed seed. After each case also
    creates the override, rewrites plan.md and rewrites the run file, the answer is still "allowed exactly when the
    path equals a `pinned.json` `file`".
  - The approved prefix reached through a symlinked `~/.local/state` still unlocks a pinned file (Defaults).
- **Green already, pinned:** R13: with `HAWTHORNE_APPROVED` unset or empty, the override allows from each root, the
  block message keeps its hint, and the snapshot rule lets `-u` through with the override, all as 0.8.3 did (the
  locked guard tests pin the same).
- **Traps:**
  - The unlock goes only where the hook already blocks (`hooks/kit-guard-tests.sh:76-82`), after the base or HEAD
    lookup. Nothing before `:62` moves.
  - With the variable unset, the hook does no new work and reads no new file (its cost).
  - Every new step in the hook ends in exit 0 or 2 (the EXIT trap at `:13` turns anything else into a refusal of
    every edit).
  - `KIT_NAME` is read with `ka_val`.
  - `HAWTHORNE_RUN` appears in no comment or string of `hooks/` or `lib/kit-*.sh`
    (`test-hawthorne-session-env.sh:149-150`).
  - `hooks/kit-guard-bash.sh` doesn't change (R9a goes through `kit_test_edits_allowed`).
  - Update the hook's header comment (`:7`), which names the override as the human path: say a run ignores it.

### T3: Start, resume and the approved directory (+1 review for the check)
- goal: `pinned.json` and `pinned_sha` beside S2's copy, the supervisor's check of them, the table re-read at `start`
  and `resume`, and the override refused at `preflight` and at `start`/`resume` even when the kit doesn't list it
- requirements: R6, R7, R8, R15 (for `preflight`), R16; D-2 (default B)
- size: M (code ~60 lines; the test ~300)
- milestones: M2
- deps: T2
- owns:
  - test-writer: `tests/test-hawthorne-pinned-run.sh` (new)
  - implementer: `lib/hawthorne/overlay.sh` (`hw_write_record`, `hw_write_approved`, `hw_check_copy`);
    `lib/hawthorne/session.sh` (`cmd_start`, `cmd_resume`, `hw_refuse_weakened`, and one new helper for R6's
    compare); `lib/hawthorne/run.sh` (`cmd_preflight` only)
- verify: `bash tests/test-hawthorne-pinned-run.sh && bash tests/test-hawthorne-approved-copy.sh && bash tests/test-hawthorne-approved-copy-sessions.sh && bash tests/test-hawthorne-approve-review-r1-0-9-0.sh && bash tests/test-hawthorne-approve-review-r2-0-9-0.sh && bash tests/test-hawthorne-resume-budget-record.sh && bash tests/test-contract.sh && bash tests/test-moab.sh`
- risk: high. It writes what the guard trusts and the check that stops a tampered run before its next session. A wrong
  check either launches on a changed pin or stops every run. `start` and `resume` are the user's commands.
- **Before it starts:** D-2 is answered, or the default B is taken. Under A, the user's three locked edits are on the
  stage branch.
- **Red before the change** (both mocks, a stub lead that records each session and ends the run):
  - R7: `start` on a run with a pinned plan writes `pinned.json` (`jq -c '.pinned'` of the run file, mode 600) beside
    the copy, and `record.json` gains `pinned_sha`, its sha256. A resume with the copy removed writes both again, and
    `resume --new-overlay` rewrites both. `resume --budget 1h` keeps `pinned_sha`. When `pinned.json` can't be written
    (a directory already at that path), `start`/`resume` refuse naming the path, and no session starts.
  - R8: before a later session, the run stops with `stop_reason` `other`, a `stop_detail` naming `pinned.json`, and no
    new session, for each of the following: `pinned.json` deleted; one byte of it changed; `pinned_sha` forged in the
    record; under B, a `pinned.json` placed beside a record with no `pinned_sha`.
  - R6: after `init`, a row added, a row's `change` edited, or the section removed in plan.md each make `start`
    refuse (exit 2) with design.md's text, naming the spec and `/hawthorne prep`. Nothing is written under
    `approved/`, and no session starts. The same holds for `resume`. Neighbour: plan.md's prose edited with the table
    unchanged goes ahead.
  - R15 (`preflight`): `.agent/allow-test-edits` in the main checkout makes `hawthorne preflight` refuse (exit 2),
    naming it and the pinned-edits section. Absent, preflight is as before.
  - R16: on the workspace mock (its `WEAKENED_FILES` doesn't list the override), `start` and `resume` refuse with the
    built-in text. On the web mock, the kit's text (`unlocks existing tests`).
- **Green already, pinned:**
  - Under B, with nothing pinned, the run's directory holds `record.json settings.json` only, and the record has no
    `pinned_sha` (the three locked assertions say the same).
  - S2's refusals keep their messages and order.
- **Traps:**
  - `hw_check_copy` keeps its contract (one line naming the check, return 1), and `hw_segment` (`session.sh:318-325`)
    doesn't change: it already stops as `other` with that line.
  - The condition for requiring `pinned.json` is the record's `pinned_sha`, never the run file, which the lead can
    write.
  - Write `pinned.json` through `hw_put` (temp file, `mv`) inside `hw_write_approved`'s `umask 077` subshell, and read
    it back with `cmp -s`.
  - Moab's preflight refuses through `hawthorne preflight` (`lib/moab/stage.sh:256`), with no change in `lib/moab/`.

### T4: B-50, flagging a task that owns a locked file
- goal: `hawthorne questions` lists tasks that own an unpinned locked file and tests locked since plan.md's last
  commit; `kit-status --check` gives a note per unpinned locked file
- requirements: R17, R18, R19, R20 (its users)
- size: M (code ~35 lines; the test ~220)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-plan-pins-flag.sh` (new)
  - implementer: `lib/hawthorne/run.sh` (`cmd_questions` only); `lib/status/check.sh` (`check_tasks` only);
    `bin/kit-status` (one source line after `:53`)
- verify: `bash tests/test-plan-pins-flag.sh && bash tests/test-status-check-workspace-owns.sh && bash tests/test-status-check-workspace.sh && bash tests/test-hawthorne-init-blocked.sh && bash tests/test-hawthorne-init-ship-plan-0-8-1.sh && bash tests/test-status-repo-log.sh && bash tests/test-contract.sh`
- risk: low. It only adds report lines and notes. `--check`'s exit code must not change, and `kit-status` must not
  load the guard libraries unless a plan owns a path.
- **Red before the change** (both mocks):
  - R17: `questions <slug>` holds `<slug>: tasks that own a locked file plan.md doesn't pin` with `T2: <file>` for a
    test-glob path on the base named on T2's `- owns:` bullet, or on its continuation lines. It doesn't list the path
    when the path is pinned to T2, but does when it is pinned to T3 only. It skips a done task, a new path and a
    non-test path. In the workspace mock, paths are `src/<repo>/…` and the glob is `*/checks/*.t`.
  - R18: a test file the base added after plan.md's last commit is listed under `<slug>: tests locked since plan.md
    was last committed`. One added before, or added and since deleted, isn't. plan.md uncommitted (the workspace mock,
    specs untracked): no section.
  - R19: `--check <slug>` prints `note      <slug>: T2 owns <file>, a locked test plan.md doesn't pin`. The `CHECK:` line
    counts it as a note, and the exit code is what it was without it (0 with notes only).
- **Green already, pinned:**
  - No such path: no section and no note.
  - `status-check-ws-0.4.0.txt` stays byte for byte.
  - The other `questions` sections are unchanged.
- **Traps:**
  - `pp_unflagged` is T1's. If it is wrong, T4 stops and reports rather than editing it.
  - `cmd_questions` reads plan.md through `hw_spec_cat`, and `check.sh` through `spec_cat`, as `check_branches_ws`
    does.

### T5: Release notes and MIGRATION.md
- goal: `release-notes.md` with the table's format, the guard's unlock, the override's refusals, B-50's flags and the
  known limits, and MIGRATION.md's lines in the `0.8.3 to 0.9.0` section
- requirements: R21
- size: S (docs ~70 lines)
- milestones: M2
- deps: T3, T4
- owns: `docs/specs/core-0-9-0-locked/release-notes.md` (new); `MIGRATION.md` (lines inside `## 0.8.3 to 0.9.0`,
  `:868`, before "Stage S9 completes this section.", `:895`). No test-writer: it changes no code.
- verify: `bash tests/test-clean.sh && bash tests/test-migration.sh && bash tests/test-hawthorne-overlay-onfailure.sh`
- risk: low. Docs only; S9 copies them into CHANGELOG.md.
- **Must hold:**
  - The release notes cover:
    - the table's format (design.md's example, with a `T<n>` task);
    - that prep shows it and the hash covers it;
    - `pinned.json` and `pinned_sha` (only when something is pinned, under D-2 B);
    - that a run ignores the override, and `preflight`, `init`, `start` and `resume` refuse it;
    - B-50's `questions` sections and `--check` notes;
    - Needs attention 5's known limits;
    - the test files, from `git diff --name-only main HEAD -- tests/`, checked again after every fix round;
    - open review findings, under Known limits.
  - MIGRATION.md says that a plan needing a locked edit pins it instead of the override, and that `preflight` and
    `init` now refuse while the override exists. It keeps one `## 0.8.3 to 0.9.0` heading
    (`test-hawthorne-overlay-onfailure.sh:191-197`).

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2 | The shared library and the pinned table at init |
| T2 | M | T1 | M2 | The test guard in a run: override ignored, pinned unlock |
| T3 | M | T2 | M2 | pinned.json, the supervisor's check, re-read at start and resume, the override refused |
| T4 | M | T1 | M2 | B-50: questions sections and --check notes for unpinned locked files |
| T5 | S | T3,T4 | M2 | Release notes and MIGRATION.md |

```mermaid
graph LR
  T1["T1 plan-pins.sh, table at init, hash"] --> T2["T2 test guard (+1 review)"]
  T2 --> T3["T3 pinned.json, check, start/resume (+1 review)"]
  T1 --> T4["T4 B-50 flags"]
  T3 --> T5["T5 release notes"]
  T4 --> T5
```
