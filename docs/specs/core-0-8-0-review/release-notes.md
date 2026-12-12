# core-0-8-0-review: release notes

The CHANGELOG lines and MIGRATION text for release-0-8-0 (which owns CHANGELOG.md, VERSION, README.md and
MIGRATION.md), the new test files and the known limits. Built from requirements.md (R17), plan.md's "Needs attention"
and the merged `feat(Tn)` commits, with the wording read from `ADAPTER.md`'s "Results" section and the SECOND_OPINION
rows, `bin/kit-info`, `lib/result/`, `lib/verify/run.sh`, `lib/hawthorne/overlay.sh` and `agents/reviewer.md`.

## CHANGELOG lines

A minor release addition: the reviewer's second opinion is configurable, and reviews and verify runs can leave a
checked JSON result. At the defaults, the reviewer still runs Codex as on 0.7.0.

**New: three adapter keys for the second opinion**
- `SECOND_OPINION_NAME` (default `Codex`): what the reviewer, /decide and /formal-model call the second opinion, as in
  `<name> second opinion: NOT RUN (<error>)`.
- `SECOND_OPINION_CMD` (default `codex review --base <base>`): the reviewer's second opinion on committed work, run as
  the whole command. `<base>` and `<repo>` are filled in by the agent. Empty means no second opinion, and the reviewer
  writes `Second opinion: NONE (not configured)`.
- `SECOND_OPINION_ASK_CMD` (default `codex exec "<prompt>"`): a second opinion that takes a prompt, used by the
  reviewer (REVIEW.md's priorities, uncommitted changes), /decide (close calls) and /formal-model (invariant audit).
  Placeholders `<prompt>` (required), `<base>`, `<repo>`. Empty means none of the three asks for one.
- The reviewer, /decide and /formal-model render these keys instead of the fixed `codex` text.

**New: the reviewer's workspace line, and its JSON twin**
- In a multi-repo workspace, the reviewer runs the second opinion once per changed repo, with that repo's path as
  `<repo>`. Single-repo kits don't get the line.
- After the review file, the reviewer writes the same review as JSON beside it (the review file's path with `.json` in
  place of its extension, `kind` `review`) and runs `kit-info result-check` on it until it exits 0. The markdown
  stays the source for `kit-status --check` and `kit-metrics`.

**New: `kit-info health` checks the keys (four FAILs, nothing printed when they are valid)**
- `SECOND_OPINION_CMD` uses a placeholder other than `<base>` and `<repo>`.
- `SECOND_OPINION_ASK_CMD` uses a placeholder other than `<prompt>`, `<base>` and `<repo>`.
- `SECOND_OPINION_ASK_CMD` is set but has no `<prompt>`.
- `SECOND_OPINION_NAME` is empty while either command is set.

**New: `kit-info result-schema` and `kit-info result-check <file>`**
- `result-schema` prints `lib/result/schema.json` (`agent-kit-result/1`, JSON Schema 2020-12) as it is. Exit 0.
- `result-check` exits 0 with no output for a valid document; exits 1 with one `<path>: <reason>` line a problem
  (jq-style paths, `.` for the document itself, sorted); exits 2 for a missing, unreadable or non-JSON file, a
  directory, a usage error, or a schema that uses a keyword the checker doesn't implement.
- Both are in `kit-info`'s `--help` header (AGENTS.md's range is now `3,39`).

**New: `.agent/logs/<mode>-result.json`**
- A verify run that ends in `VERIFY <mode>: PASS…` or `FAIL…` leaves its result there (`kind` `verify`, `verdict`
  `pass` or `fail`, `summary` the printed line, `steps` in order, each `log` relative to the repo root).
- It is removed before the first step, so a stale file doesn't outlive a run that didn't finish. If it can't be written,
  one `agent-verify: could not write <file>` line goes to stderr and the exit status is unchanged.
- `diff`, `paths` and kit modes write none.

**New: the dry run shows a refused second opinion**
- `hawthorne dry-run` checks `SECOND_OPINION_CMD` and `SECOND_OPINION_ASK_CMD` (placeholders filled in) against what a
  run never does. A refused one is a `REFUSED` row naming the key, counted in "refused or denied", a `refused` row in
  `dry-run.tsv`, and a closing sentence that the reviewer will write `<name> second opinion: NOT RUN`. Nothing changes
  at the defaults, and a refused command never becomes an allow rule.

## MIGRATION text

For MIGRATION.md's "0.7.0 to 0.8.0" section (the key rows are already in its table):

Nothing is required. The three keys default to Codex, so the reviewer behaves as on 0.7.0.

