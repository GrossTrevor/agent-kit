fix-needed

Branch `ship/core-0-9-0-s3-core-0-9-0-locked` at 7b3cf1a against `main` (582056e), round r2, on the fix round fb95b63..7b3cf1a. Spec: `docs/specs/core-0-9-0-locked/`. Round r1 is in `core-0-9-0-s3-core-0-9-0-locked-r1.md`.
The repros are in `.agent/review/ship/repro/`; each runs with `bash <path>` on a mock kit, under a throwaway HOME, and writes nothing in the checkout.

One finding, medium: finding 4's hole is closed for a symlink and still open through a nested marker file. Everything else in the fix round holds.

Codex second opinion: run, both ways (`codex review --base main`, and `codex exec` with the REVIEW.md prompt). None of its four findings is confirmed; they are under Dropped, marked `codex`.

## Round r1's findings

Each r1 repro was run on the head. `tests/test-plan-pins-review-r1-0-9-0.sh` was also run on a copy of fb95b63 (the code before the fixes): 176 of its 495 cases there fail, with at least one for each of the eight findings.

- 1, high: fixed. `approve` and `resume --new-overlay` print every row, the one added overnight included.
- 2, medium: fixed. The swapped row no longer reaches `pinned.json`; the session's edit of `tests/evil.sh` is blocked.
- 3, medium: fixed. `init` refuses the row, and no raw escape is printed.
- 4, medium: fixed for the link it named (exit 2 now). The same opening is left through a marker file: finding 9.
- 5, medium: fixed. Moab's preflight prints the note that names the file.
- 6, low: fixed for the three shapes it named. Other spellings are in the backlog.
- 7, low: fixed. `init` refuses, naming plan.md and the NUL byte.
- 8, low: fixed. 2000 rows go through `init`, and no empty run file stays behind.

## Confirmed

