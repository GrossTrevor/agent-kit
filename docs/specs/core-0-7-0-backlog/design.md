# core-0-7-0-backlog: design

## 1. Components

| file | change | requirements |
|---|---|---|
| `lib/status/backlog.sh` (new) | parse, lint, add, set, list, show, export, the `--check` problems | R1-R19, R20's checks |
| `bin/kit-status` | source `backlog`; dispatch `backlog)`; header lines for the five verbs | R32 |
| `lib/status/check.sh` | call the backlog checks when the file exists | R20 |
| `lib/hawthorne/session.sh` | `cmd_start` records `backlog_at_start` next to `gate_lines_at_start` (`:140`) | R21 |
| `lib/hawthorne/report.sh` | `hw_section_later`, called between `hw_section_decided` and the morning actions | R22 |
| `lib/moab/checkin.sh` | the "Filed for later" section after "Still open" (`:45`) | R23 |
| `rules/CORE-RULES.md` | `## Backlog`, last | R24, R25 |
| `AGENTS.md`, `README.md` | the `--help` range and a backlog line; the command list | R32 |
| `docs/specs/backlog.md` (new, data) | this repo's backlog, written only by `kit-status backlog add` | R26, R28 |
| `docs/specs/roadmap-1-0/tasks.md`, two follow-ups files | ` (B-<n>)` on seeded rows; a line per item | R27, R29 |

kit-status follows its own conventions (AGENTS.md, kit-status): `bin/kit-status` dispatches, `store.sh` gives
`require_writable` (which takes the lock), `MAIN`, `SPECS_DIR` and the clock (`KIT_STATUS_NOW`), and jq does the
parsing that's more than a line. Config comes through `cfg_get`, never by sourcing.

## 2. The file

`<SPECS_DIR>/backlog.md` in the main checkout (`$MAIN/$SPECS_DIR/backlog.md`). Created by the first add:

```markdown
# Backlog

Work found but not done. Managed by `kit-status backlog`: add with `kit-status backlog add`, never by hand.

### B-1: <title>
- **Kind:** follow-up · **Size:** M · **Target:** v0.8.0
- **Status:** open · **Filed:** 2026-12-09 by lead
- **Source:** roadmap-1-0 IB-8
- **Revisit when:** none

<text: free markdown, one or more lines, no line starting with `### `>
```

- One entry runs from its `### B-<n>:` heading to the next one or the end of the file. Ids are numbered from 1, in
  file order, with no gaps required (a gap is allowed; a duplicate or a smaller id after a larger one is a `--check`
  problem).
- A `kit-issue` adds `- **Versions:** core <VERSION>, <KIT_NAME> <KIT_VERSION>` after the status line (R12).
- `set` rewrites only the `**Status:**` part of the status line (keeping `**Filed:**`), or the `**Target:**` part of
  the first line (R4). A trail of past statuses is git's job.
- The parser (`bl_parse`, awk or sed into jq) is the one reader for `list`, `show`, `export`, `--check` and the id
  counter, so they can't disagree. Unknown `- **Label:**` lines inside an entry are kept as text.

Why markdown next to the repo decision log (D-1 A): it's read by people, `SPECS_TRACKED` makes it shared or personal
the same way, and the writer rules (main checkout, lock, CLI only) are already the decision log's.

## 3. The commands

```
kit-status backlog add --kind follow-up|idea|kit-issue|limit --title <text> (--text <text> | --text-file <f>)
                       [--source <text>] [--target <milestone>] [--size S|M|L|?] [--revisit <text>] [--by <who>]
kit-status backlog set B-<n> open | specced <slug> | done <where> | merged B-<m> | dropped (--reason <t> | --reason-file <f>)
kit-status backlog set B-<n> target <milestone>|none
kit-status backlog list [--kind <k>] [--target <m>] [--status open|all|specced|done|merged|dropped] [--json]
kit-status backlog show B-<n>
kit-status backlog export [--kind <k>] [--status open|all|...]
```

- Defaults: `--size ?`, `--target none`, `--revisit none`, `--source none`. Titles are one line, at most 120
  characters; a title or field holding a newline is refused (R6).
