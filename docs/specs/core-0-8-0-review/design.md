# core-0-8-0-review: design

## §1 The keys and the templates (R1-R5)

Three `s` keys go in `KA_KEYS` (`lib/adapter.sh`) after `SCAN_EXCLUDES_UNTRACKED`:

| key | default | read |
|---|---|---|
| `SECOND_OPINION_NAME` | `Codex` | at render time |
| `SECOND_OPINION_CMD` | `codex review --base <base>` | at render time |
| `SECOND_OPINION_ASK_CMD` | `codex exec "<prompt>"` | at render time |

The keys are adapter-only, like every render-time key: `kit-info render` reads the kit's `adapter.conf`, never a
repo's config, so an agent can't change what runs outside the sandbox (requirements, "Decided in this spec").

The pinned sources use them as `pinned-text.md` shows:
- **The reviewer's description** is a `{{?SECOND_OPINION_CMD}}`/`{{!SECOND_OPINION_CMD}}` pair. The kit with no
  second opinion gets a description without one.
- **The reviewer's step 5** is on `{{?SECOND_OPINION_CMD}}` lines, which name the command and the NOT RUN line with
  `{{SECOND_OPINION_NAME}}`:
  - a `{{?SECOND_OPINION_CMD}}{{?WORKSPACE}}` line says to run it once per changed repo (R5, C-27);
  - `{{?SECOND_OPINION_CMD}}{{?SECOND_OPINION_ASK_CMD}}` lines add the REVIEW.md run and uncommitted changes. This
    replaces 0.7.0's `codex review --uncommitted` with the prompt-taking command, because a kit's own reviewer may
    have no such flag;
  - a `{{!SECOND_OPINION_CMD}}` step 5 writes `Second opinion: NONE (not configured)`.
- **Step 7** says `source (claude, or the second opinion's name)`, and adds the JSON twin (§6).
- **/decide's close-call line and /formal-model's audit line** are on `{{?SECOND_OPINION_ASK_CMD}}` lines. /decide
  gets a `{{!…}}` line saying there's none.

Rendered with the defaults, the reviewer still holds `codex review --base <base>` and `Codex second opinion: NOT RUN`
(R2). The sandbox sentence no longer quotes the web kit's `excludedCommands` values: it says the kit's exclusion for
the command, and ADAPTER.md's rows say what a kit puts in its settings (R17).

Mocks: the web mock sets all three keys to their defaults, as explicit lines. Changing them in a mock would change
the rendered reviewer that `tests/test-pipeline-agents.sh:280-281` pins on both mocks. The new tests render other
values on scratch copies of the adapter.

## §2 kit-info health (R6)

`cmd_health`'s adapter checks get one block. Placeholders are found with `<[a-z][a-z-]*>`. It FAILs, as
`hline FAIL adapter "<KEY> …"`, when any of these holds:
- `SECOND_OPINION_CMD` holds a placeholder other than `<base>` and `<repo>`;
- `SECOND_OPINION_ASK_CMD` holds a placeholder other than `<prompt>`, `<base>` and `<repo>`;
- `SECOND_OPINION_ASK_CMD` is non-empty without `<prompt>`;
- either command is non-empty while `SECOND_OPINION_NAME` is empty.

The defaults and both mocks pass, so health's output for every existing kit is unchanged.

## §3 The result schema (R9, R11)

The schema is `lib/result/schema.json`, JSON Schema 2020-12, `$id` `agent-kit-result/1`. Its top level is an object,
with `additionalProperties: false`:

| field | type | rule |
|---|---|---|
| `schema` | string | const `agent-kit-result/1` |
| `kind` | string | `review` or `verify` |
| `verdict` | string | review: `approve`, `fix-needed`, `spec-question`; verify: `pass`, `fail` (by `if`/`then` on `kind`) |
| `summary` | string | non-empty, one line |
| `subject` | object | optional; `slug`, `branch`, `base`, `mode`, `repo`, all strings; no other field |
| `findings` | array of finding | required, may be empty |
| `steps` | array of step | required when `kind` is `verify`; refused when `kind` is `review` |
| `second_opinion` | object | required when `kind` is `review`; refused when `kind` is `verify` |

