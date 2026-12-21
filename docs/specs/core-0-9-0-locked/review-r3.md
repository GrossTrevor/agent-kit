approve

Branch `ship/core-0-9-0-s3-core-0-9-0-locked` at 1f5c079 against `main` (582056e), round r3, on the fix round 7b3cf1a..1f5c079. Spec: `docs/specs/core-0-9-0-locked/`. Earlier rounds: the `-r1.md` and `-r2.md` files beside this one.
The repros are in `.agent/review/ship/repro/`; each runs with `bash <path>` on a mock kit, under a throwaway HOME, and writes nothing in the checkout. `CORE_REPO=<copy>` runs one on another tree.

Nothing confirmed. Four odd cases still open an unpinned locked test where main blocks the same steps. They are in the backlog, not findings, and the reasons are under Dropped: the lead may want to look at that call.

Codex second opinion: run, both ways (`codex review --base main`, and `codex exec` with the REVIEW.md prompt). None of its five findings is confirmed; they are under Dropped, marked `codex`.

## Finding 9

Fixed. `s3-locked-r2-ws-marker.sh` and `s3-locked-r2-marker-guard.sh` give exit 2 for `libs/api/tests/x.sh` with the marker in `libs/`, with config trust on and off. The pinned file still opens, in linked worktrees too. `tests/test-plan-pins-review-r2-0-9-0.sh` passes on the head (78 of 78), and 24 of the 78 fail on a scratch copy with 7b3cf1a's guard.

## The condition

Run by `s3-locked-r3-names.sh` unless marked as read.

- The fix also closes a marker file that is itself a link, a nested repo with a marker between, and a linked worktree whose `.git` file goes through a link to the marked directory: each was exit 0 before it and is exit 2 now.
- A marker that is a directory or a dangling link isn't a marker: the name stays right, and a pinned `libs/api/tests/x.sh` opens.
- A repo's own marker, or one in its tests directory, blocks, even when the file is pinned.
- `KS_CFG` at `/` builds no name; one level below it, the check looks at `/` itself (read).
- A parent that can't be entered opens nothing by itself: without search permission on it, nothing below it can be reached by path either (read). Hiding the root's marker is a different case, in the backlog.
- The hook's exit status stays 0 or 2. The condition sits inside `kc_multi` and inside `HAWTHORNE_APPROVED`, so repo mode and a session outside a run are untouched (read; the new test file has cases for both).

## Dropped

- [dropped] Hiding the root's marker beats the condition: with `libs/.wskit/kit.conf` written and `chmod 000 .wskit`, a pin of `api/tests/x.sh` opens `libs/api/tests/x.sh` (`s3-locked-r3-names.sh`, case 10). Main blocks that exact sequence, but on main the `chmod` alone switches the whole lock off with no pin, and the run guard allows it. So the branch gives a lead nothing new. Backlog. Source: claude
- [dropped] Replacing a repo's `.git` with a file that names the pinned repo opens its test through that pin (case 11). Main blocks that exact step, but there `git init` in the tests directory opens the same file with no pin. Backlog. Source: claude
- [dropped] A marker above the workspace, plus a linked worktree beside it, makes the name gain the workspace's directory: `ws/libs/api/tests/x.sh` pinned opens `libs/api/tests/x.sh` in that worktree (case 9). Main blocks it. It needs a pinned repo named like the workspace's directory, holding a file at the other repo's path. Backlog. Source: claude
- [dropped] A pin of `unit/pinned.mockspec` also opens a locked file of that name ending in a newline (codex, P1). Real: `s3-locked-r3-main-too.sh` gives exit 0, and main exit 2. It needs such a filename already committed on the base. Backlog. Source: codex
- [dropped] Two rows with the same file and task and different `change` text become one (codex, P2): design.md:26 decides it.
- [dropped] A pin list over 1 MiB starts and unlocks nothing (codex, P2): a known limit in the release notes; it fails closed. Backlog.
- [dropped] `pp_owns` skips a path with neither `/` nor `.` (codex, P2): r2 dropped it too; design.md says such words aren't paths.
- [dropped] Reordered JSON keys make `start` refuse (codex, P2): r2 dropped it too. It fails closed, and nothing in the core reorders them.

## Checks

- `agent-verify diff`: one "Needs attention" item, the guard `hooks/kit-guard-tests.sh`, which the spec asks for (R9 to R14). No dependency change and no deleted test.
- I ran neither `agent-verify fast` nor `full`, as briefed, and read no verify log for this head: the lead's `full` is still to come.
- `shellcheck -x -S style` is clean on the guard and the new test file, whose mode is 100755.
- Release notes: every r2 backlog entry is in Known limits, the sentence finding 9 made false is gone, and the test list matches the diff. One wording is short, not false: a marker in the repo's own directory or below it blocks a pinned file too, not only one "between the root and the repo". The cases marked "not in the notes" below are missing.

## Refused command

