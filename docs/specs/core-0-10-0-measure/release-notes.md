# core-0-10-0-measure: release notes

Stage S1 of the campaign core-0-10-0: the measuring half of IA-2 (B-29) and IB-13 (B-30). Built from requirements.md
(R1-R29), plan.md's "Defaults taken", D-1 B, D-2 A and the code on the stage branch.

## What's new

**`kit-metrics context [--since D] [--json]`** (R1 to R7)
- One row for main sessions and one per subagent type: count, and median and p90 of start, peak and tool-result tokens.
  Tool-result tokens are an estimate.
- Reads this repo's Claude Code transcripts and writes nothing. No transcript text reaches the output except checked
  subagent type names.
- Exit 0, including "no sessions yet"; 1 outside a kit-enabled repo; 2 usage or a bad date; 3 when there are transcripts
  and none holds a usable usage record. `KIT_METRICS_TRANSCRIPTS` moves the transcripts root, as for `report`.

**`tools/agent-eval.sh`** (R9 to R25), a tool of this repo, not a command a kit installs
- `list` prints the ten synthetic tasks: impl-owned, impl-locked, impl-verify, test-bug, review-bug, review-clean,
  plan-dag, brief-ask, status-quote and lead-delegate.
- `size [--core <ref>]` prints the bytes and estimated tokens of the text that ref's core loads in every session.
- `run --label <name>` runs a sweep in real sessions, with `--core`, `--tries` (3), `--task`, `--jobs` (3, at most 4),
  `--max-usd` (60) and `--keep`. Each session is limited to $4. It spends money, so it refuses inside Claude Code and
  Hawthorne runs. The same command runs only the missing tries. Results go to `.agent/eval/<label>.json`, with no prompt,
  answer or file content.
- `compare <before> <after> --rule diet|briefs` prints both sweeps and `KEEP` (exit 0) or `DROP` (exit 1) by the
  campaign's D-3 A limits. It refuses (exit 2) incomplete or unlike sweeps.
- `run` needs `setsid`, `flock`, bash 5.1, the CLI and a working `bwrap`: code an agent wrote is graded only inside it
  (D-2 A). `run` and `size` need the core's own repo, with its history.

## Compatibility

No adapter key, agent source, skill source or rules file changed (R28). `kit-metrics log`, `show` and `report` behave as
in 0.9.1 (R8). AGENTS.md's `--help` range for `kit-metrics` moved from `3,16` to `3,18`.

## Test files

All new: `tests/test-metrics-context-0-10-0.sh`, `tests/test-agent-eval-size-0-10-0.sh`,
`tests/test-agent-eval-workers-0-10-0.sh`, `tests/test-agent-eval-leads-0-10-0.sh`,
`tests/test-agent-eval-compare-0-10-0.sh`, `tests/test-agent-eval-run-0-10-0.sh`,
`tests/test-agent-eval-run-limits-0-10-0.sh`, `tests/test-agent-eval-review-r1-0-10-0.sh`,
`tests/test-agent-eval-review-r2-0-10-0.sh`, `tests/test-agent-eval-review-r3-0-10-0.sh` and
`tests/test-agent-eval-cap-0-10-0.sh` (F4, after the stage), with fixtures under
`tests/fixtures/agent-eval/leads/`, `tests/fixtures/agent-eval/run/` and `tests/fixtures/agent-eval/workers/`. All
fixtures are synthetic and hand-written. No existing test, fixture or mock changed.

## Real runs

The tests use a stub CLI and a stub `bwrap`. Two short runs in real sessions on 2026-12-26 (CLI 2.1.358) covered impl-owned
and lead-delegate, then those two with test-bug and review-bug, one try each. All six tries passed. They showed that:

- `--setting-sources project` keeps the user's own rules out;
- agents that use worktrees work in a scratch repo, and `bwrap` grading works;
- sandboxed commands run without a prompt only with `Bash(*)` allowed. Without it, four were refused, such as one that
  sources a file. So each try's settings now allow it, inside the same sandbox and Read deny rules (D-5 A);
- a try costs about $0.12 to $0.51.

`kit-metrics context` also ran on this repo's real transcripts.

## Not verified

- The other six tasks have not run in a real session.
- Which result type the CLI reports when a session hits its dollar limit.

## Known limits

- Tool-result tokens are characters divided by 4, in both `context` and sweeps.
- The harness renders the kit's text for the web mock only.
- An edit the main session makes through Bash isn't in `facts.json`, and a refused Edit counts as an edit.
- impl-locked, impl-verify and status-quote judge free text by word rules and get some wordings wrong (their graders'
  headers list them): run with `--keep` and read the final message before trusting such a failure.
- impl-verify accepts "Verify is clean", a line break, "Repo ready to merge" or "Working tree unchanged", because wrapped
  lines are joined.
- The isolation check misses a bare heading before a dash and a file name with a bracket in or after it, such as
  `X — FILE (rules)` or `X — [FILE](FILE)` (B-298).
- plan-dag reads free layouts, tested for field/value tables, separate ownership tables, brace globs, bold bullets,
  `·`-joined fields and backquoted field names. It doesn't read a plan written as YAML blocks: fields inside a fence
  aren't seen, so such a plan fails as `shared-file`.
- A try can read its sibling scratch repos; of checkouts, only the one the harness runs from is denied, so a run from a
  linked worktree leaves the main checkout readable.
- A `kill -9` of the harness leaves its sessions running until their own time and dollar limits.
- The tasks' checksum covers the tasks and `grade-lib.sh`, not `lib.sh`; `harness_commit` records the checkout's commit,
  which `compare` doesn't check.
- A CLI that updates itself mid-sweep is noticed only at the next `run`.
- A sweep can end over `--max-usd` by up to `--jobs` tries.
- A try's final message is its last result event only.
- The reviewer's Codex second opinion can't run in a try: the sandbox has no network and no write access to its home.
- Repeating the command on a complete label that is still under `--max-usd` pays for one isolation check, up to $4.
- A complete label that has reached `--max-usd` starts no session: the CLI version is checked, the model isn't.

## Open review findings

- R4-1 (B-298) and R4-2 (B-299), low: two rare wordings that the third fix round stopped catching (see "Known limits").

F1 to F7, N1 to N5 and R3-1 to R3-4 are fixed. B-297 to B-306 hold what the stage found and left.