- [confirmed] 9, medium, hooks/kit-guard-tests.sh:84: in a workspace, a locked test that isn't pinned opens once a marker file sits between the workspace root and its repo. `KS_CFG` is the nearest directory above the file that holds the marker, so a lead that writes `libs/.wskit/kit.conf` makes the guard name `libs/api` as `api`, and a pin of `api/tests/x.sh` opens `libs/api/tests/x.sh`. The run's own guard lets a Write or a `cp -r .wskit libs/` make that file. It breaks R10 and R14, and release-notes.md:105-107's "It never opens through another repo's pin". It needs what r1's finding 4 needed: a pinned top-level repo with the same directory name as a nested one. With a kit that trusts config files (`kit_config_file`), main blocks the same edit, so there the branch brings the hole; without one, main already has a wider hole by the same file (Backlog). Repros: `.agent/review/ship/repro/s3-locked-r2-ws-marker.sh` and `.agent/review/ship/repro/s3-locked-r2-marker-guard.sh`. Output: `libs/api/tests/x.sh (not): exit 2`, then after the marker `libs/api/tests/x.sh (not): exit 0`; `run guard, Write of libs/.wskit/kit.conf: exit 0`; `config trust on, nested marker, libs/api/tests/x.sh (not pinned): exit 0`, and on main `exit 2`. Smallest fix, which only tightens: build the name only when no enabled root sits above the one found, so line 84's test becomes `[[ "$pin" == "$KS_CFG"/* ]] && ! kc_find_root "${KS_CFG%/*}/" >/dev/null`. `.agent/review/ship/repro/s3-locked-r2-fixcheck.sh` applies it to a scratch copy: both repros then give exit 2, the pinned file and its linked worktrees still open, and `test-kit-guard-tests-pinned` (321) and `test-plan-pins-review-r1-0-9-0` (517) pass. No other test file was run on that copy. Locked edit: none; the case goes in a new test file. Source: claude

## Dropped

- [dropped] Pinned rows in a run file with reordered JSON keys make `start` refuse (codex, P2): by reading true, not run. It fails closed, and nothing in the core reorders the keys.
- [dropped] A pin works in another checkout that holds the same path (codex, P1): r1 dropped it too. It's a known limit in the release notes, and binding it needs a locked edit (Backlog).
- [dropped] `pp_owns` skips a path with neither `/` nor `.`, such as `Makefile` (codex): design.md says such backticked words aren't paths.
- [dropped] "Tests locked since plan.md was last committed" isn't printed at a usual prep (codex): plan.md's Defaults decide it, and the release notes say so.
- [dropped] `cmd_approve` and `hw_write_approved` recording or writing from a failed, empty or cut read: none found, by reading. A failed `cat` dies; an empty or cut snapshot gives a hash that never matches the live file, so nothing starts.
- [dropped] `hw_plan_pins`' temp file: nothing left behind after a pass or a refused row. With no usable TMPDIR `init` refuses on main as well (`s3-locked-r2-init-edges.sh`).
- [dropped] The guard's workspace branch refusing a legitimate pin: a trailing slash on the cwd, a doubled slash, and linked worktrees inside and outside the workspace all open the pinned file and no other (`s3-locked-r2-ws-marker.sh`). The one exception, a repo at the workspace's own root, is in the backlog.
- [dropped] `hw_print_pins` on odd input: an array, a run file without `.pinned`, null and empty input are right. It fails with a jq error only when a row isn't an object, and the guard refuses such a file whole.
- [dropped] `pp_table`'s new refusals breaking a real plan: all 39 plan.md files in `docs/specs/` read as before, with no refusal.

## Checks

- `agent-verify diff`: one "Needs attention" item, the guard `hooks/kit-guard-tests.sh`, which the spec asks for (R9 to R14). No dependency change and no deleted test.
- `agent-verify fast` and `full` weren't run on this head, as briefed, and I read no verify log for it: the lead's `full` is still to come.
- Release notes and MIGRATION.md match the code, apart from the sentence finding 9 makes false and the two limits marked below as missing from the notes.

## Refused command

The shell guard refused one Bash command, and I went on without it: "Blocked by web-agent-kit guard: this puts the user's own Hawthorne or Moab command behind a scheduler or into an environment with CLAUDECODE cleared or set." It only searched files:

```
cd /home/trevorgross/kits/agent-kit-core; grep -n -i "forg\|start\b.*approv\|known limit" docs/specs/core-0-9-0-approve/{requirements,design,decisions,release-notes}.md | cut -c1-330 | head -50; grep -n "hawthorne\" resume\|hawthorne resume\|bin/hawthorne" lib/moab/stage.sh | head; grep -rn "pp_table\|hw_plan_pins\|hw_print_pins" lib bin hooks | grep -v "^lib/plan-pins.sh"; grep -n "PROTECTED_PATHS\|ENABLE_MARKER" lib/hawthorne/policy.sh hooks/hawthorne-guard.sh | head
```

So I didn't check whether S2's documents already decide the first backlog entry below.

## Backlog

- follow-up: `start` doesn't show the pinned rows, and the approval it checks is kept in the run file
  Something that can write the checkout between `approve` and `start` can add a row to plan.md and the run file and record the new hash; `start` accepts it and names no row (`s3-locked-r2-start-silent.sh`: `start exit 0`, `pinned.json: ["tests/good.sh","tests/evil.sh"]`, guard `exit 0`). Main has the same gap for the overlay's allow rules (the same script with `rule`). Printing the rows in `start`, and in a `resume` that writes the first copy, would show it. Not in the release notes' known limits.
- follow-up: a nested marker file can switch the test lock off in a workspace
  With `PROTECTED_TESTS=none` in `libs/.wskit/kit.conf`, an existing test under `libs/` can be edited with no pin and no run. Same on main (`s3-locked-r2-ws-marker.sh`). The run guard's `PROTECTED_PATHS` patterns match from a repo's or the workspace's root only.
- limit: a repo at the workspace's own root can't have a pinned test
  The guard blocks `tests/r.sh` and `<workspace directory>/tests/r.sh` alike; before the fix round the second spelling opened. It fails closed (`s3-locked-r2-ws-marker.sh`). Not in the release notes' known limits.
- limit: some spellings of the table are still read as nothing pinned
  `##  Pinned locked edits` with two spaces, `### Pinned locked edits`, a heading indented by a space, and rows without a leading `|`. `init` prints no rows, and the night blocks on the edit (`s3-locked-r2-init-edges.sh`).
- limit: a table quoted in a code fence counts
  An unindented example under the exact heading is pinned when its task exists, and `init` shows it; with the example's rows indented, `init` refuses (`s3-locked-r2-init-edges.sh`).
- follow-up: the test guard misses an edit through a link in another git repo inside the checkout
  Same on main. Still `exit 0` on this head (`s3-locked-nested-link.sh`).
- follow-up: bind the pinned unlock to this checkout
  Compare the approved directory's key with the checkout's. It would also cover finding 9. Needs a locked edit of `tests/test-kit-guard-tests-pinned.sh`.
- limit: a pin that can never match is accepted
  `init` takes `./tests/a.sh`, `tests//a.sh` or a file that doesn't exist. Nothing extra opens, and the night blocks on the edit. By reading.
- limit: a table over 1 MiB would pass `start` and unlock nothing
  Only the guard has the size cap. By reading.
- follow-up: what `hw_print_pins` prints keeps C1 control characters and Unicode direction marks
  U+202E in `change` is printed as it is (`s3-locked-r2-init-edges.sh`), and can reorder the line on some terminals. C1 by reading.
