# core-0-10-0-measure: design

## Components

### `lib/metrics/context.sh` and `lib/metrics/context.jq` (new): `kit-metrics context`

`km_context <main checkout> [since]` prints one JSON document. It uses `_kmh_paths` and `_kmh_encoded` from
`history.sh` to find the project directories, so both commands read the same sessions, and leaves `km_history` as it is.

- Main sessions: `<project dir>/<id>.jsonl`. Subagents: `<project dir>/<id>/subagents/agent-*.jsonl`, with the type from
  the `.meta.json` beside each (`agentType`). Both listed with `find … -print0`, never a glob, and links are skipped.
- Per file, jq reads line by line (`-R 'fromjson?'`) and keeps numbers only: the usage sum of each assistant line (`input_tokens` +
  `cache_read_input_tokens` + `cache_creation_input_tokens`), and the length of each `tool_result`'s text. One message can span several lines
  with the same id, so usage is counted once per message id.
- A cheap `grep -F` first selects lines with `"usage"` or `"tool_result"`. A transcript here can be over 100 MB.
- Medians and p90 use nearest rank, as `report.jq` does.

### `tools/agent-eval.sh` (new)

One script for `list`, `size`, `run` and `compare`; helpers in `tools/eval/lib.sh`, arithmetic in `tools/eval/*.jq`.

- **Text under test.** `git archive <ref>` into the scratch directory, then that copy's own `kit-info render` with the web
  mock's adapter. The rules go into the scratch repo's `CLAUDE.md`, agents and skills under its `.claude/`. The harness, tasks and graders always
  come from the current checkout, so both sides are graded by the same code. That checkout's commit is recorded too, and
  `compare` refuses when the tasks' checksum differs.
- **A try.** `claude -p <prompt> --output-format stream-json --verbose --setting-sources project --strict-mcp-config
  --no-session-persistence --permission-prompts none --permission-mode acceptEdits --settings <file> --max-budget-usd 4`, with `--agent
  <name>` for the tasks that drive one agent, stdin from `/dev/null`, under a 30-minute timeout. The settings file turns the sandbox on,
  allows no network domain and allows the few commands a task needs. The exact flags are checked against `claude --help` before a sweep, and a missing one refuses.
- **Numbers.** From the stream: `result` events for cost, seconds and model ids; assistant usage for start and peak; `tool_result`
  lengths. The final message is passed to the grader and then discarded. `--keep` leaves the scratch repos and streams for debugging, and says where.
- **Isolation check (R13).** One session with an empty `CLAUDE.md` in the scratch repo. Its `init` event lists `agents` and `mcp_servers`. Its prompt asks for the
  `## ` headings of every instruction file it was given; any heading that is in the core's rules means the user's own file was loaded.
- **Launching.** At most `--jobs` children, each tracked by its own process id. An interrupt stops only those, and keeps finished results.
- **Results.** Each try's record is written to a temporary file and renamed into `.agent/eval/<label>/`, then merged into
  `.agent/eval/<label>.json`. That is what makes R17's re-run safe after an interrupt.

### `tools/eval/tasks/<id>/` (new)

`task.json` (agent, prompt, timeout, allowed commands), `repo/` (the starting files), `hidden/` (tests and planted bugs the
agent never sees, copied in only for grading) and `grade.sh`. A grader gets the scratch repo, the final message's file and
the hidden files, prints `PASS` or `FAIL <check>`, and exits 0 either way; any other exit is a broken grader and stops the sweep.

The repos are a few small shell and Python files, so a try needs nothing installed.

## Data

`.agent/eval/` is untracked state of this checkout. The numbers S2 and S4 rely on are copied by the lead into their specs'
evidence, as `compare` prints them.

## State machine

A try is `missing`, `running`, `passed`, `failed` or `not run`. Only `passed` and `failed` are final; `missing` and `not
run` are run again. A sweep is complete when every try is final. A crash leaves `running` tries with no record, which read as `missing`.

## Failure modes

| case | behaviour |
|---|---|
| no login, or the CLI can't start | the isolation check fails, and nothing else starts |
| usage limit partway | those tries are `not run`, the sweep is incomplete, and the same command finishes it later |
| the CLI updates itself mid-sweep | R17 refuses to mix versions; the user starts a new label |
| a model alias moves between sweeps | different model ids, so `compare` gives no verdict |
| an agent deletes or replaces its scratch repo | the grader's first check fails the try |
| a hostile value in a stream | read in jq only, as numbers with bounds |
| the result file was edited by hand | a record with a field missing or out of range makes `compare` refuse |

## Security and privacy

- Transcripts hold real conversations. The meter keeps numbers and type names only (R4), tested with marker strings in every text field.
- A try runs an agent with edit rights. The sandbox limits writes to the scratch repo, and commands have no network.
- Results hold no text from a model, so they can be quoted in a spec.
- Nothing is sent anywhere except the user's own Claude Code sessions.

## The user's steps after S1 merges

Written into the stage's evidence as copy-ready steps: one short run of two tasks to see real costs, then the baseline
sweep on the 0.9.1 text. If the short run shows a sweep would cost over $60, the check-in decides before the baseline.

## Formal model

None: the only shared state is one directory written by one process, with each record renamed into place.
