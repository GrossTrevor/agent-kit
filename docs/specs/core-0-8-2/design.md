# core-0-8-2: design

Four fixes and a release, one spec, one branch. No adapter key, command, flag, default, hook file or installer change.
K-18 and K-21 are independent. K-19 and K-20 both edit `lib/hawthorne/run.sh`, so K-20 follows K-19.

## K-18 (B-132): the waiting line
In `lib/moab/view.jq`, the `waiting` entry for a finished, unmerged stage computes its dependents once:

```
(.stages[] | select(.status == "finished" and (.merged_at | not)) | . as $s
  | [$c.stages[] | select((.deps | index($s.id)) and .status != "finished" and .from != $s.id) | .id] as $d
  | select($d | length > 0) | "merge \($s.id)'s review before \($d | join(", ")) can start from the base")
```

`moab prep` already records `.from` (null when not stacked, and null again if the stage is prepared afresh from the
base), so nothing new is stored. `moab status`, the check-in and `kit-status campaign` share the view.

## K-19 (B-133): `git_holds`
One function in `lib/common.sh`, which both `bin/hawthorne` and `bin/moab` load:

```
git_holds <repo> <start> <ref>:   0 when <start> holds everything <ref> has
  (a) git merge-base --is-ancestor <ref> <start>
  (b) git merge-tree --write-tree <start> <ref>  exits 0 and prints <start>^{tree}
  (c) git rev-list --merges <start>..<ref> is empty; git cherry <start> <ref> exits 0, non-empty, no "+" line; and
      every commit in <start>..<ref> has its git patch-id --verbatim among those of <ref>..<start>; and (b) holds at
      one of the commits in <ref>..<start>, with that commit as the start
```

- Probed on git 2.53: (b) sees a squash of several commits, a rebase and a cherry-pick, also after later unrelated
  commits. It fails when the base has since changed the same lines (a conflict), where (c) still sees a rebase.
- `git cherry` leaves merge commits out, so a branch holding one could lose what its merge resolved; that is why (c)
  requires none.
- `git cherry` ignores white space, so in Python or YAML it can call different code the same; the verbatim comparison
  is there for that (D-3). It needs git 2.39; an older git fails (c), and init refuses as 0.8.1 does.
- Patch ids ignore line numbers, so the same lines added to another of two identical blocks look the same. (b) at an
  earlier commit tells them apart, and still sees a rebase whose lines changed later (D-5).
- Output is captured and compared, never piped to `grep -q` (AGENTS.md Traps). Any failure is "not held": init then
  refuses and Moab leaves the stage unmerged, as today. `merge-tree --write-tree` needs git 2.38, which Moab's preflight
  already needs; an older git fails (b) and loses nothing.
- (b) writes unreferenced objects into the repo's object store, as preflight's does. It changes no ref, index or file.

**Why the record is needed too (R6).** Tasks in a stage build on each other. If T2 changed T1's lines and the stage was
squashed, the base never held T1's version, so no git test can match T1's branch. The stage's own tip does match, or the
user recorded it. So init asks: is this branch inside a tip of a stage that merged? `campaign.json` holds `merged_at`
and `.tips[] = {repo, branch, sha}`; `hw_unmerged_done` reads them when `--campaign` is given, and checks
`merge-base --is-ancestor <task branch> <tip sha>` in that repo. The start must be the base or contain the base's tip,
because the record says only that the base has the work. A missing or unreadable `campaign.json` adds nothing.

`mb_detect_merges` swaps its `--is-ancestor` line for `git_holds`; its comment, which says a squash isn't seen, is
corrected. A stage counts only when every tip in every repo is held, as today.

Not changed: `run.sh:574` (`task … done`), `1009`, `1029` and `1092` (the fold) and `report.sh:151`, `251`.

## K-20 (B-134, D-1 A): the verdict gate in `cmd_spec`
After the arguments and the verify line are checked, and before the change report is kept or any state is written:

| review's line 1 | first call | later calls |
|---|---|---|
| `approve…` | finish, as 0.8.1 | the same |
| no file | finish, as 0.8.1, plus one line | the same |
| `spec-question…` | finish, not ready | finish, not ready |
| anything else, an empty line included | refuse, exit 2 | finish, not ready |

