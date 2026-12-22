# core-0-9-0-notify: design

## Components

### FB-5: `lib/status/write.sh`, `lib/status/view.jq`, `bin/kit-status`

- `set_phase`: after the human-phase checks, and only when `${CLAUDECODE:-}` is non-empty, refuse `approved` (R1) and
  refuse any phase but `drafting` while the stored phase is `drafting` (R2, D-2 A). Each refusal is one `die` saying
  "Approving a spec is the user's. Give the user the exact command: kit-status mark <slug> approved". The key is
  `CLAUDECODE`, as `moab approve` uses it (`lib/moab/campaign.sh:31`). A run's lead runs inside Claude Code, so it has
  it too. `tests/lib.sh` unsets it, which keeps the 84 locked set-ups passing (R4).
- `cmd_mark`: a new word `approved`, beside `pr-open|merged|closed`. It refuses from `planned` onward (R3) and writes
  `.phase = "approved"` with a `by: "mark"` history entry. `mark … phase <p>` stays the correction path.
- `view.jq:163`: the action becomes `read the spec and approve it (then: kit-status mark <slug> approved)`. The locked
  `tests/test-status-spec-shapes.sh:72-79` checks only the prefix, so it keeps passing.
- `bin/kit-status`'s header (its `--help`, `sed -n 2,43p`) gains `approved` in the mark line. If the header's length
  changes, the range in `bin/kit-status` and AGENTS.md moves with it.
- A run's lead already can't run `kit-status mark` (`lib/hawthorne/policy.sh:124`), so it can't approve. Nothing new
  is needed there.

### K-11: `lib/moab/campaign.sh`, `lib/moab/stage.sh`, `templates/campaign.md`

- Parse: in each stage, the bullet label `Stack:` holds `<a> on <b>`. Both are slugs matching `check_slug`'s pattern,
  stored as `.stack: [{slug: a, on: b}]` in the stage's state (an empty array when there's none). `moab init` and a
  re-approval write it, as they write `covers` today.
- Lint (R7): `<a>` and `<b>` are both in the stage's `covers`, `a != b`, no `a` twice, and no cycle (walk `on` from each
  `a`, at most as many steps as there are bullets). Each failure is one lint line naming the stage and the bullet.
