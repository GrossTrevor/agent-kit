# core-0-9-0-fixes: release notes

The CHANGELOG lines and MIGRATION text for release 0.9.0 (S9 owns CHANGELOG.md, VERSION and README.md), the test files and
the known limits. Built from requirements.md (R1-R27), plan.md's "Defaults taken", D-1 A, D-2 A, D-3 A and the code on the
stage branch. It closes B-137, B-139, B-51, B-57, B-67, B-73 and B-229. B-124 stays open (D-1 A).

## CHANGELOG lines

**Changed: the default `SECOND_OPINION_ASK_CMD` runs at a workspace's root (B-137; R1 to R5)**
- It is now `codex exec --skip-git-repo-check "<prompt>"`. The old default failed at a multi-repo workspace's root, which
  isn't a git repo. A kit that sets its own value keeps it.
- ADAPTER.md says to keep both second-opinion values one bare command: a redirect, pipe or prefix takes the command out of
  a `sandbox.excludedCommands` pattern like `codex exec *`.

**Added: an install saves your local edits under `INSTALL_HOME` (B-139; R6 to R11)**
- Each install records every file and link under `INSTALL_HOME` in `~/.config/<KIT_NAME>/install-home.sha256`. The next one
  compares before it replaces anything. A file that differs from the record, or isn't in it, is saved under
  `~/.config/<KIT_NAME>/pending/install-home/`, with a diff where the new copy has the same file.
- The summary lists them under "Replaced (local edits saved):". With no record yet (the first install of 0.9.0 over an
  older one), it says it couldn't check.
- If comparing or saving fails, the install refuses and `INSTALL_HOME` is unchanged.
- An install that fails after the swap keeps the edits in `~/.config/<KIT_NAME>/.install-home-edits.*` and names the
  directory on stderr. The next install that works moves them to `pending/`.
- The kit's version of a kept header item under `~/install-home/` goes to `pending/install-home.kit/`.

**Added: a pinned row can be bounded to sum lines (B-51; R12 to R15)**
- In plan.md's `## Pinned locked edits`, a `change` cell of `sum lines: <source>, <source>` lets a run change only the sums
  of those sources in that file. A sum line is `<64 hex>`, two spaces and a name that is the source or ends in `/` and it.
- The test guard works out the file an edit would leave and compares it with the base branch. It refuses any other changed
  line, an added or removed line, and any edit whose result it can't work out. An edit that would take too much work to
  check is refused. A file that also has a whole-file row is bounded.
- `hawthorne` refuses a plan whose bounded row has an empty source, an absolute path, `..`, a glob or a control character.
- Whole-file rows, the approval hash and `pinned.json` are unchanged.

**Added: `moab close` files later tasks from the journal (B-57; R16 to R19)**
- `moab journal <campaign> add follow-up --text …` is a fifth kind of entry. `moab close` files each one in the backlog as a
  `follow-up`, lists the new ids under "Filed in the backlog" in `final-report.md`, and never proposes one as a lesson.
- If one can't be filed, close stops before the archive and says which are filed. Running it again files only the rest.

**Fixed: `kit-status --check` reports both missing lines of a backlog entry at once (B-67; R20)**
- An entry with neither a kind nor a status gives "no kind line" and "no status line" in one run.

**Changed: the next action leaves out rows that live in the backlog (B-73; R21, R22)**
- A ready tasks.md row ending in `(B-<n>)`, whose entry is open or specced, is no longer offered as `/overstreet <slug>
  (start …)`. When only such rows are ready, and nothing is in progress or blocked, the next action is `<slug>: N rows in
  the backlog`, with `next: B-<n> specced in <spec>` when one is specced. N counts every unfinished row of that kind.

**Fixed: the morning report could lose its steps to a cleaned temp file (B-229; R23)**
- `kit_review_units` exiting 3 now gives 0.8.3's steps even when its output file is gone.

## MIGRATION text

Under `## 0.8.3 to 0.9.0` in MIGRATION.md. No new adapter key.

Already in place, from T1, so S9 doesn't add it again: the paragraph on the new default `SECOND_OPINION_ASK_CMD`, and the
default cell in the `SECOND_OPINION_ASK_CMD` (0.8.0) row.

For S9 to add:
- The first 0.9.0 install over an older one can't tell local edits under `INSTALL_HOME` from the kit's files. If you have
  any, copy them before you install. From the second install on, they are saved to
  `~/.config/<KIT_NAME>/pending/install-home/`.
- `pending/` is replaced whole by each install, so copy what you want out of it before the next one.
- An installer run now refuses when `install-home.sha256` is a link or can't be read, when a file name in the kit or under
  `INSTALL_HOME` holds a newline, and when `~/.config/<KIT_NAME>` can't be read.
- A pinned row whose `change` text starts `sum lines:` is now read as a bounded row. Any other text means the whole file, as
  before.
