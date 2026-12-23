# core-0-9-0-notify: release notes

The CHANGELOG lines and MIGRATION text for release 0.9.0 (S9 owns CHANGELOG.md, VERSION and MIGRATION.md's copy of these
notes), the test files and the known limits. Built from requirements.md (R1-R23), D-1 A, D-2 A, D-3 A and the code on the
stage branch. It closes B-27 (IA-14), B-23 (K-11) and B-24 (FB-5).

## CHANGELOG lines

Claude Code's Notification hook can push the user only when they have an action, Hawthorne sends one halftime push, a stage
can stack one spec on another, and agents can no longer approve a spec. With `NOTIFY_ACTIONS` unset and no `Stack:` bullet,
nothing new is sent and nothing new runs (R11, R22).

**Changed: spec approval is the user's (FB-5, B-24; R1 to R6)**
- While `CLAUDECODE` is set, `kit-status set <slug> phase approved` and any step out of `drafting` are refused with exit 2.
  Nothing changes, and the message gives the user's command (D-2 A). A human phase is still refused first, with its own
  message.
- `kit-status mark <slug> approved` is the user's step. It sets the phase to `approved` and records `by: "mark"`. Past
  `approved` it refuses with exit 2 and points to `kit-status mark <slug> phase <p>`.
- The next action for a spec in `drafting` still starts "read the spec and approve it" and now names `kit-status mark <slug>
  approved` as the user's step.
- With `CLAUDECODE` unset, `set phase` behaves as in 0.8.3 for every phase (R4).

**New: `Stack:` bullets (K-11, B-23; R7 to R10)**
- A stage bullet `- Stack: <a> on <b>` makes `moab prep` pass `--from <a>=<b's branch in this stage>` to `hawthorne init`.
  `moab lint` refuses it unless `<a>` and `<b>` are both in the stage's `Covers`, differ, `<a>` is in no other `Stack:`
  bullet of the stage, and the bullets hold no cycle. With `--stack`, the bullet wins for `<a>`.
- A stage with no `Stack:` bullet gets the same arguments as in 0.8.3 (R9). The campaign template shows the bullet in a
  comment.

**New: action pushes (IA-14, B-27; R11 to R18, R21)**
- New adapter key `NOTIFY_ACTIONS` (default empty, layer kit). Set it, for example to `on`, to turn the new pushes on.
- New hook `action-notify` (`hooks/kit-notify.sh`): event `Notification`, matcher
  `permission_prompt|elicitation_dialog|agent_needs_input|auth_storage_failure`, timeout 30, needs `NOTIFY_ACTIONS`. It sends
  "Approval needed [tag]", "Input needed [tag]" or "Sign-in needed [tag]". Any other type, `idle_prompt` included, or input it
  can't read, sends nothing. It always exits 0 and prints nothing.
- The push goes to the heartbeat's notifier as one JSON line with `message`, `cwd` (`/<tag>`), `kind` and `priority` (`high`
  for an action, `min` for information). The message is a fixed text with only the tag and counts filled in: never a repo
  name, path, branch, task text or Claude's message. The heartbeat's line is unchanged.
- The tag is the first line of `.agent/notify-tag` in the main checkout when it is 1 to 12 of `a-z`, `0-9` and `-`. Otherwise
  it is a word from a fixed list, chosen by the main checkout's path, so every worktree of a repo gets the same word.
- The same kind from the same repo within 30 minutes is dropped. Every send, drop and failure is one line in
  `.agent/notify/log`. A symlink at `.agent`, `.agent/notify`, the log or `.agent/notify-tag` counts as absent, so a cloned
  repo can't make the hook write or read a file outside it: the push still goes, without the log. A symlinked `.agent` or
  `notify-tag` makes the tag the word from the list.

**New: Hawthorne halftime (IA-14; R19)**
- With `NOTIFY_ACTIONS` set, the supervisor sends "Hawthorne halftime [tag]: <done>/<total> done, <parked> parked" once, when
  used time first reaches half the budget, or spend first reaches half of `max_usd` when that is set. It records
  `halftime_sent` in the run file and leaves one run note, whatever happened. A run that stops before halftime sends none.
  The heartbeat and the stop push are unchanged.

D-1 A: tonight lands the sender, the Notification hook and halftime. The Stop hook's and the test guard's pushes are 0.9.1's.
D-2 A: both `set phase approved` and any step out of `drafting` are refused while `CLAUDECODE` is set.
D-3 A: the user made the locked edits on the stage branch at the check-in.

