# core-0-9-0-notify: plan

Stage S6 of the campaign core-0-9-0: spec approval as the user's (FB-5, B-24), `Stack:` bullets (K-11, B-23) and
action-notify (IA-14, B-27, D-1 A). One spec, one stage branch, five tasks, run as one Hawthorne night (10 hours), one
foreground task at a time.
Inputs: requirements.md (R1-R23, M1, M2), design.md, tasks.md (T1-T5), decisions.md (D-1 A and D-2 A decided, D-3 open),
campaign.md (S6's exit criteria, Scope limits, Delegation). Every decision in the `repo` log is decided. Line numbers are
main's at `6f5f93f`, which holds S1 to S4; S5 is finished on its stage branch and not merged.

## Open questions

None. D-3 (decided A at the 2026-12-22 check-in): the user makes all nine locked edits under "Locked edits needed" on
the S6 stage branch before prep. They go there, not on main, because edit 3's fixture lines turn `tests/test-kit-info.sh`
red until T3 adds `NOTIFY_ACTIONS`, and preflight verifies main.

Nothing here needs a production action. Pushes, PRs, merges, installs and every real notification are the user's.

## Needs attention

1. **Locked edits: design.md's three hold, and D-3 adds six assertions.** The recount below confirms design.md's Locked edits
   1 to 3 exactly (the spec skill's lines 54-56, the two render sums, one `NOTIFY_ACTIONS` line after `NOTIFY_CMD` at line
   81 of each kit-info fixture). It also finds `tests/test-kit-hooks-health.sh:41`, `tests/test-install-settings.sh:335` and
   `:337`, `tests/test-install-onfailure.sh:123-124` and `:154`, and `tests/test-install-hooks.sh:249`, all red for any
   core registry entry on the Notification event (D-3). The six edits are under "Locked edits needed"; with them and
   design.md's three, every locked test the recount names passes on a scratch copy of HEAD carrying a stand-in T3, and
   the six also pass on HEAD as it is, so main stays green until T3 lands.
2. **The order is T3 → T4 → T1 → T2 → T5 (D-3 A).** The stage branch carries edit 3's fixture lines from the start, so
   `tests/test-kit-info.sh` is red there until T3 merges: T3 goes first to close that window, and the lead reads that one
   red file before T3's merge as expected, not as a failure. T1 depends on T4 and T2 on T1 for order only; they share no
   file with T3 or T4. T5 writes the notes for all four. Nothing runs side by side.
3. **S5 is unmerged and edits the same header.** S5's branch adds a line to `bin/kit-status`'s header (after line 13),
   moves `sed -n '2,43p'` to `'2,44p'` and AGENTS.md:32. T1 changes line 15 in place and keeps the header's length, so
   neither `sed -n` nor AGENTS.md moves, and the two branches merge in either order without a conflict (one unchanged
   line, 14, separates the hunks). T1's test finds `--help`'s range from the file, as `test-status-all.sh:118-128` does,
   never the literal `2,43`.
4. **Spec facts the design gets wrong or leaves open,** each settled under "Defaults taken":
   - the spend is added up in `hw_classify_end` at `lib/hawthorne/session.sh:326`, not `:196`; the tick is `:384`;
   - `lib/hawthorne/run.sh:353` isn't where `--from` is read: init's only check is `hw_unmerged_done` (`run.sh:429-449`),
     which falls back to the base when the `--from` branch doesn't exist yet (read, not run; T2's test proves it);
   - R2 versus the human-phase check: `set_phase` refuses a human phase first (`write.sh:128`), with its own message;
     design.md puts R1 and R2 after it, so `set phase merged` from `drafting` keeps today's message;
   - an indented `- Stack:` under `- Exit criteria:` is read today as an exit criterion (`campaign.sh:103`);
   - `HW_NOTIFY_SECS` may be set above 20, which would let the hook outlive its registry timeout of 30 (R17).
5. **No e2e task.** `kit-info slots e2e` gives the kit's Playwright slot, for UI journeys and HTTP endpoints. This spec
   changes CLI verbs, a hook and the supervisor, and no user journey; the new tests drive the real commands and the hook
   script on scratch copies of both mocks.