- Prep (R8): in the loop over `covers` (`stage.sh:137-145`), when the slug is some bullet's `a`, add `--from
  a=$(mb_branch_for "$s" "$b")` and skip the `--stack` `--from` for that slug. `hawthorne init` already accepts a
  `--from` branch that doesn't exist yet: the lead cuts it at the spec's first task (`lib/hawthorne/run.sh:353`).
- Order: Hawthorne runs specs in the order of `covers`. Lint also refuses a bullet whose `<b>` comes after `<a>` in
  `Covers`, so the branch `<a>` stacks on exists by the time `<a>` starts. This is a lint line, not a re-ordering.
- The template gets one commented example line under a stage. The planner checks that no locked test compares the
  template's bytes. If one does, the comment moves to the moab skill's next pinned edit instead, as a backlog line.

### IA-14: `lib/notify.sh`, `hooks/kit-notify.sh`, `hooks/kit-hooks.json`, `lib/hawthorne/session.sh`

- `kn_tag`: reads `<main checkout>/.agent/notify-tag`'s first line and checks it against `^[a-z0-9-]{1,12}$`. When
  that fails, it takes the first 8 hex digits of `sha256(<main checkout's absolute path>)` mod 64 as an index into a
  fixed list of 64 short, plain nature words. The main checkout comes from `git rev-parse --git-common-dir`. Outside a
  repo, it uses the working directory's path.
- `kn_action <kind> [done total parked]`: the fixed vocabulary, the only texts that are ever sent:

  | kind | priority | message |
  |---|---|---|
  | `approval` | high | `Approval needed [<tag>]` |
  | `input` | high | `Input needed [<tag>]` |
  | `signin` | high | `Sign-in needed [<tag>]` |
  | `halftime` | min | `Hawthorne halftime [<tag>]: <done>/<total> done, <parked> parked` |

  It returns at once when `NOTIFY_ACTIONS` is empty or no notifier resolves (`kn_resolve`). Before sending, it takes a
  lock (`mkdir`) on `.agent/notify/`, reads the newest `sent` line for the kind from `.agent/notify/log` and drops the
  push if that line is under 1800 s old (R15). It sends `{message, cwd: "/<tag>", kind, priority}` with `jq -cn`
  through the same `timeout -k 2 <secs>` as `kn_send`. Counts are checked against `^[0-9]{1,6}$` before they reach the
  text (B-180: no run-file value reaches arithmetic). Then it appends the log line. `kn_send` and the heartbeat's line
  don't change (R12).
- `hooks/kit-notify.sh`: reads stdin with a size cap (64 KiB, like the guards), takes `.notification_type` with jq,
  maps it as R16 says, calls `kn_action`, and `exit 0` on every path, including a jq or source failure (R17). It never
  reads `.message`. It runs in the background of nothing: the send's own timeout (20 s by default, `HW_NOTIFY_SECS`)
  fits inside the registry's 30.
- Registry (R18): the new entry goes between `format-and-lint` and `record-verify`
  (`tests/test-kit-info-stamp-trust.sh:8` pins `record-verify` last). Because it needs `NOTIFY_ACTIONS`, the installer
  skips it, and lists it under "Skipped hooks", wherever the key is unset. The web mock sets `NOTIFY_ACTIONS=on` (an
  added line), so `tests/test-install-hooks.sh:145`'s "nothing is skipped" holds there. The workspace mock leaves it
  unset.
- Halftime (R19): in the supervisor tick (`session.sh:384`), when `NOTIFY_ACTIONS` is set and `.halftime_sent` isn't,
  check `used + (now - segment_started) >= budget/2`. At a segment's end, where spend updates (`session.sh:196`), also
  check `spent_usd >= max_usd/2` when `max_usd` is set. The first that holds sends `halftime` with `hw_counts`'s
  numbers, sets `.halftime_sent = <time>` and leaves a note "halftime sent" or "halftime not sent: <why>", as the
  heartbeat's notes do. `hw_sane_numbers` gets `halftime_sent` (null or a string).

## State machine

Spec phase, as FB-5 changes it (agents are anyone with `CLAUDECODE` set):

```
drafting --(user: mark approved)--> approved --(agent: set planned)--> planned --> in-progress --> ... --> handoff
   |                                                                                                    |
   +--(agent: set anything)--> refused (R1, R2)                              (user: mark pr-open, merged, ...)
```

Halftime, per run: `not sent` → `sent` (once, when time or spend first reaches half). There's no way back, and a resumed
run keeps `halftime_sent`.

## Failure modes

- The notifier hangs: the `timeout -k 2` ends it, the hook still exits 0 within 30 s, and the log line says `failed`.
- `.agent/notify/` can't be written (a read-only sandbox, a linked worktree): the push is still sent, without dedupe or
  log. A push is worth more than its log, and the hook must not fail. This is a known limit, and the release notes
  say so.
- Two sessions push the same kind at once: the `mkdir` lock serializes them, so the second is dropped. If the lock
  can't be taken within 2 s, the push goes out anyway.
- Claude Code sends a `notification_type` the hook doesn't know: nothing is sent (R16). The matcher already filters,
  and the hook filters again, so a widened matcher can't bring the noise back.
- A `Stack:` bullet names a spec the stage doesn't cover: lint fails, so `moab approve` and prep refuse.
- An agent running `set phase approved` after the upgrade is refused and told the user's command. That's a behaviour
  change, and the release notes and MIGRATION.md say so.

## Security and privacy

- A push goes through a third party (ntfy). Only the fixed texts above leave the machine, with the user's tag and three
  counts. The tag is the user's nickname or a word from the list, never derived text (R13, the property test).
- The hook reads the event's JSON but never its `message`, `cwd` or `transcript_path`.
- `.agent/notify/log` holds times and kinds only. `.agent/` is ignored by git.
- FB-5 makes approval a step the user takes. `CLAUDECODE` is a hint, not a boundary: a determined agent could unset it.
  The hard gates stay `hawthorne start` and `moab approve` in the user's shell (INBOX-2 item 8).

## After the upgrade (the user's, at release)

The user's own `~/.claude/settings.json` has a Notification hook with no matcher, which calls `agent-notify` and is
what sends the noise today. Once 0.9.0 is installed and `NOTIFY_ACTIONS=on` is in the kit's adapter, the user removes
that hook by hand. S9's MIGRATION.md gives this as a step. Nothing in the core edits the user's settings.

## Formal model

Not needed. Halftime is one flag written once. The dedupe is one lock around reading the log and appending to it.

## Locked edits

These are recounted against every test file on main (9b536ef plus this check-in's commits). The planner's recount
confirmed the three below and found six more, D-3's, which plan.md's "Locked edits needed" gives as edits 4 to 9. The
user makes all nine on the S6 stage branch at this check-in, before `moab prep` (D-3 A). They go there rather than on
main because edit 3's fixture lines turn `tests/test-kit-info.sh` red until T3 adds the key, and preflight verifies
main:

1. **`skills/spec/SKILL.md` (pinned, R6).** Line 54 changes from:
   `Don't plan or code until the user approves. When the user does: \`kit-status set <slug> phase approved\`.`
   to:
   ```
   Don't plan or code until the user approves. Approval is the user's: give them `kit-status mark <slug> approved` as a
   step, to run in their own terminal or here after `! `. Never approve for them: `kit-status set <slug> phase approved`
   refuses inside Claude Code.
   ```
   The new text keeps `kit-status set <slug> phase approved`, which `tests/test-pipeline-skills.sh:185` looks for.
2. **`tests/fixtures/render-0.4.0.sha256`.** The two sums for `web/skills/spec/SKILL.md` and
   `workspace/skills/spec/SKILL.md` move, as `SHOW_SUMS=1 tests/test-pipeline-isolation.sh` prints them.
3. **`tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv`.** Each gets one line, `NOTIFY_ACTIONS` with no
   value, right after `NOTIFY_CMD` (line 81), because `lib/adapter.sh` lists the key right after `NOTIFY_CMD`.

Nothing else is expected. If the test-writer finds another locked test failing, the task parks with that line named. A
test is never loosened.