- `--partial` skips the gate: that path has no review by design.
- State: `.specs[].review_refused = {at, verdict, path}` on a refusal, and `.specs[].not_ready = {verdict, path}` on a
  not-ready finish. Both are absent otherwise, so an approved run's file has 0.8.1's fields. Neither is in
  `hw_approval_hash`.
- `hawthorne next` offers the spec again after a refusal, since `.finished` is still false. The count lives in the run
  file, so a restarted or resumed lead can't reset it.
- The review path: the status file's `.links.review`, else REVIEW_PATHS as `review_path` fills them, but with the run's
  ship branch. A stage whose reviewer wrote to `ship/<slug>` instead reads as "no review file", and the line says which
  path was looked for.
- A missing review doesn't refuse. A kit may have no reviewer, the locked runs finish specs without one, and
  `kit-status --check` already reports a missing review.
- Not ready, and a refusal (D-4): `hw_kit set <slug> phase review`, except for a spec the run covers only in part. The verifier may have set `verified` already, and `set` may move a phase
  back unless the user marked it. The evidence file is still recorded.
- The report's line goes directly under `### <slug>`, before "Partial:", "Stacked:" and "Evidence:", through `hw_clean`
  like other free text: "**Not ready:** the review's verdict is `fix-needed` (`<path>`). Read it before you push this."
  The push steps stay, as they do for a partial spec. It is printed for `.not_ready`, and for `.review_refused` while
  the spec isn't finished: a run can stop between the refusal and the second call (D-4).

### State machine
Per spec, per run: `open → refused → finished` or `open → finished`, where finished is ready or not ready. There is no
path back to `open` and at most one visit to `refused`. No formal model: three states and one writer, and R16's property
test covers every sequence of verdicts.

## K-21 (B-135): `kc_changed_paths`
One function in `lib/kit-common.sh`, the only place that parses git's path output for a change list:

```
kc_changed_paths <repo> [--files] [<base>]:  changed paths, one a line, sorted, unique; 1 if git fails
  status --porcelain -z --untracked-files=all   → "XY path"; for R or C the next record is the old path
  diff --name-only -z --no-renames <base>...HEAD, when a base is given
```

- NUL can't go through `$(…)`, so each command is read with `while IFS= read -r -d ''` from a process substitution that
  ends in an exit sentinel, as `hw_repo_dirty` does, but with git's stderr left visible: a locked test wants the error
  shown. A missing or non-zero sentinel returns 1 (AGENTS.md Traps).
- An R record lists both paths. A C (copy) record lists only the new one: the old file didn't change.
- `--files` applies `kc_repo_changed`'s filter (an existing path that isn't a regular file is dropped) to the real name,
  before a newline in it becomes `\n`. The report calls it without, as 0.8.1 does.
- `kc_repo_changed` and `diff_collect` apply their own excludes afterwards, unchanged. The excludes now match the real
  name, so a changed `my notes.md` is excluded or not exactly as `notes.md` is.
- `removed` in `diff_collect` reads `--diff-filter=D -z` in the same style, keeping rename detection, so a moved test
  isn't called deleted.
- `scan.sh:212` becomes `ls-files -o --exclude-standard -z`, as line 466 already is.
- Stack modules get `AV_CHANGED` as before, one path a line (ADAPTER.md), now with real names.

## Failure modes
- K-18: none new; a campaign file without `.from` reads as null, which is never a stage id.
- K-19: the dangerous error is calling unmerged work merged, so every doubt is "not held" and R8 is a property test. The
  remaining false refusal (a squash, then the same lines changed, outside a campaign) is named in the message.
- K-20: the dangerous errors are a stuck run (R16 bounds it) and a false "ready" (the phase can't advance).
- K-21: the dangerous error is an empty list read as "nothing changed", so a git failure fails closed in both callers.
  A branch may now read RISK where 0.8.1 said LOW.

## Security and privacy
K-21 closes a way past the change report and the untracked-file scan by naming a file oddly. K-20 stops a run from
presenting unapproved work as ready. No secrets, network access or new permissions. The review's line 1 is free text
from an agent, so the run file and the report treat it as data (`jq --arg`, `hw_clean`).

## User actions
The locked edit (R25, D-2 A), the push, the PR, the merge and the tag. The lead gives each as a copy-ready
step.

## Formal model
None (see K-20's state machine).
