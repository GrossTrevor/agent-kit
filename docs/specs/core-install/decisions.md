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


### D-4: Should INSTALL_SETTINGS_REMOVE be able to remove the core's own deny rules, or only entries from the user's file?   [blocks: fix round for S4b review finding C5]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-22 by web-reviewer · **Decided:** 2026-11-22
**Answer (user):** A. Apply INSTALL_SETTINGS_REMOVE items to the user's file only, before the merge. The core's base, the kit's INSTALL_SETTINGS and the generated layer can't be removed.
**Unblocked:** S4b, review, C5
**Why it matters now:** today a kit's remove item deletes the core base's `Read(~/.ssh/**)` and the generated `Edit(<INSTALL_HOME>/**)` deny (repro r5). Fixing it means choosing which spec line wins.
**Context:**
- R26 (requirements.md:138) "each INSTALL_SETTINGS_REMOVE entry is removed from its list", and design.md:151 applies it after the union.
- R21 (requirements.md:117) and design.md:413: "a kit can only add permission rules, never remove the core's". AGENTS.md: "Kits only add."
- The only planned use is the web kit's `sandbox.excludedCommands|codex`, a stale user entry (design.md:136).
**Options:**
  A. Apply remove items to the user's file only, before the merge. The core's and the kit's layers can't be removed. Small change in settings.sh/settings.jq.
  B. Keep it, and refuse a remove item that names an entry in the base or generated layer (check phase).
  C. Defer: a kit can loosen the core's denies.
**Recommendation:** A: it matches the one use and R21 directly. Confidence: high.
  What would change it: a kit needing to drop a core base rule (none known). If it turns out wrong: a kit's remove item stops working on its own layer, seen at once in `--print-settings`.
**Timeline impact:** none for A or B (one task in the fix round).


### D-5: Should R7's refusals also cover another kit's install and the installer's own config and agent directories?   [blocks: fix round for findings C8, C9]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-22 by web-reviewer · **Decided:** 2026-11-22
**Answer (user):** A. Add ~/.config/<KIT_NAME>, ~/.claude/agents and ~/.claude/skills to R7's shared directories (is, holds, or is inside), and require an existing install's kit/adapter.conf KIT_NAME to match. The KIT_NAME half is already in S4b's F8 fix (cac3d19, lib/install/common.sh:86-90, unreviewed); this approves it into R7. The directory half is still to do.
**Unblocked:** findings, C8, C9
**Why it matters now:** `INSTALL_HOME=~/.config/<KIT_NAME>` is accepted, and the second install's swap deletes the user's `deny-commands` and the manifest (r9), loosening the shell guard. Another kit's install is replaced without a word (r8).
**Context:**
- R7 (requirements.md:66-69) lists the shared directories by name; ~/.config/<KIT_NAME>, ~/.claude/agents and ~/.claude/skills aren't on it.
- R7's property says "an earlier install of the same kit", but its check is only `core/VERSION` and `kit/adapter.conf` (common.sh:72).
- R6: the policy files are created "only when missing", so they're meant to last.
**Options:**
  A. Add ~/.config/<KIT_NAME>, ~/.claude/agents and ~/.claude/skills to R7's list (is, holds, or is inside), and require the existing `kit/adapter.conf`'s KIT_NAME to match.
  B. A's directory list only; leave kit identity out.
  C. Defer: both repros stay possible.
**Recommendation:** A: both are one-line refusals in the check phase. Confidence: medium.
  What would change it: a kit that renames KIT_NAME and wants its old install replaced. If it turns out wrong: that kit's install refuses with a clear reason; the user removes the old directory.
**Timeline impact:** none (one task).


### D-6: Should hook commands be shell-quoted, or should the installer refuse an INSTALL_HOME a shell would split?   [blocks: fix round for finding C7]  [reversible: costly]
**Status:** superseded · **Raised:** 2026-11-22 by web-reviewer · **Decided:** 2026-11-22 · **Superseded:** 2026-11-22 by D-7
**Answer (user):** B. Quote the path in each hook command ('<path>'), teach the merge's `ours` filter both the quoted and bare forms, and refuse, in the check phase, an INSTALL_HOME (or HOME) whose path contains a single quote. design.md's hook-command format changes to the quoted form.
**Unblocked:** fix, round, for, finding, C7
**Why it matters now:** with a space in INSTALL_HOME (or HOME), every registered guard exits 127 in Claude Code's shell, which doesn't block, so the guards are silently off while the install says it succeeded (r7).
**Context:**
- design.md:94-98 fixes the form: the bare absolute path. The merge's `ours` filter (settings.jq:11-13) matches it by prefix.
- ki_safe_dir (common.sh:54-74) accepts any characters.
- core-hooks expects absolute paths (its design.md:373).
**Options:**
  A. Refuse, in the check phase, an INSTALL_HOME whose path holds anything outside `[A-Za-z0-9._/+@-]`. No format change; a user with a spaced HOME can't install until they set INSTALL_HOME elsewhere (it must stay under HOME, so not at all).
  B. Quote the path in the command (`'<path>'`), and teach `ours` both forms. Changes design.md's format and the slimming night's diff.
  C. Defer: fail-open on such paths.
