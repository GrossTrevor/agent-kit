---
name: formal-model
description: Build or update a TLA+ model of a race-prone or stateful part of a system (workflows, background jobs, sync, permissions over time), check it with TLC, and turn counterexamples into failing tests.
---
# /formal-model <area>

Goal: find bugs, not produce a proof. Counterexamples that reproduce against the real code are the output.

1. **Scope.** Read the code for `<area>` and its spec's `## State machine` section. Pick the smallest
   part where interleavings matter (two users editing, a job retrying while a user acts, a webhook
   arriving twice).
2. **Model.** Write `formal/<area>/<Area>.tla`. Model the environment nondeterministically: requests
   and messages may be duplicated, delayed, reordered or dropped; workers crash and retry; users act at
   any time. Keep state small enough for TLC to finish in minutes.
3. **Invariants** as named operators tied to requirement ids (`NoDoubleGrade == \* R3`). Add a
   liveness property where it makes sense, with explicit fairness.
4. **Configs.** `formal/<area>/<Area>.cfg` (must pass) and `formal/<area>/<Area>.mutant.cfg` — the same
   model with one guard disabled via a constant; it must FAIL. If it passes, the invariants are vacuous.
5. **Run** `{{VERIFY_CMD}} formal <area>`.
6. **Counterexamples** → failing unit or e2e tests against the real code. Only a reproduced failure
   counts. Fix the code, not the model.
7. **Report:** invariants, state-space size, counterexamples, which reproduced, tests added.

{{?SECOND_OPINION_ASK_CMD}}Ask {{SECOND_OPINION_NAME}} to audit the invariants: `{{SECOND_OPINION_ASK_CMD}}`, with `<prompt>` as
{{?SECOND_OPINION_ASK_CMD}}`Read formal/<area>. For each invariant, say whether it captures the requirement it cites, and how it could be vacuous.`
{{?SECOND_OPINION_ASK_CMD}}If it can't run, say `{{SECOND_OPINION_NAME}} second opinion: NOT RUN (<error>)`.
{{?SECOND_OPINION_ASK_CMD}}Run it in the foreground with the Bash tool's timeout set to 600000 ms. If the timeout ends it, say
{{?SECOND_OPINION_ASK_CMD}}`{{SECOND_OPINION_NAME}} second opinion: NOT RUN (no result after 10 minutes)` and don't retry it.
