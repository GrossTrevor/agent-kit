# core-0-9-0-notify: action-notify, `Stack:` bullets and spec approval as the user's

Stage S6 of the campaign `docs/specs/core-0-9-0/campaign.md`: roadmap rows IA-14 (backlog B-27), K-11 (B-23) and
FB-5 (B-24). It depends on S4 (merged, PR #49) and starts from main.

+1 review: T3 (a new hook, `hooks/kit-notify.sh`, and its registry entry, which the installer writes). Its fix round
gets its own review before the merge (AGENTS.md).

Decisions, in `decisions.md` (both decided by the user at the 2026-12-22 check-in):
- D-1 A: tonight lands the sender, the Notification hook behind `NOTIFY_ACTIONS`, and halftime. The Stop hook's and the
  test guard's pushes go to the backlog for 0.9.1.
- D-2 A: while `CLAUDECODE` is set, both `set phase approved` and any step out of `drafting` are refused.
- D-3 A: the user makes nine locked edits on the S6 stage branch at this check-in (design.md, Locked edits).

## Context

- **IA-14 (INBOX.md 14, its D-23 content and D-24 check-ins).** Pushes today come from the user's own
  `agent-notify`, outside the kit. That script is hooked to every Notification type, so the noise is `idle_prompt`,
  sent while the lead only waits on a subagent, and every message carries the repo's directory name. Hawthorne sends a
  content-free heartbeat every two hours (`lib/hawthorne/session.sh:36-50`, `NOTIFY_CMD`). The decided design: push
  only when the user has an action, name the action from a fixed vocabulary, add a tag the user chose (never a repo
  name, path, task text or Claude's message), and send one halftime push per run.
- **K-11 (repo D-1 A).** When two specs in one stage share files, a run cuts both ship branches from the base, and the
  lead had to stack them by hand from journal notes (S1, S2e, S3a of core-workflow). Repo D-1 A: a stage bullet
  `- Stack: <slug> on <slug>` that `moab prep` turns into `--from`.
- **FB-5 (INBOX-2 item 8).** Spec approval is a soft gate. The spec skill tells its agent to run `kit-status set <slug>
  phase approved` itself (`skills/spec/SKILL.md:54`), and `set_phase` doesn't reserve `approved`
  (`lib/status/write.sh:125-137`). Hawthorne's preflight accepts any phase but `drafting` (`lib/hawthorne/run.sh:262-266`).
- **84 locked test files** call `kit-status set <slug> phase approved` to set up a spec. `tests/lib.sh:10` unsets
  `CLAUDECODE`, so a refusal that keys on `CLAUDECODE`, as `moab approve` does (`lib/moab/campaign.sh:31`), leaves them
  passing.

The users are the user, who walks away from sessions and runs and wants to hear only when they're needed, and the
campaign and spec skills, which record approvals.

## Requirements

### Spec approval is the user's (FB-5)

- R1. IF `CLAUDECODE` is set THEN `kit-status set <slug> phase approved` SHALL refuse with exit 2, change nothing, and
  name the user's command `kit-status mark <slug> approved`.
- R2. IF `CLAUDECODE` is set AND the spec's phase is `drafting` THEN `kit-status set <slug> phase <p>`, for any `<p>`
  other than `drafting`, SHALL refuse in the same way (D-2 A).
- R3. WHEN the user runs `kit-status mark <slug> approved` THE kit-status SHALL set the phase to `approved` and record a
  history entry `by: "mark"`. IF the phase is already past `approved` (`planned`, `in-progress`, `review`, `verified`,
  `handoff` or a human phase) THEN it SHALL refuse with exit 2 and point to `kit-status mark <slug> phase <p>` for a correction.
- R4. [PROPERTY] WHILE `CLAUDECODE` is unset, `kit-status set <slug> phase <p>` SHALL behave as in 0.8.3 for every
  phase and starting phase.
- R5. WHEN a spec is in `drafting` THE next action shown by `kit-status` SHALL start "read the spec and approve it" (as
  today) and name `kit-status mark <slug> approved` as the user's step, not an agent's.
- R6. THE spec skill SHALL tell its agent to give the user `kit-status mark <slug> approved` as a step and never to
  approve for them. This is the pinned text in design.md's Locked edits, applied by the user at this check-in.

### `Stack:` bullets (K-11)

- R7. WHEN a stage in campaign.md has a bullet `- Stack: <a> on <b>` THE `moab lint` SHALL refuse it unless `<a>` and
  `<b>` are both in that stage's `Covers`, differ, and `<a>` appears in no other `Stack:` bullet of that stage. It SHALL
  also refuse a cycle among the stage's bullets.
- R8. WHEN `moab prep` prepares a stage with `- Stack: <a> on <b>` THE moab SHALL pass `--from <a>=<b's branch in this
  stage>` to `hawthorne init`. That branch is the one `--ship <b>=…` names. With `--stack`, the bullet wins for `<a>`,
  and every other covered spec stacks on the earlier stage as today.
- R9. [PROPERTY] WHEN a stage has no `Stack:` bullet THE arguments `moab prep` gives `hawthorne init` SHALL be the same
  as 0.8.3's.
- R10. THE campaign template (`templates/campaign.md`) SHALL show the bullet in a comment. The parser SHALL keep
  reading every heading and label it reads today.

### Action-notify (IA-14, D-1 A)

- R11. THE adapter SHALL have a new key `NOTIFY_ACTIONS`, empty by default. With it empty, the new hook isn't installed
  and halftime isn't sent, so nothing new is ever sent.
- R12. WHEN the action notifier sends THE notifier SHALL write one JSON line to the same notifier the heartbeat uses
  (`$HAWTHORNE_NOTIFY`, else `NOTIFY_CMD` on PATH) with `message`, `cwd` set to `/<tag>`, `kind` and `priority`
  (`high` for an action, `min` for information). The heartbeat's line SHALL stay byte for byte as in 0.8.3.
- R13. [PROPERTY] THE message SHALL be one of the fixed texts in design.md, with only the tag and counts filled in.
  For any repo path, branch, spec, task text or Notification `message`, none of it SHALL appear in what's sent.
- R14. THE tag SHALL be the first line of `.agent/notify-tag` in the main checkout when it matches `^[a-z0-9-]{1,12}$`.
  Otherwise it SHALL be a word from a fixed list, chosen by the sha256 of the main checkout's absolute path, so every
  session and worktree of a repo gets the same word.
- R15. IF the same kind with the same tag was sent less than 30 minutes ago from this repo THEN the notifier SHALL send
  nothing. Every send and every drop SHALL append one line, `<UTC time>\t<kind>\t<sent|dropped|failed>`, to
  `.agent/notify/log` in the main checkout.
- R16. WHEN a Notification event arrives with `notification_type` `permission_prompt` THE hook `hooks/kit-notify.sh`
  SHALL send "Approval needed [<tag>]". For `elicitation_dialog` or `agent_needs_input` it SHALL send "Input needed
  [<tag>]", and for `auth_storage_failure` it SHALL send "Sign-in needed [<tag>]". For any other type (`idle_prompt`
  among them), or for input it can't read, it SHALL send nothing.
- R17. THE hook SHALL always exit 0, print nothing on stdout, and finish within its registry timeout, even when the
  notifier hangs or fails. A notification must never block or change a session.
- R18. THE registry (`hooks/kit-hooks.json`) SHALL have an entry `action-notify`: event `Notification`, matcher
  `permission_prompt|elicitation_dialog|agent_needs_input|auth_storage_failure`, needs `NOTIFY_ACTIONS`, a timeout of
  30, and no `onFailure`. It goes before `record-verify`, which stays last.
- R19. WHILE `NOTIFY_ACTIONS` is set, WHEN a Hawthorne run's used time first reaches half its budget, or its spend first
  reaches half of `max_usd` when that is set, THE supervisor SHALL send "Hawthorne halftime [<tag>]: <done>/<total>
  done, <parked> parked" once, record `halftime_sent` in the run file and leave one run note. A run that stops before
  halftime sends no halftime push. The heartbeat and the stop push stay as they are.
- R20. THE tests SHALL use stub notifiers only. No test or night sends a real notification.

### Docs and compatibility

- R21. ADAPTER.md, MIGRATION.md's "New adapter keys" and `lib/adapter.sh` SHALL describe `NOTIFY_ACTIONS` and the
  JSON line's new fields. ADAPTER.md SHALL keep the rule that a push carries counts and a state, never a repo name or
  task text. A web mock line sets the key, so the web mock still installs every core hook. The workspace mock leaves
  it unset.
- R22. [PROPERTY] With `NOTIFY_ACTIONS` unset and no `Stack:` bullet, every locked test SHALL pass unchanged, apart
  from the locked edits the user makes at this check-in (design.md).
- R23. `release-notes.md` SHALL list each behaviour change, including the refusal agents now meet (R1, R2) and what the
  user does after upgrading: the user's own Notification hook with no matcher is what made the noise.

## What changes

- `lib/status/write.sh`, `lib/status/view.jq` (the next action's text), `bin/kit-status` (header: `mark … approved`).
- `lib/moab/campaign.sh` (parse and lint `Stack:`), `lib/moab/stage.sh` (`--from`), `templates/campaign.md` (a comment).
- `lib/notify.sh` (tag, dedupe, log, action send), `hooks/kit-notify.sh` (new), `hooks/kit-hooks.json`,
  `lib/hawthorne/session.sh` (halftime), `lib/adapter.sh`, `tests/mocks/web/kit/adapter.conf` (one added line).
- ADAPTER.md, MIGRATION.md, the spec's `release-notes.md`. Pinned and locked, applied by the user at this check-in:
  `skills/spec/SKILL.md`, `tests/fixtures/render-0.4.0.sha256` (two sums), `tests/fixtures/kit-info-defaults.tsv` and
  `kit-info-full.tsv` (one line each).
- Must not change: the guards (`kit-guard-bash.sh`, `kit-guard-tests.sh`), the Stop gate, `policy.sh`, the heartbeat's
  line and timing, the overlay, any other skill or agent source.

## Out of scope

- The Stop hook's "Your turn" push and the test guard's "Test edit needs your OK" push (D-1 A). Each changes the Stop
  gate or a guard, so each would be a "+1 review" task of its own. Both go to the backlog for 0.9.1.
- A second session's `-2` suffix, and showing the tag on the SessionStart line, the terminal title or Herdr's tab. The
  user sets `.agent/notify-tag`, or reads the word in the first push. Backlog.
- Replacing the user's `agent-notify` with a kit-owned transport, and moving its config. D-23 keeps the transport
  (ntfy through `NOTIFY_CMD`). Reading `priority` is up to the user's notifier.
- `--heartbeat` becoming `--checkin half|off`: it would change locked heartbeat tests. Halftime is added beside it.
- Reading `.agent/notify/log` into `kit-metrics report` (IA-7's report is S5's). Backlog.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned on main, locked edits in on the stage branch | 2026-12-22 |
| M2 | S6 merged on main after its review | 2026-12-24 |