**Recommendation:** B, because A locks out users whose HOME has a space. Confidence: medium.
  What would change it: knowing no user of either kit has such a HOME (then A is simpler). If it turns out wrong: B's quoted form shows up in the web kit's `--print-settings` diff.
**Timeline impact:** A none; B about one task more (format, `ours`, tests).

### D-7: How should hook commands carry an INSTALL_HOME a shell would split, given the locked tests assert the bare form?   [blocks: S4c fix round for finding F4]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-22 by claude · **Supersedes:** D-6 · **Decided:** 2026-11-22
**Answer (user):** A. Hook commands keep the bare absolute path, and are single-quoted only when the path holds a character outside [A-Za-z0-9._/+@-]. The check phase refuses a path containing a single quote. The merge's `ours` filter matches both forms. No locked test changes.
**Unblocked:** S4c, fix, round, for, finding, F4
**Why it matters now:** D-6 chose always quoting. The locked `tests/test-install-hooks.sh` asserts the bare command (`.command == $ih + "/core/hooks/kit-guard-bash.sh"`, :141-161, :206-208; also `tests/test-install-settings.sh:206`), so that task would park tonight under D-1.
**Context:**
- D-6 (this log): B, quote `'<path>'`, `ours` learns both forms, refuse a `'`. Its brief didn't count the locked assertions.
- core-workflow D-1: existing test files are locked; changing an assertion parks.
- Repro r7: a space in INSTALL_HOME makes every guard exit 127, which doesn't block.
**Options:**
  A. Quote only when the path holds a character outside `[A-Za-z0-9._/+@-]`; bare otherwise. Refuse a `'`. `ours` matches both forms. No locked test changes; a spaced HOME installs.
  B. Always quote (D-6 as answered), and the user edits the bare-form assertions themselves before tonight.
  C. Refuse such paths (D-6's A): a spaced HOME can't install.
**Recommendation:** A because it fixes r7 with no locked-test change and no lockout. Confidence: medium-high.
  What would change it: wanting one uniform format across all installs. If it turns out wrong: two command forms in settings, seen in `--print-settings`; moving to always-quoted later is B's test edit.
**Timeline impact:** A none beyond D-6's one task. B a manual test edit today. C none.

### D-8: When the next release starts, what happens to `tests/test-release-files.sh`'s 0.3.0 pins?            [blocks: none in S4; the first post-0.3.0 change]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-22 by hawthorne · **Decided:** 2026-11-22 · **Decided:** 2026-11-22
**Answer (user):** Confirmed A at the check-in on 2026-11-22: keep the 0.3.0 pins; relax them in the next release spec.
**Unblocked:** in, S4;, the, first, post-0.3.0, change
**Answer (Hawthorne, review in the morning):** Option A. R54 is a check for the end of S4; relaxing it now would let a leftover Unreleased heading pass, and nothing in S4 is blocked.
  To reverse: at the next release's spec, the user approves one edit to tests/test-release-files.sh (or its retirement) that relaxes the 0.3.0 pins. (cost: one approved test edit when 0.3.1 or the next Unreleased section starts; until then the test is red on such a change.)
**Unblocked:** in, S4;, the, first, post-0.3.0, change
**Why it matters now:** nothing in S4. The test pins `VERSION` to exactly `0.3.0`, wants `## 0.3.0 (<date>)` as
CHANGELOG.md's first `## ` heading, and wants no `## Unreleased`, as the plan says (plan.md T18; R54 "WHEN S4 ends").
After 0.3.0 the file is locked like every test (plan.md "Tests first"; AGENTS.md "Tests (D-1, R45)").
**Context:**
- design.md "From S1 to S3": each stage adds its bullets under `## Unreleased`. The first later stage that does that,
  or a 0.3.1 bump, turns this test red.
- `sync-core.sh` runs the release's own `tests/run.sh`, so a 0.3.1 release that still has this file fails its own
  sync into a kit (README "Working on it").
- Nobody can edit the file without the user's say-so.
**Options:**
  A. Keep it as written. The next release's spec retires it or relaxes it, as a test change the user approves.
  B. Change it now (still in T18): VERSION is at least 0.3.0, the CHANGELOG has a dated `## <VERSION>` entry and a
     dated `## 0.3.0` one, and `## Unreleased` is allowed above it. That's weaker for S4: a `## Unreleased` left in
     by mistake would pass.
  C. Defer, which means A.
**Recommendation:** A, because R54 is a check for the end of S4 and B would let through the mistake it's there to
catch. Confidence: medium. What would change it: a 0.3.x release planned before the next spec cycle.
If it turns out wrong: the first `## Unreleased` turns the test red; undoing it is one approved edit.
**Timeline impact:** none for S4 under either option. Under A, the next release takes one approved test edit.

### D-9: Is the S4c review fix round (3458a0e, fad120b) reviewed again before the user merges S4c?            [blocks: the S4c merge]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-22 by lead · **Decided:** 2026-11-22
**Answer (user):** A: review first. Chosen at the check-in on 2026-11-22.
**Unblocked:** nothing else
**Why it matters now:** the six C1-C6 fixes and the C3 follow-up touch the installer's settings merge, hook registration, pre-commit and release-check, which every kit's install goes through, and nobody has re-read them with a second opinion.
**Context:**
- Evidence file `.agent/evidence/ship/core-workflow-s4c-core-install.md`: "The six review fixes are unreviewed."
- The one fix that was re-read (C3) had loosened pre-commit to fail open when `git diff` fails; fixed in fad120b (journal 2026-11-22T06:58).
- Each fix is pinned by tests/test-install-review-s4c-round2.sh (32/32) or tests/test-precommit-git-fails.sh.
**Options:**
  A. A focused web-reviewer pass with Codex on 3458a0e and fad120b before the merge: about $5-10 and 20-30 minutes.
  B. Merge as is; the next release's review covers it.
  C. Defer, which means B.
**Recommendation:** A, because last night showed a fix in this round can loosen a guard. Confidence: medium.
  What would change it: a budget too tight for one more review. If it turns out wrong: a loosened guard reaches every kit at its next sync.
**Timeline impact:** A: the S4c merge waits about half an hour. B: none.

### D-10: Does the installer keep refusing a settings path that is a list on one side and not a list on the other (review fix C5)?            [blocks: the S4c merge]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-22 by lead · **Decided:** 2026-11-22
**Answer (user):** A: keep the refusal and document it (with the single-quote refusal) in CHANGELOG 0.3.0 and MIGRATION.md before the merge. Chosen at the check-in on 2026-11-22.
**Unblocked:** the, S4c, merge
**Why it matters now:** 3458a0e made it stricter than before for users, and neither CHANGELOG 0.3.0 nor MIGRATION.md says so.
**Context:**
- lib/install/settings.jq (3458a0e): `error("<path> is a list on one side and not a list on the other")`, raised in the check phase before any write (evidence file, "What could go wrong after merge").
- Journal 2026-11-22T06:10 quirk: this includes a scalar in the user's own settings.json where a layer has a list.
- The same round added a refusal of a single quote in a kit hook's script path, also undocumented (evidence addendum).
**Options:**
  A. Keep the refusal; add one line for each new refusal to CHANGELOG 0.3.0 and MIGRATION.md "Behaviour changes" on the stage branch before the merge.
  B. Keep it with no doc change.
  C. Loosen it back to the scalar replacing the list: a fix, a test change and a superseding decision.
**Recommendation:** A, because it fails loudly and leaves the machine as it was, and kits adopting 0.3.0 read MIGRATION.md. Confidence: high.
  What would change it: a known kit whose users' settings carry such a scalar. If it turns out wrong: an install refuses with the path named; loosening is one fix.
**Timeline impact:** A: two doc lines today. B: none. C: one more fix round.

### D-11: Are the five findings of the fix-round review (round 2) fixed before the S4c merge and the 0.3.0 release?            [blocks: the S4c merge; the 0.3.0 release]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-22 by lead · **Decided:** 2026-11-22
**Answer (user):** A: fix all five today in one round on the stage branch, tests first, before the S4c merge. Chosen at the check-in on 2026-11-22.
**Unblocked:** the, S4c, merge;, the, 0.3.0, release
**Why it matters now:** 0.3.0 is what every kit syncs next, and one finding lets a kit's settings layer turn the sandbox off, which CHANGELOG 0.3.0 says can't happen.
**Context:**
- Review `.agent/review/ship/core-workflow-s4c-core-install-round2.md` (fix-needed, Codex ran). Repros r1, r4, r5 re-run by the lead: each exits 1.
- 4 (Medium, predates the round): a kit layer `"sandbox": null` passes `_ki_settings_bad` (lib/install/settings.sh:24) and `$o * $n` drops `sandbox.enabled: true` (r5: merged `.sandbox` is `{"failIfUnavailable":true}`).
- 1 (Low): pre-commit misses a named env file whose name isn't valid UTF-8; fix `export LC_ALL=C`. The new CHANGELOG/MIGRATION "catches C-quoted paths" overclaims until then.
- 5 (Low, predates): pre-commit's `--diff-filter=ACMR` misses a type change (`T`); fix `ACMRT`.
- 2, 3 (Trivial, fail closed or vacuous): `{{KEY}}` in KIT_NAME; release-check's hook loops pass vacuously on a missing hooks file.
- No campaign stage is left (15/15); day 9 of 10.
**Options:**
  A. One fix round today in this session, on the stage branch: a new test file first, then the five fixes, then agent-verify full. About 1-2 hours; cost a guess.
  B. Fix 4, 1 and 5 today; 2 and 3 go to the next release's spec.
  C. Merge as is; all five go to the next release's spec, and 0.3.0 isn't tagged until then.
**Recommendation:** A, because every fix is a few lines with a known repro, and 4 is a sandbox hole in the release every kit syncs. Confidence: high.
  What would change it: no time today. If it turns out wrong: a fix that breaks the installer shows in tests/run.sh and release-check.
**Timeline impact:** A: the merge waits 1-2 hours, inside day 9. B: a little less. C: none now; 0.3.0 waits for the next spec.