A **finding** is an object with no other fields:
- `status`: `confirmed` or `dropped`;
- `title`: a non-empty string;
- `source`: a non-empty string (`claude`, or the second opinion's name in lower case);
- `severity`: `high`, `medium` or `low`, required when `status` is `confirmed`;
- `file`: a string; `line`: an integer of 1 or more;
- `evidence`: the repro or failing test's path;
- `fix`: a string;
- `why`: a string, required when `status` is `dropped`.

A **step** is an object with no other fields:
- `label` and `kind`: strings;
- `status`: `ok`, `fail` or `skipped`;
- `log`: a path relative to the repo root.

A **second opinion** is an object with no other fields:
- `name`: a string;
- `status`: `run`, `not-run` or `none`;
- `detail`: a string, required unless `status` is `run` (the error, or "not configured").

`kit-info result-schema` prints the file as it is.

## §4 The checker (R10-R12)

The checker is `lib/result/check.jq`, run by `kit-info result-check <file>`. It is a jq program that validates a
document against `schema.json` itself, so the enums and required lists live in one place. The schema and the
document go to jq on stdin, never through `--argjson`, which breaks past 128 KiB (AGENTS.md, Traps).

It implements exactly the keywords the file uses: `type`, `const`, `enum`, `required`, `properties`,
`additionalProperties` (false only), `items`, `minLength`, `minimum`, `pattern` (one-line), `if`/`then`/`else`,
`allOf`, `not` with `required`, `$id`, `$schema`, `$defs` and `$ref` (local `#/$defs/…` only), and `description`.
Any other keyword anywhere in the schema makes it print `result-check: the schema uses <keyword>, which the checker
doesn't implement` and exit 2 (R12). Problems print as `<json path>: <reason>`, one a line, sorted, and exit 1.

Exit 2 also covers a missing file, unreadable file or bad JSON, and a usage error. jq is already required
(`REQUIRED_TOOLS`), so there's no new dependency.

## §5 The verify result (R13-R15)

`lib/verify/run.sh` gains a small writer, `av_result`:
- **Steps.** `step` appends `<label>\t<kind>\t<status>\t<log>` to `$LOGDIR/.$MODE-steps.tsv`: `ok` when the step
  passes, `fail` when it fails, and `skipped` when the skip list or not-installed skips it.
- **The file.** `finish` and `fail_now` call `av_result pass|fail "<summary line>"` just before they print. It builds
  the document with jq from the TSV, and writes `$LOGDIR/$MODE-result.json` through a temp file and `mv`. The summary
  is the same text as the printed line, without the colour codes and the `  logs: …` tail.
- **No stale file.** The driver removes `$LOGDIR/$MODE-result.json` and the TSV when it creates `LOGDIR` for the
  mode, before the first step (R14). A run that dies, or is killed, leaves no file at all.
- `diff` (which prints `report written`) and `paths` (which prints no VERIFY line) never call it.
- **Failure to write** prints `agent-verify: could not write <file>` once on stderr. The exit status stays the same
  (R15). A write failure is the only time the output changes.
- In a workspace, each run writes its own `LOGDIR`'s file.
- `subject.mode` is the mode, and `subject.repo` is the repo label when there is one.
- `findings` is empty: a verify failure is its failed step.

**Merge with S3:** S3 (`core-0-8-0-ratchet`, not merged yet) adds the ratchet's step hook in `lib/verify/stacks.sh`
and `lib/verify/ratchet.sh`, and two lines in `bin/kit-info` and `bin/agent-verify`. This spec touches `run.sh`,
not those files, except for `bin/kit-info`'s header and dispatch. If S3 merges first, Moab's preflight merges main
into this branch before the night. A conflict there is a FAIL that lists the files, and preflight never forces.

## §6 The review result (R16)

The reviewer writes the review file as today, then the JSON twin:
- **Where:** beside the review file, with its extension replaced by `.json` (`.agent/review/ship/x.md` becomes
  `.agent/review/ship/x.json`).
- **What it holds:**
  - `verdict`: the first line's word;
  - `findings`: one entry per `- [confirmed]` and `- [dropped]` line;
  - `second_opinion`: `run`, `not-run` with the error, or `none`.
- **The check:** the reviewer runs `kit-info result-check` on it until it exits 0.

Nothing reads the twin in 0.8.0. The markdown stays the source for `kit-status --check` and `kit-metrics`.

## §7 The dry run (R7, R8)

`cmd_dry_run` (`lib/hawthorne/overlay.sh`) gets one loop after `hw_needed_unique`'s rows. It reads
`SECOND_OPINION_CMD` and `SECOND_OPINION_ASK_CMD` from the adapter and skips an empty one. For each other, it fills
`<base>` with the run's base, `<repo>` with `.` and `<prompt>` with `x`, and asks `hw_forbidden` (`policy.sh`) about
the result. (Corrected at planning: the draft said `hw_rule_problem`, which refuses any `"` as shell syntax in a
rule, so the default `codex exec "x"` would have shown as REFUSED on every kit; plan.md Needs attention 2.)

Only when that answers does it print the row:

```
<the command>    REFUSED    a run never does this: … (the reviewer's second opinion, SECOND_OPINION_CMD)
```

It then adds the row to `dry-run.tsv` and counts it in `n_no`. After the summary line it says
`The reviewer writes "<name> second opinion: NOT RUN" for a refused second opinion.`

With nothing refused, it prints nothing, so the dry run is byte-identical (R8), and the locked
`tests/fixtures/hawthorne-overlay-0.5.0.txt` holds.

It changes no rule. It doesn't add the command to the overlay, doesn't touch `policy.sh`, and doesn't ask the guard
anything it wouldn't ask for a plan's verify command. A Claude second opinion (`claude -p …`) matches the core's
"starting another Claude session" pattern. The run's own guard refuses that at night anyway, and this only shows
it at prep.

## §8 Safety

**What this spec doesn't touch:**
- guards and hooks, Hawthorne's policy and gate;
- the installer and the settings template;
- what a run may do;
- the sandbox (no `excludedCommands` entry is added anywhere).

**What could loosen something:**
1. A second-opinion command an agent could choose. The keys are adapter-only, and nothing reads them from a repo
   file or the environment (R1).
2. A wrapper that runs outside the sandbox. There is none (requirements, "Decided in this spec").

**Not a guard task.** The dry-run change (§7) only adds a REFUSED row, so no task is "+1 review". The stage's
review still covers it, with the Codex second opinion.

## §9 Day and night, and the locked edits (R18)

The locked and pinned edits were recounted against every test file on main (1003257). The tests that pin a key list,
a fixture or a render sum, run on a scratch copy with the change, failed exactly these, and nothing else:
- `tests/test-pipeline-agents.sh`, `tests/test-pipeline-skills.sh` and `tests/test-pipeline.sh`. Each pins the keys a
  template may name. Each gets one line, `ADDED_080=(SECOND_OPINION_NAME SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD)`
  ("forward check only", as `ADDED_060` did in core-enable-personal D-1 A), added to its comparison;
- `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`: one line per key, after
  `SCAN_EXCLUDES_UNTRACKED`;
- `tests/fixtures/render-0.4.0.sha256`: the reviewer's, /decide's and /formal-model's sums on both mocks (six), and a
  note line;
- `tests/test-migration.sh`, which T2's MIGRATION.md rows satisfy.

The whole suite then ran on that copy (design-time check, in the hand-off).

**By day, today:**
- **T2 (lead):** the keys in `lib/adapter.sh`, the ADAPTER.md and MIGRATION.md rows, and the web mock's three lines,
  committed on `ship/core-0-8-0-s4-core-0-8-0-review`, cut from main.
- **T1 (user):** the patch the action script applies, `.agent/actions/10-s4/t1-locked.patch`, committed as `test(T1)`:
  - the pinned text (`pinned-text.md`);
  - the three `ADDED_080` lines;
  - the six fixture lines;
  - the seven sums-file lines.

**At night:** T3-T11 (tasks.md). None owns a locked test, a fixture, a render sum or a pinned source.

## §10 Failure modes

- **A kit sets a command with a typo'd placeholder.** Health FAILs (R6), so the installer's health check and
  Hawthorne's preflight show it.
- **The second opinion can't run** (not installed, no login, refused in a run). The reviewer writes `<name> second
  opinion: NOT RUN (<error>)` in the review file, and `not-run` in the JSON. It is never skipped silently.
- **A result file that doesn't pass the check.** The reviewer fixes it. agent-verify's writer is tested to pass on
  every mode and outcome (T7).
- **`kit-info result-check` on a huge file.** The document goes in on stdin, never as an argument.
- **The schema and the checker disagree.** They can't on enums and required lists, because the checker reads the
  schema. The property test (R11) covers the rest, and R12 makes an unknown keyword an error rather than a silent
  pass.
- **A stale verify result.** It's removed before the first step (R14).

## §11 Formal model

None. Nothing here has states or races: the result file is written once, through a temp file and `mv`.
