# core-0-9-0-locked: release notes

The CHANGELOG lines and MIGRATION text for release 0.9.0 (S9, which owns CHANGELOG.md, VERSION and README.md), the test
files and the known limits. Built from requirements.md (R1-R22), plan.md's "Defaults taken", D-2 B and the code on the
stage branch. It closes B-136 and B-50. B-51 moved to S8 (D-1 B).

## CHANGELOG lines

A plan can now name the locked tests a night may change, and a run unlocks those files and no others. The blanket
override `.agent/allow-test-edits` no longer works in a run. With no table in plan.md, these differ from 0.8.3:
- `hawthorne preflight` and `init` refuse while `.agent/allow-test-edits` exists. `start` and `resume` do too, whether or
  not the kit's `WEAKENED_FILES` lists it.
- In a run, the test guard and the shell guard's snapshot rule ignore that file.
- `hawthorne questions` and `kit-status --check` can print new lines about locked tests (below). `--check`'s exit code
  doesn't change.

**New: pinned locked edits (B-136; R1 to R8)**
- plan.md may hold one table, anywhere after the header. `file` is relative to the repo (in a workspace, to the workspace
  root), and `task` is an id of the plan's `## Task index`:

  ```
  ## Pinned locked edits

  | file | task | change |
  |---|---|---|
  | `tests/test-contract.sh` | T2 | line 131's expected message gains the built-in refusal's wording |
  ```

- `hawthorne init` reads the table from the same plan.md as the verify commands, stores it as `.pinned` in the run file,
  and prints the rows. `hawthorne overlay` prints them again before it asks for approval, `hawthorne approve` prints
  them after its "approved:" line, and `resume --new-overlay` prints the rows it wrote to `pinned.json`. Control
  characters in a printed row show as `?`. `init` refuses, and writes no run file, when a row has an empty cell, a `file`
  that is absolute or holds `..`, a glob character or a control character, a `change` holding a control character (a tab
  is fine), or a task the plan doesn't have. It also refuses a table it would otherwise read only in part: a heading
  that begins `## Pinned locked edits` but isn't exactly it, an indented `|` line in the section, a CRLF plan.md that
  holds the section, and a plan.md with a NUL byte that holds the section.
- The approval hash covers the rows. With nothing pinned the hash is what it was in 0.8.3.
- `hawthorne start` and `resume` read the table again and refuse when it isn't the one that was approved:
  `refused: plan.md's pinned locked edits for <slug> changed after the run was prepared. Prepare it again: /hawthorne prep <slugs>`.
- When a run pins something, `start` and `resume` write the rows as `pinned.json` beside the approved copy of the overlay
  (mode 600), and the copy's `record.json` gains `pinned_sha`, its sha256. Before each session the supervisor checks the
  file against the record. A run that pins nothing has neither, and a `pinned.json` there fails the check (D-2 B). A
  failed check stops the run with reason `other`, and the report names the file.

**Changed: the test guard in a run (B-136; R9 to R14)**
- While `HAWTHORNE_APPROVED` is set, as it is in a run's sessions, a locked test can be edited only when `pinned.json`
  beside that approved copy names exactly that file. The block says
  `It isn't pinned for this run: plan.md's ## Pinned locked edits names the files a run may change.`
- Anything the guard can't read or trust there counts as "not pinned": a path outside
  `~/.local/state/<KIT_NAME>/hawthorne/approved/`, a missing, malformed or oversized (over 1 MiB) `pinned.json`, or a
  link. It blocks the locked test and leaves every other edit alone.
- A pin opens the lock on existing tests only. An edit under `VERIFY_STAMP_TRUSTED`, a vendored path's question and a
  crashed `kit_test_globs` get the answer they got before.
- Outside a run nothing changes, the override included.

**New: flagging a locked test nobody pinned (B-50; R17 to R19)**
- `hawthorne questions <slug>` lists, for each task not yet done, the existing tests on its `- owns:` bullet that the
  table doesn't pin to that task, under `<slug>: tasks that own a locked file plan.md doesn't pin`.
- It also lists tests the base branch gained after plan.md's last commit, under `<slug>: tests locked since plan.md was
  last committed`.
- `kit-status --check` gives a note for each file of the first kind: `<task> owns <file>, a locked test plan.md doesn't
  pin`.

## New keys

None, and no new verb or flag. The run file gains `.pinned`, which is part of the approval hash when it isn't empty.
`record.json` gains `pinned_sha`, and `pinned.json` sits beside it, both only when something is pinned.

## MIGRATION text

Already in MIGRATION.md's `## 0.8.3 to 0.9.0` section: pin a locked edit in plan.md instead of creating the override, and
the new refusals. S9 completes that section.

