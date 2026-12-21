# core-0-9-0-report: design

## Components

| piece | files | requirements |
|---|---|---|
| Report numbers | `lib/hawthorne/report.sh` (`hw_denied_commands`, `hw_section_timeline`), `lib/hawthorne/run.sh` (`hw_duration`) | R1 to R3 |
| Notes | `lib/hawthorne/run.sh` (`cmd_spec`: a `note` action), `lib/steps.sh` (`steps_from_template`), `bin/kit-info` (`cmd_render`, `is_derived`), `lib/hawthorne/report.sh` | R4 to R10 |
| Wip branches | `lib/hawthorne/run.sh` (`task_park`), `lib/hawthorne/report.sh` (the parked section, `hw_cleanup_lines`) | R11 to R14 |
| Action scripts | `lib/hawthorne/report.sh` (a new `hw_action_scripts`) | R15 to R18 |
| Review units | `lib/steps.sh`, `lib/hawthorne/report.sh` (`hw_section_actions`), `lib/status/handoff.sh`, `bin/kit-info`, ADAPTER.md | R19 to R25 |
| Structured output | `lib/hawthorne/session.sh` (`hw_segment`, `hw_classify_end`), new `lib/hawthorne/lead-result.schema.json`, `lib/hawthorne/report.sh` | R26 to R31 |

## Data model (the run file)

Additions only. A run file from 0.8.3 or an earlier 0.9.0 stage reads as having none of them.

```json
{
  "specs": [{ "slug": "x", "notes": { "STACK": "feat-x" } }],
  "tasks": [{ "slug": "x", "id": "T3", "status": "parked", "parked": { "kind": "question", "branch": "wip/x-t3", "repo": "." } }],
  "sessions": [{ "n": 1, "ended": 1766300000, "outcome": "checkpoint", "summary": "T1 and T2 done", "tasks": ["x/T1", "x/T2"] }],
  "json_schema": "on"
}
```

`json_schema` is `on`, or `off` when the CLI had no `--json-schema` at the run's first session (R27). `sessions[].outcome` is
one of the schema's values or `none`. The rendered `run-<ts>.md` shows the notes and wip branches.

## Run notes (R4 to R10)

`hawthorne spec <slug> note <KEY> (--text <t> | --text-file <f>)`. `--text-file` is for text that names a deploy command
or env file, which the guard scans for on command lines. The checks (R5) run before `st_update`, and the cleaning (R6)
uses one function, `hw_note_clean`, kept apart from `hw_clean` (B-186 stays its own entry). The overlay already allows
`hawthorne spec *`, so nothing in the overlay or policy changes.

`steps_from_template` gets the notes as one more argument: `KEY<US>text` records joined by `<RS>`, so no positional
argument moves for the existing callers, and `kit-status handoff` passes none. For each line:
1. `{{?NOTE_K}}` and `{{!NOTE_K}}` prefixes, like `{{?EVIDENCE}}`.
2. A line naming `{{NOTE_K}}` for an unset K is left out (R8).
3. On a `step:` or `note:` line, the value with `"$\`\\` removed; on a command line, `printf %q` of the value (R7). A kit
   that writes `"{{NOTE_K}}"` gets the quotes twice: ADAPTER.md says not to quote it.

`kit-info render` treats `NOTE_[A-Z][A-Z0-9_]*` as derived, with an empty value, so `{{?NOTE_K}}` lines drop and
`{{!NOTE_K}}` lines stay (R9).

## Wip branches (R11 to R14)

`task_park` takes `--branch <b>` with every kind. Checks (R12): `git check-ref-format --branch`, `hw_repo_with_branch`
finds it, and it isn't the spec's ship branch, `.base`, or a workspace repo's base (`hw_base_of`). It records
`parked.branch` and `parked.repo` (the repo's name in a workspace, `.` otherwise).

The report's parked section adds a line under the task: ``Unfinished work: `wip/x-t3` (repo), N commits ahead of `<ship>` ``,
where N comes from `git rev-list --count <ship>..<b>`, or `?` when that fails. `hw_cleanup_lines` builds a set of wip
branches from the run file first. A branch in it is never deleted, and a worktree that has one checked out is never
removed (R14). Each is listed in the existing "kept" comment with the reason `a parked task's unfinished work`.

## Action scripts (R15 to R18)

`hw_action_scripts` lists regular files directly in `ACTIONS_DIR` (with `find -maxdepth 1 -type f -print0`, never a glob,
AGENTS.md Traps) whose mtime is at or after the run's start (the `at` of the run log's `started` entry, written by `cmd_start`). It looks in the main checkout and in each worktree
`hw_cleanup_lines` reads. A symlink is skipped. Per script:
- spec: the first `# spec: <slug>` line in the first 20 lines that names a spec of the run; otherwise the general heading
  `### Action scripts the night wrote`, after every spec's section and before the cleanup.
- prose: the header comment's lines after the shebang, up to the first non-comment line, at most 5 lines, with `# `
  removed, through `hw_clean`.
- the step: title `Run <name>`, prose `The night wrote this: read it before you run it.` plus the header, block
  `bash <printf %q of the absolute path>`.
- in a worktree the cleanup removes: one more prose line, `It's in <worktree>, which the cleanup step removes: copy it out
  first, or it's lost.` (R18).

The report never reads past the first 20 lines, and never runs, sources or copies a script (R17).

## Review units (R19 to R25)

`kit_review_units <slug> <ship> <base>` is called with `ka_call` in a child bash, once per spec, with a 10 s timeout.
`hw_review_units` returns `undefined`, `none`, `bad` or the lines:

