# core-0-7-0-status: design

Written to D-1 A and D-2 A. Each section names its requirements, the files it owns and what it must leave alone. The
order is the order of tasks.md: the keys first, then the kit-status rows in the order they share files, then kit-info.

## 1. The three adapter keys (R1, R2)

`lib/adapter.sh`'s key list gets three rows, in the sections ADAPTER.md files them under:

```
"REPO_CONFIG_EDIT|s||the REPO_CONFIG file the core's hints tell users to edit; empty: the first entry"
"REPO_DECISIONS_FILE|s||the repo decision log, relative to the main checkout; empty: <specs dir>/decisions.md"
"FORECAST_WORKDAYS|s||the days kit-status forecasts count (mon-fri); empty: every day"
```

All three are adapter-only: a repo config value isn't read (ADAPTER.md's "Repo config keys" table doesn't change).
Validation lives in one small function per key, so `kit-info health` and the readers agree:
- `kc_config_edit` (`lib/common.sh`): prints the key's value when it equals one of `REPO_CONFIG`'s entries, else the
  first entry. `kc_config_edit_ok` returns 1 when the key is set and invalid.
- `dec_repo_rel` (`lib/status/decisions.sh`): the key's value when it's relative and holds no `..` component, else
  `$SPECS_DIR/decisions.md`. `kit-info` calls the same test through a tiny shared helper in `lib/common.sh`
  (`kc_relpath_ok`), since it doesn't source `lib/status/`.
- `kc_workdays` (`lib/common.sh`): parses the value into a JSON array of seven booleans (index 0 = Sunday, as jq's
  `gmtime` numbers them), or fails. Empty is all seven true.

`kit-info health` gets one `adapter` check per key that FAILs on an invalid value, with the key and the reason, and
prints nothing for a valid or unset one (the locked `tests/test-kit-health-precommit.sh` compares health's whole
output with a pinned copy). A FAIL
there doesn't stop the readers: each falls back to the default (R2). ADAPTER.md gets a row per key: `REPO_CONFIG_EDIT`
under "Layout and names" next to `REPO_CONFIG`, `REPO_DECISIONS_FILE` there too, `FORECAST_WORKDAYS` in a new
two-row "Status" table with `METRICS_FILE` left where it is. The keys' test is `tests/test-kit-info-0-7-0-keys.sh`;
the web mock gets `REPO_CONFIG_EDIT=.kit/mock.conf` (its first `REPO_CONFIG` entry, so every hint locked tests pin
stays), `REPO_DECISIONS_FILE=docs/specs/decisions.md` (the default path, spelled out) and `FORECAST_WORKDAYS=mon-fri`
(corrected at planning, plan.md Needs attention 4), and a scratch copy in the
test sets the bad values (mocks take additions only, so the invalid cases never live in a mock).

## 2. Config edit hints (R3, R4)

`kc_config_name` (`lib/common.sh:147`) becomes `kc_config_edit`'s caller, and `ks__repo_cfg` (`lib/slots.sh:118`)
sets `KS_CFG` from the same function. `ks__repo_cfg` runs on every slot read, so it calls `ka_val` (no subshell)
and compares against the `REPO_CONFIG` list in-process, as it does today. Every message already goes through one of
the two, so none changes text beyond the file it names.

ADAPTER.md's "Approved config" paragraph gets the sentence from R4 after its first paragraph.

## 3. tasks.md items per task (R5 to R8)

**Reading the column.** `md_table` drops the header row. A new `md_header <section>` returns it, lowercased and
trimmed, as a JSON array. In `sync_slug` (`lib/status/write.sh:54`):
- If no header cell is `tasks.md`, nothing changes: `goal` is `.[4:] | join("|")`, as now (R31).
- If the last cell is `tasks.md` and its index is 5 or more, the row's last cell is the mapping and `goal` is
  `.[4:-1] | join("|")`. A row with fewer cells than the header has an empty mapping.
