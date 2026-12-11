# core-0-8-0-ratchet: release notes

The CHANGELOG lines and MIGRATION text for release-0-8-0 (which owns CHANGELOG.md, VERSION, README.md and
MIGRATION.md), the new test files and the known limits. Built from requirements.md, the decisions of this spec
(`kit-status decision list core-0-8-0-ratchet`, D-1 A among them) and the merged `feat(Tn)` commits, with the wording
read from `lib/verify/ratchet.sh`, `bin/agent-verify`, the `counts` sections of `lib/stacks/js.sh` and `py.sh`, and
ADAPTER.md's "Lint ratchet" paragraph.

## CHANGELOG lines

A minor release addition: a lint and typecheck ratchet. With no baseline file committed, a kit's lint and typecheck
steps run as on 0.7.0.

**New: `agent-verify ratchet [--accept]`**
- Counts the lint and typecheck findings of every package of every applied module (all packages, whatever changed), in
  every repo of a workspace. It writes `.agent/ratchet/current.tsv` and `.agent/ratchet/report.md` and prints one line:
  `RATCHET: <n> rows, <a> above the baseline, <b> below, <c> packages not counted. Report: .agent/ratchet/report.md`.
- Exits 1 when a count rose above the baseline (a file with no baseline row counts as above) or a `counts` call failed;
  a package a module can't count (exit 3) is listed under "Can't count" and doesn't fail the run on its own.
- `--accept` writes each repo's baseline from the current counts (`lint-baseline.tsv`, sorted, not committed) and is the
  user's to run: it refuses inside Claude Code, as a kit `user` mode does. It writes nothing when a count failed, or when
  the baseline's directory doesn't exist.
- `ratchet` is now a core mode name in `kit-info health`.

**New: a module's `counts <lint|typecheck> <dir>` verb**
- Prints `<file><TAB><count>`, one line a file with findings. Exit 3 means the module can't count that kind. Any other
  non-zero exit fails the counts call.
- js: for lint, eslint's JSON messages per file; for typecheck, `tsc --noEmit --pretty false` errors per file, with `-`
  as the file for an error that has no file.
- py: for lint, ruff's JSON per file. py typecheck can't count, so it exits 3.

**New: the held step, and the risen failure**
- When a lint or typecheck step fails and the baseline covers it, the step is held: a count that has not risen above the
  baseline in any file turns the failure into a WARN, `<module> <kind> <dir>: held by the ratchet, <n> findings,
  baseline <m>`, and the run goes on.
- When a file's count rose, the step still fails, and the failure lists each one as `ratchet: <file> <old> → <new>`.
- When the counts can't be read, the failed step stands and says why.

**New: `lint baseline` in the change report and in `full`**
- `agent-verify diff` lists `lint baseline` among Needs attention (RISK) when the branch or the working tree changed the
  baseline file.
- `agent-verify full` prints a `lint baseline: <path>` line (the repo's name before it in a workspace) with the other
  attention lines before the summary.

## MIGRATION text

For MIGRATION.md's "0.7.0 to 0.8.0" section:

No new adapter key. Nothing is required: with no baseline file, lint and typecheck steps run as before.

- A kit mode named `ratchet` now FAILs `kit-info health`, as the core's other mode names do. Rename it.
- To adopt the ratchet, the user runs `agent-verify ratchet --accept` in their own shell, reviews the baseline and
  commits it. The file is `lint-baseline.tsv` in the directory of the first `REPO_CONFIG` entry (the repo root, when
  that entry has no directory).
- The baseline is read only from the merge-base (the base branch's copy), so a branch can't loosen it for itself: the
  baseline a branch commits takes effect once merged.

## Test files

New under `tests/` since the stage started (`git diff --name-only 100325750d721bf64f95393c97cefc34511abeee HEAD --
tests/`):
- `tests/test-verify-ratchet-0-8-0.sh`
- `tests/test-verify-ratchet-counts-0-8-0.sh`
- `tests/test-verify-ratchet-mode-0-8-0.sh`
- `tests/test-verify-ratchet-review-r1-0-8-0.sh`

Re-check this list against the diff after the review's fix round, whose new tests are the ones missed.

## Known limits

- Renames: a renamed file has no baseline row under its new name, so it counts as new (above the baseline) until the
  baseline is accepted again.
- pyright and mypy findings aren't counted (py typecheck exits 3).
- A commit straight onto the base branch (design section 6): the baseline is read from the merge-base, so there the
  baseline and the code it covers arrive together.
- `--accept` isn't covered by the shell guard or a run's policy, unlike a kit `user` mode; it has only the Claude Code
  and terminal check (D-1 A).
- The verify skill doesn't name the mode yet: `skills/verify/SKILL.md` can't change while skills are pinned by
  `tests/fixtures/render-0.4.0.sha256`.
- A first `REPO_CONFIG` entry under `.agent/` puts the baseline there, where `diff` never looks and git usually ignores
  it.
- In js scripts, quoted arguments, backslashes, newlines and the characters the shell rewrites (`$`, `~`, `{`, `!`, `#`)
  make `counts` answer 3 (for example `eslint 'src/**'`, `eslint ${DIR:-src}`). `* ? [` patterns still count.
- js `counts` answers 3 for a package with a `pre<script>` or `post<script>` for its lint script or its typecheck script,
  because npm runs them and a count can't see them. Such a step fails as on 0.7.0.
- js typecheck keys are root-relative with `..` resolved. A tsc path that still lies outside the root after that stays
  an absolute, normalised path.
- Follow-up: the driver doesn't refuse to hold a failed step whose counts total 0 (the review's backstop). The locked
  R8 property in `tests/test-verify-ratchet-0-8-0.sh` expects a hold when every count is at or below its baseline, zero
  findings included, so it needs a locked-test edit first.
- Follow-up: a step killed by a signal (exit 128 or more) can still be held. Consider holding only on exit 1 or 2.
- Follow-up: ADAPTER.md's `counts` row should say that a module answers 3 unless every way the step can fail shows up in
  its count (ADAPTER.md was outside the fix round's files).
- Follow-up: a run with a guard key from the environment (`BASE_BRANCH`) can still write a trusted stamp; this predates
  the ratchet.
- `ratchet --accept` across several repos isn't atomic: a failed write in a later repo leaves earlier repos written.
- Several `VERIFY_STACKS` modules in one repo each reload the baseline, so a bad baseline warns once per module. The
  summary deduplicates it.
- In a workspace, the root `current.tsv` has a sixth, leading column: the repo name.
- `ratchet` skips the "repo isn't kit-enabled" note and the base-missing warnings.
- In `ratchet` mode, a file with no baseline row counts as above, and a baseline row with no current count counts as
  below.
- R5's "no merge-base" is tested only through a missing base branch. An unrelated history already fails at "changed
  files".