- `set … merged B-<m>` writes `merged into B-<m>`; `dropped` writes `dropped: <reason>`, its first line only.
- Exit codes as the rest of kit-status: 0 fine, 2 refused or usage, and `--check`'s 1.
- `list`'s line: `B-12  follow-up  M  v0.8.0  <title>`. Empty: `No open entries.` (or the filter's words).
- `export`:
  ```markdown
  # Backlog export, 2026-12-09
  core 0.7.0 · 12 entries (open, kind kit-issue). Scrubbed: links, paths, hosts, emails, file names and ids.

  ### B-3: <title>
  - kit-issue · S · target none · open · filed 2026-12-09
  - Versions: core 0.7.0, <kit> <version>

  <text>
  ```
  The whole body goes through `report_scrub` once (R16). The scrub writes to a temp file in `$CTX`, and stdout gets it
  only on success (R18), as `cmd_report` does (`lib/status/report.sh:30`). Source lines are dropped from the export,
  because they name repo paths.

## 4. Authorization

- Writers (`add`, `set`): the main checkout only (`require_writable`, R9). In a linked worktree the refusal says
  "list it in your final message; the lead files it with kit-status backlog add".
- Readers: anyone, any checkout (R19), reading `$MAIN`'s file.
- Who may add: anyone with the main checkout: the user, an attended lead, a Hawthorne or Moab lead. A run lead adds
  and never `set`s, except `specced` for a spec it wrote. That's a rule in CORE-RULES (R24), not enforced: the ledger
  holds no permission, and every write is visible in git.
- A Hawthorne run needs no new overlay rule: a kit-status verb with no rule runs in the sandbox, as `kit-status set`
  does today (`tests/fixtures/hawthorne-overlay-0.5.0.txt:26`), and the sandbox lets it write the specs dir and
  `.agent/`. Adding `kit-status backlog add *` to `hw_needed` (`lib/hawthorne/overlay.sh:126-141`) would change that
  locked fixture, so it's an *entry*, not tonight's work. Nothing in `lib/hawthorne/policy.sh` forbids the verb.
- Nothing here touches a guard, a hook, the overlay or the installer, so no "+1 review" (AGENTS.md).

## 5. State machine (an entry's status)

```
open ──specced <slug>──▶ specced ──done <where>──▶ done
  │  ╲                     │
  │   ╲──done <where>──▶ done
  │                        └──open (the spec was dropped)──▶ open
  ├──merged B-<m>──▶ merged into B-<m>      (m ≠ n, B-<m> exists)
  └──dropped: <why>──▶ dropped
dropped / merged ──open──▶ open             (reopening is allowed; the title check counts it again)
```

Every move is `kit-status backlog set`. Any status may be set from any other: the ledger records, it doesn't gate.
`--check` only checks that each status is one of R5's forms and that `merged into` names an id that exists.

## 6. Wiring

- **Hawthorne start** (R21): `backlog_at_start` is the highest id, read with the same parser through `hw_kit backlog
  list --status all --json` (`hw_kit` is how the run already calls kit-status, `lib/hawthorne/report.sh:62`). 0 when
  there's no file. If the read fails, the field is left out, and the report says "Not recorded for this run."
- **Morning report** (R22): `## Filed for later` lists `- B-<n> (<kind>): <title>` for each entry with `num >
  backlog_at_start`, through `hw_clean`, then one line: "Look at them with `kit-status backlog list`." The section
  sits before `## Morning actions`, which stays byte for byte (`tests/test-hawthorne-fold-report.sh`).
- **Moab check-in** (R23): the same list for the last stage's run (`.stages[].run`, `lib/moab/stage.sh:154`), read
  from that run's file. One helper, shared with the report if the two libraries already share one; otherwise each
  calls `kit-status backlog list --json` and filters with jq.
- **CORE-RULES** (R24), about 8 lines, last:
  ```markdown
  ## Backlog
  Anything found but not done goes in the backlog, not in a decision brief: a review finding left unfixed, a reviewer's
  out-of-scope `[dropped]` line, a known limit, a kit bug. A brief is only for a choice someone must make now.
  - File it: `kit-status backlog add --kind follow-up|idea|kit-issue|limit --title … --text-file <f>`. Worktree agents
    list entries in their final message, and the lead files them.
  - Run leads may add. Adding never changes an approved spec or plan.
  - When a kit tool, guard or hook is wrong, file a `kit-issue`, use a legitimate workaround, and never patch the
    installed kit or the vendored core.
  ```
  CORE-RULES is a template (`{{VERIFY_CMD}}`), but not in `render-0.4.0.sha256`, so no sum moves.

## 7. The seed (IB-12.1)

- The seed is data, written by `kit-status backlog add` from the main checkout on the stage branch (the only writer,
  R2), so it's the lead's task, not a worktree implementer's (R9). A worktree task first writes
  `docs/specs/core-0-7-0-backlog/seed.tsv` (kind, size, target, source, title, text file), checked by hand against
  the roadmap; the lead then runs one `add` per line, and commits `docs/specs/backlog.md`, the roadmap's tasks.md and
  the follow-ups files together.
