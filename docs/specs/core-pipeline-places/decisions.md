# Decisions — core-pipeline-places

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-pipeline-places`.

### D-1: With SPECS_TRACKED=no, what do /ship and hawthorne init do when a repo's SPECS_DIR is inside it but not ignored by git?   [blocks: core-pipeline-places T6, T7]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by lead · **Decided:** 2026-11-28
**Answer (user):** A, decided by the user at S3's check-in, 2026-11-28: stop with a numbered step that adds <SPECS_DIR>/ to that repo's .git/info/exclude, checked by a new kit-info specs-ignored (R12).
**Unblocked:** core-pipeline-places T6, T7
**Why it matters now:** T6's tests and T7's code are written to one answer. A personal spec that git can see either
fails the clean-tree check or gets committed, which is what C-7 is meant to prevent.
**Context:**
- `hw_tree_dirty` counts untracked files (`lib/hawthorne/run.sh:129-137`, `--untracked-files=all`), so an unignored
  spec makes the tree dirty and init refuses with a confusing reason.
- The ship skill's step 1 needs `git status` clean (`skills/ship/SKILL.md:11-15`).
- `.git/info/exclude` is per clone and untracked, which is how this repo keeps `.kit/verify.env` out of git (core-0-4-0
  D-7's context).
- Plan C-7 says "a clean tree is still required per repo".
**Options:**
  A. Stop with a numbered step that adds `<SPECS_DIR>/` to that repo's `.git/info/exclude`. A new
     `kit-info specs-ignored` checks it (R12).
  B. Ignore spec paths in the clean-tree check when `SPECS_TRACKED=no`. No user step, but a `git add -A` can still
     commit them.
  C. Defer: say nothing, and the user finds out at init's refusal.
**Recommendation:** A, because it keeps the clean-tree rule whole and the fix is one line the user can see.
Confidence: medium.
  What would change it: the work kit's specs living outside every repo (then the check is always true).
  If it turns out wrong: drop the check, one function.
**Timeline impact:** none for any option; A adds about 10 min to T7.

### D-2: May the user add the spec's five template names to three locked tests before tonight?   [blocks: T5, T7, T9, T10]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by planner · **Decided:** 2026-11-28
**Answer (user):** A, decided by the user at S3's check-in, 2026-11-28: the user adds the five names to a forward-only ADDED_050 list in tests/test-pipeline.sh, -agents.sh and -ship.sh before S4's prep; the 35-row pin and the reverse checks stay.
**Unblocked:** T5, T9, T10
**Why it matters now:** R18 and R22 put five new names in the agent and ship templates. Three locked tests accept only
today's 35 names, so T5's `fast` fails and the run parks T5, T7, T9 and T10. No agent may edit those tests
(Delegation, "Must park"; AGENTS.md, Tests D-1).
**Context:**
- The names: `AGENT_IN_WORKTREE`, `AGENT_IN_PLACE`, `AGENT_BY_PLACE`, `SPECS_UNTRACKED` (R22) and `HANDOFF_TEMPLATE` (R18).
- `tests/test-pipeline.sh:81-91` pins 35 names both ways across the eleven sources. `tests/test-pipeline-agents.sh:385-400`
  and `tests/test-pipeline-ship.sh:393-410` pin them one way (every name a source uses is in the table).
- R26 expected no locked edit. AGENTS.md: an approved edit is the user's, made at the check-in before the night.
- If the five joined test-pipeline.sh's both-ways table, it would fail between T5 and T9. A forward-only addition
  avoids that, and T5's, T7's and T9's new tests check that each name is used.
**Options:**
  A. Before prep, the user adds the five names to the forward check only, in the three files (about 6 lines). The
     35-row pin and the reverse check stay as they are. The user commits it on main.
  B. Tonight, T5, T7 and T9 do only the commands, health and init. The template text waits for S5's check-in.
  C. Defer: the run parks T5 at its first `fast`, and everything after it.
**Recommendation:** A, because it is the only option that keeps the night whole and loosens nothing beyond the five
spec'd names. Confidence: high.
  What would change it: a way to write the text without `{{KEY}}`s. There isn't one: the renderer only knows
  `{{?KEY}}` lines (`bin/kit-info:535-545`).
  If it turns out wrong: revert the six lines.
**Timeline impact:** A none (about 15 min of the user's time before prep). B: S4's criterion 2 and part of
criterion 4 move to S5 (about 1.5 h there). C: most of S4 is lost, about one more night.

### D-3: Is S4's "render byte-identical to 0.3.2" checked against 0.4.0, as R2 and R10 say?   [blocks: S4's exit check (verifier), no task]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by planner · **Decided:** 2026-11-28
**Answer (user):** A, decided by the user at S3's check-in, 2026-11-28: renders are checked against 0.4.0; the verifier also renders v0.3.2's sources on both mocks and expects skills/hawthorne/SKILL.md:17 as the only difference, and S4's exit 2 is recorded with that note.
**Unblocked:** S4's exit check (verifier), no task
**Why it matters now:** campaign.md S4's criterion 2 says 0.3.2, but R2 and R10 (approved today) say 0.4.0. 0.4.0
changed `skills/hawthorne/SKILL.md:17` for every kit (S2's `PREFLIGHT_VERIFY` sentence). So at the defaults, that file
can never match 0.3.2.
**Context:** `git diff v0.3.2 main -- agents skills rules templates` shows that one line, and nothing else.
**Options:**
  A. Test against 0.4.0 (T5's fixture). The verifier also renders `v0.3.2`'s sources on both mocks, and expects that
     one line as the only difference.
  B. Literal 0.3.2: it can't be met without reverting a 0.4.0 change.
  C. Defer: the plan uses A.
**Recommendation:** A, because it is what the approved spec says, and it still proves criterion 2's intent (the new
keys change nothing at their defaults). Confidence: high.
  What would change it: the user meant 0.3.2 on purpose.
  If it turns out wrong: the verifier's diff already shows the 0.3.2 line.
**Timeline impact:** none.

### D-4: How does `hawthorne init` give R12's exclude step: a one-command step per repo, or an action script it writes?   [blocks: T7]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by planner · **Decided:** 2026-11-28
**Answer (user):** A, decided by the user at S3's check-in, 2026-11-28: hawthorne init prints one single-command append step per repo; the ship skill's lead writes an action script when more than one repo needs it.
**Unblocked:** T7
**Why it matters now:** design §2 calls it an action-script step "because the append is a redirect". But only agents
write action scripts today: no core script writes under `ACTIONS_DIR` (`grep ACTIONS_DIR lib bin`).
**Context:**
- CORE-RULES "Copy-ready steps" sends `&&`, `;`, `|` and second lines to a script. A single `>>` isn't in that list.
- `steps_lint` passes a one-line block that holds a redirect (`lib/steps.sh:59-69`).
- The ship skill's step 1 is done by the lead, who may write an action script.
**Options:**
  A. init prints one numbered step per repo, each a single append to that repo's `.git/info/exclude`. In the ship
     skill, the lead writes an action script when more than one repo needs it.
  B. init writes `<ACTIONS_DIR>/<NN>-exclude-specs.sh` and prints `bash <path>`. That is a new file-writing behaviour
     for a core script.
  C. Defer: the plan uses A.
**Recommendation:** A, because it adds no new behaviour and passes `steps_lint`. Confidence: medium.
  What would change it: the user reading a redirect as more than one command.
  If it turns out wrong: about 20 lines in `lib/hawthorne/run.sh`.
**Timeline impact:** none for A; B adds about 10 min to T7.

### D-5: How does MIGRATION.md satisfy the locked test that wants a "Renamed commands" row for `AGENT_ISOLATION`?   [blocks: T2 (implementer)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** Option A, confirmed by the user at S4's check-in (2026-11-29): keep the run's choice.
**Unblocked:** T2 (implementer)
**Answer (Hawthorne, review in the morning):** Option A. one MIGRATION.md doc row satisfies the locked test with no name change, no test edit and nothing loosened.
  To reverse: delete the AGENT_ISOLATION row from MIGRATION.md's "Renamed commands" table (and, if the test should then pass, the user edits the locked tests/test-migration.sh). (cost: one line now; a user-approved locked-test edit if the user wants that table to hold only real renames.)
**Why it matters now:** The locked `tests/test-migration.sh` counts every `AGENT_*` and `SKILL_*` key as a renamed
command. If `AGENT_ISOLATION` has no row in MIGRATION.md's "Renamed commands", T2's `fast` fails and the run parks T2
and everything after it.
**Context:**
- `tests/test-migration.sh:73` builds the list from the key name (`AGENT_*`). `:185-190` require one row per key, with
  KA_KEYS' default in the "0.3.0 default" column.
- R1 names the key `AGENT_ISOLATION`, and R20/R21 put it in KA_KEYS and in "New adapter keys". Neither the spec nor the
  plan mentions "Renamed commands".
- The test-writer's reference passes with this extra row (checked against `test-migration.sh`, 190/190):
  `| `AGENT_ISOLATION` (0.5.0; not a name) | `worktree` | new in 0.5.0, not a rename: … nothing to delete |`
- T2's own new test reads only "New adapter keys" and "New adapter.sh functions", so it allows any option.
**Options:**
  A. Add that row, with a note saying it isn't a rename. About 1 line, and no test changes. The cost: the "0.3.0
     default" column holds a 0.5.0 key.
  B. Rename the key so it doesn't start with `AGENT_` (for example `ISOLATION_AGENTS`). This departs from R1, and the
     test-writer's committed test would then need a new file.
  C. Defer: the implementer takes A.
**Recommendation:** A, because it is one line, changes no spec name and loosens no test. Confidence: high.
  What would change it: the user wanting "Renamed commands" to hold only real renames. Then the only way is a
  user-approved edit to the locked test.
  If it turns out wrong: we'd see it in review. Undoing it means deleting the row, plus that edit.
**Timeline impact:** none for A or C. B costs about 30 min (spec, test and fixtures).

### D-6: In a multi-repo workspace, should a repo's own `.agent/allow-test-edits` also allow edits in that repo's worktrees?            [blocks: none (T3 proceeds on the default)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** Option A, confirmed by the user at S4's check-in (2026-11-29): keep the run's choice.
**Unblocked:** none (T3 proceeds on the default)
**Answer (Hawthorne, review in the morning):** Option A. today's rule, the stricter one; no code change, nothing loosened, and the HEAD-lock answers match in both places.
  To reverse: a new task changing kc_main or hooks/kit-guard-tests.sh so a workspace repo's own override reaches its worktrees, with a new test and a guard review round. (cost: about one small task plus a guard review round; until then an override in a workspace repo is ignored in its worktrees (fails safe).)
**Why it matters now:** T3 says "`.agent/allow-test-edits` in the main checkout allows them in both places, as today". In the workspace mock, today, the repo's override allows only the in-place edits. A worktree of that repo honours the workspace root's override, not the repo's.
**Context:**
- `lib/common.sh:42` `kc_main` returns the root itself under `multi-repo-workspace`, so `kit_test_edits_allowed` (`lib/kit-common.sh:40-41`) never maps a workspace repo's worktree back to the repo.
- The hook also checks `KS_ROOT` and `KS_CFG` (`hooks/kit-guard-tests.sh:59-61`). For a workspace worktree, `KS_CFG` is the workspace root.
- Locked `tests/test-kit-guard-tests.sh:288-289` pins the workspace root's override for a workspace worktree. Repo mode maps a worktree to its main checkout (`:242-243`).
- Changing it would loosen the guard, which T3's delegation forbids (plan.md T3, "only to tighten").
**Options:**
  A. Keep today's rule: in a workspace, the workspace root's override covers both places, and the repo's own override covers in place only. No code change. `tests/test-kit-guard-tests-inplace.sh` tests exactly this.
  B. Let the repo's main-checkout override reach its worktrees in a workspace too. This changes the hook or `kc_main`, a loosening, and needs its own task and review round.
  C. Defer: A stands.
**Recommendation:** A. It is "as today", it is the stricter rule, and the workspace root is where a workspace's lead works. Confidence: medium.
  What would change it: in-place workspace runs whose users expect the repo-level file to work everywhere. If it turns out wrong: an override is ignored in a worktree, which fails safe (blocked, not allowed). The cost to undo is a small hook change plus a new test.
**Timeline impact:** none for A or C. B adds about one small task and a guard review round.

### D-7: What does the lead do with a failed in-place attempt's commits?            [blocks: none]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** Option A, confirmed by the user at S4's check-in (2026-11-29): keep the run's choice.
**Unblocked:** nothing else
**Answer (Hawthorne, review in the morning):** Option A. skill wording only; B would rewrite the ship branch and drop a locked test commit, which the HEAD lock forbids.
  To reverse: replace the in-place retry sentence in skills/hawthorne/SKILL.md (and skills/ship/SKILL.md if present) with the chosen rule. (cost: a one-line template edit plus the render tests that pin it.)
**Why it matters now:** In place, a failed task leaves its test(...) and any partial feat(...) commits on the ship branch. The in-place Hawthorne text only says "a retry starts on the ship branch from what the failed attempt committed: look at it first". If nobody decides, the lead improvises per run.
**Context:** requirements.md, design.md and decisions.md of core-pipeline-places say nothing about failed attempts (grep for retry, failed attempt, partial found nothing). In worktree mode a failed attempt's branch is simply not merged. The test guard's HEAD lock means a retry's test-writer cannot rewrite the committed tests; the implementer must build on the partial feat commit or add a follow-up commit.
**Options:**
  A. Keep the wording (look first, build on it) — no history rewrite, ship branch keeps failed commits; the final diff is still correct.
  B. Reset the ship branch to the last done task's commit before each retry — clean history, but rewrites commits and would drop the locked test commit (re-committing it is a test edit).
  C. defer — option A stays.
**Recommendation:** A because B conflicts with the HEAD lock. Confidence: medium. What would change it: a spec rule on history cleanliness. If it turns out wrong: the failed commits are visible in the ship branch log; squash at review.
**Timeline impact:** none for each option.

### D-8: With HANDOFF_TEMPLATE set in a workspace, may the ship render keep its "repeat the push" sentence, followed by the line that hands off to `kit-status handoff`?   [blocks: T9 (the workspace case of tests/test-pipeline-ship-handoff.sh)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** Option A, confirmed by the user at S4's check-in (2026-11-29): keep the run's choice.
**Unblocked:** T9 (the workspace case of tests/test-pipeline-ship-handoff.sh)
**Answer (Hawthorne, review in the morning):** Option A. skill wording only, inside R18; no locked edit and nothing loosened, and the override line follows the sentence explicitly.
  To reverse: at a check-in, the user adds a sixth derived name to the forward lists, and the sentence in skills/ship/SKILL.md moves onto it with a new test file. (cost: about 15 minutes in a later stage: one name, one line, one new test file.)
**Why it matters now:** plan.md (Settled, R18) makes the workspace sentence "repeat the push and the {{REVIEW_UNIT}} steps in each repo" (`skills/ship/SKILL.md:93`, a `{{?WORKSPACE}}` line) a `{{!HANDOFF_TEMPLATE}}` line. It must stay workspace-only and byte-identical at the defaults, so it needs both conditions at once, and the renderer can't express that.
**Context:**
- `kit-info render` honours one marker a line (`bin/kit-info`, `cmd_render`); the locked `tests/test-kit-info.sh:202` pins that a second marker stays as text.
- A sixth derived name ("workspace and no template") fails the locked forward check, `ADDED_050` in `tests/test-pipeline-ship.sh:399`. D-2 allowed five.
- R18 keeps the defaults byte-identical (T5's fixture), so the sentence can't be reworded.
**Options:**
  A. Keep the sentence. Put a `{{?HANDOFF_TEMPLATE}}` line right after it, saying `kit-status handoff <slug>` replaces the push and review steps, one group per repo. The test checks that order. No locked edit.
  B. The user adds a sixth derived name to the forward lists at a check-in, and the sentence moves onto it. The text is clean, and this one line waits a night.
  C. Defer: A.
**Recommendation:** A, because it keeps T9 whole tonight and loosens nothing. The line that overrides it is explicit. Confidence: medium.
  What would change it: the user wanting no render that holds the push sentence alongside the override.
  If it turns out wrong: a reviewer reading the workspace render flags it. B is one name, one line and a new test file.
**Timeline impact:** none for A or C; B moves one line to S5 (about 15 min there).

### D-9: Should an empty `note:` line in a morning-actions or hand-off template be dropped?   [blocks: none (T9 proceeds on the default)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** Option A, confirmed by the user at S4's check-in (2026-11-29): keep the run's choice.
**Unblocked:** none (T9 proceeds on the default)
**Answer (Hawthorne, review in the morning):** Option A. keeps 0.4.0's output byte for byte (R17) for a case outside the documented note: <text> grammar.
  To reverse: a later spec drops empty notes in steps_from_template (one line) with a new test for the edge. (cost: one line plus a new test file.)
**Why it matters now:** R17's property ("the output SHALL pass `steps_lint --generated`") fails for a step whose only note is empty: the blank line counts as its prose, so it gets neither a block nor "Do this by hand.". 0.4.0's renderer does the same. T9's property test found it (seed 4242, case 7).
**Context:**
- ADAPTER.md ("Reviews") documents `note: <text>`; an empty note is outside it.
- R17 also keeps the morning output byte-identical to 0.4.0's for the same template. Dropping empty notes changes it only for templates that hold one; neither mock's does.
**Options:**
  A. Keep 0.4.0's behaviour. The property samples only the documented grammar, and the test says so.
  B. Drop empty notes in `steps_from_template` (about one line), with a new test for that edge.
  C. Defer: A.
**Recommendation:** A tonight, B in a later spec, because it is a corner outside the documented syntax and R17's byte-identity holds as written. Confidence: medium.
  What would change it: a kit whose template uses an empty `note:` as a spacer.
  If it turns out wrong: a morning report with an empty step; the fix is one line plus a test.
**Timeline impact:** none for any option.

### D-10: Do S4 round 2's six low findings get fixed before 0.5.0 is cut, or ship as 0.5.0 known limits?   [blocks: the 0.5.0 release stage]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by lead · **Decided:** 2026-11-29
**Answer (user):** Option A, chosen by the user at S4's check-in (2026-11-29): a small fix task before 0.5.0 is cut, run first in S5 (the component walk for findings 1-3, GIT_LITERAL_PATHSPECS for 4, and the skill sentence for 6, with a new test file and one guard review).
**Unblocked:** the 0.5.0 release stage
**Why it matters now:** the run's one fix round is spent. Findings 1-4 let `kit-info specs-ignored` say "ignored" while
git sees spec files, though only under the new opt-in `SPECS_TRACKED=no`, and the clean-tree checks still catch it.
Finding 1 is a regression from round 1 inside this branch.
**Context:**
- The campaign's S2c check-in, D-13 A: only a finding that fails open against main gets a tightening fix; anything else
  is a known limit for the next release. None of these fails open against main (round 2 verdict).
- The reviewer's suggested fix for 1-3 is one change: walk SPECS_DIR's path component by component, give each in-repo
  link its own line without a slash and the physical target `/<rel>/`, and ask check-ignore about an existing directory
  without the trailing slash. Finding 4 is one environment variable. Finding 6 is one sentence of skill text.
- `docs/specs/core-pipeline-places/release-notes.md` "Known limits" doesn't list these yet.
**Options:**
  A. A small fix task by day, or in the next stage, before 0.5.0 is cut: the component walk, the literal pathspec and
     the skill sentence, with a new test file, then one guard review. About 1-1.5 h including the review.
  B. Ship them as 0.5.0 known limits: add the six to release-notes.md's Known limits, and fix in 0.5.1.
  C. Defer: B, the D-13 A default.
**Recommendation:** A, because finding 1 is a regression this branch introduced, the fix is small and local to
`kc_specs_exclude`, and 0.5.0 isn't cut yet. Confidence: medium.
  What would change it: a release date for 0.5.0 that can't take another guard round.
  If it turns out wrong: a kit using SPECS_TRACKED=no sees its specs as untracked files in `git status`, and the
  clean-tree checks stop /ship and Hawthorne. Cost: the same fix in 0.5.1.
**Timeline impact:** A adds about 1-1.5 h before the release stage. B and C: none.

### D-11: Do S5's four low guard-review findings on T11 ship as 0.5.0 known limits, or get fixed before 0.5.0 is cut?   [blocks: core-pipeline-places verified, S5 exit 1, release-0-5-0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** Kept at S5's check-in, 2026-11-29: A, as the run decided.
**Unblocked:** core-pipeline-places verified, S5 exit 1, release-0-5-0
**Answer (Hawthorne, review in the morning):** Option A. plan.md's T11 (approved at S4's check-in) applies D-13 A to this review: only a finding that fails open against main gets a fix, and none does; all four are in release-notes.md's Known limits.
  To reverse: answer this D-n again with B (--supersedes) and add a small fix task to core-pipeline-places before release-0-5-0 is cut, or in 0.5.1. (cost: one small task, about 1-1.5 h with a new test file and one guard review.)
**Why it matters now:** campaign.md S5's first exit criterion wants every confirmed finding "fixed with a test or filed as a brief". These four are neither: the reviewer applied campaign D-13 A, which you decided for S2d's leftovers, so the verifier calls the spec NOT READY until you choose.
**Context:**
- All low, none fails open against main, only with the opt-in `SPECS_TRACKED=no` (.agent/review/ship/core-0-4-0-s5-core-pipeline-places.md):
  1. a chain of links leaves the middle link without an exclude line (lib/common.sh:179-182), a partial miss of R27;
  2. a newline in a name splits or drops a printed line (lib/common.sh:182, 186-188);
  3. a `*` or `?` in SPECS_DIR passes and hides sibling paths (lib/common.sh:181, 186);
  4. a SPECS_DIR that is a regular file passes (lib/common.sh:205).
- release-notes.md's Known limits already lists all four (commit ee6cfdc). plan.md:565 reads D-13 A as covering T11.
- Preflight's and /ship's clean-tree checks still refuse a tree where git sees the specs (S4 evidence).
- For S4's six findings you chose a fix task (D-10 A).
**Options:**
  A. Ship them as 0.5.0 known limits. No work. R27 stays unmet for link chains.
  B. A small fix task before release-0-5-0: walk link targets with a hop limit, refuse newlines, escape `*` and `?`, refuse a non-directory end. Needs a new test file and one guard review. About 1-1.5 h (a guess, from T11's size).
  C. Defer: A, plan.md:565's reading.
**Recommendation:** A, because all four are low, opt-in, documented and caught by the clean-tree checks, and S5 still holds core-status-people and the release. Confidence: medium.
  What would change it: a kit that turns `SPECS_TRACKED=no` on with a linked specs directory at switch time. If it turns out wrong: someone sees `?? bridge` in git status after following the step. Undoing it costs one small task in 0.5.1.
**Timeline impact:** A: none. B: S5 grows by about 1-1.5 h (a guess).