| function | result | report |
|---|---|---|
| undefined, or exit 3 | `undefined` | exactly 0.8.3 (R20): unit steps aren't printed, `spec-step:` is read as `step:` |
| exit 0, no lines | `none` | no unit step, one prose line (R23) |
| exit 0, every line valid | the units | a unit step per unit, per R21 |
| anything else | `bad` | no unit step, one prose line (R24) |

A valid line has five tab-separated fields: the first four non-empty, `<repo>` a repo of the run (`.` in a single repo),
and `<branch>` and `<onto>` valid branch names. No field may hold a control character. A unit field is substituted like
a note (R7, R24).

In `steps_from_template` a template is split into three kinds of step. `step:` steps print per repo, as today.
`spec-step:` steps and `unit-step:` steps print once per spec. In a single repo they print in the template's order. In a
workspace, `hw_section_actions` calls the per-repo pass, which skips them, then a spec pass after the
`Go back to the workspace root` step, which prints only them (R22). With `undefined` and no `spec-step:` or `unit-step:`
line, both passes produce 0.8.3's output byte for byte (R20, R32). `kit-status handoff` (`lib/status/handoff.sh`) calls
the same function and passes the same units.

`kit-info render` knows `UNIT`, `UNIT_REPO`, `UNIT_BRANCH`, `UNIT_ONTO`, `UNIT_TITLE` as derived, and passes the
`unit-step:` and `spec-step:` lines through as text (R25). ADAPTER.md gets the function's row and the template syntax.
Neither is an adapter key, so the kit-info fixtures don't move.

## The lead's structured output (R26 to R31, +1 review)

`lib/hawthorne/lead-result.schema.json` (JSON Schema 2020-12, `additionalProperties: false`):
`outcome` enum `stop-said|checkpoint|halted|context|other`, `summary` string `maxLength` 500, and `tasks` an array
(`maxItems` 50) of strings matching `^[a-z0-9][a-z0-9-]*/T[0-9]+$`, all three required.

`hw_segment`: once per run, before the first session, `claude --help` is read (as preflight reads it, `run.sh:204`), and
`json_schema` is stored. With `on`, `--json-schema "$(cat schema)"` joins `args`, before the prompt. The flag takes one
argument, so the prompt stays last. `--disallowedTools=` keeps its one-word form. With `off`, nothing changes (R27).

After the session, `hw_classify_end` already holds the last result event (`res`). A new `hw_record_session` reads
`.structured_output` from it, and also `.result` when that parses as a JSON object (the field's name in stream-json
is a guess until it's probed). It checks the shape again with jq (the enum, the lengths, the pattern), and
appends to `.sessions`. A failed check, or no field, records `outcome: "none"`. The summary is cleaned like a note.
Nothing after that reads `.sessions` to decide anything (R29). The relaunch and stop logic in the supervisor loop is
untouched, and the property test runs the loop with generated results against a run file and compares decisions.

`hw_section_timeline` prints `- **Lead sessions:**` with one line a session (`n`, outcome, summary), only when some
session has an outcome other than `none` (R31). A session line says `differs from the run file` when the outcome is
`stop-said` and `hawthorne next` (computed read-only from the run file at that session's end) gave a task. It also says
it when `tasks` names a task the run file doesn't have as done or parked (R30). With `json_schema: off` there is no
section and no line: the run file and its `.md` hold it (R27, R32).

Where the structured result sits in a stream-json result event is read in two places because it hasn't been probed
here: the hand-off gives the user an optional one-call probe from their own shell, and review r1 checks the answer.

## State machine

The supervisor's states are unchanged. A session gets one more step at its end: `ended → recorded`, which writes
`.sessions` and never changes `.stop_reason`, `.tasks` or the next action.

## Failure modes

- A hostile note or unit field: shell-quoted on command lines, cleaned on prose lines, one line, 200 characters at most.
  The report's steps are text for the user; nothing runs them.
- A script the night wrote: listed and never run. The step tells the user to read it first. The path is quoted.
  Selection is by mtime, so a script whose mtime the night set back isn't listed (known limit; nothing lost but the
  listing, as in 0.8.3).
- A kit function that hangs or prints junk: a timeout and the `bad` path. The report is never lost over it.
- A CLI that rejects `--json-schema` mid-run: the session fails at start, as any launch failure does today, and the next
  session reads `--help` again only on `resume`. Known limit, since `--help` listing it is the check.
- A run file edited overnight: every number the report does arithmetic on goes through `hw_int` (R1). Notes, branches and
  sessions are read with jq `@tsv` or `\u001f` joins, and cleaned before printing.

## Security and privacy

Nothing new runs with more rights. The report, the template and the handoff only print. A lead can already write any
text into the run file through the verbs; R7 and R24 stop that text from becoming a command the user pastes. The tests
use synthetic notes, branches, scripts and a stub CLI only. No real transcript or result event is committed.

## The skill's text (D-2, a pinned source)

To add to `skills/hawthorne/SKILL.md`'s "Decide or park", after the blocked-command paragraph, by the user with its
render sums:

> A task you park with work worth keeping: commit it on its own branch first, then add `--branch <that branch>` to the
> park, so the morning report shows it and the cleanup keeps it. A fact the user's morning steps need, such as a
> stack's or review's name: `hawthorne spec <spec> note <KEY> --text <text>` (`--text-file` for text the guard would
> scan). An action script you write for the user: put `# spec: <spec>` in its header comment, and the report lists it
> under that spec.

## Formal model

None. The only stateful change is a record appended after a session, which R29's property test covers.
