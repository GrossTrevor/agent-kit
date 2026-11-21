# core-workflow S4a: issues the run had, to fix

Filed at the 2026-11-21 check-in, at the user's request. Sources: `.agent/hawthorne/report-20261120T235238Z.md`,
`.agent/hawthorne/gate.log`, `moab journal core-workflow` (2026-11-21 entries). None blocked S4a: 10/10 tasks passed.

## For S4b's review of T1 to T12 (S4b exit criterion 3)

1. **`ki_prune` follows a symlinked directory.** `lib/install/place.sh` decides what may be pruned by the path's text
   (no `.`, `..` or empty segments, strictly under `~/.claude/agents/` or `skills/`). If a directory inside `skills/` is a
   symlink, an unedited manifest file reached through it is still pruned, so the installer can delete a file outside
   `~/.claude`. Needs a repro and a test in a new file. Safety: high.
2. **The semgrep probe can wait for the full timeout offline.** `av_semgrep_probe` (`lib/verify/scan.sh`, frozen for the
   campaign) doesn't set `SEMGREP_ENABLE_VERSION_CHECK=0`, so `semgrep --version` calls semgrep.dev. Behind the sandbox
   proxy, `kit-info tools` shows semgrep as `-` (timed out). Tests have to stub semgrep, and bwrap too (BROKEN inside the
   sandbox, because user namespaces can't nest).
3. **Stale header in `lib/install/tools.sh:9`.** It still points at `docs/proposals/T10-tools-reference.sh`, which the
   implementer moved into place with `git mv`. Remove the line.

## Hawthorne itself, after the campaign

4. **Subagents chain their commits, and the gate denies them.** This happened on every night since 2026-11-15: about 40
   denials in `gate.log`, 9 of them on S4a, all from implementers and test-writers running `git commit ... ; git log -1`
   or `&& git ls-files`. Each one costs a retry. The lead's rule (`skills/hawthorne/SKILL.md:82-84`) says one command
   at a time, but `agents/implementer.md:28` and `agents/test-writer.md:24` don't. Fix: put the same rule in both
   agents, or have the lead's task prompt carry it.
5. **The skill and the gate disagree on commit messages.** `skills/hawthorne/SKILL.md:83` says a `-m` message "can span
   lines inside the quotes". The gate's deny text (`hooks/hawthorne-gate.sh:63`) says "single line". Pick one, and make
   both say it.
6. **The skill's "don't try another form" conflicts with the gate's advice.** The skill says a blocked command parks the
   task and must not be retried in another form. The gate's message tells the agent to run each step on its own, and
   splitting a chain is what everyone did. Say in the skill that splitting a chained command as the gate says is
   allowed, and that this is the only retry allowed.
7. **The morning report says "Partial: some tasks are parked" when nothing is parked.** `lib/hawthorne/report.sh:157`
   prints it for any `partial` spec. On S4a it was partial only because the stage covers T1 to T10 of 19. When nothing
   is parked, say "this stage covers part of the spec".
8. **"Denied during the run" is hard to read.** The report flattens multi-line commands into one line and cuts them
   short. It also doesn't say whether the same step later succeeded, and on S4a every one did. Show the gate's reason,
   and mark denials whose task finished anyway.
9. **"Next run" ignores the campaign.** In a campaign stage the report says `/hawthorne prep core-install`. It should
   point to `moab checkin <campaign>` instead.
