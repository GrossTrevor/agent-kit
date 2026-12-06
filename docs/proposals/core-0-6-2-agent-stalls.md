# Proposal: implementer and reviewer briefs against stalls (from /overstreet core-0-6-2)

## What happened

In core-0-6-2's fix rounds, background implementers stopped making progress for hours four times, with work done but
not reported:

- Round 1's three fix agents (A, B and C) stalled twice. A message sent to them was never picked up.
- Round 3's run-guard agent wrote a tested reorder, said "repros once more, then commit", and made no change for two hours.

Each time, the lead stopped the agent, copied its working tree, tested it in a scratch copy and landed it. In every
case, the agent's last visible step was a long suite run.

Agents that were told to "run every command in the foreground and never background a command and wait for it", and to
"send the report as soon as the suites pass", finished in rounds 2 and 4. The one exception is the round 3 agent above,
which had the foreground instruction but not the report one.

## Proposed edits (for the user, in the kit's agent definitions, not the core)

1. In `implementer.md`, under how to work:
   - Run test suites in the foreground with an explicit timeout.
   - Never start a background command and then wait for its notification.
   - Commit as soon as a step passes, so that stopped work is still on the branch.
2. In `implementer.md`, under the final report: the report is the last message, sent as soon as the verify command
   passes, and it is never held for another run.
3. In the overstreet skill, step 5: if an implementer's branch and worktree show no change for 60 minutes, the lead
   stops it and lands its committed work, then tests and lands its uncommitted work from a scratch copy.

## Not proposed

- Changing what the harness does with background agents: that is Claude Code's, not the kit's.