- If `tasks.md` is any other cell, `sync` dies: `plan.md ## Task index: the tasks.md column goes last, after goal`.

Each mapping item is split on commas and spaces, `-` and `none` dropped, and normalised by the same rule `boxes_json`
uses (`lib/status/store.sh:188`): digits and dots get a `T` in front, `LETTERS-?digits` stays, `*` and backticks
are removed. Anything else dies naming the task. The task gets `tasks_md: [keys]`; without the column the field is
absent, which the view reads as "match by id" (today's rule).

**The view** (`view.jq:166-177`): `$box` becomes the boxes whose key is in `$t.tasks_md` when that's an array, else
the boxes whose key is `$t.id`. `ticked` is `($box | length) > 0 and ($box | all(.checked))` when mapped, and
`any(.checked)` as today when not (one box). `has_box` is `($box | length) > 0`. `unmatched_ticked` counts ticked
boxes whose key is in no task's `tasks_md` and is no unmapped task's id.

**--check** (`check.sh`): `check_tasks` adds `MISMATCH <id> maps to tasks.md item <key>, which isn't a box in tasks.md`
for each unknown key, from a `missing_boxes` list the view computes. `check_sources` compares `[id, size, tasks_md]`
(with `null` for an absent column on both sides), so an edited mapping says "Run: kit-status sync".

**The planner** (`agents/planner.md:40`): one paragraph and an example with the sixth column, saying to add it only
when tasks.md's items aren't numbered by the plan's ids.

## 4. Blocked tasks (R9 to R11)

**Answering unblocks** (`cmd_dec_answer`, `lib/status/decisions.sh`). After `dec_set_status` and only when the status
is `decided`, `deferred-with-default` or `decided-by-hawthorne`, the log isn't `repo` and the spec has a status file:
one `store_update` (under the lock `require_writable` already holds) sets every task with `status == "blocked"` whose
`[reason | scan("(?<![A-Za-z0-9-])D-[0-9]+(?![A-Za-z0-9])")] | unique == [$id]` (so `repo-D-3` and `D-20x` aren't
ids, and `D-2.` is):

```
.status = (if .started then "in_progress" else "pending" end) | .reason = null
| hist({what: "task", id: .id, action: "unblock", decision: $id})   # by: "decision"
```

It prints `Unblocked by the answer: T3, T5` before the existing lines. The "Marked blocked by hand" line then lists
only the tasks that are still blocked, so the two can't name one task. A reason with no D-id, as in the locked tests'
"a synthetic vendor reply", never matches (R32), so the locked "Marked blocked by hand" cases are unchanged.

**Init parks hand-blocked tasks** (`lib/hawthorne/run.sh:416-421`). The `scoped` filter's status and parked fields
gain a second branch: a task with `.eff == "blocked"` and no `.waiting` is parked as
`{kind: "hand", d: null, waiting: "You: \(.reason); then kit-status set <slug> task <id> unblock", command: null,
log: null}`. `report.sh:27`'s "Parked because" case gains `hand) echo "it was blocked before the run: <reason>"` (the
reason from `waiting`, cleaned as the report already cleans text). Nothing in `policy.sh` or the hooks changes; the
park kinds aren't a guard input.

**questions** (`cmd_questions`, `run.sh:279`). For each slug with a status file (`hw_kit "$slug" --json` succeeds; a
slug without one adds nothing, as today), two more sections:
- `<slug>: tasks with no verify command in plan.md`: the task ids whose id `hw_plan_verifies` doesn't print, for tasks
  that aren't done.
- `<slug>: tasks already blocked`: `<id> — <reason>` for hand-blocked tasks, `<id> — waiting on D-<n>` for tasks
  waiting on an open decision.

## 5. The repo decision log (R12 to R15)

**One path.** `dec_rel repo` returns `dec_repo_rel` (section 1). `dec_cat`, `dec_write_guard`, `cmd_dec_add` and
`cmd_dec_answer` already go through `dec_rel`, so the key reaches all of them. `hawthorne questions` calls
`kit-status decision list repo`, so it follows.