6. **Never a real notification (campaign Scope limits, R20).** Every test sets `HAWTHORNE_NOTIFY` to a stub that writes to
   `$WORK`, and puts a stub `mock-notify` (the web mock's `NOTIFY_CMD`) first on PATH. No test or agent runs the hook or
   `kn_action` with the user's own notifier on PATH and `HAWTHORNE_NOTIFY` unset. `tests/lib.sh:10` unsets
   `HAWTHORNE_NOTIFY`, so a test that forgets the stub resolves `NOTIFY_CMD` from PATH: the test sets PATH itself.
7. **The guards refuse some command lines this stage needs** (CLAUDE.local.md). A Bash line that assigns `CLAUDECODE`, or
   names the user's Moab verbs, is refused. Tests set `CLAUDECODE=1` inside the test file (`CLAUDECODE=1 run "$KS" set …`);
   probes and greps that need either go in a script written with the Write tool and run by path.
8. **`agent-verify fast` takes about 15 minutes here, `full` longer** (S4 measured 27-28). Start each in the background and
   wait for its notification. Never two at once, or beside another test run. The lead runs `fast` after each merge into
   the stage branch and `full` once per reviewed head; tasks run in worktrees, where `full` doesn't run. I didn't run
   `agent-verify paths` (the lead's instruction); like S5, this is one package with no package graph.
9. **Tonight's `kit-status`, `moab` and `hawthorne` on PATH are the installed release (0.8.3),** so the night itself
   never meets the new refusal, and S6's code is exercised only by its tests, which call `$CORE/bin/…` by path.
10. **The review** goes at `.agent/review/ship/core-0-9-0-s6-core-0-9-0-notify.md` (the stage branch's name), written to
    the main checkout's absolute path. T3 is +1 review: its fix round is reviewed again before any merge. Budget four
    rounds (S5 took six; S2 to S4 three each).
11. **A risk the plan can't settle tonight (inferred, not read):** whether Claude Code sends a `permission_prompt`
    Notification inside a Hawthorne run, whose gate answers prompts. If it does, an installed `action-notify` could push
    "Approval needed" overnight (at most one per 30 minutes per kind). The hook may not read `HAWTHORNE_RUN`
    (`tests/test-hawthorne-session-env.sh:149-150` pins that no hook does), so T5 lists it as a known limit, for the
    check-in to file.
12. **The exit criteria map to tasks** as follows:
    - "every core-0-9-0-notify task is done, and `tests/run.sh` passes on the stage branch with shellcheck run": T1-T5,
      then the lead's `fast` (check its shellcheck line isn't "NOT RUN").
    - "with the notify keys unset nothing is sent, and every sender in the tests is a stub": T3's R11 cases (no hook
      registered, `kn_action` returns at once) and T4's (no halftime check, no note), on scratch copies with the key
      unset; Needs attention 6.
    - "`moab prep` passes a stage's `- Stack:` bullets as `--from`, and the `approved` phase is reserved for the user":
      T2 and T1.
    - "no night commit changes an `agents/*.md` or `skills/*/SKILL.md` source or its render sums": no task owns one; the
      user's check-in commit holds them.
    - `release-notes.md` and the review with the Codex second opinion: T5, then the lead.
13. **Time (an estimate, from S5's 6.3 to 6.5 hours for four M tasks and six review rounds).** Five tasks at about 40 to
    60 minutes each (T1 and T5 at the low end), about 4 hours; three to six review rounds at about 30 to 40 minutes, 1.5
    to 3.5 hours; the lead's `full` runs about 30 minutes each, 0.5 to 1.5 hours. About 6 to 9 hours: it fits the 10-hour
    budget with one to four hours to spare. The risk is T3's rounds: AGENTS.md notes fix rounds on hooks and the
    installer have run long before. If the budget runs short, the night ends with T5's notes and an open finding rather
    than an unreviewed fix.

## Locked-file recount (every test file on `6f5f93f`)

Searched every tracked file under `tests/` (434, mocks and fixtures included) for: `phase approved`,
`CLAUDECODE` set to a value, `kit-status mark`, the next action's text, `--help` ranges, the hook registry, its ids and
events, `Notification`, `Skipped hooks`, `.skipped`, `NOTIFY_CMD` and `NOTIFY`, `HAWTHORNE_NOTIFY`, run-log reads
(`.log[]`), `hw_sane_numbers`, `templates/campaign.md`, `moab plan`/`lint`/`prep`, `Stack:`, `hooks/kit-*.sh` loops,
`HAWTHORNE_RUN` and the kit-info fixtures. Then simulated T3's registry entry, key, web-mock line, ADAPTER.md and
MIGRATION.md rows and design.md's fixture lines on a scratch copy of HEAD (with the user's uncommitted spec-skill
edit), and ran 17 tests there (listed below). Nothing was run in this checkout but `test-pipeline-skills.sh` and
`test-pipeline-notes-file.sh`.

**The 84 `set <slug> phase approved` set-ups:** 84 files run it, and every one sources `tests/lib.sh`, whose line 10
unsets `CLAUDECODE` (the only file naming `set … phase` that doesn't is `tests/fixtures/hawthorne-overlay-0.5.0.txt`, a
fixture). Six test files set `CLAUDECODE` to a value on purpose; none does so around a `kit-status set`:

| file:line | what it runs with `CLAUDECODE` set | reaches `set_phase`? |
|---|---|---|
| `test-contract.sh:132` | `hawthorne start` | no: start refuses first (`session.sh:65`) |
| `test-hawthorne-approved-copy.sh:203-209, 219, 265` | `hawthorne approve`, `hawthorne start` | no: approve calls no `kit-status set`; start refuses |
| `test-hawthorne-preflight-stamp.sh:112` | `hawthorne preflight` | no: preflight reads `kit-status <slug> --json` only (`run.sh:261`) |
| `test-stamp-trust-review-s2.sh:227` | `hawthorne preflight` | no, as above |
| `test-moab.sh:167, 184, 283` | `moab approve`, `start`, `resume` | no: each refuses first (`campaign.sh:31`) |
| `test-moab-flags-0-9-0.sh:269, 321` | `moab start`, `moab resume` | no, as above |

The others that set it (`test-install-check.sh:164-165`, `test-kit-guard-review-0-6-2.sh:173`, `test-verify-*.sh`) run the
installer, a guard or `agent-verify`, never `kit-status`. Hawthorne's own `kit-status set … phase review|verified|handoff`
(`run.sh:1041, 1072`) runs only for a spec preflight already found past `drafting`.

**Every locked line the change touches:**

| file:line | what it checks | task | locked edit needed |
|---|---|---|---|
| `test-pipeline-skills.sh:185` | the rendered spec skill holds `kit-status set <slug> phase approved` | user (edit 1) | no: the new line 55 keeps it; 216/216 pass on the working tree's edit |
| `fixtures/render-0.4.0.sha256:30, 44` (read by `test-pipeline-notes-file.sh` and `test-pipeline-isolation.sh`) | the two spec skill renders' sums | user (edit 1) | yes: design.md's edit 2 (only these two fail, 113/115, on the working tree's edit) |
| `test-pipeline-notes-file.sh:93` | spec skill's counts of the notes-file markers, `1 0` | user (edit 1) | no: the new text adds neither |
| `test-status-spec-shapes.sh:72-79` | a drafting spec's next action starts `read the spec and approve it`; the line and detail match that prefix | T1 | no, while view.jq keeps the prefix |
| `test-status-all.sh:118-128` | `--help` is the contiguous `#` block from line 2, and AGENTS.md's `kit-status` range equals it | T1 | no, while the header keeps its length |
| `test-release-files.sh:107-124` | every AGENTS.md `--help` range prints exactly `bin/<x> --help` | T1 | no, as above |
| `test-status-handoff.sh:455-457` | `--help` holds `kit-status handoff <slug>` | T1 | no |
| (none) | no test runs `kit-status mark <slug> approved` or pins `mark`'s usage or unknown-word text | T1 | no |
| `test-moab.sh:157-160` | `moab plan` writes the template, and the bare template doesn't lint (exit 1) | T2 | no: the example sits in an HTML comment the parser skips |
| (none) | no test compares `templates/campaign.md`'s bytes or `moab plan`'s output file | T2 | no: the comment stays in the template |
| `test-moab.sh:170, 205-206`, `test-moab-flags-0-9-0.sh` | prep's refusals and `--stack` with no `Stack:` bullet | T2 | no (R9) |
| `test-moab-status-stacked-0-8-2.sh:164, 252` | hand-built `campaign.json` stages without a `stack` key | T2 | no, while the code reads `.stack // []` |
| `fixtures/kit-info-defaults.tsv:81`, `kit-info-full.tsv:81` (read by `test-kit-info.sh:22-24, 99-101`) | every key and its value, in `KA_KEYS` order | T3 | yes: design.md's edit 3, a line `NOTIFY_ACTIONS` after line 81 in each (passes in the simulation) |
| `test-kit-hooks-keys.sh:145-150`, `test-steps-docs.sh:241-246` | the fixtures list their keys | T3 | no (pass in the simulation) |
| `test-kit-hooks-health.sh:41` | every registry event is PreToolUse, PostToolUse, Stop or SubagentStop | T3 | **yes (D-3, edit 4)** |
| `test-kit-hooks-health.sh:36-39` | every `hooks/kit-*.sh` has a registry entry | T3 | no: `kit-notify.sh` has one |
| `test-kit-hooks-health.sh:52-75` | no `$(ka_get`, `$(ka_list` or piped `ka_get` in `hooks/kit-*.sh`; `ka_call` only for three functions | T3 | no, a constraint (Traps) |
| `test-kit-hooks-health.sh:94-102, 159-167` | health exits 0 with no FAIL on both mocks; named guard lines PASS | T3 | no: the new hook is PASS on web, WARN (exit 0) on workspace |
| `test-install-settings.sh:335` | after the merge, Notification holds the user's group only | T3 | **yes (D-3, edit 5)** |
| `test-install-settings.sh:336-338` | every event but PreToolUse and Stop is the layers' groups exactly | T3 | **yes (D-3, edit 6)** |
| `test-install-onfailure.sh:122-124` | the workspace mock's skipped ids, exactly | T3 | **yes (D-3, edit 7)** |
| `test-install-onfailure.sh:152-154` | a kit Notification entry is the only Notification group | T3 | **yes (D-3, edit 8)** |
| `test-install-hooks.sh:246-249` | a kit Notification entry with timeout 1 is the only Notification group | T3 | **yes (D-3, edit 9)** |
| `test-install-hooks.sh:145` | web mock: nothing skipped | T3 | no, because the web mock sets `NOTIFY_ACTIONS=on` (without it: yes) |
| `test-install-review-s4c.sh:59-64, 295-395` | every core entry is registered on the web mock | T3 | no, as above (89/89 in the simulation) |
| `test-install-hooks.sh:168-217`, `test-install.sh:289, 366, 375-377`, `test-install-settings.sh:265` | computed models, checks by id, `Stop|SubagentStop|PostToolUse` absent on workspace | T3 | no (pass in the simulation) |
| `test-kit-info-stamp-trust.sh:8, 76-81` | `record-verify` is the registry's last entry, exactly | T3 | no: the new entry goes before it |
| `test-migration.sh:166-179` | one "New adapter keys" row per new key, default `(none)`, layer and kit cells | T3 | no: T3 adds the row (passes in the simulation) |
| `test-install-mocks.sh:15`, `test-kit-info-enable-personal.sh:12, 129-136` | ADAPTER.md documents every key; both mocks have no FAIL in health | T3 | no: T3 adds the ADAPTER.md row |
| `test-hawthorne-session-env.sh:149-150` | no `hooks/*.sh` or `lib/kit-*.sh` names `HAWTHORNE_RUN` | T3 | no, a constraint |
| `test-verify-stamp.sh:525-527` | no `hooks/*.sh` calls `kit_tool_hint` or `reinstall_hint` | T3 | no, a constraint |
| `test-kit-info-stamp-dir.sh:40-42` | the Stop gate's health lines, byte for byte (filtered by name) | T3 | no |
| `test-hawthorne-heartbeat-contract.sh:136-150` | every line a run sends is `{message, cwd: "/hawthorne"}` with the heartbeat's text; the last is the finish heartbeat | T3, T4 | no: 1 h budgets and runs of seconds, so halftime never falls due there |
| `test-hawthorne-heartbeat-notes.sh:83-130` | heartbeat notes counted by `^heartbeat (sent|not sent)`; the report's Heartbeats line | T4 | no, while halftime notes start `halftime` |
| `test-hawthorne-session-time-0-9-0.sh:173-183` | case (b): a 2 h budget used up on a fake clock | T4 | no: halftime fires on the web leg, and nothing (b) asserts reads notes or the notifier (a `cat >/dev/null` stub) |
| `test-hawthorne-session-time-0-9-0.sh:186-203` | `hw_sane_numbers` leaves a normal run file byte-identical, optional fields absent included | T4 | no, while it never adds `halftime_sent` when absent |
| `test-hawthorne-lead-result.sh:328, 417` | twin runs' log texts; `s-spend-cap` sets `max_usd` and `spent_usd` to 1 with no session | T4 | no (inferred: twins see the same notes, and no session ends in `s-spend-cap`); T4 runs it |
| `test-hawthorne-report-actions.sh:183, 376` | the count of `started` notes | T4 | no |
| the other run tests with a stub notifier (`git grep -l HAWTHORNE_NOTIFY tests`) | 1 h or 2 h budgets, real time | T4 | no: halftime never falls due |

**Run on the scratch copy with the stand-in T3 and design.md's three edits:** red were exactly the six D-3 assertions and
the two render sums; green were `test-install-review-s4c.sh` (89), `test-kit-info.sh` (187), `test-kit-info-stamp-trust.sh`
(81), `test-migration.sh` (251), `test-install-mocks.sh` (128), `test-kit-hooks-keys.sh` (133),
`test-hawthorne-session-env.sh` (56), `test-kit-info-enable-personal.sh` (278), `test-kit-info-stamp-dir.sh` (142),
`test-verify-stamp.sh` (163), `test-install.sh` (146) and `test-steps-docs.sh` (147). With the six edits below,
`test-kit-hooks-health.sh` (101), `test-install-settings.sh` (183), `test-install-onfailure.sh` (155) and
`test-install-hooks.sh` (171) pass too.

## Locked edits needed (the user's, on the S6 stage branch, at this check-in, before `moab prep`; D-3 A)

Edits 1 to 3 are design.md's Locked edits, confirmed as written. The spec skill's text is already in the working tree;
its two sums come from `SHOW_SUMS=1 tests/test-pipeline-isolation.sh` after it. Edits 4 to 9 are D-3's, on A. Each
replaces exactly the text shown.

4. `tests/test-kit-hooks-health.sh:41`, from:
   ```
   if [[ -n "$out" ]] && ! grep -qvxE 'PreToolUse|PostToolUse|Stop|SubagentStop' <<<"$out"; then ok; else bad "every event is PreToolUse, PostToolUse, Stop or SubagentStop"; fi
   ```
   to:
   ```
   if [[ -n "$out" ]] && ! grep -qvxE 'PreToolUse|PostToolUse|Stop|SubagentStop|Notification' <<<"$out"; then ok; else bad "every event is PreToolUse, PostToolUse, Stop, SubagentStop or Notification"; fi
   ```
5. `tests/test-install-settings.sh:335`, from:
   ```
   jt "Notification, the user's only, is kept" '.hooks.Notification == $u[0].hooks.Notification'
   ```
   to:
   ```
   jt "Notification: the layers' group, then the user's, kept" '.hooks.Notification == $l[0].hooks.Notification + $u[0].hooks.Notification'
   ```
6. `tests/test-install-settings.sh:337`, the text `select(. != "PreToolUse" and . != "Stop"); . as $e` becomes
   `select(. != "PreToolUse" and . != "Stop" and . != "Notification"); . as $e` (the rest of the line, and line 338,
   unchanged).
7. `tests/test-install-onfailure.sh:123-124`, from:
   ```
     '[.skipped[].id] == ["stop-gate", "subagent-stop-gate", "format-and-lint", "record-verify"]
      or [.skipped[].id] == ["stop-gate", "subagent-stop-gate", "format-and-lint"]'
   ```
   to (one line added, today's two shapes kept, as the existing `or` kept the shape from before `record-verify`):
   ```
     '[.skipped[].id] == ["stop-gate", "subagent-stop-gate", "format-and-lint", "record-verify"]
      or [.skipped[].id] == ["stop-gate", "subagent-stop-gate", "format-and-lint"]
      or [.skipped[].id] == ["stop-gate", "subagent-stop-gate", "format-and-lint", "action-notify", "record-verify"]'
   ```
8. `tests/test-install-onfailure.sh:154`, from:
   ```
     '.hooks.Notification == [{hooks: [{type: "command", command: ($ih + "/kit/hooks/ok.sh")}]}]'
   ```
   to:
   ```
     '[.hooks.Notification[] | select(.hooks[0].command == $ih + "/kit/hooks/ok.sh")] == [{hooks: [{type: "command", command: ($ih + "/kit/hooks/ok.sh")}]}]'
   ```
9. `tests/test-install-hooks.sh:249`, from:
   ```
     '.hooks.Notification == [{hooks: [{type: "command", command: ($ih + "/kit/hooks/ok.sh"), timeout: 1}]}]'
   ```
   to:
   ```
     '[.hooks.Notification[] | select(.hooks[0].command == $ih + "/kit/hooks/ok.sh")] == [{hooks: [{type: "command", command: ($ih + "/kit/hooks/ok.sh"), timeout: 1}]}]'
   ```

All six pass on HEAD as it is, before T3 (`test-kit-hooks-health.sh` 99, `test-install-settings.sh` 183,
`test-install-onfailure.sh` 155, `test-install-hooks.sh` 171, run on a scratch copy of `6f5f93f`), and on the scratch
copy with the stand-in T3. So main stays green for `moab prep`'s preflight, and the lead's `fast` after T1 and T2 isn't
red for a test that waits on T3. The user can run those four files after the edits to check.

## Defaults taken (so nobody asks)

- *Sizes count the new tests*, as S1 to S5 did, so all five are M (tasks.md gives T1 S: its code is about 35 lines, its
  test about 200).
- *T1, the refusal* (R1, R2, D-2 A): in `set_phase` after the two human-phase checks, `[[ -n "${CLAUDECODE:-}" ]]` (an
  empty value is unset, as `moab approve` reads it). One message for both refusals: `Approving a spec is the user's. Give
  the user the exact command: kit-status mark <slug> approved`, exit 2 through `die`, nothing written. `set phase
  drafting` from `drafting` is never refused. The refusal comes before `sync_slug`, so a refused `set phase planned`
  doesn't import plan.md either.
- *T1, `mark approved`* (R3): a fourth word beside `pr-open|merged|closed`, taking `--at`. From `drafting` or `approved`
  it writes `.phase = "approved"` and a history entry `{at, by: "mark", what: "phase", to: "approved"}` every time. From
  `planned`, `in-progress`, `review`, `verified`, `handoff` or a human phase it exits 2: `<slug> is already <phase>; to
  correct it: kit-status mark <slug> phase <phase you want>`. `mark` doesn't read `CLAUDECODE` (R3 is the user's
  command; a run's lead can't run `mark`, `policy.sh:124`).
- *T1, the next action* (R5): `read the spec and approve it (then: kit-status mark <slug> approved)`, owner `you`, the
  `plain` text unchanged. The header's line 15 becomes `#   kit-status mark <slug> approved|pr-open|merged|closed [--at
  <date>]`; `cmd_mark`'s usage and unknown-word messages list `approved` too.
- *T2, the bullet* (R7, R10): read only from an unindented line `- Stack: <a> on <b>` (label case-insensitive, as the
  others are), so an indented exit criterion that says "Stack:" stays an exit criterion. Exactly three words; both slugs
  match `check_slug`'s pattern. Stored per stage as `.stack: [{slug, on}]` by `mb_stage_fields` (init, and re-approval
  for stages not started); everything that reads it uses `.stack // []`, so a campaign approved before 0.9.0 reads as
  none. Lint lines: `<stage>: Stack: <a> on <b>: <why>`, one per problem, the why one of `needs <spec> on <spec>`, `<x>
  isn't in Covers`, `a spec can't stack on itself`, `<a> is stacked twice`, `<b> comes after <a> in Covers`, `a cycle`.
- *T2, prep* (R8): in the loop at `stage.sh:137-145`, a slug that is some bullet's `<a>` gets `--from <a>=$(mb_branch_for
  "$s" "<b>")` and no `--stack` `--from`; every other slug is as today. Arguments otherwise keep today's order.
- *T2, the template* (R10): one line under S1's bullets, before `- Exit criteria:`: `<!-- - Stack: <spec slug> on <spec
  slug>   (two specs in this stage that share files: the first starts from the second's branch) -->`.
- *T3, the key and docs* (R11, R21): `KA_KEYS` gains `NOTIFY_ACTIONS|s||…` on the line after `NOTIFY_CMD` (the fixtures'
  order). ADAPTER.md's Notifier table gains its row (default `none`) and a paragraph on the action line's four fields and
  the fixed texts; the rule "counts and a state, never a repo name or task text" stays word for word. MIGRATION.md's "New
  adapter keys" table gains a row for `NOTIFY_ACTIONS (0.9.0)` with default `(none)`, layer `kit`, and what a kit does
  (optional: set it to push the user only when they have an action). The web mock gains the line
  `NOTIFY_ACTIONS=on` at its end; the workspace mock nothing.
- *T3, `kn_tag`* (R14): the tag file's first line through `head -n1`, checked against `^[a-z0-9-]{1,12}$`; otherwise a word
  from a list of 64 plain lowercase nature words of 3 to 8 letters (none a name, brand or place), indexed by the first 8
  hex digits of `sha256sum` of the main checkout's absolute path, mod 64. The main checkout is the parent of `git
  rev-parse --path-format=absolute --git-common-dir`; outside a repo (a workspace root), `pwd -P`.
- *T3, `kn_action`* (R12, R13, R15): kinds `approval`, `input`, `signin` (priority `high`) and `halftime` (`min`), and no
  other; counts matched against `^[0-9]{1,6}$` or the call sends nothing and returns 2. Log lines are `YYYY-MM-DDTHH:MM:SSZ`
  (`date -u`), the kind and `sent`, `dropped` or `failed` (the notifier's exit not 0, a timeout included), tab-separated.
  The dedupe reads the newest `sent` line for the kind and compares in jq (`fromdateiso8601`), so no log text reaches
  bash arithmetic; under 1800 s is a drop. The lock is `mkdir <main>/.agent/notify/lock`, tried every 0.2 s for 2 s,
  removed by a trap; without it the push still goes, unlogged (design.md, Failure modes). Tests seed the log with lines
  29 and 31 minutes old instead of faking a clock (no new variable).
- *T3, the hook* (R16, R17): sources `lib/adapter.sh` and `lib/notify.sh` only, reads `NOTIFY_ACTIONS` with `ka_val`,
  reads at most 65537 bytes of stdin and sends nothing past 65536, takes `.notification_type` with `jq -r` and nothing
  else, and caps the send's timeout at 20 s whatever `HW_NOTIFY_SECS` says, so it ends inside the registry's 30.
  Every path ends `exit 0` with nothing on stdout. Its registry line keeps the file's one-entry-a-line layout.
- *T4, halftime* (R19): only when `NOTIFY_ACTIONS` is non-empty and `.halftime_sent` is absent or null. The time check is
  one jq expression in the tick, after the heartbeat check (`used_seconds + (now - segment_started) >= budget_seconds / 2`,
  all from the run file, in jq); the spend check sits in `hw_classify_end` after `.spent_usd` is written, when `max_usd` is
  a number. Whichever holds first calls `kn_action halftime` with `hw_counts`'s three numbers taken in jq, then writes
  `.halftime_sent` (the ISO time) whether the push went, was dropped or failed, so it is tried once. The note is
  `halftime sent`, or `halftime not sent: <why>` (no notifier, dropped, timed out, exited N): never starting
  `heartbeat`. `hw_sane_numbers` gets `fix("halftime_sent"; <a string stays, anything else null>; true)`, which never
  adds the key.
- *No formal model* (design.md).

## How the tasks run

- One package. A task's verify is its named test files, run with `bash` from the repo root, plus its shellcheck slice.
  The lead runs `agent-verify fast` in the background after each merge into the stage branch, and `full` once per reviewed
  head.
- **Order: T3 → T4 → T1 → T2 → T5, one at a time (D-3 A).** Each task starts from a stage branch holding every task before it. A
  task edits only what it owns; one that needs another file stops and reports it. If T1 finds the header must grow, it
  stops: the range would then conflict with S5.
- Inside each id, tests come first. The test-writer commits only its new test file, `test(Tn): …`, red where the plan
  says so, after proving it green on a throwaway prototype. The implementer runs `git merge --ff-only <the test-writer's
  branch>`, changes only what it owns, and commits `feat(Tn): …` (T5: `docs(T5): …`). Only the implementer's branch merges
  into the stage branch. Each agent commits before it reports. A wrong committed test is fixed in another new file, never
  edited (AGENTS.md, D-1, R45).
- **For test-writers** (S5's journal): don't run agent-verify (the lead runs it after the merge); call `code <name>
  <want>` with two arguments and prove each exit check red; edit only with the file tools; write probes that assign
  `CLAUDECODE` or name the Moab verbs in a file, never on a Bash line. Every new test file: mode 100755 before its first
  commit (`git ls-files -s`); `shellcheck -x -S style` clean from the repo root (0.11: SC2329, SC2154 for `printf -v`
  names); no run of exactly twelve digits (write `touch -d @<epoch>`); no email outside `@example.(invalid|com|org)`;
  `bash tests/test-clean.sh` passes. It sources `tests/lib.sh`, unsets `HAWTHORNE_APPROVED`, `HAWTHORNE_RUN`,
  `HAWTHORNE_NOW`, `MOAB_NOW` and `NOTIFY_ACTIONS` at the top, calls the core by path (`$CORE/bin/…`, `$CORE/hooks/…`),
  runs on both mocks under `$WORK` with no git history needed, captures output before grepping, and gives each refusal its
  nearest neighbour that passes. Property cases use a fixed, printed seed and fail when fewer than 100 cases ran.
- **The shellcheck slices**, run from the repo root (about 15 s), plus every tracked file that sources a file the task
  changed (`git grep -l` for its path):
  - T1: `shellcheck -x -S style bin/kit-status lib/status/*.sh tests/test-status-approve-user-0-9-0.sh`
  - T2: `shellcheck -x -S style bin/moab lib/moab/*.sh tests/test-moab-stack-0-9-0.sh`
  - T3: `shellcheck -x -S style hooks/kit-notify.sh lib/notify.sh lib/adapter.sh bin/kit-info bin/hawthorne lib/hawthorne/session.sh tests/test-notify-actions-0-9-0.sh`
  - T4: `shellcheck -x -S style bin/hawthorne lib/hawthorne/*.sh lib/notify.sh tests/test-hawthorne-halftime-0-9-0.sh`
- Commit named paths only, never `-A` or `.`.

### For the implementer briefs (S1b to S5 journals, AGENTS.md Traps)

- No value read from a run file, a log line, a tag file or an event reaches `$(( ))`, `(( ))`, `[[ -lt ]]`, an array
  subscript or `eval` (B-180). Numbers are computed in jq; bash compares jq's `true`.
- `hooks/kit-notify.sh` is fail-open by design (a notification must never block), unlike the guards: every error path
  exits 0. It never names `HAWTHORNE_RUN`, never calls `kit_tool_hint`, `reinstall_hint` or `ka_call`, and has no
  `$(ka_get` (R39). It is 100755 before its first commit.
- `kn_send` and the heartbeat's line stay byte for byte (R12, `test-hawthorne-heartbeat-contract.sh`).
- Feed the event to jq on stdin, never `--argjson`. Under `pipefail`, capture first, then grep.
- New array locals and globals carry a prefix (`_kn_`, `KN_`, `_mbs_`): shellcheck reads a sourced lib as part of each
  file that sources it (S4 T5).

## Tasks

### T1: Spec approval is the user's
- goal: while `CLAUDECODE` is set, `kit-status set` refuses `approved` and any step out of `drafting`, naming the user's
  new `kit-status mark <slug> approved`
- requirements: R1, R2, R3, R4, R5 (R6 is the user's locked edit 1)
- size: M (code ~35 lines; the test ~200)
- milestones: M2
- deps: T4 (order only, D-3 A)
- owns:
  - test-writer: `tests/test-status-approve-user-0-9-0.sh` (new)
  - implementer: `lib/status/write.sh` (`set_phase` at `:125-137`, `cmd_mark` at `:193-225`); `lib/status/view.jq`
    (`:163` only); `bin/kit-status` (line 15 only)
- verify: `bash tests/test-status-approve-user-0-9-0.sh && bash tests/test-status-spec-shapes.sh && bash tests/test-status-all.sh && bash tests/test-status-handoff.sh && bash tests/test-pipeline-skills.sh && bash tests/test-release-files.sh && bash tests/test-clean.sh`, then every `tests/test-status*.sh` (a background loop) and T1's shellcheck slice
- risk: medium. It changes who can move a spec's phase: wrong, it either locks the planner out after a real approval or
  leaves the gate open. 84 locked set-ups depend on `tests/lib.sh` unsetting `CLAUDECODE`.
- **Red before the change** (both mocks; a scratch repo with a drafted spec):
  - R1: `CLAUDECODE=1`: `set phase approved` exits 2, names `kit-status mark <slug> approved`, and the status file is
    byte-identical; `CLAUDECODE=0` refuses too; `CLAUDECODE=` (empty) doesn't.
  - R2: from `drafting`, `planned`, `in-progress`, `review`, `verified` and `handoff` are refused the same way (the
    `planned` case leaves the task list unimported); `set phase drafting` passes. From `approved`, `set phase planned`
    passes (the planner's step).
  - R3: `mark <slug> approved` from `drafting` sets `approved` with a `by: "mark"` entry, with and without `--at`, with
    `CLAUDECODE` set or not; from `planned` and from `merged` it exits 2 and points to `mark <slug> phase`.
  - R4 [PROPERTY]: with `CLAUDECODE` unset, for every pair of starting phase and target phase (11 × 11, each on a fresh
    copy of a spec that has a Task index), `set phase`'s exit and resulting phase equal the table the test computes from
    0.8.3's rules: a human target refused, a human start refused, anything else set.
  - R5: a drafting spec with all three files: `--json`'s `next.action` starts `read the spec and approve it` and holds
    `kit-status mark <slug> approved`; the line and detail show it.
  - `--help` lists `mark <slug> approved` and stays the contiguous block AGENTS.md's range prints.
- **Green already, pinned:** the locked status tests and `test-pipeline-skills.sh:185`.
- **Traps:** don't move a header line; don't pin `2,43`. The refusal never sources anything new (`--check`'s load trace,
  `test-plan-pins-flag.sh:235-240`).

### T2: `Stack:` bullets in `moab lint` and `moab prep`
- goal: a stage bullet `- Stack: <a> on <b>` is linted and turned into `hawthorne init --from <a>=<b's branch in the stage>`
- requirements: R7, R8, R9, R10
- size: M (code ~70 lines; the test ~250)
- milestones: M2
- deps: T1 (order only, D-3 A)
- owns:
  - test-writer: `tests/test-moab-stack-0-9-0.sh` (new)
  - implementer: `lib/moab/campaign.sh` (`mb_parse` at `:61-105`, `mb_lint_json` at `:106-132`, `mb_stage_fields` at
    `:133-137`); `lib/moab/stage.sh` (the loop at `:137-145`); `templates/campaign.md` (one comment line)
- verify: `bash tests/test-moab-stack-0-9-0.sh && bash tests/test-moab-flags-0-9-0.sh && bash tests/test-moab-status-stacked-0-8-2.sh && bash tests/test-moab-checkin-backlog.sh && bash tests/test-moab-why-file-0-8-1.sh && bash tests/test-clean.sh`, then `tests/test-moab.sh` (slow, in the background) and T2's shellcheck slice
- risk: medium. Prep's arguments decide which branch a spec starts from; a wrong `--from` builds on the wrong code.
- **Red before the change** (both mocks; a campaign with a stage covering three specs, prep run with a recording stub for
  `hawthorne` that logs its arguments, the way `test-moab-flags-0-9-0.sh` drives prep):
  - R7: lint refuses, one line each, naming the stage and bullet: `<a>` not in Covers, `<b>` not in Covers, `a on a`, `<a>`
    in two bullets, `<b>` after `<a>` in Covers, a cycle, a bullet of two or four words; the nearest neighbour of each
    lints clean. `moab approve` refuses a campaign lint refuses.
  - R8: prep passes `--from <a>=<the --ship branch of b>` for each bullet; with `--stack`, `<a>` keeps the bullet's and
    every other spec gets the earlier stage's branch.
  - R9 [PROPERTY]: at least 100 generated stages without a `Stack:` bullet (covers of 1 to 4 specs, task subsets, with and
    without `--stack`): the arguments equal those of a copy of 0.8.3's loop the test keeps.
  - R10: `templates/campaign.md` holds the bullet in a comment, the bare template still fails lint, and `mb_parse` of a
    campaign with every label gives the same JSON as before plus `stack`.
  - End to end on each mock: prep with a bullet, real `hawthorne init`, and the run file's `from` for `<a>` is `<b>`'s
    ship branch, which doesn't exist yet.
- **Green already, pinned:** the locked moab tests.
- **Traps:** a campaign approved before 0.9.0 has no `stack` key. The template's comment stays one line, before `- Exit
  criteria:`.

### T3: The action notifier and the Notification hook (+1 review)
- goal: with `NOTIFY_ACTIONS` set, a permission, input or sign-in Notification sends one fixed text with the user's tag,
  deduped and logged; with it empty, nothing new is installed or sent
- requirements: R11, R12, R13, R14, R15, R16, R17, R18, R20, R21 (the key rows)
- size: M (code ~150 lines, the top of M; the test ~300)
- milestones: M2
- deps: none (D-3 A: the user's nine edits are on the stage branch before the night)
- owns:
  - test-writer: `tests/test-notify-actions-0-9-0.sh` (new)
  - implementer: `lib/notify.sh` (`kn_tag`, `kn_action` and helpers; `kn_resolve`, `kn_secs`, `kn_send` untouched);
    `hooks/kit-notify.sh` (new, 100755); `hooks/kit-hooks.json` (one entry before `record-verify`); `lib/adapter.sh` (one
    `KA_KEYS` row after `NOTIFY_CMD`); `ADAPTER.md` (the Notifier section); `MIGRATION.md` (one "New adapter keys" row);
    `tests/mocks/web/kit/adapter.conf` (one added line, `NOTIFY_ACTIONS=on`)
- verify: `bash tests/test-notify-actions-0-9-0.sh && bash tests/test-kit-hooks-health.sh && bash tests/test-kit-info.sh && bash tests/test-migration.sh && bash tests/test-hawthorne-session-env.sh && bash tests/test-verify-stamp.sh && bash tests/test-clean.sh`, then every `tests/test-install*.sh`, `tests/test-kit-info*.sh`, `tests/test-kit-hooks*.sh` and `tests/test-hawthorne-heartbeat*.sh`, plus `tests/test-steps-docs.sh` (a background loop, about 15 minutes), and T3's shellcheck slice. No build needed.
- risk: high. A new hook in every session's settings (installer, registry), whose output leaves the machine through a
  third party (privacy: R13 is all that keeps repo text out); a hook that hangs or exits non-zero would disturb every
  session.
- **Red before the change** (both mocks; scratch copies of each mock's `kit/` with `NOTIFY_ACTIONS` set or removed; stub
  notifiers that append stdin to a file in `$WORK` and exit 0, 3, or sleep past the timeout):
  - R11: key unset: `ki_hooks_json` skips `action-notify` with `missing: ["NOTIFY_ACTIONS"]`, the hook sends nothing, no
    log is written; `kit-info get NOTIFY_ACTIONS` is empty by default.
  - R12: one compact line with exactly `message`, `cwd` (`/<tag>`), `kind`, `priority`; the heartbeat's `kn_send` line is
    unchanged (both shapes checked by `jq -c keys`).
  - R13 [PROPERTY]: at least 100 cases with a random marker in the repo path, the branch name, a spec slug, a task id in
    plan.md and the event's `message`, `cwd`, `transcript_path` and an unknown key: the notifier's input never holds the
    marker, and every message is one of the four texts with only the tag and counts filled in.
  - R14: a good tag file is used; `UPPER`, 13 characters, an empty file and a second line are not; the fallback word is the
    same from the main checkout, a linked worktree and a subdirectory, and differs between two repos (most of the time:
    the test picks two paths whose words differ, computed in the test).
  - R15: a second `approval` within 30 minutes is `dropped`; one after a seeded line 31 minutes old is `sent`; another
    kind isn't deduped; every call appends one log line of the right shape; a read-only `.agent/notify/` still sends.
  - R16: each of the four mapped types sends its text; `idle_prompt`, an unknown type, a missing field, invalid JSON, an
    empty stdin and 70 KB of stdin send nothing.
  - R17: in every case above the hook exits 0 and prints nothing on stdout; with a notifier that sleeps 60 s and
    `HW_NOTIFY_SECS=60`, it ends within 25 s and logs `failed`.
  - R18: the registry entry equals design.md's, sits just before `record-verify`, has no `onFailure`; installed on the
    web mock it is one Notification group with that matcher and `timeout: 30`.
  - R21: ADAPTER.md and MIGRATION.md name the key; ADAPTER.md still says a push never carries a repo name or task text.
- **Green already, pinned:** the locked install, kit-info, hooks-health and heartbeat tests (with D-3's edits).
- **Traps:** Needs attention 6 and the implementer briefs above. `kit-info health` keeps exactly one notifier line
  (`test-hawthorne-heartbeat-notes.sh`, R29). The word list passes `tests/test-clean.sh`.

### T4: Hawthorne halftime
- goal: with `NOTIFY_ACTIONS` set, a run sends one "Hawthorne halftime" push when its time or spend first reaches half,
  recorded in the run file and a note
- requirements: R19, R20
- size: M (code ~45 lines; the test ~250)
- milestones: M2
- deps: T3
- owns:
  - test-writer: `tests/test-hawthorne-halftime-0-9-0.sh` (new)
  - implementer: `lib/hawthorne/session.sh` (the tick at `:365-385`, `hw_classify_end` at `:322-330`, `hw_sane_numbers`
    at `:140-155`); `lib/notify.sh` (only if `kn_action` needs a change for the call; tasks.md allows it)
- verify: `bash tests/test-hawthorne-halftime-0-9-0.sh && bash tests/test-notify-actions-0-9-0.sh && bash tests/test-hawthorne-heartbeat-contract.sh && bash tests/test-hawthorne-heartbeat-notes.sh && bash tests/test-hawthorne-notifier-hang-0-6-2.sh && bash tests/test-clean.sh`, then `tests/test-hawthorne-session-time-0-9-0.sh`, `tests/test-hawthorne-session-env.sh`, `tests/test-hawthorne-lead-result.sh` and `tests/test-hawthorne-per-session.sh` (a background loop) and T4's shellcheck slice
- risk: medium. The supervisor's tick runs all night; a value the lead can write (`halftime_sent`, the budget, the
  spend) must not reach arithmetic, and a failure here must not stop the run.
- **Red before the change** (both mocks; real runs on the nohup backend with a stub lead and the fake `date` clock of
  `test-hawthorne-session-time-0-9-0.sh`, and a stub notifier recording stdin):
  - time first: a 2 h budget, sessions of 3000 s and 1000 s: one halftime line, `Hawthorne halftime [<tag>]: 1/3 done, 0
    parked` with the run's real counts, `kind` `halftime`, `priority` `min`; `.halftime_sent` set; one `halftime sent` note.
  - spend first: `--max-usd 1` and sessions costing 0.6: halftime after the first session, not the time one later.
  - a run that stops before half (`stopped` at 1000 s of 2 h) sends no halftime and leaves no halftime note.
  - a resumed run with `halftime_sent` set sends none again, even with more budget.
  - key unset: no halftime line, no note, no `halftime_sent`; no notifier resolving: note `halftime not sent: …`.
  - the heartbeat lines and the stop push are what they were (`kn_send`'s shape), in the same run.
  - `hw_sane_numbers`: `halftime_sent` absent stays absent; a string stays; `$(touch <canary>)` as a number or an object
    becomes null, and the canary never appears.
- **Green already, pinned:** the locked heartbeat and session tests.
- **Traps:** the halftime note never starts `heartbeat` (the report counts those). The tick's check reads the run file once
  through jq and passes bash only `true` or `false`.

### T5: Release notes and the stage's review
- goal: `release-notes.md` covers the stage: CHANGELOG lines, MIGRATION text (one new key, the refusal agents now meet,
  the user's own Notification hook to remove), the test files, D-1 to D-3, and the known limits
- requirements: R22 (stated, from the lead's `fast` run), R23; every requirement's user-facing text
- size: M (docs ~110 lines)
- milestones: M2
- deps: T2 (and through it T1, T4)
- owns: `docs/specs/core-0-9-0-notify/release-notes.md` (new). No test-writer: it changes no code.
- verify: `bash tests/test-clean.sh && bash tests/test-release-files.sh`; then the lead runs `agent-verify fast` in the
  background (it runs `tests/run.sh` with shellcheck) and checks its shellcheck line isn't "NOT RUN"
- risk: low. Docs only; S9 copies the notes into CHANGELOG.md.
- **Must hold:**
  - the format of `docs/specs/core-0-9-0-report/release-notes.md`; no edit to CHANGELOG.md or VERSION (S9's);
  - the test files from `git diff --name-only main HEAD -- tests/` on the stage branch, checked again after every fix
    round, and the user's locked edits listed as the user's (their commit on the stage branch, not the night's);
  - behaviour changes (R23): agents are refused `set phase approved` and any step out of `drafting` inside Claude Code;
    `kit-status mark <slug> approved` is the user's step; the new key; what the user does after upgrading (remove their own
    unmatched Notification hook, by hand, once `NOTIFY_ACTIONS=on` is set);
  - known limits: a read-only or worktree `.agent/notify/` sends without dedupe or log; the Stop hook's and the test
    guard's pushes are 0.9.1's (D-1 A); a `permission_prompt` inside a Hawthorne run may push (Needs attention 11);
    `CLAUDECODE` is a hint, not a boundary; open review findings, since the lead can't file backlog entries (CLAUDE.local.md,
    0.8.0).

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | T4 | M2 | Spec approval is the user's: set refuses under CLAUDECODE, mark approved |
| T2 | M | T1 | M2 | Stack bullets in moab lint and prep, passed as --from |
| T3 | M | - | M2 | Action notifier, Notification hook and NOTIFY_ACTIONS (+1 review) |
| T4 | M | T3 | M2 | Hawthorne halftime push |
| T5 | M | T1,T2,T4 | M2 | Release notes for the stage |

```mermaid
graph LR
  T3["T3 notifier and hook (+1 review)"] --> T4["T4 halftime"]
  T4 --> T1["T1 approval is the user's"]
  T1 --> T2["T2 Stack bullets"]
  T2 --> T5["T5 release notes"]
```
