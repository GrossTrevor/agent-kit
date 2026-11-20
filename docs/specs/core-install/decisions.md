# Decisions — core-install

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-install`.

### D-1: Which parts of check-tools.sh and enable-repo.sh move into the core in 0.3.0?   [blocks: core-install requirements, S4 sizing]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** C: all of it. The check-tools runner moves into the core as `kit-info tools [--install]`, and enable-repo's generic part as `tools/kit-enable.sh`, with the release tasks kept last so a check-in can split the stage if the night runs short. The user asked about C's risks first and wants all the tools in the release, if possible. Accepted risks: likely a second night, which uses the campaign's remaining budget slack ($300 total); the generic enable's shape is designed from the workspace mock, a guess about the work kit.
**Unblocked:** core-install, requirements, S4, sizing
**Why it matters now:** S4 is one 6-hour night. The named mechanics already make 15 small tasks, and each extra part adds a test-and-implementation pair.
**Context:**
- The ask names the core's mechanics: the settings merge (with the hooks), hash-skip, the rules block and kit-metrics. INBOX item 12 lists the same.
- check-tools.sh: about 40 of its 74 lines are a generic probe runner. The tool list is mostly web (:40), and the probes are in lib-common.sh:132-175, which core-hooks splits.
- enable-repo.sh: about 40 of its 208 lines are generic (:32, :37-41, :114-117, :200-208). The rest is web: the CI workflow (:123-198) and an earlier kit's migration (:44-89).
**Options:**
  A. Only the named mechanics. Both scripts stay in the kit, and MIGRATION.md says so.
  B. A, plus check-tools' runner as `kit-info tools [--install]`. That's 2 more tasks and about 250 more lines, and it depends on core-hooks' split.
  C. B, plus enable-repo's generic part as `tools/kit-enable.sh`. 2 more tasks.
  (Defer: the agent uses A.)
**Recommendation:** A, because S4 stays one night, and adopting 0.3.0 needs neither script. Confidence: medium. That the work kit has its own checks is a guess.
  What would change it: the work kit duplicating the gitleaks probe or the excludes. If it turns out wrong: a later release moves them, which is additive.
**Timeline impact:** A: none. B: S4 likely needs a second night. C: a second night, almost certainly.

### D-2: Should each core-install task id carry its own tests and then its code, re-scoped from tasks.md?   [blocks: S4a prep, T1-T19]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-20 by planner · **Decided:** 2026-11-20
**Answer (user):** A (the user's, at the 2026-11-20 check-in): keep the 19 ids and the stages; each id carries its own tests and then its code, as core-install plan.md has it (the core-verify and capability-slots D-2 precedent).
**Unblocked:** S4a, prep, T1-T19
**Why it matters now:** tasks.md's odd ids commit a test that stays red until the next id. Hawthorne parks a task whose verify can't pass on its own, so T1 would park tonight and S4a would stop at its first task.
**Context:**
- tasks.md:22, 40, 55, 67, 84, 102, 121, 134 and 148: "fails until T<n+1>".
- core-verify D-2 (A) and capability-slots D-2 (A) re-scoped their ids this way (capability-slots plan.md:18-22).
- The campaign's Covers lists fix the ids (campaign.md, S4a and S4b).
- plan.md "Tasks" gives each id one slice (e.g. keys, then mocks; installer check phase, then write phase), adding four test files beyond requirements.md's list (test layout is delegated).
**Options:**
  A. Keep the 19 ids and stages; each id is its tests then its code, as plan.md has it. No re-approval.
  B. Keep tasks.md's shape. The odd ids park every night, and S4 can't finish.
  C. Merge each pair into one id: 10 ids, new Covers lists, a campaign re-approval.
**Recommendation:** A, the precedent twice over. Confidence: high.
  What would change it: Hawthorne gaining a "red until" task kind. If it turns out wrong: moving a case between ids costs a task, not a stage.
**Timeline impact:** A none. B: S4 never completes. C none, plus a re-approval before prep.


### D-3: Should TOOLS_CHECK_CMD's default stay empty in 0.3.0, since changing it breaks two locked assertions?   [blocks: T10, T17]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-20 by planner · **Decided:** 2026-11-20
**Answer (user):** A (the user's, at the 2026-11-20 check-in): TOOLS_CHECK_CMD's default stays empty in 0.3.0; T10 leaves it, and MIGRATION.md's row tells a kit to set TOOLS_CHECK_CMD=kit-info tools. No locked test changes.
**Unblocked:** T10, T17
**Why it matters now:** tasks.md T10 changes the default to `kit-info tools`. Two locked assertions expect it empty on the workspace mock, so T10 would park tonight, and the test guard refuses agents the edit (journal, 2026-11-17 05:46).
**Context:**
- `tests/test-pipeline-ship.sh:137`: `pin "$WS" TOOLS_CHECK_CMD ''`.
- `tests/test-pipeline-ship.sh:313`: the workspace mock's onboard skill must say "install command", which only the `{{!TOOLS_CHECK_CMD}}` line has (`skills/onboard/SKILL.md:14-15`).
- The mock can't set it empty instead: `tests/test-pipeline-keys.sh:136-138` wants the core's default, unset.
- Planned in core-pipeline design.md:336 and core-install design.md:314 (MIGRATION's row).
**Options:**
  A. Keep it empty. T10 leaves it alone, and MIGRATION.md's row tells a kit to set `TOOLS_CHECK_CMD=kit-info tools`: one adapter line per kit.
  B. Change it. The user amends both lines on the S4a branch at the check-in, before prep; T10 also edits `lib/adapter.sh`, a fixture line and ADAPTER.md.
  (C. defer: the plan uses A.)
**Recommendation:** A, because it needs nothing before tonight, and a later release can change the default additively. Confidence: medium.
  What would change it: wanting every kit to get the tools check with no line of its own. If it turns out wrong: a one-line default change and the two amendments in a later release.
**Timeline impact:** A none. B needs the user's edit before S4a's prep, or T10 parks.

