# core-0-8-2: 0.8.2, merged stages, review verdicts and the change report's paths

Four kit issues the work-kit triage filed on 2026-12-15 (B-132, B-133, B-134, B-135), and the release that ships them.
A patch release: fixes only (roadmap R2, repo D-8 A). Roadmap rows K-18 to K-21 and REL-0.8.2.

**Status:** approved by the user, 2026-12-15.

**Open decisions:** none.

**Already decided:**
- core-0-8-2 D-1 A (2026-12-15): `hawthorne spec <slug> done` refuses an unapproved review once, then finishes the spec
  as not ready (R10 to R16).
- core-0-8-2 D-2 A (2026-12-15): 0.8.2 corrects the hawthorne and moab skills; the user edits the 4 locked sums (R17,
  R25).
- core-0-8-2 D-3 A (2026-12-16, raised by the planner): `git cherry` ignores white space, so R4(c) also compares the
  exact patches.
- core-0-8-2 D-4 A (2026-12-16, raised by the planner): a refusal already sets the phase to `review`, and the report warns
  about a refused spec the run didn't finish (R13, R15).
- core-0-8-2 D-5 A (2026-12-16, raised by T2's test-writer): patch ids ignore line numbers, so R4(c) also checks that the
  branch's change is at the same place (R4).
- roadmap-1-0 D-10 A (2026-12-15): these four entries, before v0.9.0, with a target of 2026-12-16.
- repo D-8 A, roadmap R2: a patch adds no adapter key and no command, and changes no default.
- roadmap-1-0 D-6 A: /spec sets each entry `specced core-0-8-2`; the release ticks the rows, and each entry is set
  `done` once the release lands.
- From release-0-6-0 to core-0-8-1: the tarball is built once, after the last review round; release notes list test
  files from the diff, checked again after every fix round.

## Context
**The problem.** Four places where the kit tells the user something untrue:
- `moab status` keeps asking for a merge "before S4 can start from the base" after S4 was prepared stacked on S3 (B-132).
- After a rebase or squash merge, `hawthorne init` says a done task's code is missing from the base when it's there, and
  refuses the next stage. Recording the merge at the check-in doesn't help (B-133).
- A run can finish a spec, and hand it over as ready, while the review on disk still says `fix-needed` (B-134).
- `agent-verify diff` says LOW for a change to a risk path whose name git quotes (B-135).

**B-135 is wider than filed.** Probed on 0.8.1 with the web mock, 2026-12-15, each expected to be RISK:

| change | 0.8.1 says |
|---|---|
| untracked `migrations/one two.ts` | LOW |
| untracked or **committed** `migrations/é.ts` | LOW |
| deleted protected test `tests/é.test.ts` | LOW, and "test files deleted" doesn't list it |
| `git mv migrations/old.ts lib/old.ts`, staged or committed | LOW |

The committed cases matter most: a branch is reviewed committed. Semgrep's list of untracked files
(`lib/verify/scan.sh:212`) reads quoted names the same way and drops them (found by reading; not reproduced).

**Who it's for:** the user, who merges and checks in by these outputs, and every kit that syncs 0.8.2.

**Why now:** v0.9.0's campaign prepares stacked stages, merges them and reads change reports every night.

## Requirements

### B-132 (K-18): `moab status` and a stacked stage
- R1. THE "merge <stage>'s review before … can start from the base" line SHALL name only the dependents that haven't
  finished and whose recorded `.from` isn't that stage.
- R2. WHEN no dependent is left to name THE line SHALL NOT be printed. The check-in's "Reviews to merge" section still
  lists the stage until it's merged.
- [PROPERTY] R3. For a campaign where no stage records a `.from`, `moab status`, its `--json` and
  `kit-status campaign` SHALL print what 0.8.1 prints, byte for byte.

### B-133 (K-19): a rebase or squash merge counts as merged
- R4. A branch SHALL count as held by a start point, in one repo, when any of these is true:
  (a) it is an ancestor of the start (0.8.1's test);
  (b) merging it into the start would leave the start's tree unchanged;
  (c) no commit between the start and the branch is a merge, `git cherry <start> <branch>` lists at least one commit and
  marks none `+`, and each of those commits' exact patch, white space included (`git patch-id --verbatim`), is the patch
  of a commit the start has and the branch doesn't (D-3); and merging the branch into some commit the start has and
  the branch doesn't would leave that commit's tree unchanged (D-5).
  IF git fails during a test THEN that test SHALL count as false.
- R5. `hawthorne init`'s check on done tasks SHALL use R4.
- R6. WHERE init is given `--campaign <c>/<s>` THE check SHALL also count a done task's branch as held when a stage of
  that campaign has a `merged_at` (seen in git or recorded with `--merged`), one of that stage's recorded tips in that
  repo contains the branch, and the start is the base or contains the base's tip.
- R7. Moab's own merge detection SHALL use R4 for each recorded tip, so a squash or rebase merge is noticed without
  `--merged`. `--merged` keeps working, also on a stage already seen as merged.
- [PROPERTY] R8. For a done task's branch that changes a file in a way neither the start nor, under R6, a merged stage
  holds, init SHALL refuse with exit 2 and write nothing, whatever mix of merged, rebased, squashed, partly picked and
  unmerged branches surrounds it.
- R9. THE refusal SHALL keep 0.8.1's text and add one line: if the branch was squash-merged and the code changed again
  since, git can't tell, so check it, then rename or delete the branch.

### B-134 (K-20): a spec isn't ready while its review says otherwise (D-1)
- R10. WHEN `hawthorne spec <slug> done` runs without `--partial` THE command SHALL read line 1 of the spec's review
  file: the status file's review link if there is one, else the first REVIEW_PATHS entry that exists, with `{branch}`
  filled with the run's ship branch. A line starting with `approve`, in any case, is an approval, as in
  `kit-status --check`.
- R11. WHEN it is an approval THE command SHALL do what 0.8.1 does.
- R12. WHEN the review file doesn't exist THE command SHALL do what 0.8.1 does, and print one line saying that no
  review was found and where it looked.
- R13. IF the verdict is neither an approval nor `spec-question`, and the run hasn't refused this spec before, THEN the
  command SHALL exit 2, leave the spec unfinished, record the refusal in the run file, set the spec's phase to `review`
  (not for a spec this run covers only in part), and say: the verdict, the file, to run the reviewer again on the ship
  branch's head with its new verdict in that same file, never to edit the verdict by hand, and that the next call
  finishes the spec either way. (D-4)
- R14. WHEN the verdict is still not an approval on a later call, or is `spec-question` on any call, THE command SHALL
  finish the spec as **not ready**: exit 0, record the verdict in the run file, and set the spec's phase to `review`
  instead of `verified` or `handoff`, whatever the evidence says. A spec this run covers only in part keeps its phase,
  as in 0.8.1.
- R15. THE morning report SHALL say, first under the spec's heading in Morning actions, that it isn't ready, with the
  verdict and the review file, for a spec finished as not ready and for one that was refused and that the run didn't
  finish. (D-4)
- [PROPERTY] R16. For every sequence of verdicts, `hawthorne spec <slug> done` SHALL refuse a spec at most once per run
  for its verdict, so a review that never approves can't hold up a run; and the phase SHALL NOT become `verified` or
  `handoff` through this command unless the review approves or doesn't exist.
- R17. The hawthorne skill's **`spec`** step SHALL say to run the reviewer again after the fix round, before
  `hawthorne spec … done`, and what a refusal means. The moab skill's check-in step 3 SHALL say Moab also sees most
  squash and rebase merges, and that `--merged` is for one it missed. (D-2)

### B-135 (K-21): every changed path, read exactly
- R18. THE change report and `kit_changed_source` SHALL read changed paths from git NUL-separated, through one shared
  function, so a path with a space, quote, backslash, tab or non-ASCII character is the file's real name. A newline in
  a name is printed as `\n`, as `hw_tree_dirty` does, so the list stays one path a line.
- R19. WHEN a file is renamed, committed or not, both its old and its new path SHALL be in the list.
- R20. THE report's "Test files deleted" list SHALL be read the same way, so a deleted protected test is listed whatever
  its name.
- R21. THE semgrep scan's list of untracked files SHALL be read NUL-separated, so a new file with a quoted name is
  scanned.
- R22. IF git fails while listing the changed paths THEN `agent-verify diff` SHALL fail at "changed files", as `fast`
  does, instead of reporting on an empty list; `kit_changed_source` still returns 1, and the Stop gate still refuses.
- [PROPERTY] R23. For a repo whose changed paths hold only letters, digits and `._/-`, with no rename, the report, its
  counts, `kit_changed_source`'s output and the Stop gate's decision SHALL be 0.8.1's, byte for byte.
- [PROPERTY] R24. For generated file names (spaces, quotes, backslashes, tabs, newlines, accents, `->`, leading dashes),
  `kit_changed_source` SHALL list exactly the changed files, in both mocks, whether untracked, modified, staged,
  deleted or committed.

### The user's locked edit (D-2)
- R25. `tests/fixtures/render-0.4.0.sha256` SHALL get 4 new sums (the hawthorne and moab skills, web and workspace) and
  one header line naming core-0-8-2. The user makes it, from an action script the lead writes once the skill text is
  final, before the branch's `full` run; no agent edits it.

### Release (REL-0.8.2)
- R26. VERSION SHALL be `0.8.2`, and CHANGELOG.md's first `## ` heading `## 0.8.2 (<date>)`, the release commit's UTC
  date. The entry says it is a patch (no adapter key, command, flag or default), then has one bullet per entry naming
  its B-id and row, "Tests:" with the files `git diff --name-only v0.8.1 HEAD -- tests/` shows, re-run after every fix
  round, and **Known limits**.
- R27. MIGRATION.md SHALL gain `## 0.8.1 to 0.8.2`: the sync and reinstall steps; no new keys; that a change report may
  now say RISK where it said LOW, and why; that a lead may now be told to run the reviewer again; and whether a run
  prepared under 0.8.1 must be approved again, checked against `hw_approval_hash` and the diff, not assumed.
- [PROPERTY] R28. `KA_KEYS`, every key's default and `KA_FUNCTIONS` SHALL equal v0.8.1's.
- R29. The branch SHALL get a review with the second opinion before release-check. K-21 changes code the Stop hook
  runs, so a fix round of it gets its own review (AGENTS.md), and every fix round's brief forbids changes beyond the
  findings it names.
- R30. Only after the last review round, `tools/release-check.sh` SHALL print `release-check: PASS 0.8.2`, and
  `tools/make-release.sh` SHALL build the tarball and its `.sha256` once.
- R31. The v0.8.2 roadmap rows SHALL be ticked on the release branch, and B-132 to B-135 set `done` on main by the lead
  after the user merges.
- [PROPERTY] R32. Nothing syncs the release into a kit, runs `tools/kit-install.sh` for real, tags, pushes, merges,
  opens a PR or publishes.

### Every task
- R33. Existing test files stay unchanged; new cases go in new files, mode 100755, `shellcheck -x -S style` clean from
  the repo root, with no run of twelve digits. Mocks take additions only. Nothing kit-specific and no person's name.
  `agent-verify full` PASSes on the branch's head.

## What changes, and what must not
Changes: `lib/moab/view.jq` (K-18); `lib/common.sh`, `lib/moab/stage.sh`, `lib/hawthorne/run.sh` (K-19);
`lib/hawthorne/run.sh`, `lib/hawthorne/report.sh` (K-20); `lib/kit-common.sh`, `lib/verify/diff.sh`,
`lib/verify/scan.sh` (K-21); `skills/hawthorne/SKILL.md`, `skills/moab/SKILL.md` and the locked sums (D-2); new
`tests/test-*-0-8-2.sh` files; `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, the roadmap and the backlog.
Must not change: `lib/adapter.sh`, ADAPTER.md's key rows, every hook file and guard, the installer, the fold's ancestry
checks, `hawthorne task … done`, any existing test file or any fixture besides R25's, and any kit.

## Out of scope
- B-136 to B-139 (v0.9.0) and B-140 (a known limit).
- `hawthorne task … done` and the fold keep strict ancestry: there a task is merged by the lead, never squashed (B-133).
- Whether a night with a not-ready spec still counts as clean for `UNATTENDED_NIGHTS=2`. It does today; T7 files it in
  the backlog.
- Checking that the approving review read the branch's current head. Only the verdict is checked.
- A renamed test file still isn't listed under "Test files deleted" (git sees a rename, not a deletion); R19 does put
  its old path in the changed files.
- The stack modules' own manifest lists (`lib/stacks/py.sh:23`, `js.sh:27`) also read quoted names; T7 files it in the
  backlog.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, the decisions answered | none |
| M2 | release-check PASS 0.8.2 and the tarball built | 2026-12-16 |

M2 is roadmap-1-0's v0.8.2 target (D-10 A). The user gave no date for M1.