The run guard refused one Bash command, and I went on without it: "a git subcommand the guard can't read (init\): write it as a plain word." The words came from a grep pattern. It would have rerun four earlier repros and searched the backlog, so the older entries below rest on r1's and r2's runs (this round changed only the guard's one condition), and I didn't check whether `docs/specs/backlog.md` already holds the new ones.

```
cat .agent/review/ship/core-0-9-0-s3-core-0-9-0-locked.json | head -60; for s in s3-locked-r2-start-silent.sh s3-locked-r2-init-edges.sh s3-locked-nested-link.sh s3-locked-ws-link.sh; do echo "== $s"; bash .agent/review/ship/repro/$s 2>&1 | cut -c1-220; done; grep -n "B-1[0-9][0-9].*\(chmod\|marker\|git init\)" docs/specs/backlog.md | cut -c1-200
```

## Backlog

New in this round:

- follow-up: the run guard lets a lead move, remove or hide the kit's own directory, which switches the test lock off
  `mv .kit kept`, `rm -r .kit` and `chmod 000 .kit` all pass the run guard, and an unpinned locked test then opens. It refuses the same commands on a file inside (`mv .kit/mock.conf x`). Same on main (`s3-locked-r3-main-too.sh`). The pattern made from `.kit/*` needs the slash. In a workspace, hiding the root's marker also gets round finding 9's fix (`s3-locked-r3-names.sh`, case 10). The repros run the hooks only: whether a real run's sandbox stops the command wasn't tried. Not in the notes.
- follow-up: a new git repo inside the tests directory takes its files out of the lock
  After `git init` in the tests directory, or a `.git` file written there, the guard takes that directory as the repo and finds nothing on its base. The run guard allows both. Same on main (`s3-locked-r3-main-too.sh`, and `s3-locked-r3-names.sh`, case 11). A repo whose `.git` is replaced by a file naming the pinned repo opens through the pin. Not in the notes.
- follow-up: in a workspace, an edit through a link that sits outside the workspace passes the guard
  The directory is looked up by the path as written, so no marker is found. Same on main (`s3-locked-r3-names.sh`, case 6). Close to the nested-link entry below. Not in the notes.
- limit: a repo with its own marker file can't have a pinned test in a workspace
  It fails closed (`s3-locked-r3-names.sh`, case 3). The notes cover only a marker between the root and the repo.
- limit: a marker above the workspace can make a pinned name match a linked worktree of another repo
  Dropped above (`s3-locked-r3-names.sh`, case 9). Binding the unlock to this checkout wouldn't clearly cover it; building the name from the run's own checkout would. Not in the notes.
- limit: a pin also opens a locked file of the same name ending in a newline
  Dropped above (`s3-locked-r3-main-too.sh`). Not in the notes.

Still holding from r1 and r2, all in the release notes:

- follow-up: `start` doesn't show the pinned rows, and the approval it checks is kept in the run file
  Something that can write the checkout between `approve` and `start` can add a row to plan.md and the run file and record the new hash; `start` accepts it and names no row (`s3-locked-r2-start-silent.sh`). Main has the same gap for the overlay's allow rules.
- follow-up: a nested marker file can switch the test lock off in a workspace
  With `PROTECTED_TESTS=none` in `libs/.wskit/kit.conf`, an existing test under `libs/` can be edited with no pin and no run. Same on main. Run again on this head: exit 0 (`s3-locked-r2-ws-marker.sh`).
- limit: a repo at the workspace's own root can't have a pinned test
  It fails closed. Run again on this head (`s3-locked-r2-ws-marker.sh`).
- limit: some spellings of the table are still read as nothing pinned
  `##  Pinned locked edits` with two spaces, `### Pinned locked edits`, a heading indented by a space, and rows without a leading `|`. `init` prints no rows, and the night blocks on the edit (`s3-locked-r2-init-edges.sh`).
- limit: a table quoted in a code fence counts
  An unindented example under the exact heading is pinned when its task exists, and `init` shows it; with the example's rows indented, `init` refuses (`s3-locked-r2-init-edges.sh`).
- follow-up: the test guard misses an edit through a link in another git repo inside the checkout
  Same on main (`s3-locked-nested-link.sh`).
- follow-up: bind the pinned unlock to this checkout
  Compare the approved directory's key with the checkout's. Needs a locked edit of `tests/test-kit-guard-tests-pinned.sh`.
- limit: a pin that can never match is accepted
  `init` takes `./tests/a.sh`, `tests//a.sh` or a file that doesn't exist. Nothing extra opens, and the night blocks on the edit. By reading.
- limit: a table over 1 MiB would pass `start` and unlock nothing
  Only the guard has the size cap. By reading.
- follow-up: what `hw_print_pins` prints keeps C1 control characters and Unicode direction marks
  U+202E in `change` is printed as it is (`s3-locked-r2-init-edges.sh`), and can reorder the line on some terminals. C1 by reading.
