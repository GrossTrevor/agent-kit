READY — NEEDS ATTENTION: the change report's four risk paths (a new hook in every session's settings, its registry entry, a new adapter key) are R11 and R16-R21, reviewed twice (r1 fix-needed, r2 approve); 24 "untested: file" lines (the core has no stack module; tests/run.sh ran all six new test files, 405 of 405 pass); an unmerged fix-round branch whose committed tests fail shellcheck; 16 of 23 branch commits carry no Co-Authored-By trailer

# Evidence: core-0-9-0-notify (campaign core-0-9-0, stage S6)

Branch `ship/core-0-9-0-s6-core-0-9-0-notify`, HEAD 7610c49 (docs only, on top of eaba0c2, where `full` ran; the last code
commit is the r1 fix round's 5eef566, merged in 8673173) plus this file, from `main` at 95c157e (the merge-base). Spec:
`docs/specs/core-0-9-0-notify/requirements.md` (R1 to R23), `design.md`, `plan.md`, `tasks.md` (T1 to T5), `decisions.md`
(D-1 A, D-2 A, D-3 A, all decided at the 2026-12-22 check-in; none open). Hawthorne run 20261222T054428Z.

`kit-status core-0-9-0-notify --line`, read before this evidence was recorded:

```
core-0-9-0-notify: tasks in progress · 5/5 tasks · M1 2026-12-22 no estimate · next: agent — /overstreet core-0-9-0-notify (integrate, then review)
```

## Needs attention

From `agent-verify diff` on 7610c49 (`.agent/change-report.md`, "Change report: RISK", 30 changed files):
- **guard: `hooks/kit-hooks.json`, `hooks/kit-notify.sh`.** The new `action-notify` entry (event Notification, matcher
  `permission_prompt|elicitation_dialog|agent_needs_input|auth_storage_failure`, timeout 30, needs `NOTIFY_ACTIONS`, no
  `onFailure`, before `record-verify`) and its fail-open hook (R16-R18). T3 was "+1 review": r1 found four issues (below),
  the fix round closed them, and r2 reviewed the fix round and approved. The installer writes the hook only where
  `NOTIFY_ACTIONS` is set, so with the key unset nothing new is installed (R11).
- **adapter: `lib/adapter.sh`, `ADAPTER.md`.** The new key `NOTIFY_ACTIONS` (default empty) and its docs (R21). The ADAPTER.md
  rule "The core sends counts and a state, never a repo name or task text." stays word for word (pinned by the T3 test).
- **24 `untested: file` lines.** The core has no stack module (`full-warnings.txt`: "no stack module checks this repo"), so
  `agent-verify` can't attribute a test to a shell or jq file. `tests/run.sh`, a step of the same `full` run, ran every new
  test file (counts below).
- No migration, auth path, dependency change or deleted test.

Other items for the user:
1. **An unmerged fix-round branch.** `worktree-agent-ac913238da00541f6` holds the first r1 fix round: tests 0ea8a9b and the
   fix eb48bd2. Its two committed test files carry shellcheck info notes (SC2012, SC2015), which fail `tests/run.sh`, and
   committed tests are locked. So the round was redone on `worktree-agent-a4f7c78525bdd7420`: the same assertions in the
   `-r1b` files, made shellcheck-clean, and eb48bd2 cherry-picked as 5eef566. Only the redo is merged. Leave the first branch
   for `kit-info tidy`.
2. **Trailers.** The commit guard took only single-line `-m` messages, so 16 of the 23 branch commits have no
   Co-Authored-By trailer.
3. **After upgrading** (R23, release-notes.md): set `NOTIFY_ACTIONS=on`, run the installer, and remove your own
   Notification hook with no matcher from `~/.claude/settings.json` by hand.

## Verification

- `agent-verify full` on eaba0c2: `VERIFY full: PASS (7 steps; untested: 24 files)`. `tests/run.sh`: 405 of 405 pass,
  shellcheck on 494 files (`ok - shellcheck (494 files)`, not "NOT RUN"). 7610c49 adds only docs (release notes and four
  backlog entries).
- `agent-verify fast` passed after each task's merge: T3 (after a retry), T4, T1 and T2. T3's first fast failed shellcheck
  SC2153: an unprefixed `local main` in `lib/notify.sh` read as a misspelling of `$MAIN` in `lib/hawthorne/session.sh`.
  The retry prefixed every new local. `full` on 3436838 (the five tasks, before the review) passed too.
- New test files, from `git diff --name-only main HEAD -- tests/`, with their counts in the final `full`:
  - `tests/test-notify-actions-0-9-0.sh` (T3): 375
  - `tests/test-hawthorne-halftime-0-9-0.sh` (T4): 246
  - `tests/test-status-approve-user-0-9-0.sh` (T1): 261
  - `tests/test-moab-stack-0-9-0.sh` (T2): 354
  - `tests/test-notify-review-r1b-0-9-0.sh` (r1 fix round): 38
  - `tests/test-moab-stack-review-r1b-0-9-0.sh` (r1 fix round): 13
  
  Each test-writer proved its file red on the stage branch and green against a throwaway prototype before committing it.
  The fix round's files were red before its fix: 15 of 38 and 3 of 13.
- Mock addition: `tests/mocks/web/kit/adapter.conf` gains `NOTIFY_ACTIONS=on`. The user's locked edits are their commit
  7ee6736 (D-3 A): the two kit-info fixtures, the render sums, `skills/spec/SKILL.md` and four install and hooks-health
  tests. No night commit changes an `agents/*.md` or `skills/*/SKILL.md` source or its sums.
- No e2e: this changes CLI verbs, a hook and the supervisor, and no UI journey (plan.md Needs attention 5). Every sender in
  the tests is a stub, and no real notification was sent during the night (R20).

## Review

`.agent/review/ship/core-0-9-0-s6-core-0-9-0-notify.md`, round r2: **approve**. Codex second opinion ran in both rounds.
- r1, on 3436838, fix-needed:
  - F1 (medium): symlinks under `.agent/` let a cloned repo make the hook write or read outside it.
  - F2 (medium): `moab preflight` created a same-stage stacked branch too early.
  - F3 (low): the 20 s cap wrapped in bash arithmetic.
  - F4 (low): the dedupe read only the last 500 lines.
  
  Five items were dropped with reasons.
- r2, on eaba0c2, approve: all four closed, re-checked with r1's repros. Nothing loosened, no B-180 path, and the hook stays
  fail-open. Two Codex items were dropped, with their follow-ups filed.

## Backlog filed tonight

B-238 (limit: the notify lock never expires), B-239 (follow-up: the hook logs in non-kit repos), B-240 (idea: drop a second
push while a live sender holds the lock), B-241 (follow-up: anchor the dedupe grep; `kn_secs`' stderr for `08`), B-242
(limit: an "Approval needed" push may fire inside a Hawthorne run, plan.md Needs attention 11).

## Exit criteria (campaign S6)

Recorded with `moab exit` at the end of the night; see `moab status core-0-9-0`.
