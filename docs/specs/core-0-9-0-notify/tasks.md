# core-0-9-0-notify: tasks

Stage S6 of core-0-9-0. Before the night: this spec, its plan and decisions on main and pushed, and the user's nine
locked edits on the S6 stage branch (design.md's three and plan.md's six, D-3 A). The order is T3, T4, T1, T2, T5, so
the fixture lines' red window on `tests/test-kit-info.sh` closes first. One adapter key
is added, `NOTIFY_ACTIONS`, with its web-mock line. The planner recounts the locked tests against every test file on
HEAD. The registry and fixture checks (`test-install-hooks.sh`, `test-install.sh`, `test-kit-info-stamp-trust.sh`,
`test-kit-info.sh`) and the 84 `set … phase approved` set-ups are the ones to recount.

T3 is +1 review. Tests come first, each in a new file, from a test-writer, on both mock kits (`tests/mocks/web`,
`tests/mocks/workspace`), with stub notifiers only. Brief every test-writer, as S5's journal asks: don't run
agent-verify (the lead runs it after the merge), call `code <name> <want>` with two arguments, prove each exit check
red, and edit only with the file tools. T1, T2 and T3 share no file except AGENTS.md's `--help` ranges, and only T1
touches `bin/kit-status`. T3 and T4 both edit `lib/notify.sh` and `lib/adapter.sh`, so T4 follows T3.

- [ ] T1: Spec approval is the user's (R1 to R5). Files: `lib/status/write.sh`, `lib/status/view.jq`, `bin/kit-status`
  (header), `AGENTS.md` (the `kit-status` range only, if it moves), `tests/test-status-approve-user-0-9-0.sh`. Size S. Depends on T4 (order only).
  Verify: that test, every `tests/test-status*.sh` and `tests/test-pipeline-skills.sh` pass.
- [ ] T2: `Stack:` bullets in `moab lint` and `moab prep` (R7 to R10). Files: `lib/moab/campaign.sh`,
  `lib/moab/stage.sh`, `templates/campaign.md`, `tests/test-moab-stack-0-9-0.sh`. Size M. Depends on T1 (order only). Verify: that test and every
  `tests/test-moab*.sh` pass.
- [ ] T3: The action notifier and the Notification hook (R11 to R18, R20, R21's key rows), +1 review. Files:
  `lib/notify.sh`, `hooks/kit-notify.sh` (new), `hooks/kit-hooks.json`, `lib/adapter.sh`, `ADAPTER.md`, `MIGRATION.md`
  (the "New adapter keys" row), `tests/mocks/web/kit/adapter.conf` (one added line), `tests/test-notify-actions-0-9-0.sh`.
  Size M. Verify: that test (with the R13 property over hostile repo paths and messages), every `tests/test-install*.sh`,
  `tests/test-kit-info*.sh`, `tests/test-kit-hooks*.sh` and `tests/test-hawthorne-heartbeat*.sh` pass.
- [ ] T4: Hawthorne halftime (R19). Files: `lib/hawthorne/session.sh`, `lib/notify.sh` (only the halftime call it
  needs), `tests/test-hawthorne-halftime-0-9-0.sh`. Size M. Depends on T3. Verify: that test (time first, spend first,
  a run ending before halftime, a resumed run that doesn't send twice) and every `tests/test-hawthorne-heartbeat*.sh`
  and `tests/test-hawthorne-session*.sh` pass.
- [ ] T5: Release notes and the stage's review, with T3's fix round reviewed before the merge (R22, R23). Files:
  `docs/specs/core-0-9-0-notify/release-notes.md`. Size M. Depends on T1, T2, T4. Verify: `tests/run.sh` passes with
  shellcheck run, and `tests/test-clean.sh` passes.