## Test files

From `git diff --name-only main HEAD -- tests/`. New:
- `tests/test-plan-pins.sh` (the table, `- owns:` paths, `init`, `overlay`, the approval hash)
- `tests/test-kit-guard-tests-pinned.sh` (the two guards in a run, with the property case)
- `tests/test-hawthorne-pinned-run.sh` (`pinned.json`, the check before each session, `start`, `resume`, `preflight`)
- `tests/test-plan-pins-flag.sh` (`questions` and `--check`)
- `tests/test-plan-pins-review-r1-0-9-0.sh` (review r1's findings 1 to 8)
- `tests/test-plan-pins-review-r2-0-9-0.sh` (review r2's finding 9)

No locked test, fixture, render sum or pinned source changed. Check this list against the diff again after any fix round.

## Known limits

- The planner doesn't write the table yet: `agents/planner.md` is a pinned source. Until a check-in changes it, the lead
  writes the table at prep.
- A pinned file is open all night to every agent of the run, not only to its task's agent.
- The test guard covers Edit and Write only. A Bash `sed -i` on a locked test isn't seen, as in 0.8.3.
- The shell guard's message for a refused snapshot rewrite (`hooks/kit-guard-bash.sh:567`) still says the user can
  `touch .agent/allow-test-edits`, which a run now ignores.
- `kit-info health` still WARNs when a kit's `WEAKENED_FILES` doesn't list the override, though the core now refuses it
  itself.
- In a workspace, `preflight`, `init`, `start` and `resume` look for the override in the main checkout only, not in each
  repo. A run ignores it in all of them.
- A default workspace gets no `--check` notes: they need `CHECK_WORKSPACE_REPOS=on`, like the other git checks there.
- "Tests locked since plan.md was last committed" prints only when plan.md is read from a branch such as `ship/<slug>`.
  At a usual prep, with the base branch checked out, plan.md is read from the working tree and the section is left out,
  even when plan.md is committed (plan.md's Defaults; for the backlog). A workspace never gets it.
- That section compares commit dates. A test committed on a side branch before plan.md's last commit, and merged after
  it, isn't listed (for the backlog).
- The guard checks that the approved copy is under `approved/`, not that it belongs to this checkout or this run. Only
  the launcher sets the path, and a lead can't write there (for the backlog).
- The guard blocks a pinned file when it can't be sure of the repo's name as plan.md writes it: in a workspace reached
  through a symlink, in one that sits inside another enabled workspace, when a kit marker file lies anywhere below the
  root on the way to the file (the repo's own marker included), and for a repo at the workspace's own root (review r1 to
  r3, for the backlog).
- A lead can still take a test out of the lock without a pin, as in 0.8.3 (review r3, for the backlog): by moving,
  removing or hiding the kit's own directory, by making a new git repo inside the tests directory, or, in a workspace, by
  an edit through a link that sits outside it. The repros ran the hooks only, so whether a run's sandbox stops the first
  isn't known.
- Three odd layouts open an unpinned locked test through a pin (review r3, for the backlog): a repo whose `.git` was
  replaced by a file that names the pinned repo; a marker above the workspace with a linked worktree beside it and a
  pinned repo named like the workspace's directory; and a file whose name is the pinned one plus a newline.
- `hawthorne start` doesn't print the pinned rows. A process that can write the checkout between `approve` and `start`
  can add a row to plan.md and the run file and record the new hash, and no command shows it. The overlay's allow rules
  have the same gap, as in 0.8.3 (review r2, for the backlog).
- In a workspace, a marker file an agent writes below the root, holding `PROTECTED_TESTS=none`, switches the test lock
  off for the repos under it, as in 0.8.3 (review r2, for the backlog).
- Some spellings of the table are still read as nothing pinned, and the night blocks on the edit: two spaces after `##`,
  `###`, a heading indented by a space, and rows without a leading `|`. A table quoted in a code fence counts as the real
  one, and `init` shows it (review r2, for the backlog).
- The test guard misses an edit through a link that sits in another git repo inside the checkout, as in 0.8.3 (review r1,
  for the backlog).
- `init` accepts a pin that can never match, such as `./tests/a.sh` or a file that doesn't exist, and the night then
  blocks on the edit (review r1, for the backlog).
- A table over 1 MiB passes `start` and unlocks nothing: only the guard has the size cap (review r1, for the backlog).
- Two-byte C1 control characters (U+0080 to U+009F) and Unicode direction marks aren't stripped from printed rows (review
  r1 and r2, for the backlog).