## Behaviour changes (R23)

- **Agents are refused.** Inside Claude Code (`CLAUDECODE` set), `kit-status set <slug> phase approved` and any `set phase`
  out of `drafting` exit 2 and tell the agent to give the user `kit-status mark <slug> approved`. The spec skill says the
  same. Scripts and tests run with `CLAUDECODE` unset are not affected.
- **The user approves.** `kit-status mark <slug> approved`, in the user's own shell.
- **After upgrading.** Set `NOTIFY_ACTIONS=on` in the kit's adapter, and run the kit's installer so the hook is written.
  Then remove your own Notification hook with no matcher from `~/.claude/settings.json`, by hand: it is what sends the
  `idle_prompt` noise, and it would still send beside the new hook. Nothing in the core edits your settings.
- Without `NOTIFY_ACTIONS`, the hook isn't installed and halftime isn't sent.

## R22

R22 holds from the lead's `agent-verify fast` runs on the stage branch, after every merge (the last: `VERIFY fast: PASS
(2 steps; untested: 22 files)`, shellcheck on 492 files). With `NOTIFY_ACTIONS` unset and no `Stack:` bullet, every locked
test passes unchanged, apart from the user's locked edits below. T3's first fast run failed shellcheck SC2153 because an
unprefixed `local main` in `lib/notify.sh` read as a misspelling of `$MAIN` in `lib/hawthorne/session.sh`. The retry
prefixed every new local.

## MIGRATION text

Under "New adapter keys" in MIGRATION.md: `NOTIFY_ACTIONS` (0.9.0), default none, layer kit. ADAPTER.md has the key's row and
the JSON line's new fields. The behaviour changes above go under `## 0.8.3 to 0.9.0`.

## Test files

New, the night's: `tests/test-notify-actions-0-9-0.sh` (T3, 375 tests), `tests/test-hawthorne-halftime-0-9-0.sh` (T4, 246),
`tests/test-status-approve-user-0-9-0.sh` (T1, 261) and `tests/test-moab-stack-0-9-0.sh` (T2, 354). From the r1 review's
fix round: `tests/test-notify-review-r1b-0-9-0.sh` (38) and `tests/test-moab-stack-review-r1b-0-9-0.sh` (13).

Mock addition (T3): `tests/mocks/web/kit/adapter.conf` gains `NOTIFY_ACTIONS=on`, so the web mock still installs every core
hook. The workspace mock leaves it unset.

The user's locked edits, their commit 7ee6736 on the stage branch (D-3 A), not the night's: `tests/fixtures/kit-info-defaults.tsv`,
`tests/fixtures/kit-info-full.tsv`, `tests/fixtures/render-0.4.0.sha256`, `tests/test-install-hooks.sh`,
`tests/test-install-onfailure.sh`, `tests/test-install-settings.sh`, `tests/test-kit-hooks-health.sh`, plus
`skills/spec/SKILL.md`.

## Known limits

- A read-only `.agent/notify/` sends without writing the log (it still dedupes when it can read one); one that can't be
  created sends without the dedupe or the log.
- The lock is removed with `rmdir` after the send, not by a trap. A killed sender can leave `.agent/notify/lock`, after which
  later sends wait 2 s and go unlocked.
- `.agent/notify/log` grows without bound.
- The hook runs wherever it is installed with `NOTIFY_ACTIONS` set, kit-enabled repo or not, and writes `.agent/notify/log`
  there, which can leave an untracked `.agent/` in a repo that doesn't ignore it.
- A second push of the same kind, while a sender slower than 2 s holds the lock, goes out unlocked and can duplicate
  (design.md's stated failure mode).
- `moab preflight` no longer creates the branch of a spec stacked on another spec of the same stage: the lead cuts it at
  that spec's first task, from the other spec's branch (r1 review F2).
- The Stop hook's "Your turn" push and the test guard's "Test edit needs your OK" push are 0.9.1's (D-1 A).
- A `permission_prompt` Notification inside a Hawthorne run may push "Approval needed": the hook doesn't read
  `HAWTHORNE_RUN`, and no hook may (`tests/test-hawthorne-session-env.sh:149-150` pins that).
- `CLAUDECODE` is a hint, not a boundary: an agent can unset it. The refusal stops the honest path, as `moab approve` does.
- Open review findings: none. Review r1 found four (F1 to F4), all fixed in the r1 fix round; r2 approved the fixes. The
  reviews' backlog lines are filed as B-238 to B-241, and Needs attention 11 as B-242.