- Roadmap rows (R26): 49 rows on 2026-12-08 (v0.8.0 14, v0.9.0 14, v0.10.0 7, v1.0.0 10, v1.x 4). The text is the
  row's text plus "Detail: docs/specs/roadmap-1-0/plan.md, row <id>, and the row's source." The size comes from plan.md's
  Task index.
- The other entries (R28): D-7 A's two; `/triage`; the out-of-scope *entry* items in requirements.md; the reconcile
  entry; and any follow-up item that's neither fixed nor a roadmap row. On 2026-12-08 that looked like none:
  `core-0-4-0-followups.md` items 1-3 are roadmap rows K-1, K-2 and K-3, and `capability-slots-followups.md` items 2-5
  were fixed in core-0-6-2 T19, and item 1 is G-12. The seed task checks each again.
- The S2b nit (`set +f` in `kit-info health` turns globbing on regardless of how it started, from the S2b evidence)
  is filed too, as a `follow-up`.

## 8. Failure modes

| what fails | what happens |
|---|---|
| two adds at once | the lock serialises them; each gets its own id (R10) |
| a linked worktree tries to write | refused, exit 2, with "the lead files it" (R9) |
| `IDENTIFIER_PATTERNS` broken | a `kit-issue` add refuses (R13); export prints nothing and exits 2 (R18) |
| a hand edit breaks the file | `--check` names each problem (R20); add still appends, with id = max + 1 |
| text holds a line starting `### ` | refused (R6): it would split the entry |
| the main checkout is on another branch than the stage's | the entry lands on that branch, as with the repo decision log. The lead files on the stage branch (CORE-RULES; design 7) |
| a run file from 0.6.2 has no `backlog_at_start` | the report says "Not recorded for this run." (R22) |
| no backlog file | readers show empty; `--check` unchanged (R19, R20) |

## 9. Security and privacy

- The backlog is in the repo, so it's shared when `SPECS_TRACKED` is on. Kit issues pass through `redact_ids` at add
  (R12), so account ids, ARNs and the kit's patterns don't get committed. Free text in other kinds isn't redacted:
  it's the same as a decision brief, written by the same agents.
- The export goes through the full report scrubber (R16, R17), because it leaves the repo. It goes to stdout only,
  and the user decides where it goes.
- No production action, no env var, no deploy setting: nothing for the user to run beyond S3's merge.

## 10. Formal model

None. The writer is append-only under a lock that already serialises every kit-status write, and the only state is a
status word per entry, with no transition that gates anything. R3, R4 and R17's property tests cover the invariants.

## 11. Tests (new files only)

| file | covers |
|---|---|
| `tests/test-status-backlog.sh` | R1-R11, R14, R15, R19 on both mocks: add, set, list, show, refusals, worktree refusal, two adds in parallel |
| `tests/test-status-backlog-props.sh` | R3, R4 [PROPERTY]: random sequences of adds and sets over generated titles and text; every earlier byte stays |
| `tests/test-status-backlog-export.sh` | R12, R13, R16-R18 [PROPERTY R17]: kit-issue redaction, versions line, scrub, broken patterns |
| `tests/test-status-backlog-check.sh` | R20: each problem; no file means output unchanged |
| `tests/test-hawthorne-report-backlog.sh` | R21, R22: a run file with and without the field, entries above the mark, Morning actions unchanged |
| `tests/test-moab-checkin-backlog.sh` | R23, from a fixture campaign state, not a real Moab night (`tests/test-moab.sh` is slow) |
| `tests/test-core-rules-backlog.sh` | R24, R25: the section, its place, its four rules, in the source and a scratch install |
| `tests/test-backlog-seed.sh` | R26-R29 on this repo's files: every unreleased open row has a B-id and an entry with its source; the follow-ups lines |

`tests/test-backlog-seed.sh` reads `$CORE/docs/specs/`, never the current repo's, and needs no git history (AGENTS.md,
Traps). The release is `git archive HEAD` (`tools/make-release.sh:22`), and `.gitattributes` has `docs/specs/
export-ignore`, so a kit's vendored `core/` has no specs: there the test prints a `# SKIP` note and checks nothing, as
`tests/test-release-files.sh` does (fixed by the planner, plan.md "Needs attention" 4). The seed's text is tracked, so `tests/test-clean.sh` must keep passing: copy rows as the roadmap
words them, and name no kit, person or host.