**The screen and --line** (`render.sh`). `cmd_screen` and `cmd_repo_line` compute `repo_open` once:
`dec_json repo | jq 'map(select(.status == "open"))'`. The screen prints, after its header line (or after
"No active specs."), `repo decisions: <n> open, waiting on you: D-2, D-4; get D-5 answered by Pat`, the same wording
as a spec's block. `--line` appends ` · repo: <n> decision(s) waiting on you (/decide repo)` after the prefix and the
`[ask:]` counts, before `<slug> next:`. Only entries without `[ask:]` count, as for specs. With no active spec and
`<n> > 0`, `--line` prints `kit-status: no active specs · repo: <n> …` instead of staying quiet (R13).

**--check** (`check.sh`). `check_decisions` takes its entries from a view. The repo log has no view, so a new
`check_repo_log` builds the same `decisions` array (`dec_sorted repo`) into a small JSON file and runs the status,
answer, default and duplicate-id checks; the phase and task checks don't apply. It runs in `cmd_check`'s whole-repo
branch with `CHECK_SLUG=repo`, after the untracked-spec notes.

**--report** (`report.sh`, `report.jq`). `cmd_report` passes the repo log's entries as `$repo` to `report`. "Done"
gets the decided ones in the period under the title `Across the project`; "Decisions or help needed" gets the open ones.

## 6. Spec shapes (R16, R17)

**bugfix.md.** A helper `spec_reqs <slug>` (`store.sh`) is `spec_cat requirements.md`, else `spec_cat bugfix.md`.
`view_json`'s `files.requirements` is true for either; `check_phase` (`check.sh:138`) asks `spec_reqs`, and its message
names both files; `sync_slug` reads its title and `## Milestones` from `spec_reqs`.

**No status file.** `cmd_detail` (`render.sh:19`), when the spec exists but isn't tracked and the mode isn't json:
reads `spec_cat <slug> tasks.md` through `boxes_json` and prints

```
<slug> — no status file
tasks.md: 3/7 boxes ticked                 (or: no tasks.md)
Next: agent — kit-status init <slug> && kit-status sync <slug>
```

and, for `--line`, `<slug>: no status file · 3/7 boxes ticked in tasks.md · next: agent — kit-status init <slug> &&
kit-status sync <slug>`. Exit 0. `--json` keeps today's `die` (exit 2).

## 7. The evidence qualifier (R18)

`view.jq` adds `ready_qualifier`: `$i.evidence.first | capture("^READY\\s+(—|–|--|-)\\s*(?<q>\\S.*)$").q // null`,
kept only when the phase is `verified`, `handoff` or `pr-open`. `render.jq`'s `line` and `block` append
` · READY — \(.ready_qualifier | clean)`. `report.jq`'s `$risks` adds `<title>: verified, with a caveat: <q>`.
`report_scrub` then treats it like any other free text.

## 8. Working-day forecasts (R19 to R21)

`store.sh`'s `view_json` passes `--argjson workdays "$(kc_workdays "$(ka_get FORECAST_WORKDAYS)" || echo null)"` and
the raw value. A `null` (unset or invalid) is every day, so the arithmetic below collapses to today's.

`view.jq`:
- `workdays_between($a; $b)`: the number of working days in `(a, b]`, by whole weeks plus the remainder, so the cost
  doesn't grow with the span.
- `throughput`: `$span` becomes `workdays_between($start; $n)` (at least 1) when `$workdays` is set; `per_day` follows.
  The note says `at <x> points a working day (<value>)`.
- `milestone_view`: `$d` working days are added by walking whole weeks, then single days, skipping off days, so the
  estimate always lands on a working day (R21).

`render.jq`'s and `report.jq`'s "days late" stay calendar days: a date is a date.

## 9. Milestones done by phase or stage (R22 to R24)