- A script that reads `kit-status`'s next action sees the new backlog wording. `ready` in `--json` still lists every ready
  task.

## R24 to R26

The locked edits are the user's (`5178b0a`, D-1 A and D-3 A), made before the night. The night changed no locked test,
fixture, render sum, mock line, adapter key name, or skill or agent source. Each entry's case is in a new test file, shown
red on the code before its task and green after it, on both mock kits where it applies to both.

## Settled during the night

Details the plan left open, all inside the spec and reversible:
- **T2:** the edits are also kept outside the scratch directory until the summary has listed them, because an install that
  failed after the swap would have lost them (R9).
- **T3:** a bounded row with no usable source refuses the edit; the plan's wording would have opened the whole file. A
  bounded row is kept beside a whole-file row for the same file and task. With no base branch, a bounded edit is refused.
- **T4:** a title already in the backlog gets ` (journal line <n>)`, because `backlog add` refuses a repeated title and
  that would have blocked close for good. The entry's source text is the plan's, not design.md's.
- **T5:** work in progress and blocked tasks come before the backlog line. A task that stands for several rows counts as a
  backlog row only when every unticked one is.

## Test files

New: `tests/test-second-opinion-default-0-9-0.sh` (T1), `tests/test-install-home-edits-0-9-0.sh` (T2),
`tests/test-pinned-bounded-0-9-0.sh` (T3), `tests/test-moab-close-followups-0-9-0.sh` (T4),
`tests/test-status-backlog-rows-0-9-0.sh` (T5), `tests/test-steps-review-units-0-9-0.sh` (T6) and
`tests/test-fixes-review-r1b-0-9-0.sh` (the review fix round).

Locked edits, the user's: `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv`,
`tests/fixtures/render-0.4.0.sha256`, `tests/mocks/web/kit/adapter.conf`, `tests/test-hawthorne-second-opinion-0-8-0.sh`,
`tests/test-review-keys-0-8-0.sh` and `tests/test-second-opinion-timeout-0-8-1.sh`.

## Known limits

To file in the backlog at the check-in (a run can't write the backlog):

The installer:
- The next install that works replaces `pending/` whole, so a saved edit nobody has looked at is deleted then.
- After an install that failed past the swap, the next one can list files the kit itself changed as local edits, and the
  user's own copy may be the one named `<file>.earlier-1`. Nothing is lost.
- An edit made while the installer runs, between the comparison and the swap, isn't saved.
- A saved directory left by a failed install, whose files and directories clash with a new edit's, makes each install refuse
  until the user moves it. The error names it.
- An edited `rules/*.md` under `INSTALL_HOME` is saved without a diff.
- A mode-only change, an empty directory or a special file such as a FIFO under `INSTALL_HOME` isn't saved or listed.
- The `shasum` fallback was checked on Linux only, function by function, not on macOS.
- The record doesn't tell a link from a file: a kit's link replaced by a file holding exactly `symlink:<its target>` is
  replaced without being saved (review r2).
- An install stopped between its two moves leaves the old `INSTALL_HOME` beside the new one, as in 0.8.3 (review r2, read).
- An idea from review r1: when `diff` fails on a saved edit, warn instead of refusing the install. GNU diffutils before 3.4
  fails on any edited binary file.

The bounded row:
- The guard judges the edit it is given. Claude Code may also remove the newline after `old_string` when `new_string` is
  empty. That is from memory, not checked: the run's guard refused the command that would have. The guard refuses such an
  edit when the file on disk is as long as the base's copy; a file already changed outside the guard can still slip by one
  newline.
- Edits through Bash to a pinned file aren't seen, as in core-0-9-0-locked.
- `base_ref` returns a bare branch name, and git resolves a tag of the same name first, so a tag called `main` would change
  what the whole test guard compares with. Read, not reproduced; older than this stage.
- A source written in backticks in the `change` cell matches nothing, so the edit is refused.
- A bounded row for a file that isn't on the base branch doesn't bound it. Such a file isn't locked either, so the row opens
  nothing (review r2, read).
- An idea from review r1: warn on a `change` cell that nearly starts `sum lines:`, such as `Sum lines:`. It reads as a
  whole-file row, as R12 says.

`moab close`:
- An entry is recognised as filed by its campaign, journal line and stage. If a closed campaign's archive is moved away and
  its name reused, a new follow-up on the same line and stage is taken as filed.
- The hawthorne and moab skills still name four journal kinds, so a night's lead doesn't learn of `follow-up` from them. That
  is a pinned-source edit.

`kit-status`:
- A `(B-<n>)` on a wrapped second line of a tasks.md row isn't seen.
- The backlog line doesn't mention an untagged task that waits only on a backlog row.

B-124 (codex waiting on an open stdin) is still open. The 10-minute limit on a second opinion stays as the backstop.