- A kit that carried its own copy of the reviewer agent to use a different second opinion deletes it and sets
  `SECOND_OPINION_NAME`, `SECOND_OPINION_CMD` and `SECOND_OPINION_ASK_CMD` instead.
- A kit that changes the second opinion allows the command in its own settings, and excludes it from the sandbox
  (`sandbox.excludedCommands`) when it needs a login the sandbox hides, as the web kit does for `codex review *` and
  `codex exec *`. It also lists the tool in its own `CHECK_TOOLS`: `kit-info tools` doesn't check it.
- The Claude CLI as the second opinion (a `-p` session) is refused inside a Hawthorne run. `hawthorne dry-run` shows
  it as REFUSED, and the reviewer writes `<name> second opinion: NOT RUN`. Outside a run it works.
- A kit whose adapter already holds a value that `kit-info health` now FAILs (a stray `<placeholder>`, an
  `SECOND_OPINION_ASK_CMD` without `<prompt>`, an empty name with a command set) fixes it.

## Test files

New under `tests/` on this branch (`git diff --name-only main...HEAD -- tests/`):
- `tests/fixtures/kit-info-defaults.tsv`
- `tests/fixtures/kit-info-full.tsv`
- `tests/fixtures/render-0.4.0.sha256`
- `tests/mocks/web/kit/adapter.conf`
- `tests/test-hawthorne-second-opinion-0-8-0.sh`
- `tests/test-pipeline-agents.sh`
- `tests/test-pipeline-skills.sh`
- `tests/test-pipeline.sh`
- `tests/test-result-schema-0-8-0.sh`
- `tests/test-review-fixes-0-8-0.sh`
- `tests/test-review-keys-0-8-0.sh`
- `tests/test-verify-result-0-8-0.sh`

Of these, the fixtures and the three `tests/test-pipeline*.sh` files are the user's locked T1 edit, and the web mock's
`adapter.conf` holds the T2 values; `tests/test-review-fixes-0-8-0.sh` is the review's fix round. Re-check this list against the diff after the review's fix round, whose new tests
are the ones missed.

## Known limits

- The second opinion gets no schema: `--output-schema` (Codex) and `--json-schema` (Claude) aren't passed, so the
  reviewer writes the JSON twin itself and checks it. Backlog.
- Nothing reads the JSON results in 0.8.0. `kit-status`, `kit-metrics` and the morning report keep reading the markdown
  and the summary line.
- WORKFLOW-RULES' "review with a Codex second opinion" and the ship skill's "Claude + Codex review" description still
  say Codex whatever the keys hold; tests pin the former. Backlog.
- In a multi-repo workspace at the default `SECOND_OPINION_CMD`, the reviewer's "once per changed repo" second opinion
  has no `<repo>` to fill, so each run is the same command from the same directory (review r1 finding 2, B-102). A
  workspace kit can set `codex -C <repo> review --base <base>`; core-0-8-0-lean adds that guidance and a health
  warning (D-1).
- Review r2 (`review-r2.md`, D-3 C), fixed in core-0-8-0-lean: a step label holding a control character other than
  tab, LF or CR leaves no result file; a failing step's label with a newline gives a summary result-check refuses; a
  `$ref` to a non-definition object checks nothing; and result-check accepts the number forms `01`, `+1` and `1.`.
- `kit-info tools` doesn't check the second-opinion tool. A kit that changes it lists the tool in its own
  `CHECK_TOOLS`.
- The dry run checks only what a run never does (`hw_forbidden`). A second opinion that only the kit's guard blocks, or
  that the overlay's rules would refuse, gets no row. `hw_rule_problem` would flag the default `codex exec "x"`, so it
  isn't used.
- Kit modes write no result file: a kit mode runs the kit's script, so the core never prints the last line the result
  comes from. `audit`, `e2e` and `formal` do write one.
- A run that exits before `LOGDIR` is made (an unapproved config, not a git repo, an unknown mode or argument) leaves an
  earlier run's `<mode>-result.json` in place. That file was written by a run that exited 0, but a reader could take it
  for the latest run. Removing it earlier needs `bin/agent-verify`. Follow-up.
- The result writer renames its temp file with `mv -T`, which is GNU coreutils; a system without it writes no result
  and prints the one stderr line.
- In a workspace at the default keys, the reviewer is told to run the second opinion once per changed repo with that
  repo's path as `<repo>`, but the default `SECOND_OPINION_CMD` (`codex review --base <base>`) has no `<repo>` and the
  same step forbids `cd … &&`, so each per-repo run is the same command from the same directory (review r1 finding 2,
  not fixed: it needs the user's edit to the pinned reviewer text and its render sums, or to the default). Follow-up.