**sync.** The `## Milestones` table's fourth cell, when present and not `-` or empty, must be a phase name from
`PHASES` or `deployed:<stage>` (stage: `[A-Za-z0-9._-]+`). It's stored as `done_when`. Anything else dies naming the
milestone and listing what's allowed. `check_sources` compares `[id, target, done_when]`.

**The view** (`milestone_view`): `auto_done_at` is computed and never stored:
- `done_when` a phase `p` other than `closed`: when the current phase's rank is at least `p`'s and below `closed`'s
  (a closed spec counts when the history shows it passed `p` before closing), the `at` of the first history entry
  whose `to` has a rank at least `p`'s and isn't `closed`. A spec corrected back below `p` (`mark phase`) isn't done.
- `done_when: closed`: when the phase is `closed`, that entry's `at`.
- `deployed:<s>`: `.deployed[s].at` when present.

`$m.done_at // auto_done_at` is what every state, screen and report reads, with `done_by: "mark" | "phase" | "stage"`
for the detail view (`done 2026-12-08 (by phase merged)`).

**At risk on hand-blocked work.** `milestone_view` adds `hand_blocked`: remaining tasks with `.status == "blocked"`.
The state order becomes: done, missed, tasks-done, **at-risk when a target is set and `hand_blocked` isn't empty**,
at-risk by forecast, on-track, unknown. `ms_status` says `at risk: blocked by hand (T4, T7)`; the report's risk line
names the tasks' goals, as its blocked-task lines already do.

## 10. Finished specs and pull requests (R25, R26)

`bin/kit-status` gets `--all) cmd_screen 1`. `cmd_screen` with `all=1` prints the active blocks as now, then
`Finished:` and each inactive view's `block`, and skips the "(n finished, hidden …)" line. `decision list --all` is a
different command and doesn't change.

`report.jq`'s `$help` adds `<title>: the pull request needs reviewers` for each active view in `pr-open`.

## 11. Bug reports (R27 to R29, D-1 A)

**The scrubber moves.** `report_scrub`'s sed and awk body moves to `lib/redact.sh` as `redact_scrub <identifier
patterns>`; `report_scrub` in `lib/status/report.sh` becomes `redact_scrub "$(cfg_get "$MAIN" IDENTIFIER_PATTERNS)"`,
byte-for-byte the same output (the locked report tests check it).

**The command** (`bin/kit-info`, `cmd_bug_report`):
1. Find the place: `git rev-parse --show-toplevel` (in a linked worktree, the worktree's own top, which its agent can
   write), else exit 2. The kit root, when there is one (`kc_find_root "$PWD"`), supplies `IDENTIFIER_PATTERNS` and
   the repo names to scrub.
2. Gather into a temp file under `$TMPDIR`: `kit-info --version`, `health --no-verify` (its exit code noted, not
   fatal), `slots`, then `--cmd`'s text and the output (`--output-file`, or stdin when `! -t 0`), each under a heading
   and in a fence. Output is capped at 256 KiB, with a line saying how much was cut.
3. Scrub: `redact_scrub` with the root's `IDENTIFIER_PATTERNS`, then a second pass replacing the literal host names
   (`hostname`, `hostname -f`), `$USER`, `$HOME`, and the base names of the root and of each `kc_repos` entry. Literal
   strings go through `awk index()`, not a regex, so a name with regex characters can't break the pass. Any failed
   step exits 2 before the write.
4. Write `.agent/bug-reports/<YYYYMMDDTHHMMSSZ>.md` with mode 600, make sure `.agent/` is excluded as
   `require_writable` does, and print `wrote <path> (<n> values replaced); read it before you carry it to another machine`.

The file's last line: `Read this file before carrying it to another machine: the scrub removes known shapes and names,
not everything.`

**Why it never runs `--cmd`** (D-1 A): a command passed as text inside `kit-info`'s arguments isn't in command position,
so the shell guard and a run's guard would read it as a quoted argument. `kit-info` would become a wrapper that runs
what the guards never saw. Reading the output instead keeps the failing command on its own line, where the guards see
it: `<cmd> 2>&1 | kit-info bug-report --cmd '<cmd>'`.

## 12. Notifier test (R30)

`lib/notify.sh` (new) holds `kn_resolve` (today's `hw_notifier` body: sets `KN_PATH` or `KN_WHY`, and `KN_KEY`) and
`kn_send <message> <secs>` (the `jq -cn … | timeout -k 2 <secs> <path>` line, returning the notifier's exit code, 124
or 137 on a timeout). `hw_notifier` and `hw_heartbeat` (`session.sh:19-54`) call them, keeping their variable names
and notes, so the 0.6.2 heartbeat tests pass unchanged. `health_notifier` (`kit-info:518`) calls `kn_resolve` for its
lookup and keeps its own messages.

`kit-info notify-test` calls `kn_resolve`, then `kn_send "hawthorne: 0/0 tasks done, 0 parked, running" <secs>`, with
`<secs>` read as `hw_heartbeat` reads it (`HW_NOTIFY_SECS` when it's a positive integer, else 20), and prints the
result line (R30). ADAPTER.md's Notifier section gets one sentence naming the command and its line.

## State machines

**A plan task** (status file; `eff` adds "waiting on an open decision" as blocked):

```
pending --start--> in_progress --done--> done
   |                    |
   +--block-->  blocked <--block--+
                  |  unblock (by hand), or [new, R9] an answer to the one decision its reason names
                  v
        in_progress if it had started, else pending
any --reset--> pending
```

The R9 edge fires only from `decision answer` with decided, deferred-with-default or decided-by-hawthorne, and only
for a reason whose decision ids are exactly the answered one.

**A Hawthorne run's task** gains one entry edge: at init, `blocked by hand → parked (kind hand)`. A parked task leaves
parked only as it does today (the user, in the morning).

**A milestone** (computed each time, never stored except `done_at` from `mark`):

```
done        mark milestone, or [new, R22] its done-when phase or stage reached
missed      target passed, not done
tasks-done  every mapped task done, not marked, no done-when reached
at-risk     [new, R23] a remaining task blocked by hand and a target; or the estimate is after the target
on-track    an estimate on or before the target
unknown     no tasks mapped, no target with an estimate, or too little history
```

## Failure modes

- **A hand-edited mapping or milestone column.** `sync` refuses, naming the task or milestone, and writes nothing.
- **An invalid key value.** `health` FAILs naming it; the readers use the default, so kit-status keeps working.
- **A reason naming the decision in prose ("waiting on the vendor, see D-2").** It names only D-2, so R9 unblocks it.
  That's the rule as written: a reason that names one decision is waiting on that decision. The history entry and
  the printed line say so, and `set … block` puts it back.
- **A bug report with nothing to scrub, or a scrub that fails** (a bad `IDENTIFIER_PATTERNS`): exit 2, no file.
- **A notifier that hangs.** The 20 s timeout, as a heartbeat; `notify-test` says so and exits 1.
- **jq differences.** `scan` with look-behind relies on jq's Oniguruma regexes. Checked on this machine's jq 1.8.1
  (2026-12-06); which older jq versions the core supports isn't written down anywhere I found, so T17's test runs the
  pattern on whatever jq the suite uses and fails loudly rather than unblocking nothing.

## Security and privacy

- `bug-report` writes only under `.agent/` (excluded from git), mode 600, and never runs or sends anything. The scrub is
  best-effort, so the closing line asks the user to read the file; the command never claims it is clean.
- `notify-test` sends the pinned shape with zero counts: no repo name, path or task text, as a heartbeat.
- R9 changes a task's state from free text. It is limited to an exact decision-id match, writes a history entry, and
  prints what it did.

No production action: nothing here deploys, migrates, or needs an env var or a setting outside the kit.

## Formal model

None. Nothing here is concurrent or long-running beyond what kit-status' lock already serialises: the new state edges
are one write each under the existing lock, and the milestone rule is a pure function of the status file, which the
property tests (R21, R31, R32) cover better than a model would.
